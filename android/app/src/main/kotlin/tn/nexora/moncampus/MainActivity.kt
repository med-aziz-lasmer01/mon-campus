package tn.nexora.moncampus

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import org.json.JSONArray

/**
 * The document picker (images and PDF). On a phone short of memory Android
 * kills the app while the picker is open; the result is then delivered to the
 * recreated activity, where it is kept until Dart asks for it ("lost").
 */
class MainActivity : FlutterActivity() {
    private val code = 4711
    private var waiting: MethodChannel.Result? = null

    private val prefs
        get() = getSharedPreferences("mc.picker", Context.MODE_PRIVATE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mc/picker")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> pick(
                        call.argument<List<String>>("mimes") ?: listOf("*/*"),
                        call.argument<Boolean>("multiple") ?: false,
                        result,
                    )
                    "lost" -> {
                        val raw = prefs.getString("lost", null)
                        prefs.edit().remove("lost").apply()
                        result.success(strings(raw))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun pick(mimes: List<String>, multiple: Boolean, result: MethodChannel.Result) {
        waiting?.success(emptyList<String>())
        waiting = result
        prefs.edit().remove("lost").apply()
        val images = mimes.all { it.startsWith("image/") }
        val intent = when {
            // photos: the phone's Gallery, not the Files app
            images && Build.VERSION.SDK_INT >= 33 ->
                Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                    if (multiple) putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, 4)
                }
            images ->
                Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI).apply {
                    type = "image/*"
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
                }
            // PDF alone: the documents
            mimes.size == 1 ->
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mimes[0]
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
                }
            // photos and PDF mixed: the list of apps (Gallery, Files…)
            else -> Intent.createChooser(
                Intent(Intent.ACTION_GET_CONTENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, mimes.toTypedArray())
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
                },
                null,
            )
        }
        startActivityForResult(intent, code)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != code) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val paths = if (resultCode == Activity.RESULT_OK) copy(data) else emptyList()
        val result = waiting
        waiting = null
        if (result != null) {
            result.success(paths)
        } else if (paths.isNotEmpty()) {
            prefs.edit().putString("lost", JSONArray(paths).toString()).commit()
        }
    }

    /** The picked documents, copied into the app's cache. */
    private fun copy(data: Intent?): List<String> {
        val clip = data?.clipData
        val uris = if (clip != null) {
            (0 until clip.itemCount).map { clip.getItemAt(it).uri }
        } else {
            listOfNotNull(data?.data)
        }
        val dir = File(cacheDir, "picked").apply { mkdirs() }
        return uris.take(4).mapIndexedNotNull { i, uri ->
            try {
                var name = "document"
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) name = it.getString(0) ?: name }
                val ext = when (contentResolver.getType(uri)) {
                    "application/pdf" -> "pdf"
                    "image/png" -> "png"
                    "image/webp" -> "webp"
                    "image/jpeg" -> "jpg"
                    else -> name.substringAfterLast('.', "jpg")
                }
                val out = File(dir, "${System.currentTimeMillis()}-$i.$ext")
                contentResolver.openInputStream(uri)!!.use { input ->
                    out.outputStream().use { input.copyTo(it) }
                }
                out.absolutePath
            } catch (e: Exception) {
                null
            }
        }
    }

    private fun strings(raw: String?): List<String> {
        if (raw == null) return emptyList()
        val a = JSONArray(raw)
        return (0 until a.length()).map { a.getString(it) }
    }
}
