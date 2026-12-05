package com.murekkep.kopru

import android.app.Notification
import android.content.ComponentName
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.io.ByteArrayOutputStream

/**
 * Bildirimleri ve çalan medyayı Flutter'a iletir. Kullanıcı Ayarlar'da
 * "Bildirim erişimi" verince sistem bağlar. Uygulama açık değilken iletim yok.
 */
class KopruNotificationListener : NotificationListenerService() {
    companion object {
        var instance: KopruNotificationListener? = null
        var onPosted: ((Map<String, Any?>) -> Unit)? = null
        var onRemoved: ((String) -> Unit)? = null
        var onMedia: ((Map<String, Any?>) -> Unit)? = null
    }

    private val icons = HashMap<String, ByteArray?>()
    private var sessions: MediaSessionManager? = null
    private var controller: MediaController? = null

    override fun onListenerConnected() {
        instance = this
        startMedia()
    }

    override fun onListenerDisconnected() {
        stopMedia()
        if (instance == this) instance = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val send = onPosted ?: return
        if (sbn.packageName == packageName) return
        val n = sbn.notification
        // Süren işler (müzik, indirme) ve grup özetleri gitmez.
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        // Uygulama "kilit ekranında hiç gösterme" demişse bilgisayara da
        // gitmez; "içeriği gizle" demişse yalnız herkese açık sürümü gider.
        if (n.visibility == Notification.VISIBILITY_SECRET) return
        val private = n.visibility == Notification.VISIBILITY_PRIVATE
        val shown = if (private) n.publicVersion else n
        val extras = shown?.extras
        var title = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        var text = (extras?.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras?.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (private && title.isBlank() && text.isBlank()) {
            text = "İçerik gizli"
        }
        if (title.isBlank() && text.isBlank()) return
        mirrored.add(sbn.key)
        if (mirrored.size > 500) mirrored.remove(mirrored.first())
        val info = appInfo(sbn)
        send(
            mapOf(
                "key" to sbn.key,
                "pkg" to sbn.packageName,
                "app" to (info?.loadLabel(packageManager)?.toString() ?: sbn.packageName),
                "title" to title,
                "text" to text,
                "at" to sbn.postTime,
                "icon" to icons.getOrPut(sbn.packageName) { info?.let(::iconPng) },
            ),
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        mirrored.remove(sbn.key)
        onRemoved?.invoke(sbn.key)
    }

    /** Bilgisayar yalnız kendisine iletilen bildirimleri kapatabilir. */
    fun dismiss(key: String) {
        if (key in mirrored) cancelNotification(key)
    }

    /** Bilgisayara iletilmiş bildirim anahtarları (ekleme sırasıyla). */
    private val mirrored = LinkedHashSet<String>()

    /** Bildirimin içindeki uygulama bilgisi; Android 11+ paket görünürlüğü gerekmez. */
    @Suppress("DEPRECATION")
    private fun appInfo(sbn: StatusBarNotification): ApplicationInfo? {
        val extras = sbn.notification.extras
        val fromExtras = if (Build.VERSION.SDK_INT >= 33) {
            extras.getParcelable("android.appInfo", ApplicationInfo::class.java)
        } else {
            extras.getParcelable("android.appInfo")
        }
        return fromExtras ?: try {
            packageManager.getApplicationInfo(sbn.packageName, 0)
        } catch (e: Exception) {
            null
        }
    }

    private fun iconPng(info: ApplicationInfo): ByteArray? = try {
        val d = info.loadIcon(packageManager)
        val size = 96
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, size, size)
        d.draw(Canvas(bmp))
        ByteArrayOutputStream().use {
            bmp.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    } catch (e: Exception) {
        null
    }

    // Medya: çalan oturum varsa başlığı ve durumu bildirir.

    private val sessionsChanged =
        MediaSessionManager.OnActiveSessionsChangedListener { pick(it) }

    private val callback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = report()
        override fun onPlaybackStateChanged(state: PlaybackState?) = report()
        override fun onSessionDestroyed() {
            controller = null
            report()
        }
    }

    private fun startMedia() {
        val msm = getSystemService(MediaSessionManager::class.java) ?: return
        sessions = msm
        val me = ComponentName(this, KopruNotificationListener::class.java)
        try {
            msm.addOnActiveSessionsChangedListener(sessionsChanged, me)
            pick(msm.getActiveSessions(me))
        } catch (e: SecurityException) {
            sessions = null
        }
    }

    private fun stopMedia() {
        sessions?.removeOnActiveSessionsChangedListener(sessionsChanged)
        controller?.unregisterCallback(callback)
        controller = null
        sessions = null
    }

    /** Çalan oturumu, yoksa en son oturumu izler. */
    private fun pick(list: List<MediaController>?) {
        val next = list?.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            ?: list?.firstOrNull()
        if (next?.sessionToken != controller?.sessionToken) {
            controller?.unregisterCallback(callback)
            controller = next
            next?.registerCallback(callback)
        }
        report()
    }

    fun mediaState(): Map<String, Any?> {
        val c = controller ?: return emptyMap()
        val m = c.metadata ?: return emptyMap()
        val title = m.getString(MediaMetadata.METADATA_KEY_TITLE) ?: return emptyMap()
        val label = try {
            packageManager.getApplicationLabel(
                packageManager.getApplicationInfo(c.packageName, 0),
            ).toString()
        } catch (e: Exception) {
            c.packageName
        }
        return mapOf(
            "app" to label,
            "title" to title,
            "artist" to (m.getString(MediaMetadata.METADATA_KEY_ARTIST)
                ?: m.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST)),
            "playing" to (c.playbackState?.state == PlaybackState.STATE_PLAYING),
        )
    }

    private fun report() {
        onMedia?.invoke(mediaState())
    }

    fun mediaCommand(action: String) {
        val c = controller ?: return
        val t = c.transportControls
        when (action) {
            "toggle" ->
                if (c.playbackState?.state == PlaybackState.STATE_PLAYING) t.pause() else t.play()
            "next" -> t.skipToNext()
            "prev" -> t.skipToPrevious()
        }
    }
}
