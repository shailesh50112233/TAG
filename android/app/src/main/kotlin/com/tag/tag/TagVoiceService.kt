package com.tag.tag

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Hands-free mode. A microphone foreground service (with a persistent
 * notification, as Android requires) that keeps listening for the wake word
 * "Hey Tag" / "हे टैग", even when Tag is closed or the screen is locked.
 *
 *  1. Hears "Hey Tag, open YouTube and search Arijit Singh".
 *  2. If the phone is locked: optionally verifies the owner's voice
 *     pass-phrase, wakes the screen and opens Android's unlock prompt
 *     ([UnlockActivity]). Android requires the user's PIN / fingerprint /
 *     face for a secure lock screen; no app can skip that.
 *  3. Once unlocked, the rest of the sentence runs as a command, handled by
 *     the same Dart parser as the app, in a background Flutter engine.
 */
class TagVoiceService : Service() {

    companion object {
        @Volatile var running = false
        @Volatile var instance: TagVoiceService? = null
        private const val NOTIF_ID = 7
        private const val CHANNEL = "tag_hands_free"
        private const val ACTION_STOP = "com.tag.STOP"
        private val WAKE = Regex(
            "^.*?\\b(?:hey|hi|ok|okay)?\\s*(?:tag|taag)\\b[\\s,]*|^.*?(?:हे|ओके)?\\s*(?:टैग|टेग|टॅग)[\\s,]*",
            RegexOption.IGNORE_CASE)

        fun start(ctx: Context) {
            val i = Intent(ctx, TagVoiceService::class.java)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, TagVoiceService::class.java))
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var bg: MethodChannel? = null
    private var dartReady = false
    private var recognizer: SpeechRecognizer? = null
    private var onDevice = Build.VERSION.SDK_INT >= 33
    private var busy = false
    private var awaitingCommand = false
    private var pendingCommand: String? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
        instance = this
        goForeground()
        startEngine()
        listen()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE).edit()
                .putBoolean("flutter.handsFree", false).apply()
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        instance = null
        main.removeCallbacksAndMessages(null)
        recognizer?.destroy()
        recognizer = null
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    // ------------------------------------------------------------ foreground

    private fun goForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(
                CHANNEL, "Hands-free listening", NotificationManager.IMPORTANCE_LOW))
        }
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1,
            Intent(this, TagVoiceService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val n = b.setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Tag is listening")
            .setContentText("Say “Hey Tag, open YouTube” · “हे टैग, यूट्यूब खोलो”")
            .setOngoing(true)
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "Stop", stop).build())
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    // --------------------------------------------------------- Dart engine

    private fun startEngine() {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val e = FlutterEngine(applicationContext)
        MethodChannel(e.dartExecutor.binaryMessenger, "tag/device")
            .setMethodCallHandler(DeviceActions(applicationContext))
        val ch = MethodChannel(e.dartExecutor.binaryMessenger, "tag/background")
        ch.setMethodCallHandler { call, result ->
            if (call.method == "ready") dartReady = true
            result.success(null)
        }
        e.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "tagBackgroundMain"))
        engine = e
        bg = ch
    }

    /** Calls Dart and hands the reply to [done]; waits for the engine if it is still starting. */
    private fun askDart(method: String, arg: Any?, tries: Int = 0, done: (Any?) -> Unit) {
        val ch = bg
        if (ch == null || !dartReady) {
            if (tries > 40) return done(null)
            main.postDelayed({ askDart(method, arg, tries + 1, done) }, 150)
            return
        }
        ch.invokeMethod(method, arg, object : MethodChannel.Result {
            override fun success(r: Any?) = done(r)
            override fun error(c: String, m: String?, d: Any?) = done(null)
            override fun notImplemented() = done(null)
        })
    }

    private fun say(en: String, hi: String, then: () -> Unit = {}) =
        askDart("say", mapOf("en" to en, "hi" to hi)) { then() }

    // ------------------------------------------------------------ listening

    private fun hindi(): Boolean = try {
        getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE).getLong("flutter.lang", 0L) == 1L
    } catch (_: Exception) { false }

    private fun newRecognizer(): SpeechRecognizer =
        if (onDevice && Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(this))
            SpeechRecognizer.createOnDeviceSpeechRecognizer(this) // offline: faster, private
        else SpeechRecognizer.createSpeechRecognizer(this)

    private fun listen() {
        if (busy || !running) return
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            main.postDelayed({ listen() }, 10_000)
            return
        }
        val r = recognizer ?: newRecognizer().also { recognizer = it; it.setRecognitionListener(listener) }
        r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, if (hindi()) "hi-IN" else "en-IN")
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName))
    }

    private fun relisten(delayMs: Long = 250) {
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ listen() }, delayMs)
    }

    private val listener = object : RecognitionListener {
        override fun onResults(results: Bundle?) {
            val alts = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: arrayListOf()
            onHeard(alts)
        }

        override fun onError(error: Int) {
            when (error) {
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> stopSelf()
                12, 13 -> { // language not supported / unavailable on-device → use the online recogniser
                    onDevice = false
                    recognizer?.destroy(); recognizer = null
                    relisten(300)
                }
                SpeechRecognizer.ERROR_RECOGNIZER_BUSY, SpeechRecognizer.ERROR_CLIENT -> {
                    recognizer?.destroy(); recognizer = null
                    relisten(1200)
                }
                SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_SERVER -> relisten(3000)
                else -> relisten() // no match / silence: just keep listening
            }
        }

        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onPartialResults(partialResults: Bundle?) {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private fun onHeard(alts: List<String>) {
        if (alts.isEmpty()) return relisten()
        val command: String
        if (awaitingCommand) {
            awaitingCommand = false
            command = alts[0]
        } else {
            val hit = alts.firstNotNullOfOrNull { a -> WAKE.find(a)?.let { a.substring(it.range.last + 1) } }
                ?: return relisten() // not for Tag
            command = hit.trim()
        }
        process(command)
    }

    // ------------------------------------------------------------- actions

    private fun process(command: String) {
        busy = true
        recognizer?.cancel() // free the microphone for voice match / TTS
        val km = getSystemService(KeyguardManager::class.java)
        if (km.isKeyguardLocked) {
            askDart("needsVoiceMatch", null) { needs ->
                if (needs == true) {
                    askDart("verifyVoice", null) { ok -> if (ok == true) unlockThen(command) else finish() }
                } else unlockThen(command)
            }
        } else if (command.isBlank()) {
            say("Yes?", "हाँ, बोलिए?") { awaitingCommand = true; finish() }
        } else {
            run(command)
        }
    }

    private fun run(command: String) = askDart("command", command) { finish() }

    private fun unlockThen(command: String) {
        pendingCommand = command.ifBlank { null }
        val i = Intent(this, UnlockActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
        try {
            (TagAccessibilityService.instance ?: this).startActivity(i)
        } catch (_: Exception) {
            finish()
        }
    }

    /** Called by [UnlockActivity] once Android's unlock prompt finishes. */
    fun onUnlockResult(unlocked: Boolean) {
        val cmd = pendingCommand
        pendingCommand = null
        when {
            unlocked && cmd != null -> run(cmd)
            unlocked -> say("Unlocked. What should I do?", "फ़ोन खुल गया। क्या करूँ?") {
                awaitingCommand = true; finish()
            }
            else -> finish()
        }
    }

    private fun finish() {
        busy = false
        relisten(400)
    }
}
