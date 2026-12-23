package com.tag.tag

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Hosts the Flutter UI and the `tag/device` channel. */
class MainActivity : FlutterActivity() {

    companion object {
        /** Lets the accessibility button hand voice commands to the app's Dart side. */
        @Volatile var channel: MethodChannel? = null
        private const val REQ_PERMS = 41
        private const val REQ_HANDS_FREE = 42
    }

    private var pendingHandsFree: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tag/device")
        channel = ch
        val actions = DeviceActions(this).apply {
            askPermission = { p -> requestPermissions(arrayOf(p), REQ_PERMS) }
        }
        ch.setMethodCallHandler { call, result ->
            if (call.method == "startHandsFree") startHandsFree(result)
            else actions.onMethodCall(call, result)
        }
    }

    /** Asks for microphone (+ notifications on Android 13+), then starts the service. */
    private fun startHandsFree(result: MethodChannel.Result) {
        val needed = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= 33) needed += Manifest.permission.POST_NOTIFICATIONS
        val missing = needed.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) {
            TagVoiceService.start(this)
            result.success(true)
        } else {
            pendingHandsFree?.success(false) // never leave an earlier request hanging
            pendingHandsFree = result
            requestPermissions(missing.toTypedArray(), REQ_HANDS_FREE)
        }
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, perms, grants)
        if (code != REQ_HANDS_FREE) return
        val r = pendingHandsFree ?: return
        pendingHandsFree = null
        val micOk = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        if (micOk) TagVoiceService.start(this)
        r.success(micOk)
    }

    override fun onDestroy() {
        channel = null
        super.onDestroy()
    }
}
