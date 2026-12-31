package com.example.gitget

import android.Manifest
import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/**
 * Hosts the `gitget/native` method channel so the Flutter app can save/share
 * poster images and toggle the daily reminder without extra pub dependencies.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "gitget/native"
        private const val REQ_NOTIFICATION = 1001
        private const val REQ_WRITE_STORAGE = 1002
    }

    private var pendingReminderResult: MethodChannel.Result? = null
    private var pendingReminderArgs: Triple<Boolean, Int, Int>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImageToGallery" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "gitget_poster.png"
                        if (bytes == null) {
                            result.error("INVALID_ARGS", "Missing image bytes", null)
                        } else {
                            try {
                                result.success(saveImageToGallery(bytes, fileName))
                            } catch (e: Exception) {
                                result.error("SAVE_FAILED", e.message, null)
                            }
                        }
                    }

                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "gitget_poster.png"
                        val text = call.argument<String>("text")
                        if (bytes == null) {
                            result.error("INVALID_ARGS", "Missing image bytes", null)
                        } else {
                            try {
                                result.success(shareImage(bytes, fileName, text))
                            } catch (e: Exception) {
                                result.error("SHARE_FAILED", e.message, null)
                            }
                        }
                    }

                    "setDailyReminder" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val hour = call.argument<Int>("hour") ?: 9
                        val minute = call.argument<Int>("minute") ?: 0
                        handleSetDailyReminder(enabled, hour, minute, result)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun sanitizeFileName(name: String): String {
        val cleaned = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
        return if (cleaned.isBlank()) "gitget_poster.png" else cleaned
    }

    /** Saves PNG bytes into Pictures/GitGet using MediaStore (no legacy perms on Q+). */
    private fun saveImageToGallery(bytes: ByteArray, fileName: String): Boolean {
        val safeName = sanitizeFileName(fileName)
        val resolver = contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, safeName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    Environment.DIRECTORY_PICTURES + "/GitGet"
                )
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: return false
            val written = resolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                true
            } ?: false
            if (!written) {
                resolver.delete(uri, null, null)
                return false
            }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return true
        }

        if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(
                arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                REQ_WRITE_STORAGE
            )
            return false
        }
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, safeName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: return false
        return try {
            resolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                true
            } ?: false
        } catch (e: Exception) {
            false
        }
    }

    /** Writes the PNG to cache and hands a FileProvider URI to the system share sheet. */
    private fun shareImage(bytes: ByteArray, fileName: String, text: String?): Boolean {
        val dir = File(cacheDir, "shared")
        if (!dir.exists() && !dir.mkdirs()) return false
        val file = File(dir, sanitizeFileName(fileName))
        FileOutputStream(file).use { it.write(bytes) }

        val uri: Uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            if (!text.isNullOrBlank()) putExtra(Intent.EXTRA_TEXT, text)
            clipData = ClipData.newUri(contentResolver, "GitGet poster", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val chooser = Intent.createChooser(sendIntent, "分享到").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(chooser)
        return true
    }

    private fun handleSetDailyReminder(
        enabled: Boolean,
        hour: Int,
        minute: Int,
        result: MethodChannel.Result
    ) {
        if (!enabled) {
            ReminderScheduler.cancel(this)
            ReminderScheduler.savePrefs(this, false, hour, minute)
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            pendingReminderResult = result
            pendingReminderArgs = Triple(true, hour, minute)
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_NOTIFICATION
            )
            return
        }
        result.success(ReminderScheduler.schedule(this, hour, minute))
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_NOTIFICATION) return
        val granted =
            grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        val args = pendingReminderArgs
        val result = pendingReminderResult
        pendingReminderArgs = null
        pendingReminderResult = null
        if (args != null && result != null) {
            if (granted && args.first) {
                result.success(ReminderScheduler.schedule(this, args.second, args.third))
            } else {
                result.success(false)
            }
        }
    }
}
