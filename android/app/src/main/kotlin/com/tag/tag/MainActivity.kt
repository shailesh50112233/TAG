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
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter UI and the `tag/device` channel. Actions that need to act
 * on other apps (gestures, global navigation) are delegated to
 * [TagAccessibilityService]; everything else uses ordinary Android intents.
 */
class MainActivity : FlutterActivity() {

    companion object {
        /** Lets the accessibility service hand voice commands to Dart. */
        @Volatile var channel: MethodChannel? = null
        private const val REQ_PERMS = 41
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tag/device")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "isAccessibilityEnabled" -> result.success(isAccessibilityOn())
                    "openAccessibilitySettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "swipe" -> result.success(
                        TagAccessibilityService.instance?.swipe(call.argument<String>("direction") ?: "up") ?: false)
                    "tap" -> result.success(
                        TagAccessibilityService.instance?.tapCenter(call.argument<Boolean>("double") ?: false) ?: false)
                    "tapText" -> result.success(
                        TagAccessibilityService.instance?.tapText(call.argument<String>("text") ?: "") ?: false)
                    "globalAction" -> result.success(
                        TagAccessibilityService.instance?.global(call.argument<String>("action") ?: "") ?: false)
                    "openApp" -> result.success(openApp(call.argument<String>("target") ?: ""))
                    "youtube" -> result.success(youtube(call.argument<String>("query") ?: ""))
                    "webSearch" -> result.success(webSearch(call.argument<String>("query") ?: ""))
                    "call" -> result.success(placeCall(call.argument<String>("number") ?: ""))
                    "findContact" -> result.success(findContact(call.argument<String>("name") ?: ""))
                    "whatsapp" -> result.success(whatsapp(
                        call.argument<String>("number") ?: "", call.argument<String>("text") ?: ""))
                    "volume" -> result.success(volume(call.argument<String>("direction") ?: "up"))
                    "torch" -> result.success(torch(call.argument<Boolean>("on") ?: true))
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("TAG_ERROR", e.message, null)
            }
        }
    }

    override fun onDestroy() {
        channel = null
        super.onDestroy()
    }

    // ------------------------------------------------------------------ helpers

    private fun isAccessibilityOn(): Boolean {
        val expected = ComponentName(this, TagAccessibilityService::class.java).flattenToString()
        val enabled = Settings.Secure.getString(contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        val splitter = TextUtils.SimpleStringSplitter(':').apply { setString(enabled) }
        return splitter.any { it.equals(expected, ignoreCase = true) } &&
            TagAccessibilityService.instance != null
    }

    private fun launch(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (_: ActivityNotFoundException) { false }

    private fun openApp(target: String): Boolean {
        if (target.startsWith("android.")) return launch(Intent(target)) // camera, settings…
        packageManager.getLaunchIntentForPackage(target)?.let { return launch(it) }
        // Unknown spoken name: match against installed launcher labels.
        val name = target.lowercase().trim()
        if (name.isEmpty()) return false
        val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val match = packageManager.queryIntentActivities(main, 0).firstOrNull {
            it.loadLabel(packageManager).toString().lowercase().contains(name)
        } ?: return false
        return launch(packageManager.getLaunchIntentForPackage(match.activityInfo.packageName) ?: return false)
    }

    private fun youtube(q: String): Boolean {
        val app = Intent(Intent.ACTION_SEARCH).setPackage("com.google.android.youtube").putExtra("query", q)
        return launch(app) || launch(Intent(Intent.ACTION_VIEW,
            Uri.parse("https://www.youtube.com/results?search_query=" + Uri.encode(q))))
    }

    private fun webSearch(q: String): Boolean =
        launch(Intent(Intent.ACTION_WEB_SEARCH).putExtra("query", q)) ||
            launch(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=" + Uri.encode(q))))

    private fun granted(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun placeCall(number: String): Boolean {
        val clean = number.filter { it.isDigit() || it == '+' }
        if (clean.isEmpty()) return false
        val uri = Uri.parse("tel:$clean")
        if (granted(Manifest.permission.CALL_PHONE)) return launch(Intent(Intent.ACTION_CALL, uri))
        requestPermissions(arrayOf(Manifest.permission.CALL_PHONE), REQ_PERMS)
        return launch(Intent(Intent.ACTION_DIAL, uri)) // user taps call this once
    }

    private fun findContact(name: String): String? {
        if (!granted(Manifest.permission.READ_CONTACTS)) {
            requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), REQ_PERMS)
            return null
        }
        contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(ContactsContract.CommonDataKinds.Phone.NUMBER),
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?",
            arrayOf("%$name%"), null
        )?.use { c -> if (c.moveToFirst()) return c.getString(0) }
        return null
    }

    private fun whatsapp(number: String, text: String): Boolean {
        val n = number.filter { it.isDigit() }.let { if (it.length == 10) "91$it" else it }
        return launch(Intent(Intent.ACTION_VIEW,
            Uri.parse("https://wa.me/$n?text=" + Uri.encode(text))))
    }

    private fun volume(dir: String): Boolean {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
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
        val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val id = cm.cameraIdList.firstOrNull {
            cm.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: return false
        cm.setTorchMode(id, on)
        return true
    }
}
