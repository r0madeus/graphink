package com.r0madeus.locus

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val STORAGE_CHANNEL = "com.r0madeus.locus/storage"
        private const val DEEP_LINK_CHANNEL = "com.r0madeus.locus/deep_link"
        private const val PDF_CHANNEL = "com.r0madeus.locus/pdf_renderer"
        private const val MEDIA_CHANNEL = "com.r0madeus.locus/media"
        private const val NOTIFICATION_CHANNEL = "com.r0madeus.locus/notifications"
        private const val IMAGE_CHANNEL = "com.r0madeus.locus/image_tools"
        private const val REQUEST_MANAGE_STORAGE_CODE = 4201
        private const val REQUEST_LEGACY_STORAGE_CODE = 4202
        private const val REQUEST_AUDIO_PERMISSION_CODE = 4203
        private const val REQUEST_CAMERA_CAPTURE_CODE = 4204
        private const val REQUEST_NOTIFICATION_PERMISSION_CODE = 4205
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingAudioResult: MethodChannel.Result? = null
    private var pendingAudioPath: String? = null
    private var pendingCameraResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null
    private var mediaRecorder: MediaRecorder? = null
    private var activeRecordingPath: String? = null
    private var mediaPlayer: MediaPlayer? = null
    private var activePlayingPath: String? = null
    private var pendingNotification: Triple<Int, String, String>? = null
    private var deepLinkChannel: MethodChannel? = null
    private val pendingDeepLinks = ArrayList<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val deepLink = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEEP_LINK_CHANNEL,
        )
        deepLinkChannel = deepLink
        deepLink.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPendingUris" -> {
                    val pending = ArrayList(pendingDeepLinks)
                    pendingDeepLinks.clear()
                    result.success(pending)
                }
                else -> result.notImplemented()
            }
        }
        handleInitialDeepLink(intent)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PDF_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPageCount" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(0)
                        return@setMethodCallHandler
                    }
                    try {
                        val file = File(path)
                        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
                            PdfRenderer(fd).use { renderer ->
                                result.success(renderer.pageCount)
                            }
                        }
                    } catch (e: Exception) {
                        result.success(0)
                    }
                }

                "renderPage" -> {
                    val path = call.argument<String>("path")
                    val pageIndex = call.argument<Int>("pageIndex") ?: 0
                    val widthPx = (call.argument<Int>("widthPx") ?: 1080).coerceIn(400, 2400)
                    if (path.isNullOrBlank()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    try {
                        val file = File(path)
                        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
                            PdfRenderer(fd).use { renderer ->
                                if (pageIndex < 0 || pageIndex >= renderer.pageCount) {
                                    result.success(null)
                                    return@setMethodCallHandler
                                }
                                renderer.openPage(pageIndex).use { page ->
                                    val heightPx = (widthPx.toFloat() * page.height / page.width)
                                        .toInt()
                                        .coerceAtLeast(1)
                                    val bitmap = Bitmap.createBitmap(
                                        widthPx,
                                        heightPx,
                                        Bitmap.Config.ARGB_8888,
                                    )
                                    val canvas = Canvas(bitmap)
                                    canvas.drawColor(Color.WHITE)
                                    page.render(
                                        bitmap,
                                        null,
                                        null,
                                        PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY,
                                    )
                                    val out = ByteArrayOutputStream()
                                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                                    bitmap.recycle()
                                    result.success(out.toByteArray())
                                }
                            }
                        }
                    } catch (e: Exception) {
                        result.success(null)
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MEDIA_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startRecording" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        pendingAudioResult?.success(false)
                        pendingAudioResult = result
                        pendingAudioPath = path
                        requestPermissions(
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            REQUEST_AUDIO_PERMISSION_CODE,
                        )
                    } else {
                        result.success(startNativeRecording(path))
                    }
                }

                "stopRecording" -> {
                    result.success(stopNativeRecording())
                }

                "capturePhoto" -> {
                    launchCameraCapture(result)
                }

                "play" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        result.success(startNativePlayback(path))
                    }
                }

                "pause" -> {
                    try {
                        if (mediaPlayer?.isPlaying == true) {
                            mediaPlayer?.pause()
                        }
                    } catch (_: Exception) {}
                    result.success(null)
                }

                "seek" -> {
                    val ms = call.argument<Int>("ms") ?: 0
                    try {
                        mediaPlayer?.seekTo(ms.coerceAtLeast(0))
                    } catch (_: Exception) {}
                    result.success(null)
                }

                "stop" -> {
                    stopNativePlayback()
                    result.success(null)
                }

                "getState" -> {
                    val mp = mediaPlayer
                    val playing = try {
                        mp?.isPlaying == true
                    } catch (_: Exception) {
                        false
                    }
                    val pos = try {
                        mp?.currentPosition ?: 0
                    } catch (_: Exception) {
                        0
                    }
                    val dur = try {
                        mp?.duration ?: 0
                    } catch (_: Exception) {
                        0
                    }
                    result.success(
                        mapOf(
                            "path" to activePlayingPath,
                            "isPlaying" to playing,
                            "positionMs" to pos,
                            "durationMs" to dur,
                        ),
                    )
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATION_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "notify") {
                val id = call.argument<Int>("id") ?: 0
                val title = call.argument<String>("title") ?: "Locus"
                val body = call.argument<String>("body") ?: ""
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                    PackageManager.PERMISSION_GRANTED
                ) {
                    pendingNotification = Triple(id, title, body)
                    requestPermissions(
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        REQUEST_NOTIFICATION_PERMISSION_CODE,
                    )
                    result.success(false)
                } else {
                    showReminderNotification(id, title, body)
                    result.success(true)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            IMAGE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "convertHeicToJpeg") {
                val path = call.argument<String>("path")
                val outputPath = call.argument<String>("outputPath")
                if (path.isNullOrBlank() || outputPath.isNullOrBlank()) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                try {
                    val bitmap = BitmapFactory.decodeFile(path)
                    if (bitmap == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val outFile = File(outputPath)
                    outFile.parentFile?.mkdirs()
                    outFile.outputStream().use { stream ->
                        bitmap.compress(Bitmap.CompressFormat.JPEG, 90, stream)
                    }
                    bitmap.recycle()
                    result.success(if (outFile.exists() && outFile.length() > 0) outFile.absolutePath else null)
                } catch (_: Exception) {
                    result.success(null)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STORAGE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasStoragePermission" -> {
                    result.success(hasAllFilesPermission())
                }

                "requestStoragePermission" -> {
                    if (hasAllFilesPermission()) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    requestAllFilesPermission(result)
                }

                "resolveTreeUriToPath" -> {
                    val rawUri = call.argument<String>("uri")
                    if (rawUri.isNullOrBlank()) {
                        result.success(null)
                    } else {
                        result.success(resolveTreeUriToPath(rawUri))
                    }
                }

                "installApk" -> {
                    val apkPath = call.argument<String>("path")
                    if (apkPath.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        result.success(launchApkInstaller(apkPath))
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun extractDeepLink(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
            val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim()
            if (!sharedText.isNullOrEmpty() || !subject.isNullOrEmpty()) {
                val builder = Uri.Builder()
                    .scheme("locus")
                    .authority("capture")
                if (!subject.isNullOrEmpty()) {
                    builder.appendQueryParameter("title", subject)
                }
                if (!sharedText.isNullOrEmpty()) {
                    builder.appendQueryParameter("text", sharedText)
                }
                return builder.build().toString()
            }
        }
        val data = intent.data ?: return null
        return if (data.scheme == "locus" || data.scheme == "graphink") data.toString() else null
    }

    private fun handleInitialDeepLink(intent: Intent?) {
        val uri = extractDeepLink(intent) ?: return
        pendingDeepLinks.add(uri)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = extractDeepLink(intent) ?: return
        val channel = deepLinkChannel
        if (channel != null) {
            channel.invokeMethod("onUri", uri)
        } else {
            pendingDeepLinks.add(uri)
        }
    }

    private fun showReminderNotification(id: Int, title: String, body: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "locus_reminders"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                getString(R.string.notification_channel_reminders),
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            manager.createNotificationChannel(channel)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pendingIntent = PendingIntent.getActivity(
            this,
            id,
            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            },
            flags,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            Notification.Builder(this)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_locus)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()
        manager.notify(id, notification)
    }

    private fun launchApkInstaller(apkPath: String): Boolean {
        val file = File(apkPath)
        if (!file.exists()) return false
        return try {
            val contentUri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun hasAllFilesPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            return Environment.isExternalStorageManager()
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val readGranted = checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            val writeGranted = checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            return readGranted && writeGranted
        }
        return true
    }

    @Suppress("DEPRECATION")
    private fun requestAllFilesPermission(result: MethodChannel.Result) {
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val appIntent = Intent(
                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                Uri.parse("package:$packageName"),
            )
            try {
                startActivityForResult(appIntent, REQUEST_MANAGE_STORAGE_CODE)
            } catch (_: Exception) {
                try {
                    val fallbackIntent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                    startActivityForResult(fallbackIntent, REQUEST_MANAGE_STORAGE_CODE)
                } catch (_: Exception) {
                    pendingPermissionResult = null
                    result.success(false)
                }
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            requestPermissions(
                arrayOf(
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE,
                ),
                REQUEST_LEGACY_STORAGE_CODE,
            )
        } else {
            pendingPermissionResult = null
            result.success(true)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_MANAGE_STORAGE_CODE) {
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            pending?.success(hasAllFilesPermission())
        } else if (requestCode == REQUEST_CAMERA_CAPTURE_CODE) {
            val pending = pendingCameraResult
            val file = pendingCameraFile
            pendingCameraResult = null
            pendingCameraFile = null
            if (resultCode == Activity.RESULT_OK && file != null && file.exists() && file.length() > 0) {
                pending?.success(file.absolutePath)
            } else {
                file?.delete()
                pending?.success(null)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_LEGACY_STORAGE_CODE) {
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            pending?.success(hasAllFilesPermission())
        } else if (requestCode == REQUEST_AUDIO_PERMISSION_CODE) {
            val pending = pendingAudioResult
            val path = pendingAudioPath
            pendingAudioResult = null
            pendingAudioPath = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted && !path.isNullOrBlank()) {
                pending?.success(startNativeRecording(path))
            } else {
                pending?.success(false)
            }
        } else if (requestCode == REQUEST_NOTIFICATION_PERMISSION_CODE) {
            val notification = pendingNotification
            pendingNotification = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted && notification != null) {
                showReminderNotification(notification.first, notification.second, notification.third)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun startNativeRecording(outputPath: String): Boolean {
        stopNativeRecording()
        return try {
            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(this)
            } else {
                MediaRecorder()
            }
            recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
            recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            recorder.setAudioEncodingBitRate(128000)
            recorder.setAudioSamplingRate(44100)
            recorder.setOutputFile(outputPath)
            recorder.prepare()
            recorder.start()
            mediaRecorder = recorder
            activeRecordingPath = outputPath
            true
        } catch (_: Exception) {
            mediaRecorder?.release()
            mediaRecorder = null
            activeRecordingPath = null
            false
        }
    }

    private fun stopNativeRecording(): String? {
        val recorder = mediaRecorder
        val path = activeRecordingPath
        mediaRecorder = null
        activeRecordingPath = null
        if (recorder != null) {
            try {
                recorder.stop()
            } catch (_: Exception) {}
            try {
                recorder.release()
            } catch (_: Exception) {}
        }
        return if (path != null && File(path).exists() && File(path).length() > 0) {
            path
        } else {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun launchCameraCapture(result: MethodChannel.Result) {
        pendingCameraResult?.success(null)
        pendingCameraResult = result
        try {
            val photoFile = File(cacheDir, "cam_${System.currentTimeMillis()}.jpg")
            pendingCameraFile = photoFile
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                photoFile,
            )
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivityForResult(intent, REQUEST_CAMERA_CAPTURE_CODE)
        } catch (_: Exception) {
            pendingCameraResult = null
            pendingCameraFile = null
            result.success(null)
        }
    }

    private fun startNativePlayback(path: String): Boolean {
        return try {
            if (mediaPlayer != null && activePlayingPath == path) {
                mediaPlayer?.start()
                return true
            }
            stopNativePlayback()
            val mp = MediaPlayer().apply {
                setDataSource(path)
                prepare()
                start()
            }
            mediaPlayer = mp
            activePlayingPath = path
            true
        } catch (_: Exception) {
            stopNativePlayback()
            false
        }
    }

    private fun stopNativePlayback() {
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
        activePlayingPath = null
    }

    override fun onDestroy() {
        stopNativeRecording()
        stopNativePlayback()
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    private fun resolveTreeUriToPath(rawUri: String): String {
        if (!rawUri.startsWith("content://")) {
            return rawUri
        }

        val parsedUri = Uri.parse(rawUri)
        val treeDocId = try {
            DocumentsContract.getTreeDocumentId(parsedUri)
        } catch (_: Exception) {
            val treeMarker = "/tree/"
            val idx = rawUri.indexOf(treeMarker)
            if (idx == -1) return rawUri
            var segment = rawUri.substring(idx + treeMarker.length)
            val docIdx = segment.indexOf("/document/")
            if (docIdx != -1) segment = segment.substring(0, docIdx)
            Uri.decode(segment)
        }

        if (treeDocId.isNullOrBlank()) {
            return rawUri
        }

        if (treeDocId.startsWith("raw:")) {
            val rawPath = treeDocId.removePrefix("raw:")
            return if (rawPath.isNotEmpty()) rawPath else rawUri
        }

        val colonIndex = treeDocId.indexOf(':')
        if (colonIndex == -1) {
            return rawUri
        }

        val volumeId = treeDocId.substring(0, colonIndex)
        val relativePath = treeDocId.substring(colonIndex + 1).trim('/')
        val primaryRoot = Environment.getExternalStorageDirectory().absolutePath

        val basePath = when {
            volumeId.equals("primary", ignoreCase = true) -> primaryRoot
            volumeId.equals("home", ignoreCase = true) -> "$primaryRoot/Documents"
            volumeId.isNotEmpty() -> "/storage/$volumeId"
            else -> return rawUri
        }

        return if (relativePath.isEmpty()) basePath else "$basePath/$relativePath"
    }
}
