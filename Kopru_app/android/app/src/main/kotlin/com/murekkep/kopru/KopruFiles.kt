package com.murekkep.kopru

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File

/** Dosya işleri: seçilen/paylaşılan dosyayı kopyalama, İndirilenler'e kaydetme, açma. */
object KopruFiles {
    private const val FOLDER = "Köprü"

    /** İçerik adresindeki dosyayı uygulamanın geçici klasörüne kopyalar. */
    fun copyToCache(context: Context, uri: Uri): Map<String, String>? {
        // Yalnız başka uygulamaların içerik adresleri. file:// ya da
        // Köprü'nün kendi adresiyle gelen paylaşım, Köprü'nün gizli
        // dosyalarını (ör. kimlik anahtarı) okutmaya çalışıyor olabilir.
        if (uri.scheme != "content") return null
        if (uri.authority?.startsWith(context.packageName) == true) return null
        val name = displayName(context, uri) ?: uri.lastPathSegment ?: "dosya"
        val dir = File(context.cacheDir, "outgoing").apply { mkdirs() }
        val target = File(dir, "${System.nanoTime()}-${name.replace('/', '_')}")
        return try {
            context.contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { input.copyTo(it, 256 * 1024) }
            } ?: return null
            mapOf("path" to target.absolutePath, "name" to name)
        } catch (e: Exception) {
            target.delete()
            null
        }
    }

    private fun displayName(context: Context, uri: Uri): String? =
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }

    fun mimeOf(name: String): String =
        MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
            ?: "application/octet-stream"

    /** Gelen dosyayı İndirilenler/Köprü'ye taşır; açmak için adresini döner. */
    fun publish(context: Context, path: String, name: String): String {
        val source = File(path)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, name)
                    put(MediaStore.Downloads.MIME_TYPE, mimeOf(name))
                    put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$FOLDER")
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val resolver = context.contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: error("Kaydedilemedi")
                resolver.openOutputStream(uri)?.use { out ->
                    source.inputStream().use { it.copyTo(out, 256 * 1024) }
                }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                return uri.toString()
            }
            // Eski sürümler: izin istemeden uygulamanın kendi İndirilenler klasörü.
            val dir = File(context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), FOLDER)
                .apply { mkdirs() }
            var target = File(dir, name)
            var n = 1
            while (target.exists()) {
                val dot = name.lastIndexOf('.')
                target = File(
                    dir,
                    if (dot > 0) "${name.substring(0, dot)} ($n)${name.substring(dot)}" else "$name ($n)",
                )
                n++
            }
            source.copyTo(target)
            return target.absolutePath
        } finally {
            source.delete()
        }
    }

    /** Kaydedilen dosyayı uygun uygulamayla açar. */
    fun open(context: Context, location: String, name: String): Boolean {
        if (!location.startsWith("content://")) return false
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(Uri.parse(location), mimeOf(name))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            context.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            false
        }
    }
}
