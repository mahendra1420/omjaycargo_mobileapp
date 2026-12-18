package com.omjaycargo.android

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val FILE_PICKER_CHANNEL = "com.omjaycargo.android/file_picker"
        private const val APP_ACTIONS_CHANNEL = "com.omjaycargo.android/app_actions"
        private const val PICK_CSV_REQUEST_CODE = 4201
    }

    private var pendingCsvResult: MethodChannel.Result? = null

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
                } else {
                    result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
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
