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
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.widget.Toast
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Auto mode. A microphone foreground service (with a persistent
 * notification, as Android requires) that keeps listening, even when Tag is
 * closed or the screen is locked, the way Siri or Gemini do.
 *
 *  - "Open Instagram", "open YouTube and search Arijit Singh song",
 *    "unlock my phone": no wake word needed (it can be required in Settings).
 *  - If the phone is locked, Tag wakes the screen and opens Android's unlock
 *    (fingerprint / face / PIN; Android doesn't let any app skip it), then
 *    runs the rest of the command.
 *  - Silent: Android's recogniser beep is muted, and Tag answers with a short
 *    vibration and an on-screen message, never with sound.
 */
class TagVoiceService : Service() {

    companion object {
        @Volatile var running = false
        @Volatile var instance: TagVoiceService? = null
        private const val NOTIF_ID = 7
        private const val CHANNEL = "tag_auto_mode"
        private const val ACTION_STOP = "com.tag.STOP"
        /** "Hey Tag" and the ways recognisers commonly mishear it. */
        private val WAKE = Regex(
            "^.*?\\b(?:hey|hi|ok|okay)\\s*(?:tag|taag|tak|take|tech|tug|tagg)\\b[\\s,]*" +
                "|^\\s*(?:tag|taag)\\b[\\s,]*" +
                "|^.*?(?:हे|ओके)\\s*(?:टैग|टेग|टॅग|टेक|टाग)[\\s,]*",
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
    private lateinit var audio: AudioManager

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
        instance = this
        audio = getSystemService(AudioManager::class.java)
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
        restoreSound()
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
                CHANNEL, "Tag auto mode", NotificationManager.IMPORTANCE_MIN).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            })
        }
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1,
            Intent(this, TagVoiceService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val n = b.setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Tag auto mode is on")
            .setContentText("Say “open YouTube and play Arijit Singh” or “unlock my phone”")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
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
            when (call.method) {
                "ready" -> dartReady = true
                "notice" -> notice(call.arguments as? String ?: "")
            }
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

    // ------------------------------------------------- silent feedback

    /** A small on-screen message instead of speech. */
    private fun notice(text: String) {
        if (text.isBlank()) return
        main.post { Toast.makeText(applicationContext, "Tag: $text", Toast.LENGTH_SHORT).show() }
    }

    private fun buzz(ms: Long = 35) {
        try {
            val v = if (Build.VERSION.SDK_INT >= 31)
                getSystemService(VibratorManager::class.java).defaultVibrator
            else @Suppress("DEPRECATION") getSystemService(Vibrator::class.java)
            if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
            else @Suppress("DEPRECATION") v.vibrate(ms)
        } catch (_: Exception) {}
    }

    // ------------------------------------------------- no recogniser beep

    // Android's speech recogniser plays a short tone every time it starts and
    // stops listening; restarting it all the time made the phone "bell"
    // every few seconds. Tag mutes the streams that tone uses while it is
    // only waiting for a command, and gives the sound back the moment music
    // or a video starts, or when Auto mode stops.
    private var musicMuted = false
    private var systemMuted = false

    private fun setMute(stream: Int, mute: Boolean) {
        try {
            audio.adjustStreamVolume(stream,
                if (mute) AudioManager.ADJUST_MUTE else AudioManager.ADJUST_UNMUTE, 0)
        } catch (_: Exception) {} // e.g. Do Not Disturb forbids changing a stream
    }

    private val unmuteSystem = Runnable {
        if (systemMuted) {
            setMute(AudioManager.STREAM_SYSTEM, false)
            setMute(AudioManager.STREAM_NOTIFICATION, false)
            systemMuted = false
        }
    }

    /** Something started playing (YouTube, Spotify…): give it its sound back. */
    private val musicWatch: Runnable = object : Runnable {
        override fun run() {
            if (!musicMuted) return
            if (audio.isMusicActive) { setMute(AudioManager.STREAM_MUSIC, false); musicMuted = false }
            else main.postDelayed(this, 800)
        }
    }

    private fun muteBeep() {
        if (!systemMuted) {
            setMute(AudioManager.STREAM_SYSTEM, true)
            setMute(AudioManager.STREAM_NOTIFICATION, true)
            systemMuted = true
        }
        if (audio.isMusicActive) {
            if (musicMuted) { setMute(AudioManager.STREAM_MUSIC, false); musicMuted = false }
        } else if (!musicMuted) {
            setMute(AudioManager.STREAM_MUSIC, true)
            musicMuted = true
            main.postDelayed(musicWatch, 800)
        }
        // Notifications must still be heard: only keep them muted around the tone.
        main.removeCallbacks(unmuteSystem)
        main.postDelayed(unmuteSystem, 1500)
    }

    private fun restoreSound() {
        main.removeCallbacks(musicWatch)
        if (musicMuted) { setMute(AudioManager.STREAM_MUSIC, false); musicMuted = false }
        main.removeCallbacks(unmuteSystem)
        unmuteSystem.run()
    }

    // ------------------------------------------------------------ listening

    private fun prefs() = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)

    private fun hindi(): Boolean = try { prefs().getLong("flutter.lang", 0L) == 1L } catch (_: Exception) { false }

    private fun newRecognizer(): SpeechRecognizer =
        if (onDevice && Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(this))
            SpeechRecognizer.createOnDeviceSpeechRecognizer(this) // offline: faster, private
        else SpeechRecognizer.createSpeechRecognizer(this)

    private val relistenRunnable = Runnable { listen() }

    private fun listen() {
        if (busy || !running) return
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            main.postDelayed(relistenRunnable, 10_000)
            return
        }
        muteBeep()
        val r = recognizer ?: newRecognizer().also { recognizer = it; it.setRecognitionListener(listener) }
        r.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, if (hindi()) "hi-IN" else "en-IN")
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 1500L)
            .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName))
    }

    private fun relisten(delayMs: Long = 250) {
        main.removeCallbacks(relistenRunnable)
        main.postDelayed(relistenRunnable, delayMs)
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
        if (awaitingCommand) {
            awaitingCommand = false
            return classifyThen(alts[0], woke = true)
        }
        // "Hey Tag, …" (or a mishearing of it) in any alternative?
        val afterWake = alts.firstNotNullOfOrNull { a -> WAKE.find(a)?.let { a.substring(it.range.last + 1).trim() } }
        if (afterWake != null) {
            if (afterWake.isBlank()) {
                buzz(); notice("Listening…")
                awaitingCommand = true
                return relisten(150)
            }
            return classifyThen(afterWake, woke = true)
        }
        classifyThen(alts[0], woke = false)
    }

    /** Dart decides whether the sentence is a command: 'unlock', 'command' or 'none'. */
    private fun classifyThen(text: String, woke: Boolean) {
        busy = true
        askDart("classify", mapOf("text" to text, "woke" to woke)) { kind ->
            when (kind) {
                "unlock", "command" -> process(text, kind == "unlock")
                else -> { busy = false; relisten() } // ordinary talk, not for Tag
            }
        }
    }

    // ------------------------------------------------------------- actions

    private fun process(command: String, unlockOnly: Boolean) {
        busy = true
        recognizer?.cancel() // free the microphone
        restoreSound()        // the command may start music or a video
        buzz()
        val km = getSystemService(KeyguardManager::class.java)
        if (km.isKeyguardLocked) {
            askDart("needsVoiceMatch", null) { needs ->
                if (needs == true) {
                    buzz(60)
                    askDart("verifyVoice", null) { ok ->
                        if (ok == true) unlockThen(command, unlockOnly) else finish()
                    }
                } else unlockThen(command, unlockOnly)
            }
        } else if (unlockOnly) {
            notice("Phone is already unlocked")
            finish()
        } else {
            run(command)
        }
    }

    private fun run(command: String) = askDart("command", command) { finish() }

    private fun unlockThen(command: String, unlockOnly: Boolean) {
        pendingCommand = if (unlockOnly) null else command.ifBlank { null }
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
            else -> finish()
        }
    }

    private fun finish() {
        busy = false
        relisten(400)
    }
}
