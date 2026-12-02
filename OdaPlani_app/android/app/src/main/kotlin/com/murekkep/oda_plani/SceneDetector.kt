package com.murekkep.oda_plani

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.Image
import com.google.ar.core.Pose
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.objectdetector.ObjectDetector
import java.io.ByteArrayOutputStream
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Kamera karesinde eşya arar (MediaPipe, EfficientDet-Lite0 / COCO) ve her
 * eşyanın zemine değdiği ön noktayı, genişliğini ve yüksekliğini dünya
 * koordinatında tahmin eder. Kare yakalandığı andaki kamera pozu ve iç
 * parametreleriyle çalıştığı için ARCore karesinden bağımsız, arka planda koşar.
 */
class SceneDetector private constructor(private val detector: ObjectDetector) {

    /** Yakalanan kare: NV21 baytlar + o anki kamera bilgisi. */
    class Capture(
        val nv21: ByteArray,
        val width: Int,
        val height: Int,
        /** Görüntüyü dik yapmak için saat yönünde döndürme (0/90/180/270). */
        val rotation: Int,
        val pose: Pose,
        val focal: FloatArray,
        val principal: FloatArray,
        val floorY: Float,
    )

    fun detect(c: Capture): List<Map<String, Any?>> {
        val upright = toBitmap(c)
        val result = detector.detect(BitmapImageBuilder(upright).build())
        val uw = upright.width.toFloat()
        val uh = upright.height.toFloat()
        upright.recycle()
        val margin = 4f

        val out = mutableListOf<Map<String, Any?>>()
        for (d in result.detections()) {
            val cat = d.categories().firstOrNull() ?: continue
            val b = d.boundingBox()
            // Tabanı görünmüyorsa zemine değdiği yer bilinmez.
            if (b.bottom >= uh - margin) continue
            val cx = (b.left + b.right) / 2f

            val front = floorHit(c, cx, b.bottom) ?: continue
            val left = floorHit(c, b.left, b.bottom) ?: continue
            val right = floorHit(c, b.right, b.bottom) ?: continue
            val width = horizontal(left, right)

            // Kameradan eşyaya yatay bakış yönü.
            val o = c.pose.translation
            var vx = front[0] - o[0]
            var vz = front[2] - o[2]
            val len = sqrt(vx * vx + vz * vz)
            if (len < 0.2f) continue
            vx /= len
            vz /= len

            // Tepe: ön noktadan geçen, kameraya bakan dik düzlemle kesişim.
            var height: Double? = null
            if (b.top > margin) {
                val (ro, rd) = ray(c, cx, b.top)
                val denom = rd[0] * vx + rd[2] * vz
                if (abs(denom) > 1e-4f) {
                    val t = ((front[0] - ro[0]) * vx + (front[2] - ro[2]) * vz) / denom
                    if (t > 0) height = (ro[1] + rd[1] * t - c.floorY).toDouble()
                }
            }

            out += mapOf(
                "label" to cat.categoryName(),
                "score" to cat.score().toDouble(),
                "front" to doubleArrayOf(front[0].toDouble(), front[2].toDouble()),
                "dir" to doubleArrayOf(vx.toDouble(), vz.toDouble()),
                "width" to width.toDouble(),
                "height" to height,
                // Dik görüntüde kutu, 0–1 (ekranda o an göstermek için).
                "box" to doubleArrayOf(
                    (b.left / uw).toDouble(), (b.top / uh).toDouble(),
                    (b.right / uw).toDouble(), (b.bottom / uh).toDouble(),
                ),
            )
        }
        return out
    }

    fun close() = detector.close()

    // --- Geometri ---

    /** Dik görüntüdeki noktayı ham sensör görüntüsü pikseline çevirir. */
    private fun toSensor(c: Capture, x: Float, y: Float): FloatArray = when (c.rotation) {
        90 -> floatArrayOf(y, c.height - 1 - x)
        180 -> floatArrayOf(c.width - 1 - x, c.height - 1 - y)
        270 -> floatArrayOf(c.width - 1 - y, x)
        else -> floatArrayOf(x, y)
    }

    /** Dik görüntüdeki noktadan dünyaya ışın (başlangıç, yön). */
    private fun ray(c: Capture, x: Float, y: Float): Pair<FloatArray, FloatArray> {
        val s = toSensor(c, x, y)
        // ARCore kamera pozu: +X sağ, +Y yukarı, -Z bakış (sensör okuma yönünde).
        val dir = floatArrayOf(
            (s[0] - c.principal[0]) / c.focal[0],
            -(s[1] - c.principal[1]) / c.focal[1],
            -1f,
        )
        return c.pose.translation to c.pose.rotateVector(dir)
    }

    private fun floorHit(c: Capture, x: Float, y: Float): FloatArray? {
        val (o, d) = ray(c, x, y)
        if (d[1] > -1e-4f) return null
        val t = (c.floorY - o[1]) / d[1]
        if (t <= 0f || t > 12f) return null
        return floatArrayOf(o[0] + d[0] * t, c.floorY, o[2] + d[2] * t)
    }

    private fun horizontal(a: FloatArray, b: FloatArray): Float {
        val dx = a[0] - b[0]
        val dz = a[2] - b[2]
        return sqrt(dx * dx + dz * dz)
    }

    private fun toBitmap(c: Capture): Bitmap {
        val yuv = YuvImage(c.nv21, ImageFormat.NV21, c.width, c.height, null)
        val jpeg = ByteArrayOutputStream()
        yuv.compressToJpeg(Rect(0, 0, c.width, c.height), 80, jpeg)
        val bytes = jpeg.toByteArray()
        val raw = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        if (c.rotation == 0) return raw
        val m = Matrix().apply { postRotate(c.rotation.toFloat()) }
        val rotated = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, false)
        raw.recycle()
        return rotated
    }

    companion object {
        /** Odada işe yarayan COCO sınıfları. */
        private val labels = listOf(
            "chair", "couch", "bed", "dining table", "tv", "refrigerator",
            "potted plant", "toilet", "sink", "oven", "bench",
        )

        fun create(context: Context): SceneDetector? = try {
            val options = ObjectDetector.ObjectDetectorOptions.builder()
                .setBaseOptions(
                    BaseOptions.builder().setModelAssetPath("efficientdet_lite0.tflite").build(),
                )
                .setRunningMode(RunningMode.IMAGE)
                .setScoreThreshold(0.45f)
                .setMaxResults(8)
                .setCategoryAllowlist(labels)
                .build()
            SceneDetector(ObjectDetector.createFromOptions(context, options))
        } catch (e: Exception) {
            null
        }

        /** YUV_420_888 görüntüyü NV21 bayt dizisine kopyalar. */
        fun nv21(image: Image): ByteArray {
            val w = image.width
            val h = image.height
            val out = ByteArray(w * h * 3 / 2)
            val y = image.planes[0]
            var pos = 0
            val yBuf = y.buffer
            for (row in 0 until h) {
                val start = row * y.rowStride
                for (col in 0 until w) {
                    out[pos++] = yBuf.get(start + col * y.pixelStride)
                }
            }
            val u = image.planes[1]
            val v = image.planes[2]
            val uBuf = u.buffer
            val vBuf = v.buffer
            for (row in 0 until h / 2) {
                for (col in 0 until w / 2) {
                    out[pos++] = vBuf.get(row * v.rowStride + col * v.pixelStride)
                    out[pos++] = uBuf.get(row * u.rowStride + col * u.pixelStride)
                }
            }
            return out
        }
    }
}
