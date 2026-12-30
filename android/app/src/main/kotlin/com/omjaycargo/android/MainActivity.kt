package com.omjaycargo.android

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val FILE_PICKER_CHANNEL = "com.omjaycargo.android/file_picker"
        private const val APP_ACTIONS_CHANNEL = "com.omjaycargo.android/app_actions"
        private const val LOCATION_TRACKING_CHANNEL = "com.omjaycargo.android/location_tracking"
        private const val PICK_CSV_REQUEST_CODE = 4201
        private const val REQ_BG_LOCATION = 4210
        private const val REQ_NOTIF_PERMISSION = 4211
        private const val REQ_BATTERY_OPT = 4212
    }

    private var pendingCsvResult: MethodChannel.Result? = null
    private var pendingBgLocationResult: MethodChannel.Result? = null
    private var pendingNotifResult: MethodChannel.Result? = null
    private var pendingBatteryResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_PICKER_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "pickCsvFile") {
                    if (pendingCsvResult != null) {
                        result.error("ALREADY_ACTIVE", "A file picker request is already running.", null)
                        return@setMethodCallHandler
                    }
                    pendingCsvResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf(
                                "text/csv",
                                "text/comma-separated-values",
                                "application/csv",
                                "application/vnd.ms-excel",
                                "text/plain",
                            ),
                        )
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, PICK_CSV_REQUEST_CODE)
                    } catch (e: Exception) {
                        pendingCsvResult = null
                        result.error("UNAVAILABLE", e.localizedMessage ?: "No file picker available.", null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_ACTIONS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "shareText") {
                    val text = call.argument<String>("text") ?: ""
                    val subject = call.argument<String>("subject") ?: "OmJay Cargo"
                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_SUBJECT, subject)
                        putExtra(Intent.EXTRA_TEXT, text)
                    }
                    try {
                        val chooser = Intent.createChooser(sendIntent, "Share")
                        startActivity(chooser)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_FAILED", e.localizedMessage ?: "Unable to open share sheet.", null)
                    }
                } else if (call.method == "saveAndOpenPdf") {
                    val rawName = call.argument<String>("fileName") ?: "payslip.pdf"
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("INVALID_ARGS", "PDF bytes are required.", null)
                        return@setMethodCallHandler
                    }
                    val safeName = rawName
                        .replace(Regex("[^A-Za-z0-9._-]"), "_")
                        .let { if (it.endsWith(".pdf", ignoreCase = true)) it else "$it.pdf" }

                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        result.success(
                            mapOf(
                                "saved" to false,
                                "opened" to false,
                            ),
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        val resolver = applicationContext.contentResolver
                        val values = ContentValues().apply {
                            put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                            put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
                            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                            put(MediaStore.Downloads.IS_PENDING, 1)
                        }
                        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        if (uri == null) {
                            result.success(mapOf("saved" to false, "opened" to false))
                            return@setMethodCallHandler
                        }
                        resolver.openOutputStream(uri)?.use { out ->
                            out.write(bytes)
                            out.flush()
                        }
                        values.clear()
                        values.put(MediaStore.Downloads.IS_PENDING, 0)
                        resolver.update(uri, values, null, null)

                        var opened = false
                        val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/pdf")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        try {
                            startActivity(viewIntent)
                            opened = true
                        } catch (_: ActivityNotFoundException) {
                            opened = false
                        } catch (_: Exception) {
                            opened = false
                        }

                        result.success(
                            mapOf(
                                "saved" to true,
                                "opened" to opened,
                                "label" to "Downloads/$safeName",
                            ),
                        )
                    } catch (e: Exception) {
                        result.error(
                            "SAVE_PDF_FAILED",
                            e.localizedMessage ?: "Failed to save PDF.",
                            null,
                        )
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_TRACKING_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkPermissionsStatus" -> {
                        result.success(
                            mapOf(
                                "foregroundGranted" to LocationUploadHelper.hasForegroundLocationPermission(applicationContext),
                                "backgroundGranted" to LocationUploadHelper.hasBackgroundLocationPermission(applicationContext),
                                "notificationGranted" to hasNotificationPermission(),
                                "batteryOptimizationIgnored" to isIgnoringBatteryOptimizations(),
                            ),
                        )
                    }

                    "requestBackgroundLocation" -> {
                        if (LocationUploadHelper.hasBackgroundLocationPermission(applicationContext)) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.success(LocationUploadHelper.hasForegroundLocationPermission(applicationContext))
                            return@setMethodCallHandler
                        }
                        if (pendingBgLocationResult != null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        pendingBgLocationResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION),
                            REQ_BG_LOCATION,
                        )
                    }

                    "requestNotificationPermission" -> {
                        if (hasNotificationPermission()) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (pendingNotifResult != null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        pendingNotifResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REQ_NOTIF_PERMISSION,
                        )
                    }

                    "requestIgnoreBatteryOptimizations" -> {
                        if (isIgnoringBatteryOptimizations()) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (pendingBatteryResult != null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        pendingBatteryResult = result
                        @SuppressLint("BatteryLife")
                        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                            data = Uri.parse("package:$packageName")
                        }
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_BATTERY_OPT)
                        } catch (_: Exception) {
                            val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                            try {
                                @Suppress("DEPRECATION")
                                startActivityForResult(fallback, REQ_BATTERY_OPT)
                            } catch (_: Exception) {
                                pendingBatteryResult = null
                                result.success(isIgnoringBatteryOptimizations())
                            }
                        }
                    }

                    "startTracking" -> {
                        val employeeId = call.argument<String>("employeeId")?.trim() ?: ""
                        val dateKey = call.argument<String>("dateKey")?.trim() ?: ""
                        val endpointUrl = call.argument<String>("endpointUrl")
                            ?: LocationTrackingPrefs.DEFAULT_ENDPOINT
                        val startedAtMs = (call.argument<Number>("startedAtMs"))?.toLong()
                            ?: System.currentTimeMillis()
                        val distanceMeters = (call.argument<Number>("distanceMeters"))?.toDouble()
                            ?: LocationTrackingPrefs.DEFAULT_DISTANCE_METERS
                        val intervalMs = (call.argument<Number>("intervalMs"))?.toLong()
                            ?: LocationTrackingPrefs.DEFAULT_INTERVAL_MS
                        val initialLat = (call.argument<Number>("initialLat"))?.toDouble()
                        val initialLng = (call.argument<Number>("initialLng"))?.toDouble()
                        val initialAddress = call.argument<String>("initialAddress")

                        if (employeeId.isEmpty()) {
                            result.error("INVALID_ARGS", "employeeId is required", null)
                            return@setMethodCallHandler
                        }

                        LocationTrackingPrefs.startSession(
                            context = applicationContext,
                            employeeId = employeeId,
                            dateKey = dateKey,
                            endpointUrl = endpointUrl,
                            startedAtMs = startedAtMs,
                            distanceMeters = distanceMeters,
                            intervalMs = intervalMs,
                            initialLat = initialLat,
                            initialLng = initialLng,
                            initialAddress = initialAddress,
                        )

                        if (LocationUploadHelper.hasForegroundLocationPermission(applicationContext)) {
                            val svcIntent = Intent(
                                applicationContext,
                                LocationTrackingService::class.java,
                            ).apply {
                                action = LocationTrackingService.ACTION_START
                            }
                            try {
                                ContextCompat.startForegroundService(applicationContext, svcIntent)
                            } catch (_: Exception) {
                                evaluateCurrentLocationInProcess(forceSend = false)
                            }
                        }
                        result.success(true)
                    }

                    "stopTracking" -> {
                        LocationTrackingPrefs.stopSession(applicationContext)
                        LocationTrackingService.cancelAlarms(applicationContext)
                        val stopIntent = Intent(
                            applicationContext,
                            LocationTrackingService::class.java,
                        ).apply {
                            action = LocationTrackingService.ACTION_STOP
                        }
                        try {
                            applicationContext.stopService(stopIntent)
                        } catch (_: Exception) {
                        }
                        result.success(true)
                    }

                    "syncNow" -> {
                        if (!LocationTrackingPrefs.isTracking(applicationContext)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        if (LocationUploadHelper.hasForegroundLocationPermission(applicationContext)) {
                            val syncIntent = Intent(
                                applicationContext,
                                LocationTrackingService::class.java,
                            ).apply {
                                action = LocationTrackingService.ACTION_SYNC_NOW
                            }
                            try {
                                ContextCompat.startForegroundService(applicationContext, syncIntent)
                            } catch (_: Exception) {
                                evaluateCurrentLocationInProcess(forceSend = true)
                            }
                        }
                        result.success(true)
                    }

                    "checkLocationNow" -> {
                        if (!LocationTrackingPrefs.isTracking(applicationContext)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        if (LocationUploadHelper.hasForegroundLocationPermission(applicationContext)) {
                            val checkIntent = Intent(
                                applicationContext,
                                LocationTrackingService::class.java,
                            ).apply {
                                action = LocationTrackingService.ACTION_CHECK_NOW
                            }
                            try {
                                ContextCompat.startForegroundService(applicationContext, checkIntent)
                            } catch (_: Exception) {
                                evaluateCurrentLocationInProcess(forceSend = false)
                            }
                        }
                        result.success(true)
                    }

                    "getStatus" -> {
                        result.success(LocationTrackingPrefs.buildStatusMap(applicationContext))
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            applicationContext,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return true
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        when (requestCode) {
            REQ_BG_LOCATION -> {
                val res = pendingBgLocationResult
                pendingBgLocationResult = null
                res?.success(LocationUploadHelper.hasBackgroundLocationPermission(applicationContext))
                return
            }

            REQ_NOTIF_PERMISSION -> {
                val res = pendingNotifResult
                pendingNotifResult = null
                res?.success(hasNotificationPermission())
                return
            }

            else -> super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_BATTERY_OPT) {
            val res = pendingBatteryResult
            pendingBatteryResult = null
            res?.success(isIgnoringBatteryOptimizations())
            return
        }

        if (requestCode != PICK_CSV_REQUEST_CODE) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }

        val result = pendingCsvResult
        pendingCsvResult = null

        if (result == null) return

        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            result.success(null)
            return
        }

        try {
            val fileName = resolveDisplayName(uri) ?: "complains.csv"
            val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
            if (bytes == null) {
                result.error("READ_FAILED", "Unable to read the selected CSV file.", null)
                return
            }
            result.success(
                mapOf(
                    "name" to fileName,
                    "bytes" to bytes,
                ),
            )
        } catch (e: Exception) {
            result.error("READ_FAILED", e.localizedMessage ?: "Failed to read CSV file.", null)
        }
    }

    private fun evaluateCurrentLocationInProcess(forceSend: Boolean) {
        if (!LocationUploadHelper.hasForegroundLocationPermission(applicationContext)) return
        val executor = Executors.newSingleThreadExecutor()
        val fused = LocationServices.getFusedLocationProviderClient(applicationContext)
        try {
            fused.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    executor.execute {
                        try {
                            if (loc != null) {
                                LocationUploadHelper.evaluateAndSendIfNeeded(
                                    applicationContext,
                                    loc,
                                    isHeartbeat = true,
                                    forceSend = forceSend,
                                )
                            } else {
                                LocationUploadHelper.flushPendingQueue(applicationContext)
                            }
                        } finally {
                            executor.shutdown()
                        }
                    }
                }
                .addOnFailureListener {
                    executor.execute {
                        try {
                            LocationUploadHelper.flushPendingQueue(applicationContext)
                        } finally {
                            executor.shutdown()
                        }
                    }
                }
        } catch (_: SecurityException) {
            executor.shutdown()
        }
    }

    private fun resolveDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) {
                    return cursor.getString(index)
                }
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/')
    }
}
