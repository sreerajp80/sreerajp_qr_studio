package `in`.sreerajp.qr_studio

import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSuggestion
import android.content.ActivityNotFoundException
import android.net.Uri
import android.os.Build
import android.provider.CalendarContract
import android.provider.ContactsContract
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import android.content.ClipboardManager
import android.app.StatusBarManager
import android.content.ComponentName
import android.graphics.drawable.Icon
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.app.Activity
import android.os.Bundle
import androidx.activity.result.contract.ActivityResultContracts
import android.view.WindowManager
import java.lang.ref.WeakReference

class MainActivity: FlutterFragmentActivity() {
    companion object {
        /** Sent only by GhostScanCaptureService; carries no data. */
        const val ACTION_GHOST_SCAN = "in.sreerajp.qr_studio.ACTION_GHOST_SCAN"

        // Wi-Fi connect statuses sent back to Dart (PayloadActionService).
        private const val WIFI_SAVED = "saved"
        private const val WIFI_SUGGESTED = "suggested"
        private const val WIFI_CANCELLED = "cancelled"
        private const val WIFI_UNSUPPORTED = "unsupported"
        private const val WIFI_FAILED = "failed"

        // Shared files are copied into cacheDir/<this folder> (prepareSharedFiles).
        private const val SHARED_COPIES_DIR = "shared_in"

        // Same limits as AppConstants.maxImportPdfMb and maxImportImageMb in Dart.
        private const val MAX_SHARED_PDF_BYTES = 100L * 1024 * 1024
        private const val MAX_SHARED_IMAGE_BYTES = 50L * 1024 * 1024

        /** The running activity, so GhostScanActivity can send the app to the back. */
        private var current: WeakReference<MainActivity>? = null

        /**
         * Moves the app's task to the back, so the screen capture sees the app
         * below it. Called by GhostScanActivity only after the user agreed to
         * the capture, while that consent screen is still in front.
         */
        fun sendAppToBack() {
            current?.get()?.moveTaskToBack(true)
        }
    }

    private val lightChannel = "in.sreerajp.qr_studio/ambient_light"
    private val wifiChannel = "in.sreerajp.qr_studio/wifi"
    private val clipboardChannel = "in.sreerajp.qr_studio/clipboard"
    private val ghostScanChannel = "in.sreerajp.qr_studio/ghost_scan"
    private val scanBubbleChannel = "in.sreerajp.qr_studio/scan_bubble"
    private val windowChannel = "in.sreerajp.qr_studio/window"
    private val actionsChannel = "in.sreerajp.qr_studio/actions"
    private var pendingGhostScanCapture: Map<String, Any>? = null

    /** The Flutter call waiting for the user's answer in the "Add networks" screen. */
    private var pendingWifiResult: MethodChannel.Result? = null

    /**
     * Opens the system "Add networks" screen for a result. Android requires this:
     * the Settings app closes at once if it cannot see which app opened it.
     */
    private val addWifiNetworksLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { activityResult ->
            val result = pendingWifiResult ?: return@registerForActivityResult
            pendingWifiResult = null
            result.success(addNetworksStatus(activityResult.resultCode, activityResult.data))
        }
    private var ghostScanMethodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before the share plugin reads it (it would crash on a file we may
        // not open, and it cannot open some storage paths).
        prepareSharedFiles(intent)
        super.onCreate(savedInstanceState)
        current = WeakReference(this)
        publishScanBubbleShortcut()
    }

