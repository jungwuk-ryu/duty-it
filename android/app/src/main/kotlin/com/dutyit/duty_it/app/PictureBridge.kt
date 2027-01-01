package com.dutyit.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Where the phone's camera puts a photo for the app, and nobody else can look. */
class PictureFiles : FileProvider(R.xml.picture_files)

/**
 * Lets people pick pictures of the roster they have now, or take one, over
 * `com.dutyit.app/pictures`. The phone's own picker shows them their library and hands over only
 * what they pick, and its own camera app takes the photo, so the app asks for no permission. Only
 * a photo taken here is a file for a moment: it is gone once it was read.
 *
 * It also puts a picture among theirs that they want to keep.
 */
internal class PictureBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())

    /** What was picked or taken last, until the app has read it. */
    private var picked = emptyList<Uri>()
    private var most = 1
    private var answer: MethodChannel.Result? = null

    private val photo get() = File(File(activity.cacheDir, "rosters"), "photo.jpg")

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.dutyit.app/pictures").setMethodCallHandler(this)
        // The phone may have closed the app before it could do so.
        thread { photo.delete() }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(call.arguments() ?: 1, result)
            "canTake" -> result.success(
                activity.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY),
            )
            "take" -> take(result)
            "read" -> read(call.arguments() ?: 0, result)
            "forget" -> {
                picked = emptyList()
                photo.delete()
                result.success(null)
            }
            "canSave" -> result.success(canSave)
            "save" -> save(call, result)
            else -> result.notImplemented()
        }
    }

    /** Answers how many pictures were picked, none when the person left the picker. */
    private fun pick(most: Int, result: MethodChannel.Result) {
        if (answer != null) return result.success(0)
        this.most = most
        answer = result
        try {
            activity.startActivityForResult(request(most), PICK)
        } catch (_: ActivityNotFoundException) {
            finish(emptyList())
        }
    }

    private fun request(most: Int): Intent {
        val hasPicker = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2
        if (!hasPicker) {
            return Intent(Intent.ACTION_GET_CONTENT)
                .setType("image/*")
                .addCategory(Intent.CATEGORY_OPENABLE)
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, most > 1)
        }
        return Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*").apply {
            // For one it is left out: the picker takes no other number below two.
            if (most > 1) {
                putExtra(
                    MediaStore.EXTRA_PICK_IMAGES_MAX,
                    minOf(most, MediaStore.getPickImagesMaxLimit()),
                )
            }
        }
    }

    /** Answers 1 with a photo that was taken now, and 0 when the person left the camera. */
    private fun take(result: MethodChannel.Result) {
        if (answer != null) return result.success(0)
        photo.parentFile?.mkdirs()
        photo.delete()
        most = 1
        answer = result
        try {
            activity.startActivityForResult(
                Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                    .putExtra(MediaStore.EXTRA_OUTPUT, photoUri)
                    // Lets the camera, and only it, write there.
                    .addFlags(
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                    .apply { clipData = ClipData.newRawUri(null, photoUri) },
                TAKE,
            )
        } catch (error: ActivityNotFoundException) {
            answer = null
            result.error("failed", error.message, null)
        }
    }

    /** Before Android 10 it took the permission to see all the photos there are. */
    private val canSave get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

    /** Answers whether the picture is among the person's photos now. */
    private fun save(call: MethodCall, result: MethodChannel.Result) {
        val picture = call.argument<ByteArray>("picture")
        val name = call.argument<String>("name")
        if (picture == null || name == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return result.success(false)
        }
        thread {
            val isSaved = runCatching { write(picture, name) }.getOrDefault(false)
            main.post { result.success(isSaved) }
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun write(picture: ByteArray, name: String): Boolean {
        val photos = activity.contentResolver
        val images = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val description = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/듀잇")
            // Nobody sees half of it.
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = photos.insert(images, description) ?: return false
        try {
            photos.openOutputStream(uri)!!.use { it.write(picture) }
            val done = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
            if (photos.update(uri, done, null, null) > 0) return true
        } catch (error: Exception) {
            photos.delete(uri, null, null)
            throw error
        }
        photos.delete(uri, null, null)
        return false
    }

    private val photoUri
        get() = FileProvider.getUriForFile(activity, "${activity.packageName}.pictures", photo)

    /** Returns whether the answer was one to [pick] or [take]. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK && requestCode != TAKE) return false
        val clip = data?.clipData
        finish(
            when {
                resultCode != Activity.RESULT_OK -> emptyList()
                requestCode == TAKE -> listOfNotNull(photoUri.takeIf { photo.length() > 0 })
                clip != null -> List(clip.itemCount) { clip.getItemAt(it).uri }
                else -> listOfNotNull(data?.data)
            },
        )
        return true
    }

    /** The app may have been closed behind the picker: then nobody waits for an answer. */
    private fun finish(uris: List<Uri>) {
        val waiting = answer ?: return
        answer = null
        picked = uris.take(most)
        waiting.success(picked.size)
    }

    /** One picture at a time, or a dozen photos would fill the memory. */
    private fun read(index: Int, result: MethodChannel.Result) {
        val uri = picked.getOrNull(index) ?: return result.success(null)
        val resolver = activity.applicationContext.contentResolver
        thread {
            // A picture kept in a cloud may be out of reach, or gone by now.
            val bytes = runCatching {
                resolver.openInputStream(uri)?.use { it.readBytes() }
            }.getOrNull()
            main.post { result.success(bytes) }
        }
    }

    private companion object {
        const val PICK = 0x4455
        const val TAKE = 0x4456
    }
}
