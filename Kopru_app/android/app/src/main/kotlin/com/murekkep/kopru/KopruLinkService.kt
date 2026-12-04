package com.murekkep.kopru

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Bilgisayara bağlıyken uygulama arka planda kapanmasın diye ön plan
 * hizmeti. Bildirimde "Bağlantıyı kes" düğmesi var.
 */
class KopruLinkService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_DISCONNECT) {
            onDisconnect?.invoke()
            stopSelf()
            return START_NOT_STICKY
        }
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Köprü"
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: ""
        val n = build(title, text)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(ID, n)
        }
        return START_NOT_STICKY
    }

    // Uygulama son kullanılanlardan atılınca bağlantı da biter.
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
    }

    private fun build(title: String, text: String): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Bağlantı", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Bilgisayara bağlıyken görünür."
                    setShowBadge(false)
                },
            )
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val disconnect = PendingIntent.getService(
            this,
            1,
            Intent(this, KopruLinkService::class.java).setAction(ACTION_DISCONNECT),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_kopru)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .setColor(0xFF1E9DF2.toInt())
            .addAction(
                Notification.Action.Builder(null, "Bağlantıyı kes", disconnect).build(),
            )
            .build()
    }

    companion object {
        private const val ID = 7
        private const val CHANNEL = "link"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val ACTION_DISCONNECT = "com.murekkep.kopru.DISCONNECT"

        /** Bildirimden "Bağlantıyı kes"e basılınca Flutter'a haber verir. */
        var onDisconnect: (() -> Unit)? = null

        /** Gösterilen son metin; bildirim izni sonradan gelirse yenilenir. */
        private var last: Pair<String, String>? = null

        fun show(context: Context, title: String, text: String) {
            last = title to text
            val intent = Intent(context, KopruLinkService::class.java)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_TEXT, text)
            context.startForegroundService(intent)
        }

        /** İzin verilmeden gönderilen bildirim gizli kalır; yeniden gönder. */
        fun refresh(context: Context) {
            last?.let { show(context, it.first, it.second) }
        }

        fun hide(context: Context) {
            last = null
            context.stopService(Intent(context, KopruLinkService::class.java))
        }
    }
}
