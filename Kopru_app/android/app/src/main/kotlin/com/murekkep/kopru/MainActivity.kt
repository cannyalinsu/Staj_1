package com.murekkep.kopru

import android.os.Build
import android.provider.Settings
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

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
