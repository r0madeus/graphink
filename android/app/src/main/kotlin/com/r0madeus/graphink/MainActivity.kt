package com.r0madeus.graphink

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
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
        private const val STORAGE_CHANNEL = "com.r0madeus.graphink/storage"
        private const val DEEP_LINK_CHANNEL = "com.r0madeus.graphink/deep_link"
        private const val PDF_CHANNEL = "com.r0madeus.graphink/pdf_renderer"
        private const val REQUEST_MANAGE_STORAGE_CODE = 4201
        private const val REQUEST_LEGACY_STORAGE_CODE = 4202
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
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
                    .scheme("graphink")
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
        return if (data.scheme == "graphink") data.toString() else null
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
        }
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
