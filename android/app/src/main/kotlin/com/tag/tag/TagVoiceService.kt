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
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import android.widget.Toast
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Auto mode. A microphone foreground service (with a persistent
 * notification, as Android requires) that keeps listening while Tag is closed
 * and other apps are open.
 *
 *  - “Hey swipe up”, “hey YouTube laga do”, “unlock my phone”.
 *  - If the phone is locked, Tag wakes the screen and opens Android's unlock
 *    (fingerprint / face / PIN; Android doesn't let any app skip it), then
 *    runs the rest of the command.
 *  - Silent and steady: [SpeechEngine] opens the microphone once. Tag answers
 *    with a short vibration and an on-screen message.
 *
 * Whether a sentence is meant for Tag is decided in Dart (listener_brain.dart).
 */
class TagVoiceService : Service(), SpeechEngine.Listener {

    companion object {
        @Volatile var running = false
        @Volatile var instance: TagVoiceService? = null
        private const val LOG = "TagVoice"
        private const val NOTIF_ID = 7
        private const val RESUME_ID = 8
        private const val CHANNEL = "tag_auto_mode"
        private const val CHANNEL_RESUME = "tag_auto_mode_resume"
        private const val ACTION_STOP = "com.tag.STOP"
        const val EXTRA_RESUME = "com.tag.RESUME_AUTO"

        fun prefs(ctx: Context) = ctx.getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        fun wanted(ctx: Context) = prefs(ctx).getBoolean("flutter.handsFree", false)

        /** Only from the app itself: Android gives the microphone to services started on screen. */
        fun start(ctx: Context) {
            val i = Intent(ctx, TagVoiceService::class.java)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        /** After a restart of the phone or of Tag: try, or else ask with a notification. */
        fun resumeIfWanted(ctx: Context) {
            if (running || !wanted(ctx)) return
            try { ctx.startService(Intent(ctx, TagVoiceService::class.java)) }
            catch (_: Exception) { askToResume(ctx) }
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, TagVoiceService::class.java))
        }

        private fun askToResume(ctx: Context) {
            val nm = ctx.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                nm.createNotificationChannel(NotificationChannel(
                    CHANNEL_RESUME, "Auto mode needs a tap", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    setSound(null, null)
                })
            }
            val open = PendingIntent.getActivity(ctx, 2, Intent(ctx, MainActivity::class.java)
                .putExtra(EXTRA_RESUME, true), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, CHANNEL_RESUME)
                else @Suppress("DEPRECATION") Notification.Builder(ctx)
            try {
                nm.notify(RESUME_ID, b.setSmallIcon(R.drawable.ic_stat_tag)
                    .setContentTitle("Tap to turn Auto mode back on")
                    .setContentText("Android stopped Tag. It needs one tap to use the microphone again.")
                    .setContentIntent(open).setAutoCancel(true).build())
            } catch (_: SecurityException) {}
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var bg: MethodChannel? = null
    private var ears: SpeechEngine? = null
    private var pendingCommand: String? = null
    private var armedUntil = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
        instance = this
        try {
            goForeground("Getting ready…")
        } catch (e: Exception) { // Android 14+: not allowed to use the microphone from here
            Log.w(LOG, "foreground refused: $e")
            askToResume(this)
            stopSelf()
            return
        }
        getSystemService(NotificationManager::class.java).cancel(RESUME_ID)
        startEngine()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            prefs(this).edit().putBoolean("flutter.handsFree", false).apply()
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        instance = null
        main.removeCallbacksAndMessages(null)
        ears?.stop()
        ears = null
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    // ------------------------------------------------------------ foreground

    private fun goForeground(text: String) {
        val n = notification(text)
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    private fun notification(text: String): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(
                CHANNEL, "Tag auto mode", NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            })
        }
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1,
            Intent(this, TagVoiceService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
            else @Suppress("DEPRECATION") Notification.Builder(this)
        return b.setSmallIcon(R.drawable.ic_stat_tag)
            .setContentTitle("Tag auto mode is on")
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "Stop", stop).build())
            .build()
    }

    private fun status(text: String) = main.post {
        if (running) getSystemService(NotificationManager::class.java).notify(NOTIF_ID, notification(text))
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
                "ready" -> startListening(call.arguments as Map<*, *>)
                "notice" -> notice(call.arguments as? String ?: "")
            }
            result.success(null)
        }
        e.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "tagBackgroundMain"))
        engine = e
        bg = ch
    }

    /** Dart is up and says which sentences to listen for. */
    @Suppress("UNCHECKED_CAST")
    private fun startListening(a: Map<*, *>) {
        if (ears != null || !running) return
        ears = SpeechEngine(applicationContext, SpeechEngine.Grammar(
            a["commands"] as Map<String, List<String>>, a["overMedia"] as Map<String, List<String>>), this)
            .also { it.start() }
    }

    /** Calls Dart; [done] is always called once, with null if there is no answer in time. */
    private fun askDart(method: String, arg: Any?, timeoutMs: Long, done: (Any?) -> Unit) {
        val ch = bg ?: return done(null)
        var answered = false
        val once = { r: Any? -> if (!answered) { answered = true; done(r) } }
        main.postDelayed({ once(null) }, timeoutMs)
        ch.invokeMethod(method, arg, object : MethodChannel.Result {
            override fun success(r: Any?) { once(r) }
            override fun error(c: String, m: String?, d: Any?) { Log.w(LOG, "$method: $c $m"); once(null) }
            override fun notImplemented() { once(null) }
        })
    }

    // ------------------------------------------------- silent feedback

    /** A small on-screen message instead of speech. */
    private fun notice(text: String) {
        if (text.isBlank()) return
        if (Log.isLoggable(LOG, Log.DEBUG)) Log.d(LOG, "notice: $text")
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

    // ------------------------------------------------------------ listening

    /** Something else in Tag needs the microphone; 0 gives it back early. */
    fun pauseListening(ms: Long) { ears?.pause(ms) }

    /** The next sentence is for Tag, without “hey” (accessibility button). */
    fun arm() {
        armedUntil = SystemClock.elapsedRealtime() + 7000
        buzz()
        notice("Listening…")
    }

    override fun onReady() {
        Log.i(LOG, "listening")
        status("Say “hey swipe up”, “hey YouTube laga do” or “unlock my phone”")
    }

    override fun onFailed(reason: String) {
        Log.e(LOG, "speech engine: $reason")
        status("Couldn’t start listening. Turn Auto mode off and on again.")
    }

    override fun onSentence(heard: List<Map<String, Any>>, speechSec: Double, clip: ShortArray) {
        main.post {
            if (!running) return@post
            val armed = SystemClock.elapsedRealtime() < armedUntil
            askDart("heard", mapOf("heard" to heard, "speech" to speechSec, "armed" to armed), 4000) { r ->
                val d = r as? Map<*, *> ?: return@askDart
                when (d["verdict"]) {
                    "wake" -> arm()
                    "dictate" -> dictate(clip, d["woke"] == true)
                    "command" -> act(d)
                }
            }
        }
    }

    override fun onOverMedia(heard: List<Map<String, Any>>) {
        // Nearly always nothing: don't bother Dart.
        if (heard.all { h -> (h["words"] as List<*>).none { val w = (it as Map<*, *>)["w"]; w == "hey" || w == "हे" } }) return
        main.post {
            if (!running) return@post
            askDart("overMedia", mapOf("heard" to heard), 2000) { r ->
                (r as? Map<*, *>)?.let { if (it["verdict"] == "command") act(it) }
            }
        }
    }

    /** A song or a name was asked for: write down the same recording word by word. */
    private fun dictate(clip: ShortArray, woke: Boolean) {
        if (woke) buzz()
        ears?.dictate(clip) { free ->
            main.post {
                if (!running) return@post
                askDart("dictated", mapOf("heard" to free, "woke" to woke), 4000) { r ->
                    val d = r as? Map<*, *>
                    if (d?.get("verdict") == "command") act(d)
                    else if (woke) notice("Didn’t catch that, please say it again")
                }
            }
        }
    }

    // ------------------------------------------------------------- actions

    private var busy = false

    /** Whatever happens to a command, Tag listens again after this long. */
    private val stuck = Runnable { Log.w(LOG, "command took too long"); finish() }

    private fun act(d: Map<*, *>) {
        if (busy) return
        val command = d["text"] as String
        val unlock = d["unlock"] == true
        val locked = getSystemService(KeyguardManager::class.java).isKeyguardLocked
        // Ordinary talk near a locked phone must not wake it up.
        if (locked && !unlock && d["woke"] != true) return
        Log.i(LOG, "command: $command")
        busy = true
        armedUntil = 0
        ears?.deaf = true // the microphone stays open, so its icon doesn't blink
        main.removeCallbacks(stuck)
        main.postDelayed(stuck, 45_000)
        buzz()
        when {
            unlock && !locked -> { notice("Phone is already unlocked"); finish() }
            locked && d["needsUnlock"] == true -> verifyThenUnlock(if (unlock) null else command)
            else -> run(command)
        }
    }

    private fun verifyThenUnlock(command: String?) = askDart("needsVoiceMatch", null, 3000) { needs ->
        if (needs != true) return@askDart unlockThen(command)
        buzz(60)
        askDart("verifyVoice", null, 12_000) { ok -> if (ok == true) unlockThen(command) else finish() }
    }

    private fun run(command: String) = askDart("command", command, 15_000) { finish() }

    private fun unlockThen(command: String?) {
        pendingCommand = command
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
        if (unlocked && cmd != null) main.postDelayed({ run(cmd) }, 300) else finish()
    }

    private fun finish() {
        main.removeCallbacks(stuck)
        main.postDelayed({ busy = false; ears?.deaf = false }, 500)
    }
}
