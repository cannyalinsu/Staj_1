package com.murekkep.kopru

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    private var shareChannel: MethodChannel? = null

    /** Paylaş menüsünden gelen, Flutter'ın henüz almadığı metin. */
    private var shared: String? = null

    /** Sunum ekranı açıkken ses tuşları slayt değiştirir, ses değişmez. */
    private var volumeKeys = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kopru/device").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    // Kullanıcının verdiği cihaz adı; yoksa model adı.
                    "name" -> result.success(
                        Settings.Global.getString(contentResolver, "device_name")
                            ?: "${Build.MANUFACTURER} ${Build.MODEL}",
                    )
                    "volumeKeys" -> {
                        volumeKeys = call.arguments == true
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kopru/share").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(shared)
                    shared = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Yeniden oluşturulan pencerede aynı paylaşım ikinci kez gitmesin.
        if (savedInstanceState == null) readShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (readShare(intent)) shareChannel?.invokeMethod("shared", null)
    }

    private fun readShare(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_SEND || intent.type != "text/plain") return false
        shared = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return false
        return true
    }

    private fun isVolume(keyCode: Int) =
        keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (volumeKeys && isVolume(keyCode)) {
            if (event.repeatCount == 0) {
                channel?.invokeMethod(
                    "volume",
                    if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) "up" else "down",
                )
            }
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean {
        if (volumeKeys && isVolume(keyCode)) return true
        return super.onKeyUp(keyCode, event)
    }
}
