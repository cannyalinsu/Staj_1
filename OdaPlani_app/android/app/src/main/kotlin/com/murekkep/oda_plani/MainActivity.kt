package com.murekkep.oda_plani

import com.google.ar.core.ArCoreApk
import com.google.ar.core.exceptions.UnavailableException
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var installRequested = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "oda_plani/ar_view", ArViewFactory(this, flutterEngine.dartExecutor.binaryMessenger),
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "oda_plani/arcore")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "availability" -> result.success(availability())
                    "requestInstall" -> result.success(requestInstall())
                    else -> result.notImplemented()
                }
            }
    }

    /** ARCore desteğini Dart tarafının anlayacağı sabit bir dizeye çevirir. */
    private fun availability(): String {
        val a = ArCoreApk.getInstance().checkAvailability(this)
        return when {
            a.isTransient -> "checking"
            a == ArCoreApk.Availability.SUPPORTED_INSTALLED -> "ready"
            a == ArCoreApk.Availability.SUPPORTED_NOT_INSTALLED ||
                a == ArCoreApk.Availability.SUPPORTED_APK_TOO_OLD -> "needsInstall"
            else -> "unsupported"
        }
    }

    /** Google Play Hizmetleri (AR) kurulu değilse Play Store kurulumunu başlatır. */
    private fun requestInstall(): String = try {
        when (ArCoreApk.getInstance().requestInstall(this, !installRequested)) {
            ArCoreApk.InstallStatus.INSTALLED -> "ready"
            ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
                installRequested = true
                "installing"
            }
            else -> "unsupported"
        }
    } catch (e: UnavailableException) {
        "unsupported"
    }
}
