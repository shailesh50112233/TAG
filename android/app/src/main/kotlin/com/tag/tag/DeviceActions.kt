package com.tag.tag

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.provider.ContactsContract
import android.provider.Settings
import android.text.TextUtils
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Every phone action Tag can perform, shared by the app's engine and the
 * hands-free service's background engine (channel `tag/device`).
 *
 * Starting another app from the background is normally blocked on Android
 * 10+; it is allowed here because Tag's accessibility service is bound by the
 * system, so launches go through that service's context when it is running.
 */
class DeviceActions(private val ctx: Context) : MethodChannel.MethodCallHandler {

    /** Optional hook for runtime permission prompts (only an Activity can show them). */
    var askPermission: ((String) -> Unit)? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "isAccessibilityEnabled" -> result.success(isAccessibilityOn())
                "openAccessibilitySettings" -> result.success(
                    launch(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)))
                "swipe" -> result.success(
                    TagAccessibilityService.instance?.swipe(call.argument<String>("direction") ?: "up") ?: false)
                "tap" -> result.success(
                    TagAccessibilityService.instance?.tapCenter(call.argument<Boolean>("double") ?: false) ?: false)
                "tapText" -> result.success(
                    TagAccessibilityService.instance?.tapText(call.argument<String>("text") ?: "") ?: false)
                "globalAction" -> result.success(
                    TagAccessibilityService.instance?.global(call.argument<String>("action") ?: "") ?: false)
                "openApp" -> result.success(openApp(call.argument<String>("target") ?: ""))
                "youtube" -> result.success(youtube(
                    call.argument<String>("query") ?: "", call.argument<Boolean>("play") ?: false))
                "webSearch" -> result.success(webSearch(call.argument<String>("query") ?: ""))
                "call" -> result.success(placeCall(
                    call.argument<String>("number") ?: "", call.argument<Boolean>("dialOnly") ?: false))
                "findContact" -> result.success(findContact(call.argument<String>("name") ?: ""))
                "whatsapp" -> result.success(whatsapp(
                    call.argument<String>("number") ?: "", call.argument<String>("text") ?: ""))
                "volume" -> result.success(volume(call.argument<String>("direction") ?: "up"))
                "torch" -> result.success(torch(call.argument<Boolean>("on") ?: true))
                "isHandsFreeRunning" -> result.success(TagVoiceService.running)
                "stopHandsFree" -> { TagVoiceService.stop(ctx); result.success(true) }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("TAG_ERROR", e.message, null)
        }
    }

    // ------------------------------------------------------------------ helpers

    fun isAccessibilityOn(): Boolean {
        val expected = ComponentName(ctx, TagAccessibilityService::class.java).flattenToString()
        val enabled = Settings.Secure.getString(ctx.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        val splitter = TextUtils.SimpleStringSplitter(':').apply { setString(enabled) }
        return splitter.any { it.equals(expected, ignoreCase = true) } &&
            TagAccessibilityService.instance != null
    }

    private fun launch(intent: Intent): Boolean = try {
        val from: Context = TagAccessibilityService.instance ?: ctx
        from.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (_: ActivityNotFoundException) { false } catch (_: SecurityException) { false }

    private fun openApp(target: String): Boolean {
        val pm = ctx.packageManager
        if (target.startsWith("android.")) return launch(Intent(target)) // camera, settings…
        pm.getLaunchIntentForPackage(target)?.let { return launch(it) }
        // Unknown spoken name: match against installed launcher labels.
        val name = target.lowercase().trim()
        if (name.isEmpty()) return false
        val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val match = pm.queryIntentActivities(main, 0).firstOrNull {
            it.loadLabel(pm).toString().lowercase().contains(name)
        } ?: return false
        return launch(pm.getLaunchIntentForPackage(match.activityInfo.packageName) ?: return false)
    }

    /** Opens the YouTube app on the search for [q]; with [play], starts the top video. */
    private fun youtube(q: String, play: Boolean): Boolean {
        val app = Intent(Intent.ACTION_SEARCH).setPackage(TagAccessibilityService.YOUTUBE).putExtra("query", q)
        if (launch(app)) {
            if (play) TagAccessibilityService.instance?.playFirstYouTubeResult(q)
            return true
        }
        return launch(Intent(Intent.ACTION_VIEW,
            Uri.parse("https://www.youtube.com/results?search_query=" + Uri.encode(q))))
    }

    private fun webSearch(q: String): Boolean =
        launch(Intent(Intent.ACTION_WEB_SEARCH).putExtra("query", q)) ||
            launch(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=" + Uri.encode(q))))

    private fun granted(p: String) = ctx.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun placeCall(number: String, dialOnly: Boolean): Boolean {
        val clean = number.filter { it.isDigit() || it == '+' }
        if (clean.isEmpty()) return false
        val uri = Uri.parse("tel:$clean")
        if (!dialOnly && granted(Manifest.permission.CALL_PHONE)) return launch(Intent(Intent.ACTION_CALL, uri))
        if (!dialOnly) askPermission?.invoke(Manifest.permission.CALL_PHONE)
        return launch(Intent(Intent.ACTION_DIAL, uri)) // user taps call
    }

    private fun findContact(name: String): String? {
        if (!granted(Manifest.permission.READ_CONTACTS)) {
            askPermission?.invoke(Manifest.permission.READ_CONTACTS)
            return null
        }
        ctx.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(ContactsContract.CommonDataKinds.Phone.NUMBER),
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?",
            arrayOf("%$name%"), null
        )?.use { c -> if (c.moveToFirst()) return c.getString(0) }
        return null
    }

    private fun whatsapp(number: String, text: String): Boolean {
        val n = number.filter { it.isDigit() }.let { if (it.length == 10) "91$it" else it }
        return launch(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/$n?text=" + Uri.encode(text))))
    }

    private fun volume(dir: String): Boolean {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val adj = when (dir) {
            "down" -> AudioManager.ADJUST_LOWER
            "mute" -> AudioManager.ADJUST_MUTE
            else -> AudioManager.ADJUST_RAISE
        }
        repeat(if (dir == "mute") 1 else 2) {
            am.adjustStreamVolume(AudioManager.STREAM_MUSIC, adj, AudioManager.FLAG_SHOW_UI)
        }
        return true
    }

    private fun torch(on: Boolean): Boolean {
        val cm = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val id = cm.cameraIdList.firstOrNull {
            cm.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: return false
        cm.setTorchMode(id, on)
        return true
    }
}
