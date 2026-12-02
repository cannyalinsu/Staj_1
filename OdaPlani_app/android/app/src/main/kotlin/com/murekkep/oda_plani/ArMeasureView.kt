package com.murekkep.oda_plani

import android.app.Activity
import android.app.Application
import android.content.Context
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import com.google.ar.core.Anchor
import com.google.ar.core.Coordinates2d
import com.google.ar.core.Config
import com.google.ar.core.Plane
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

class ArViewFactory(
    private val activity: Activity,
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        ArMeasureView(activity, messenger)
}

/**
 * ARCore oturumu + kamera görüntüsü. Ekran ortasından zemine ışın atar, köşeleri
 * çapa (anchor) olarak tutar ve her kamera karesinde dünya/ekran konumlarını
 * Flutter'a yollar. Çizgiler ve yazılar Flutter tarafında çizilir.
 *
 * Aynı anda kamera karesinde eşya arar ([SceneDetector], arka planda) ve
 * bulduklarını sıradaki kareyle birlikte yollar.
 *
 * Köşe listesi yalnızca GL iş parçacığında değişir (queueEvent).
 */
class ArMeasureView(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : PlatformView, GLSurfaceView.Renderer, Application.ActivityLifecycleCallbacks {

    private val glView = GLSurfaceView(activity)
    private val main = Handler(Looper.getMainLooper())
    private val methods = MethodChannel(messenger, "oda_plani/ar_measure")
    private val events = EventChannel(messenger, "oda_plani/ar_events")
    private var sink: EventChannel.EventSink? = null
    private var pendingError: String? = null

    private var session: Session? = null
    private val background = BackgroundRenderer()
    private var textureSet = false
    private var width = 1
    private var height = 1
    private var geometryChanged = true
    private var lastTimestamp = 0L

    private val anchors = mutableListOf<Anchor>()
    private var aim: Pose? = null

    private val view = FloatArray(16)
    private val proj = FloatArray(16)
    private val viewProj = FloatArray(16)
    private val vecIn = FloatArray(4)
    private val vecOut = FloatArray(4)

    // Eşya tanıma: tek iş parçacığı, aynı anda bir kare.
    private val detector = SceneDetector.create(activity)
    private val worker = Executors.newSingleThreadExecutor()
    @Volatile private var detecting = false
    private var lastDetect = 0L
    private val detections = AtomicReference<List<Map<String, Any?>>?>(null)

    init {
        glView.preserveEGLContextOnPause = true
        glView.setEGLContextClientVersion(2)
        glView.setEGLConfigChooser(8, 8, 8, 8, 16, 0)
        glView.setRenderer(this)
        glView.renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY

        events.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
                pendingError?.let { events.error(it, null, null) }
            }

            override fun onCancel(arguments: Any?) {
                sink = null
            }
        })
        methods.setMethodCallHandler { call, result ->
            when (call.method) {
                "addPoint" -> onGl(result) { addPoint() }
                "undo" -> onGl(result) { anchors.removeLastOrNull()?.detach() }
                "reset" -> onGl(result) {
                    anchors.forEach { it.detach() }
                    anchors.clear()
                }
                else -> result.notImplemented()
            }
        }
        activity.application.registerActivityLifecycleCallbacks(this)
        resume()
    }

    /** İşi GL iş parçacığında yapar, sonucu ana iş parçacığında döndürür. */
    private fun onGl(result: MethodChannel.Result, work: () -> Any?) {
        glView.queueEvent {
            val value = work()
            main.post { result.success(if (value is Unit) null else value) }
        }
    }

    private fun addPoint(): Boolean {
        val s = session ?: return false
        val pose = aim ?: return false
        anchors += s.createAnchor(pose)
        return true
    }

    private fun resume() {
        if (session == null) {
            try {
                session = Session(activity).also {
                    it.configure(Config(it).apply {
                        planeFindingMode = Config.PlaneFindingMode.HORIZONTAL
                        focusMode = Config.FocusMode.AUTO
                        updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                    })
                }
            } catch (e: Exception) {
                fail(e.javaClass.simpleName)
                return
            }
        }
        try {
            session?.resume()
        } catch (e: CameraNotAvailableException) {
            fail("CameraNotAvailable")
            return
        }
        glView.onResume()
    }

    private fun pause() {
        glView.onPause()
        session?.pause()
    }

    private fun fail(code: String) {
        pendingError = code
        main.post { sink?.error(code, null, null) }
    }

    // --- GL ---

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES20.glClearColor(0f, 0f, 0f, 1f)
        background.create()
        textureSet = false
    }

    override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
        GLES20.glViewport(0, 0, w, h)
        width = w
        height = h
        geometryChanged = true
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
        val s = session ?: return
        if (!textureSet) {
            s.setCameraTextureName(background.textureId)
            textureSet = true
        }
        if (geometryChanged) {
            @Suppress("DEPRECATION")
            s.setDisplayGeometry(activity.windowManager.defaultDisplay.rotation, width, height)
            geometryChanged = false
        }
        val frame = try {
            s.update()
        } catch (e: Exception) {
            return
        }
        background.draw(frame)
        if (frame.timestamp == lastTimestamp) return
        lastTimestamp = frame.timestamp

        val camera = frame.camera
        if (camera.trackingState != TrackingState.TRACKING) {
            aim = null
            emit(mapOf("state" to "limited", "reason" to camera.trackingFailureReason.name))
            return
        }

        aim = frame.hitTest(width / 2f, height / 2f).firstOrNull {
            val t = it.trackable
            t is Plane && t.type == Plane.Type.HORIZONTAL_UPWARD_FACING &&
                t.isPoseInPolygon(it.hitPose)
        }?.hitPose

        camera.getViewMatrix(view, 0)
        camera.getProjectionMatrix(proj, 0, 0.05f, 100f)
        Matrix.multiplyMM(viewProj, 0, proj, 0, view, 0)

        val world = DoubleArray(anchors.size * 2)
        val screen = DoubleArray(anchors.size * 2)
        anchors.forEachIndexed { i, a ->
            val p = a.pose
            world[i * 2] = p.tx().toDouble()
            world[i * 2 + 1] = p.tz().toDouble()
            val sp = project(p.tx(), p.ty(), p.tz())
            screen[i * 2] = sp?.get(0) ?: Double.NaN
            screen[i * 2 + 1] = sp?.get(1) ?: Double.NaN
        }

        val planes = s.getAllTrackables(Plane::class.java).filter {
            it.trackingState == TrackingState.TRACKING && it.subsumedBy == null &&
                it.type == Plane.Type.HORIZONTAL_UPWARD_FACING
        }
        val planeOutlines = planes.take(4).mapNotNull { projectPlane(it) }
        // Zemin: en alçak yatay düzlem.
        val floorY = planes.minOfOrNull { it.centerPose.ty() }
        if (floorY != null) startDetection(frame, floorY)

        emit(mapOf(
            "state" to "tracking",
            "planeFound" to planes.isNotEmpty(),
            "aim" to aim?.let { doubleArrayOf(it.tx().toDouble(), it.tz().toDouble()) },
            "world" to world,
            "screen" to screen,
            "planes" to planeOutlines,
            "floorY" to floorY?.toDouble(),
            "viewProj" to DoubleArray(16) { viewProj[it].toDouble() },
            "viewport" to doubleArrayOf(width.toDouble(), height.toDouble()),
            "detections" to detections.getAndSet(null),
        ))
    }

    /** En fazla ~3 kez/sn kamera görüntüsünü alıp arka planda eşya arar. */
    private fun startDetection(frame: com.google.ar.core.Frame, floorY: Float) {
        val d = detector ?: return
        val now = System.currentTimeMillis()
        if (detecting || now - lastDetect < 350) return
        val image = try {
            frame.acquireCameraImage()
        } catch (e: Exception) {
            return
        }
        val capture = try {
            val w = image.width
            val h = image.height
            // Görüntünün x ekseni ekranda hangi yöne bakıyor → dikleştirme açısı.
            val ref = floatArrayOf(0f, 0f, w.toFloat(), 0f)
            val view = FloatArray(4)
            frame.transformCoordinates2d(
                Coordinates2d.IMAGE_PIXELS, ref, Coordinates2d.VIEW, view,
            )
            val dx = view[2] - view[0]
            val dy = view[3] - view[1]
            val rotation = when {
                kotlin.math.abs(dx) >= kotlin.math.abs(dy) -> if (dx > 0) 0 else 180
                else -> if (dy > 0) 90 else 270
            }
            val intr = frame.camera.imageIntrinsics
            SceneDetector.Capture(
                nv21 = SceneDetector.nv21(image),
                width = w,
                height = h,
                rotation = rotation,
                pose = frame.camera.pose,
                focal = intr.focalLength,
                principal = intr.principalPoint,
                floorY = floorY,
            )
        } finally {
            image.close()
        }
        detecting = true
        lastDetect = now
        worker.execute {
            try {
                val found = d.detect(capture)
                if (found.isNotEmpty()) detections.set(found)
            } catch (e: Exception) {
                // Tek kare kaçarsa sorun değil.
            } finally {
                detecting = false
            }
        }
    }

    private fun project(x: Float, y: Float, z: Float): DoubleArray? {
        vecIn[0] = x; vecIn[1] = y; vecIn[2] = z; vecIn[3] = 1f
        Matrix.multiplyMV(vecOut, 0, viewProj, 0, vecIn, 0)
        val w = vecOut[3]
        if (w <= 0f) return null
        return doubleArrayOf(
            ((vecOut[0] / w + 1f) / 2f * width).toDouble(),
            ((1f - vecOut[1] / w) / 2f * height).toDouble(),
        )
    }

    private fun projectPlane(plane: Plane): DoubleArray? {
        val poly = plane.polygon
        val n = poly.limit() / 2
        val out = DoubleArray(n * 2)
        val center = plane.centerPose
        for (i in 0 until n) {
            val w = center.transformPoint(floatArrayOf(poly.get(i * 2), 0f, poly.get(i * 2 + 1)))
            val sp = project(w[0], w[1], w[2]) ?: return null
            out[i * 2] = sp[0]
            out[i * 2 + 1] = sp[1]
        }
        return out
    }

    private fun emit(data: Map<String, Any?>) {
        main.post { sink?.success(data) }
    }

    // --- Yaşam döngüsü ---

    override fun getView(): View = glView

    override fun dispose() {
        activity.application.unregisterActivityLifecycleCallbacks(this)
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        pause()
        anchors.clear()
        worker.execute { detector?.close() }
        worker.shutdown()
        session?.close()
        session = null
    }

    override fun onActivityResumed(a: Activity) {
        if (a === activity && session != null) resume()
    }

    override fun onActivityPaused(a: Activity) {
        if (a === activity) pause()
    }

    override fun onActivityCreated(a: Activity, b: Bundle?) {}
    override fun onActivityStarted(a: Activity) {}
    override fun onActivityStopped(a: Activity) {}
    override fun onActivitySaveInstanceState(a: Activity, b: Bundle) {}
    override fun onActivityDestroyed(a: Activity) {}
}
