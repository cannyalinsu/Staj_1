package com.murekkep.kopru

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    private var shareChannel: MethodChannel? = null

    /** Paylaş menüsünden gelen, Flutter'ın henüz almadığı metin. */
    private var shared: String? = null

    /** Paylaşılan, geçici klasöre kopyalanmış dosyalar. */
    private var sharedFiles: List<Map<String, String>>? = null

    /** Paylaşılan ama okunamayan dosya sayısı. */
    private var shareFailed = 0

    /** Dosya seçici açıkken bekleyen yanıt. */
    private var pickResult: MethodChannel.Result? = null

    private val main = Handler(Looper.getMainLooper())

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
                    result.success(
                        mapOf("text" to shared, "files" to sharedFiles, "failed" to shareFailed),
                    )
                    shared = null
                    sharedFiles = null
                    shareFailed = 0
                } else {
                    result.notImplemented()
                }
            }
        }
        val notify = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kopru/notify")
        notify.setMethodCallHandler { call, result ->
            val listener = KopruNotificationListener.instance
            when (call.method) {
                "access" -> result.success(hasNotificationAccess())
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "dismiss" -> {
                    listener?.dismiss(call.arguments as String)
                    result.success(null)
                }
                "media" -> result.success(listener?.mediaState() ?: emptyMap<String, Any?>())
                "mediaCommand" -> {
                    listener?.mediaCommand(call.arguments as String)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        KopruNotificationListener.onPosted = { notify.invokeMethod("posted", it) }
        KopruNotificationListener.onRemoved = { notify.invokeMethod("removed", it) }
        KopruNotificationListener.onMedia = { notify.invokeMethod("media", it) }
        val link = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kopru/link")
        KopruLinkService.onDisconnect = { main.post { link.invokeMethod("disconnect", null) } }
        link.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    askNotificationPermission()
                    try {
                        KopruLinkService.show(
                            this,
                            call.argument<String>("title") ?: "Köprü",
                            call.argument<String>("text") ?: "",
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        // Arka planda başlatma yasağı vb.: bağlantı yine çalışır.
                        result.success(false)
                    }
                }
                "hide" -> {
                    KopruLinkService.hide(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kopru/files").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> pick(result)
                    "publish" -> {
                        val path = call.argument<String>("path")!!
                        val name = call.argument<String>("name")!!
                        thread {
                            try {
                                val where = KopruFiles.publish(this@MainActivity, path, name)
                                main.post { result.success(where) }
                            } catch (e: Exception) {
                                main.post { result.error("publish", e.message, null) }
                            }
                        }
                    }
                    "open" -> result.success(
                        KopruFiles.open(
                            this@MainActivity,
                            call.argument<String>("location")!!,
                            call.argument<String>("name")!!,
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        KopruNotificationListener.onPosted = null
        KopruNotificationListener.onRemoved = null
        KopruNotificationListener.onMedia = null
        KopruLinkService.onDisconnect = null
        KopruLinkService.hide(this)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Android 13+: bağlantı bildirimi için bir kez izin ister. */
    private fun askNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || asked) return
        asked = true
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFY_PERMISSION)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFY_PERMISSION &&
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        ) {
            try {
                KopruLinkService.refresh(this)
            } catch (e: Exception) {
                // Hizmet artık başlatılamıyor: bağlantı yine sürer.
            }
        }
    }

    private var asked = false

    private fun hasNotificationAccess(): Boolean =
        Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?.split(':')
            ?.any { it.startsWith("$packageName/") } == true

    private fun pick(result: MethodChannel.Result) {
        pickResult?.success(emptyList<Any>())
        pickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, PICK)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK) return
        val result = pickResult ?: return
        pickResult = null
        val uris = if (resultCode == Activity.RESULT_OK) urisOf(data) else emptyList()
        copyAll(uris) { result.success(it) }
    }

    private fun urisOf(data: Intent?): List<Uri> {
        val clip = data?.clipData
        if (clip != null) return (0 until clip.itemCount).map { clip.getItemAt(it).uri }
        return listOfNotNull(data?.data)
    }

    /** Büyük dosyalar arayüzü dondurmasın diye kopyalama ayrı iş parçacığında. */
    private fun copyAll(uris: List<Uri>, done: (List<Map<String, String>>) -> Unit) {
        thread {
            val files = uris.mapNotNull { KopruFiles.copyToCache(this, it) }
            main.post { done(files) }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Yeniden oluşturulan pencerede aynı paylaşım ikinci kez gitmesin.
        if (savedInstanceState == null) {
            // Önceki açılıştan kalan, gönderilmek için kopyalanmış dosyalar.
            java.io.File(cacheDir, "outgoing").deleteRecursively()
            readShare(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (readShare(intent)) shareChannel?.invokeMethod("shared", null)
    }

    /** Paylaşılan metni hemen, dosyaları kopyalandıktan sonra Flutter'a bildirir. */
    private fun readShare(intent: Intent?): Boolean {
        val action = intent?.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return false
        val uris = streamsOf(intent)
        if (uris.isNotEmpty()) {
            copyAll(uris) { files ->
                sharedFiles = (sharedFiles ?: emptyList()) + files
                shareFailed += uris.size - files.size
                shareChannel?.invokeMethod("shared", null)
            }
            return false
        }
        shared = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return false
        return true
    }

    @Suppress("DEPRECATION")
    private fun streamsOf(intent: Intent): List<Uri> =
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList()
        } else {
            listOfNotNull(intent.getParcelableExtra(Intent.EXTRA_STREAM))
        }

    companion object {
        private const val PICK = 4782
        private const val NOTIFY_PERMISSION = 4783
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
