package com.murekkep.kopru

import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kopru/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Kullanıcının verdiği cihaz adı; yoksa model adı.
                    "name" -> result.success(
                        Settings.Global.getString(contentResolver, "device_name")
                            ?: "${Build.MANUFACTURER} ${Build.MODEL}",
                    )
                    else -> result.notImplemented()
                }
            }
    }
}
