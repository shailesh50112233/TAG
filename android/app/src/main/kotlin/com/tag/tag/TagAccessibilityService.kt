package com.tag.tag

import android.accessibilityservice.AccessibilityButtonController
import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast

/**
 * Performs gestures and global actions inside whatever app is on screen
 * (Instagram, YouTube…). It never reads or stores screen content on its own:
 * it acts only when Tag gives it a command, and [tapText] looks for a label
 * only when the user asked to tap it.
 *
 * Pressing the system accessibility button starts a voice command while the
 * user stays inside the other app; the recognised text is sent to Dart.
 */
class TagAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile var instance: TagAccessibilityService? = null
    }

    private val main = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var buttonCallback: AccessibilityButtonController.AccessibilityButtonCallback? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val cb = object : AccessibilityButtonController.AccessibilityButtonCallback() {
                override fun onClicked(controller: AccessibilityButtonController) = listenOnce()
            }
            accessibilityButtonController.registerAccessibilityButtonCallback(cb)
            buttonCallback = cb
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            buttonCallback?.let { accessibilityButtonController.unregisterAccessibilityButtonCallback(it) }
        }
        recognizer?.destroy()
        instance = null
        super.onDestroy()
    }

    // ------------------------------------------------------------- gestures

    private fun screen(): Rect {
        val m = resources.displayMetrics
        return Rect(0, 0, m.widthPixels, m.heightPixels)
    }

    private fun dispatch(path: Path, durationMs: Long, startMs: Long = 0, extra: Path? = null): Boolean {
        val b = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, startMs, durationMs))
        extra?.let { b.addStroke(GestureDescription.StrokeDescription(it, 120, durationMs)) }
        return dispatchGesture(b.build(), null, null)
    }

    fun swipe(direction: String): Boolean {
        val s = screen()
        val cx = s.width() / 2f
        val cy = s.height() / 2f
        val p = Path()
        when (direction) {
            "up" -> { p.moveTo(cx, s.height() * 0.78f); p.lineTo(cx, s.height() * 0.22f) }
            "down" -> { p.moveTo(cx, s.height() * 0.22f); p.lineTo(cx, s.height() * 0.78f) }
            "left" -> { p.moveTo(s.width() * 0.85f, cy); p.lineTo(s.width() * 0.15f, cy) }
            "right" -> { p.moveTo(s.width() * 0.15f, cy); p.lineTo(s.width() * 0.85f, cy) }
            else -> return false
        }
        return dispatch(p, 280)
    }

    fun tapCenter(double: Boolean): Boolean {
        val s = screen()
        val p = Path().apply { moveTo(s.width() / 2f, s.height() / 2f) }
        return if (double) dispatch(p, 40, 0, Path(p)) else dispatch(p, 40)
    }

    fun tapText(text: String): Boolean {
        val root = rootInActiveWindow ?: return false
        val node = root.findAccessibilityNodeInfosByText(text).firstOrNull() ?: return false
        var n: AccessibilityNodeInfo? = node
        while (n != null) {
            if (n.isClickable) return n.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            n = n.parent
        }
        val r = Rect().also { node.getBoundsInScreen(it) }
        return dispatch(Path().apply { moveTo(r.exactCenterX(), r.exactCenterY()) }, 40)
    }

    fun global(action: String): Boolean {
        val a = when (action) {
            "back" -> GLOBAL_ACTION_BACK
            "home" -> GLOBAL_ACTION_HOME
            "recents" -> GLOBAL_ACTION_RECENTS
            "notifications" -> GLOBAL_ACTION_NOTIFICATIONS
            "screenshot" -> if (Build.VERSION.SDK_INT >= 28) GLOBAL_ACTION_TAKE_SCREENSHOT else return false
            "lockScreen" -> if (Build.VERSION.SDK_INT >= 28) GLOBAL_ACTION_LOCK_SCREEN else return false
            else -> return false
        }
        return performGlobalAction(a)
    }

    // -------------------------------------------------- in-app voice capture

    private fun listenOnce() = main.post {
        val channel = MainActivity.channel
        if (channel == null) {
            Toast.makeText(this, "Open Tag once, then try again", Toast.LENGTH_SHORT).show()
            return@post
        }
        if (!SpeechRecognizer.isRecognitionAvailable(this)) return@post
        recognizer?.destroy()
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val hindi = try { prefs.getLong("flutter.lang", 0L) == 1L } catch (_: Exception) { false }
        val r = SpeechRecognizer.createSpeechRecognizer(this)
        recognizer = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                if (!text.isNullOrBlank()) {
                    Toast.makeText(this@TagAccessibilityService, "Tag: $text", Toast.LENGTH_SHORT).show()
                    MainActivity.channel?.invokeMethod("backgroundCommand", text)
                }
            }
            override fun onError(error: Int) {
                Toast.makeText(this@TagAccessibilityService, "Tag didn't catch that", Toast.LENGTH_SHORT).show()
            }
            override fun onReadyForSpeech(params: Bundle?) {
                Toast.makeText(this@TagAccessibilityService, "Tag is listening…", Toast.LENGTH_SHORT).show()
            }
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partialResults: Bundle?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, if (hindi) "hi-IN" else "en-IN"))
    }
}
