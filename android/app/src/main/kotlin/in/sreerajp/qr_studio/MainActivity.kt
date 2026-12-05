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
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager

class MainActivity: FlutterFragmentActivity() {
    companion object {
        /** Sent only by GhostScanCaptureService; carries no data. */
        const val ACTION_GHOST_SCAN = "in.sreerajp.qr_studio.ACTION_GHOST_SCAN"
    }

    private val lightChannel = "in.sreerajp.qr_studio/ambient_light"
    private val wifiChannel = "in.sreerajp.qr_studio/wifi"
    private val clipboardChannel = "in.sreerajp.qr_studio/clipboard"
    private val ghostScanChannel = "in.sreerajp.qr_studio/ghost_scan"
    private val scanBubbleChannel = "in.sreerajp.qr_studio/scan_bubble"
    private val windowChannel = "in.sreerajp.qr_studio/window"
    private val actionsChannel = "in.sreerajp.qr_studio/actions"
    private var pendingGhostScanCapture: Map<String, Any>? = null
    private var ghostScanMethodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before the share plugin reads it (it would crash on a file we may
        // not open).
        dropUnreadableSharedFiles(intent)
        super.onCreate(savedInstanceState)
        publishScanBubbleShortcut()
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
                    val success = connectToWifi(ssid, password, securityType, isHidden)
                    result.success(success)
                } catch (e: Exception) {
                    result.error("WIFI_CONNECT_ERROR", e.message, null)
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
                            moveTaskToBack(true)
                            Handler(Looper.getMainLooper()).postDelayed({
                                val intent = Intent(this@MainActivity, GhostScanActivity::class.java).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                                }
                                startActivity(intent)
                            }, 350)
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
                        startActivity(ScanBubbleService.overlayPermissionIntent(this))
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
        dropUnreadableSharedFiles(intent)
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
     * This activity takes shared images and PDFs from any app. If a shared
     * file cannot be opened (no read grant, missing file), the share plugin
     * throws and the whole app closes. Drop such files here so the app opens
     * normally instead.
     */
    private fun dropUnreadableSharedFiles(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        try {
            if (action == Intent.ACTION_SEND) {
                val uri = streamUri(intent) ?: return
                if (!canRead(uri)) {
                    intent.removeExtra(Intent.EXTRA_STREAM)
                }
            } else {
                val uris = streamUris(intent) ?: return
                val readable = ArrayList(uris.filter { canRead(it) })
                val dropped = uris.size - readable.size
                if (dropped > 0) {
                    if (readable.isEmpty()) {
                        intent.removeExtra(Intent.EXTRA_STREAM)
                    } else {
                        intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, readable)
                    }
                }
            }
        } catch (e: Exception) {
            // Broken extras from the sender: drop them all.
            intent.removeExtra(Intent.EXTRA_STREAM)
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

    private fun canRead(uri: Uri): Boolean = try {
        contentResolver.openFileDescriptor(uri, "r")?.use { true } ?: false
    } catch (e: Exception) {
        false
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

    private fun connectToWifi(ssid: String, password: String, securityType: String, isHidden: Boolean): Boolean {
        if (ssid.isEmpty()) return false

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Android 10+ (API 29+)
            val suggestionBuilder = WifiNetworkSuggestion.Builder()
                .setSsid(ssid)
                .setIsHiddenSsid(isHidden)

            if (securityType.contains("WPA3") || securityType.contains("SAE")) {
                if (password.isNotEmpty()) {
                    suggestionBuilder.setWpa3Passphrase(password)
                }
            } else if (securityType.contains("WPA") || securityType.contains("WEP")) {
                if (password.isNotEmpty()) {
                    suggestionBuilder.setWpa2Passphrase(password)
                }
            }

            val suggestion = suggestionBuilder.build()
            val suggestionsList = arrayListOf(suggestion)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                // Android 11+ (API 30+): System Add Networks dialog
                val intent = Intent(Settings.ACTION_WIFI_ADD_NETWORKS).apply {
                    putParcelableArrayListExtra(Settings.EXTRA_WIFI_NETWORK_LIST, suggestionsList)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
                return true
            } else {
                // Android 10 (API 29)
                val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val status = wifiManager.addNetworkSuggestions(suggestionsList)
                return status == WifiManager.STATUS_NETWORK_SUGGESTIONS_SUCCESS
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
                return true
            }
            return false
        }
    }
}