    override fun onDestroy() {
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    /**
     * Publishes the "Start scan bubble" app icon shortcut from code, so it
     * points at the right package for every build flavor.
     */
    private fun publishScanBubbleShortcut() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        try {
            val shortcutManager = getSystemService(ShortcutManager::class.java) ?: return
            val intent = Intent(this, ScanBubbleShortcutActivity::class.java)
                .setAction(Intent.ACTION_VIEW)
            val shortcut = ShortcutInfo.Builder(this, "start_scan_bubble")
                .setShortLabel(getString(R.string.scan_bubble_shortcut_short))
                .setLongLabel(getString(R.string.scan_bubble_shortcut_long))
                .setIcon(Icon.createWithResource(this, R.drawable.ic_shortcut_scan_bubble))
                .setIntent(intent)
                .build()
            shortcutManager.dynamicShortcuts = listOf(shortcut)
        } catch (_: Exception) {
            // Shortcuts are optional; never fail app start because of them.
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, actionsChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveContact" -> result.success(openNewContact(call.arguments as? Map<*, *>))
                "addCalendarEvent" -> result.success(openNewCalendarEvent(call.arguments as? Map<*, *>))
                else -> result.notImplemented()
            }
        }
        // Screenshot / screen-recording protection for sensitive screens
        // (FLAG_SECURE). Dart turns it on while such a screen is open.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, windowChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    val secure = call.argument<Boolean>("secure") ?: false
                    runOnUiThread {
                        if (secure) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    }
                }
                // Keeps the screen awake while an AirQR stream is shown or
                // read. A window flag, so no WAKE_LOCK permission is needed.
                "setKeepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }

        val sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val lightSensor = sensorManager.getDefaultSensor(Sensor.TYPE_LIGHT)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, lightChannel).setStreamHandler(
            object : EventChannel.StreamHandler {
                private var listener: SensorEventListener? = null

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (lightSensor == null) {
                        events?.error("UNAVAILABLE", "Ambient light sensor not available on this device", null)
                        return
                    }
                    listener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent?) {
                            if (event != null && event.values.isNotEmpty()) {
                                events?.success(event.values[0].toDouble())
                            }
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                            // Accuracy changes are not needed for ambient lux tracking
                        }
                    }
                    sensorManager.registerListener(listener, lightSensor, SensorManager.SENSOR_DELAY_NORMAL)
                }

                override fun onCancel(arguments: Any?) {
                    listener?.let { sensorManager.unregisterListener(it) }
                    listener = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, wifiChannel).setMethodCallHandler { call, result ->
            if (call.method == "connectWifi") {
                val ssid = call.argument<String>("ssid") ?: ""
                val password = call.argument<String>("password") ?: ""
                val securityType = (call.argument<String>("securityType") ?: "WPA").uppercase()
                val isHidden = call.argument<Boolean>("isHidden") ?: false

                try {
                    connectToWifi(ssid, password, securityType, isHidden, result)
                } catch (e: Exception) {
                    // Never pass the exception text on: it could hold the network details.
                    result.success(WIFI_FAILED)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, clipboardChannel).setMethodCallHandler { call, result ->
            if (call.method == "getClipboardImage") {
                try {
                    val imagePath = getClipboardImagePath()
                    result.success(imagePath)
                } catch (e: Exception) {
                    result.error("CLIPBOARD_IMAGE_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }

        ghostScanMethodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ghostScanChannel).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> {
                        result.success(true)
                    }
                    "isTileRequestSupported" -> {
                        val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                        result.success(supported)
                    }
                    "requestAddTile" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            try {
                                val statusBarManager = getSystemService(Context.STATUS_BAR_SERVICE) as StatusBarManager
                                val componentName = ComponentName(this@MainActivity, GhostScanTileService::class.java)
                                statusBarManager.requestAddTileService(
                                    componentName,
                                    getString(R.string.ghost_scan_tile_label),
                                    Icon.createWithResource(this@MainActivity, R.drawable.ic_ghost_scan_tile),
                                    mainExecutor
                                ) { statusCode ->
                                    val success = statusCode == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED ||
                                        statusCode == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED
                                    result.success(success)
                                }
                            } catch (e: Exception) {
                                result.error("TILE_REQUEST_ERROR", e.message, null)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    "startGhostScan" -> {
                        try {
                            // Open the consent screen now, while the app is in
                            // front. Starting it after moveTaskToBack() is a
                            // background start, which MIUI and Android 10+
                            // block. GhostScanActivity sends the app to the back
                            // only after the user agrees.
                            val intent = Intent(this@MainActivity, GhostScanActivity::class.java).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                                putExtra(GhostScanActivity.EXTRA_FROM_APP, true)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("GHOST_SCAN_START_ERROR", e.message, null)
                        }
                    }
                    "getInitialGhostScanImage" -> {
                        val capture = pendingGhostScanCapture
                        pendingGhostScanCapture = null
                        result.success(capture)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, scanBubbleChannel).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "canDrawOverlays" -> result.success(ScanBubbleService.canDrawOverlays(this))
                    "openOverlayPermissionSettings" -> {
                        startActivity(ScanBubbleService.overlayPermissionIntent(this, newTask = false))
                        result.success(true)
                    }
                    "startBubble" -> result.success(ScanBubbleService.start(this))
                    "stopBubble" -> {
                        ScanBubbleService.stop(this)
                        result.success(true)
                    }
                    "isBubbleRunning" -> result.success(ScanBubbleService.isRunning)
                    "clearData" -> {
                        ScanBubbleService.stop(this)
                        ScanBubblePrefs.clear(this)
                        result.success(true)
                    }
                    "isStartOnBoot" -> result.success(ScanBubblePrefs.isStartOnBoot(this))
                    "setStartOnBoot" -> {
                        ScanBubblePrefs.setStartOnBoot(this, call.argument<Boolean>("value") ?: false)
                        result.success(true)
                    }
                    "isTileRequestSupported" -> {
                        result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                    }
                    "requestAddTile" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val statusBarManager = getSystemService(Context.STATUS_BAR_SERVICE) as StatusBarManager
                            statusBarManager.requestAddTileService(
                                ComponentName(this@MainActivity, ScanBubbleTileService::class.java),
                                getString(R.string.scan_bubble_tile_label),
                                Icon.createWithResource(this@MainActivity, R.drawable.ic_scan_bubble),
                                mainExecutor
                            ) { statusCode ->
                                result.success(
                                    statusCode == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED ||
                                        statusCode == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED
                                )
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("SCAN_BUBBLE_ERROR", e.message, null)
            }
        }

        handleGhostScanIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        prepareSharedFiles(intent)
        super.onNewIntent(intent)
        setIntent(intent)
        handleGhostScanIntent(intent)
    }

    /**
     * Opens the system "new contact" screen with the scanned details filled
     * in. Nothing is saved until the user taps Save there.
     */
    private fun openNewContact(args: Map<*, *>?): Boolean {
        if (args == null) return false
        val intent = Intent(ContactsContract.Intents.Insert.ACTION).apply {
            type = ContactsContract.RawContacts.CONTENT_TYPE
            putNonEmpty(ContactsContract.Intents.Insert.NAME, args["name"])
            putNonEmpty(ContactsContract.Intents.Insert.COMPANY, args["company"])
            putNonEmpty(ContactsContract.Intents.Insert.JOB_TITLE, args["jobTitle"])
            putNonEmpty(ContactsContract.Intents.Insert.POSTAL, args["address"])
            val phones = (args["phones"] as? List<*>).orEmpty().map { it.toString() }
            val phoneKeys = listOf(
                ContactsContract.Intents.Insert.PHONE,
                ContactsContract.Intents.Insert.SECONDARY_PHONE,
                ContactsContract.Intents.Insert.TERTIARY_PHONE,
            )
            phones.zip(phoneKeys).forEach { (value, key) -> putNonEmpty(key, value) }
            val emails = (args["emails"] as? List<*>).orEmpty().map { it.toString() }
            val emailKeys = listOf(
                ContactsContract.Intents.Insert.EMAIL,
                ContactsContract.Intents.Insert.SECONDARY_EMAIL,
                ContactsContract.Intents.Insert.TERTIARY_EMAIL,
            )
            emails.zip(emailKeys).forEach { (value, key) -> putNonEmpty(key, value) }
        }
        return startSafely(intent)
    }

    /**
     * Opens the phone's calendar app with a new event filled in. Nothing is
     * saved until the user saves it there, and nothing goes to the network.
     */
    private fun openNewCalendarEvent(args: Map<*, *>?): Boolean {
        if (args == null) return false
        val begin = (args["beginMillis"] as? Number)?.toLong() ?: return false
        val end = (args["endMillis"] as? Number)?.toLong() ?: (begin + 3_600_000L)
        val intent = Intent(Intent.ACTION_INSERT).apply {
            data = CalendarContract.Events.CONTENT_URI
            putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin)
            putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)
            putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, args["allDay"] == true)
            putNonEmpty(CalendarContract.Events.TITLE, args["title"])
            putNonEmpty(CalendarContract.Events.DESCRIPTION, args["description"])
            putNonEmpty(CalendarContract.Events.EVENT_LOCATION, args["location"])
        }
        return startSafely(intent)
    }

    private fun Intent.putNonEmpty(key: String, value: Any?) {
        val text = value?.toString()?.trim().orEmpty()
        if (text.isNotEmpty()) putExtra(key, text)
    }

    private fun startSafely(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }

    /**
     * This activity takes shared images and PDFs from any app. Each shared
     * file the app can read is copied into its private cache, and the intent
     * then points at the copy, before the share plugin reads it.
     *
     * Why: the plugin turns some content URIs (for example files shared from
     * the system Files app) into plain storage paths, which this app cannot
     * open without storage permission. A copy in the cache always opens.
     *
     * Files that cannot be read (no read grant, missing file) are dropped, so
     * the plugin does not throw and close the app. Only content URIs are
     * taken: a file:// URI from another app could point at this app's own
     * private files.
     */
    private fun prepareSharedFiles(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        try {
            if (action == Intent.ACTION_SEND) {
                val uri = streamUri(intent) ?: return
                if (isOwnSharedCopy(uri)) return // Already prepared (activity recreated).
                clearSharedCopies()
                val copy = copySharedFile(uri, intent.type, 0)
                if (copy == null) {
                    intent.removeExtra(Intent.EXTRA_STREAM)
                } else {
                    intent.putExtra(Intent.EXTRA_STREAM, copy)
                }
            } else {
                val uris = streamUris(intent) ?: return
                if (uris.isNotEmpty() && uris.all { isOwnSharedCopy(it) }) return
                clearSharedCopies()
                val copies = ArrayList<Uri>()
                uris.forEachIndexed { index, uri ->
                    copySharedFile(uri, intent.type, index)?.let { copies.add(it) }
                }
                if (copies.isEmpty()) {
                    intent.removeExtra(Intent.EXTRA_STREAM)
                } else {
                    intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, copies)
                }
            }
        } catch (e: Exception) {
            // Broken extras from the sender: drop them all.
            intent.removeExtra(Intent.EXTRA_STREAM)
        }
    }

    /** Folder in the private cache that holds the copy of the newest share. */
    private fun sharedCopiesDir(): File = File(cacheDir, SHARED_COPIES_DIR)

    private fun clearSharedCopies() {
        sharedCopiesDir().listFiles()?.forEach { it.delete() }
    }

    /** True for a file:// URI that points at one of our own share copies. */
    private fun isOwnSharedCopy(uri: Uri): Boolean {
        if (uri.scheme != "file") return false
        val path = uri.path ?: return false
        return try {
            val file = File(path).canonicalFile
            file.parentFile == sharedCopiesDir().canonicalFile && file.isFile
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Copies one shared content URI into [sharedCopiesDir] under a name this
     * app chooses (never the sender's name). Returns the copy's file:// URI,
     * or null when the file cannot be read or is not an image or PDF.
     *
     * At most the import limit + 1 byte is copied: a bigger file then fails
     * the size check in MediaScanService ("too large") and is never read in
     * full.
     */
    private fun copySharedFile(uri: Uri, intentType: String?, index: Int): Uri? {
        if (uri.scheme != "content") return null
        val mime = try {
            contentResolver.getType(uri)
        } catch (e: Exception) {
            null
        } ?: intentType
        val isPdf = mime == "application/pdf"
        val isImage = mime?.startsWith("image/") == true
        if (!isPdf && !isImage) return null
        val extension = if (isPdf) {
            "pdf"
        } else {
            android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(mime) ?: "img"
        }
        val limit = (if (isPdf) MAX_SHARED_PDF_BYTES else MAX_SHARED_IMAGE_BYTES) + 1
        val dir = sharedCopiesDir()
        if (!dir.isDirectory && !dir.mkdirs()) return null
        val target = File(dir, "shared_${System.currentTimeMillis()}_$index.$extension")
        return try {
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { inStream ->
                target.outputStream().use { outStream ->
                    val buffer = ByteArray(64 * 1024)
                    var copied = 0L
                    while (copied < limit) {
                        val wanted = minOf(buffer.size.toLong(), limit - copied).toInt()
                        val read = inStream.read(buffer, 0, wanted)
                        if (read < 0) break
                        outStream.write(buffer, 0, read)
                        copied += read
                    }
                }
            }
            Uri.fromFile(target)
        } catch (e: Exception) {
            target.delete()
            null
        }
    }

    private fun streamUri(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    private fun streamUris(intent: Intent): List<Uri>? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }

    /**
     * This activity is exported, so any app can send this action. Nothing is
     * read from the intent's extras: the capture comes only from the
     * in-process [GhostScanCaptureStore], which only our capture service fills.
     */
    private fun handleGhostScanIntent(intent: Intent?) {
        if (intent?.action == ACTION_GHOST_SCAN) {
            val stored = GhostScanCaptureStore.take()
            if (stored != null) {
                val capture = mapOf<String, Any>(
                    "imagePath" to stored.imagePath,
                    "fromBubble" to stored.fromBubble,
                    "blocked" to stored.blocked
                )
                if (ghostScanMethodChannel != null) {
                    ghostScanMethodChannel?.invokeMethod("onGhostScanImage", capture)
                } else {
                    pendingGhostScanCapture = capture
                }
            }
        }
    }


    private fun getClipboardImagePath(): String? {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        if (!clipboard.hasPrimaryClip()) return null
        val clip = clipboard.primaryClip ?: return null
        if (clip.itemCount == 0) return null

        val item = clip.getItemAt(0)
        val uri = item.uri
        val mimeType = clip.description?.getMimeType(0)

        val isImageMime = clip.description?.hasMimeType("image/*") == true
        val isImageUri = uri != null && (contentResolver.getType(uri)?.startsWith("image/") == true ||
                uri.toString().lowercase().endsWith(".png") ||
                uri.toString().lowercase().endsWith(".jpg") ||
                uri.toString().lowercase().endsWith(".jpeg") ||
                uri.toString().lowercase().endsWith(".webp"))

        if (uri != null && (isImageMime || isImageUri)) {
            try {
                val inputStream = contentResolver.openInputStream(uri) ?: return null
                val resolvedMime = contentResolver.getType(uri) ?: mimeType
                val ext = when {
                    resolvedMime?.contains("png") == true -> ".png"
                    resolvedMime?.contains("webp") == true -> ".webp"
                    else -> ".jpg"
                }
                val tempFile = File(cacheDir, "clipboard_image_${System.currentTimeMillis()}$ext")
                tempFile.outputStream().use { output ->
                    inputStream.copyTo(output)
                }
                inputStream.close()
                return tempFile.absolutePath
            } catch (e: Exception) {
                return null
            }
        }
        return null
    }

    /**
     * Adds a Wi-Fi network and answers [result] with one of the WIFI_* statuses.
     * On Android 11+ the answer comes later, when the user closes the system screen.
     */
    private fun connectToWifi(
        ssid: String,
        password: String,
        securityType: String,
        isHidden: Boolean,
        result: MethodChannel.Result,
    ) {
        if (ssid.isEmpty()) {
            result.success(WIFI_FAILED)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Android 10+ (API 29+). Network suggestions cannot hold a WEP key.
            if (securityType.contains("WEP")) {
                result.success(WIFI_UNSUPPORTED)
                return
            }

            val suggestionBuilder = WifiNetworkSuggestion.Builder()
                .setSsid(ssid)
                .setIsHiddenSsid(isHidden)

            try {
                if (password.isNotEmpty()) {
                    if (securityType.contains("WPA3") || securityType.contains("SAE")) {
                        suggestionBuilder.setWpa3Passphrase(password)
                    } else if (securityType.contains("WPA")) {
                        suggestionBuilder.setWpa2Passphrase(password)
                    }
                }
            } catch (_: IllegalArgumentException) {
                // A passphrase must be 8 to 63 characters.
                result.success(WIFI_FAILED)
                return
            }

            val suggestionsList = arrayListOf(suggestionBuilder.build())

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                // Android 11+ (API 30+): the system "Add networks" screen.
                if (pendingWifiResult != null) {
                    // One request at a time.
                    result.success(WIFI_FAILED)
                    return
                }
                val intent = Intent(Settings.ACTION_WIFI_ADD_NETWORKS).apply {
                    putParcelableArrayListExtra(Settings.EXTRA_WIFI_NETWORK_LIST, suggestionsList)
                }
                pendingWifiResult = result
                try {
                    addWifiNetworksLauncher.launch(intent)
                } catch (_: ActivityNotFoundException) {
                    // Some phone makers remove this screen.
                    pendingWifiResult = null
                    result.success(WIFI_FAILED)
                }
            } else {
                // Android 10 (API 29): Android connects later, after the user
                // allows it from a system notification.
                val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val status = wifiManager.addNetworkSuggestions(suggestionsList)
                result.success(
                    if (status == WifiManager.STATUS_NETWORK_SUGGESTIONS_SUCCESS ||
                        status == WifiManager.STATUS_NETWORK_SUGGESTIONS_ERROR_ADD_DUPLICATE
                    ) WIFI_SUGGESTED else WIFI_FAILED
                )
            }
        } else {
            // Android 9 and lower (API 24-28)
            @Suppress("DEPRECATION")
            val wifiConfig = WifiConfiguration().apply {
                SSID = "\"$ssid\""
                hiddenSSID = isHidden
                if (securityType.contains("WEP")) {
                    wepKeys[0] = "\"$password\""
                    wepTxKeyIndex = 0
                    allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
                    allowedGroupCiphers.set(WifiConfiguration.GroupCipher.WEP40)
                } else if (securityType.contains("WPA")) {
                    preSharedKey = "\"$password\""
                } else {
                    allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
                }
            }
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            if (!wifiManager.isWifiEnabled) {
                @Suppress("DEPRECATION")
                wifiManager.isWifiEnabled = true
            }
            @Suppress("DEPRECATION")
            val netId = wifiManager.addNetwork(wifiConfig)
            if (netId != -1) {
                @Suppress("DEPRECATION")
                wifiManager.disconnect()
                @Suppress("DEPRECATION")
                wifiManager.enableNetwork(netId, true)
                @Suppress("DEPRECATION")
                wifiManager.reconnect()
                result.success(WIFI_SAVED)
            } else {
                result.success(WIFI_FAILED)
            }
        }
    }

    /** Turns the "Add networks" screen's answer into a WIFI_* status. */
    private fun addNetworksStatus(resultCode: Int, data: Intent?): String {
        if (resultCode != Activity.RESULT_OK) return WIFI_CANCELLED
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return WIFI_SAVED
        val codes = data?.getIntegerArrayListExtra(Settings.EXTRA_WIFI_NETWORK_RESULT_LIST)
        // Some phones send RESULT_OK with no list; the user did tap Save.
        val code = codes?.firstOrNull() ?: return WIFI_SAVED
        return when (code) {
            Settings.ADD_WIFI_RESULT_SUCCESS,
            Settings.ADD_WIFI_RESULT_ALREADY_EXISTS -> WIFI_SAVED
            else -> WIFI_FAILED
        }
    }
}

