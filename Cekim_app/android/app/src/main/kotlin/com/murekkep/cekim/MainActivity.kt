package com.murekkep.cekim

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cekim/wifi")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "read" -> result.success(readWifi())
                    else -> result.notImplemented()
                }
            }
    }

    /** Bağlı ağın anlık bilgisi. Tarama yapmaz, Android'in tarama sınırına takılmaz. */
    @Suppress("DEPRECATION")
    private fun readWifi(): Map<String, Any?> {
        val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        if (!wm.isWifiEnabled) return mapOf("enabled" to false, "connected" to false)
        val info = wm.connectionInfo
        val connected = info != null && info.networkId != -1 && info.rssi > -127
        val ssid = info?.ssid?.trim('"')?.takeUnless { it == "<unknown ssid>" || it.isBlank() }
        return mapOf(
            "enabled" to true,
            "connected" to connected,
            "rssi" to info?.rssi,
            "linkSpeed" to info?.linkSpeed,
            "frequency" to info?.frequency,
            "ssid" to ssid,
        )
    }
}
