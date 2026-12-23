package com.tag.tag

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.os.Build
import android.os.SystemClock
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * Tag's own ears: the microphone is opened once and stays open, and speech is
 * recognised inside Tag, offline (Vosk). Nothing is recorded to storage or
 * sent anywhere.
 *
 * Android's SpeechRecognizer can't do this: it only listens for a few
 * seconds, then has to be started again, with a beep and a blinking
 * microphone icon each time.
 *
 * Two ways of listening:
 *  - Quiet: wait for a sentence, then check it against Tag's commands.
 *  - A video or song is playing: there is no silence to wait for, so the last
 *    [WINDOW_MS] are checked a few times per second for “hey …”.
 */
class SpeechEngine(private val ctx: Context, private val grammar: Grammar, private val out: Listener) {

    /** The sentences to listen for, per language ("en", "hi"). */
    class Grammar(val commands: Map<String, List<String>>, val overMedia: Map<String, List<String>>)

    interface Listener {
        fun onReady()
        fun onFailed(reason: String)
        /** One spoken sentence. [clip] can be given to [dictate]. */
        fun onSentence(heard: List<Map<String, Any>>, speechSec: Double, clip: ShortArray)
        /** What was said during the last moments of a playing video. */
        fun onOverMedia(heard: List<Map<String, Any>>)
    }

    companion object {
        private const val TAG = "TagEngine"
        private const val RATE = 16000
        private const val CHUNK = RATE / 20          // 50 ms
        private const val PRE_ROLL = 7               // chunks kept from before speech starts
        private const val END_SILENCE = 11           // 550 ms of quiet ends a sentence
        private const val MAX_CHUNKS = 180           // 9 s: longer than any command
        private const val WINDOW_MS = 2000
        private const val WINDOW_EVERY = 8           // chunks between two checks over media
        /** Change when the bundled models change, so they are unpacked again. */
        private const val MODEL_VERSION = "1"
    }

    @Volatile private var alive = true
    /** While set, the microphone is released for someone else (a call, Tag's own recorder). */
    @Volatile private var pausedUntil = 0L
    /** While set, the microphone stays open but what it hears is ignored. */
    @Volatile var deaf = false
        set(v) { field = v; if (!v) flush = true }
    @Volatile private var flush = false

    private class Ear(val lang: String) {
        val work = Executors.newSingleThreadExecutor()
        var model: Model? = null
        var commands: Recognizer? = null
        var overMedia: Recognizer? = null
    }

    private val ears = listOf(Ear("en"), Ear("hi"))
    private val audio = ctx.getSystemService(AudioManager::class.java)
    private val boss = Executors.newSingleThreadExecutor()
    private val micThread = Thread({ run() }, "tag-mic")

    fun start() = micThread.start()

    fun stop() {
        alive = false
        micThread.interrupt()
        boss.shutdown()
        // Close the native objects on the threads that use them, after their last job.
        Thread {
            try { micThread.join(3000) } catch (_: InterruptedException) {}
            ears.forEach { e ->
                e.work.execute {
                    e.commands?.close(); e.overMedia?.close(); e.model?.close()
                    given.clear(); e.commands = null; e.overMedia = null; e.model = null
                }
                e.work.shutdown()
            }
        }.start()
    }

    fun pause(ms: Long) { pausedUntil = if (ms <= 0) 0 else SystemClock.elapsedRealtime() + ms }

    // -------------------------------------------------------------- models

    private fun load() {
        val root = File(ctx.filesDir, "speech")
        val marker = File(root, "version")
        if (!marker.exists() || marker.readText() != MODEL_VERSION) {
            root.deleteRecursively()
            ears.forEach { unpack("models/${it.lang}", File(root, it.lang)) }
            marker.writeText(MODEL_VERSION)
        }
        ears.map { e ->
            e.work.submit {
                val m = Model(File(root, e.lang).path)
                e.model = m
                e.commands = recognizer(m, grammar.commands.getValue(e.lang))
                e.overMedia = recognizer(m, grammar.overMedia.getValue(e.lang))
            }
        }.forEach { it.get() }
    }

    private fun recognizer(m: Model, phrases: List<String>) =
        Recognizer(m, RATE.toFloat(), JSONArray(phrases).toString()).apply { setWords(true) }

    private fun unpack(asset: String, to: File) {
        val children = ctx.assets.list(asset) ?: emptyArray()
        if (children.isEmpty()) {
            to.parentFile?.mkdirs()
            ctx.assets.open(asset).use { i -> to.outputStream().use { i.copyTo(it, 1 shl 16) } }
        } else children.forEach { unpack("$asset/$it", File(to, it)) }
    }

    // ---------------------------------------------------------- microphone

    @SuppressLint("MissingPermission") // checked before the service starts
    private fun openMic(): AudioRecord? {
        val size = maxOf(
            AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT),
            RATE * 2) // one second
        // VOICE_COMMUNICATION removes the phone's own sound (the reel that is
        // playing) from what the microphone hears.
        for (source in intArrayOf(MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                MediaRecorder.AudioSource.VOICE_RECOGNITION, MediaRecorder.AudioSource.MIC)) {
            val r = try {
                val b = AudioRecord.Builder().setAudioSource(source).setBufferSizeInBytes(size)
                    .setAudioFormat(AudioFormat.Builder().setSampleRate(RATE)
                        .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                // Never take the microphone away from another app that is recording.
                if (Build.VERSION.SDK_INT >= 30) b.setPrivacySensitive(false)
                b.build()
            } catch (e: Exception) { Log.w(TAG, "source $source: $e"); null } ?: continue
            if (r.state == AudioRecord.STATE_INITIALIZED) {
                try {
                    r.startRecording()
                    if (r.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                        if (AcousticEchoCanceler.isAvailable()) {
                            AcousticEchoCanceler.create(r.audioSessionId)?.enabled = true
                        }
                        Log.i(TAG, "microphone open, source $source")
                        return r
                    }
                } catch (e: Exception) { Log.w(TAG, "source $source: $e") }
            }
            r.release()
        }
        return null
    }

    private fun micWanted(): Boolean {
        if (SystemClock.elapsedRealtime() < pausedUntil) return false
        return when (audio.mode) { // on a call: stay out of it
            AudioManager.MODE_IN_CALL, AudioManager.MODE_IN_COMMUNICATION, AudioManager.MODE_RINGTONE -> false
            else -> true
        }
    }

    private fun run() {
        try { load() } catch (e: Throwable) {
            Log.e(TAG, "models", e)
            if (alive) out.onFailed(e.toString())
            return
        }
        if (!alive) return
        out.onReady()
        var mic: AudioRecord? = null
        val chunk = ShortArray(CHUNK)
        val listen = Listening()
        var sinceCheck = 0
        try {
            while (alive) {
                if (++sinceCheck >= 10 || mic == null) { // twice a second
                    sinceCheck = 0
                    listen.media = audio.isMusicActive || testing("media") != null
                    if (!micWanted()) {
                        mic?.let { it.stop(); it.release() }
                        mic = null
                        listen.reset()
                        Thread.sleep(400)
                        continue
                    }
                }
                val m = mic ?: openMic()?.also { mic = it }
                if (m == null) { Thread.sleep(2500); continue }
                val n = m.read(chunk, 0, CHUNK)
                if (n < 0) { m.release(); mic = null; Thread.sleep(500); continue }
                if (flush) { flush = false; listen.reset() }
                testSound(chunk, n)
                if (!deaf && n > 0) listen.take(chunk.copyOf(n))
            }
        } catch (_: InterruptedException) {
        } catch (e: Throwable) {
            Log.e(TAG, "listening", e)
            if (alive) out.onFailed(e.toString())
        } finally {
            try { mic?.stop() } catch (_: Exception) {}
            mic?.release()
        }
    }

    /** Finds sentences in the stream of sound. */
    private inner class Listening {
        var media = false
        private val recent = ArrayDeque<ShortArray>()
        private val levels = ArrayDeque<Double>()
        private val sentence = ArrayList<ShortArray>()
        private var speaking = false
        private var loud = 0
        private var quiet = 0
        private var tooLong = false
        private var floor = -60.0
        private var sinceWindow = 0
        @Volatile private var checking = false
        private var peak = -120.0
        private var seen = 0

        fun reset() {
            recent.clear(); levels.clear(); sentence.clear()
            speaking = false; tooLong = false; loud = 0; quiet = 0; sinceWindow = 0
        }

        fun take(c: ShortArray) {
            val db = level(c)
            // The background level follows quieter sound quickly, louder sound slowly.
            floor = if (db < floor) floor * 0.7 + db * 0.3 else minOf(floor + 0.06, db, -25.0)
            peak = maxOf(peak, db)
            if (++seen % 40 == 0) { // every 2 s
                debug { "level peak=%.0f floor=%.0f media=%b speaking=%b".format(peak, floor, media, speaking) }
                peak = -120.0
            }
            val keep = if (media) WINDOW_MS / 50 else PRE_ROLL
            recent.addLast(c); levels.addLast(db)
            while (recent.size > keep) { recent.removeFirst(); levels.removeFirst() }
            if (media) overMedia() else inQuiet(c, db > maxOf(floor + 9, -58.0))
        }

        private fun inQuiet(c: ShortArray, voice: Boolean) {
            if (!speaking) {
                loud = if (voice) loud + 1 else 0
                if (loud >= 2) {
                    speaking = true; quiet = 0; tooLong = false
                    sentence.clear(); sentence.addAll(recent)
                }
                return
            }
            if (!tooLong) sentence.add(c)
            quiet = if (voice) 0 else quiet + 1
            if (sentence.size > MAX_CHUNKS) { tooLong = true; sentence.clear() }
            if (quiet < END_SILENCE) return
            speaking = false; loud = 0
            if (tooLong) return // a conversation, not a command
            val clip = join(sentence)
            // From the first to the last loud moment. Measured against the
            // sentence itself: faint noise around a short command isn't speech.
            val loudness = sentence.map { level(it) }
            val least = loudness.max() - 25
            val speech = (loudness.indexOfLast { it > least } - loudness.indexOfFirst { it > least } + 1) * 0.05
            sentence.clear()
            if (speech < 0.2) return
            submit {
                val heard = hear(clip, false)
                debug { "sentence %.1fs: %s".format(speech, heard) }
                out.onSentence(heard, speech, clip)
            }
        }

        private fun overMedia() {
            speaking = false
            if (++sinceWindow < WINDOW_EVERY || recent.size < WINDOW_MS / 50 || checking) return
            sinceWindow = 0
            // Something must have been louder than the background lately.
            if (levels.max() < maxOf(floor + 6, -55.0)) return
            val clip = join(recent)
            checking = true
            submit { try { out.onOverMedia(hear(clip, true)) } finally { checking = false } }
        }

        private fun level(c: ShortArray): Double {
            var s = 0.0
            for (v in c) s += v.toDouble() * v
            return 20 * log10(sqrt(s / c.size) / 32768 + 1e-6)
        }

        private fun join(parts: Collection<ShortArray>): ShortArray {
            val all = ShortArray(parts.sumOf { it.size })
            var at = 0
            for (p in parts) { p.copyInto(all, at); at += p.size }
            return all
        }
    }

    // Test runs only (tool/emulator_check.sh): the emulator has no microphone,
    // so recordings are put in Tag's private folder, which only root can do.
    private var testClip: ShortArray? = null
    private var testAt = 0
    private var testWait = 0

    private fun testing(name: String): File? =
        if (Log.isLoggable(TAG, Log.DEBUG)) File(ctx.filesDir, "test-$name").takeIf { it.exists() } else null

    private fun testSound(chunk: ShortArray, n: Int) {
        if (testClip == null) {
            if (++testWait % 10 != 0) return
            val f = testing("mic.pcm") ?: return
            val b = java.nio.ByteBuffer.wrap(f.readBytes()).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            testClip = ShortArray(b.remaining()).also { b.get(it) }
            testAt = 0
            f.delete()
        }
        val clip = testClip ?: return
        for (i in 0 until n) chunk[i] = if (testAt < clip.size) clip[testAt++] else 0
        if (testAt >= clip.size) testClip = null
    }

    /** Test runs only: silent unless `setprop log.tag.TagEngine DEBUG` was set over USB. */
    private inline fun debug(text: () -> String) { if (Log.isLoggable(TAG, Log.DEBUG)) Log.d(TAG, text()) }

    private fun submit(job: () -> Unit) {
        try {
            boss.execute { try { if (alive) job() } catch (e: Throwable) { Log.w(TAG, "decode", e) } }
        } catch (_: java.util.concurrent.RejectedExecutionException) {}
    }

    // --------------------------------------------------------- recognition

    /** Both languages at once; ~0.1–0.3 s for a short command. */
    private fun hear(clip: ShortArray, media: Boolean) = both { e ->
        decode((if (media) e.overMedia else e.commands)!!, clip)
    }

    /** Free transcription (for song and people's names); slower. [done] runs on a worker thread. */
    fun dictate(clip: ShortArray, done: (List<Map<String, Any>>) -> Unit) = submit {
        val free = both { e -> Recognizer(e.model!!, RATE.toFloat()).use {
            it.setWords(true)
            try { decode(it, clip) } finally { given.remove(it) }
        } }
        debug { "written down: $free" }
        done(free)
    }

    private fun both(f: (Ear) -> List<Map<String, Any>>): List<Map<String, Any>> =
        ears.map { e -> e to e.work.submit(Callable { f(e) }) }
            .map { (e, r) -> mapOf("lang" to e.lang, "words" to r.get()) }

    /** Seconds each recognizer has been given so far; touched only by its own worker. */
    private val given = java.util.concurrent.ConcurrentHashMap<Recognizer, Double>()

    private fun decode(r: Recognizer, clip: ShortArray): List<Map<String, Any>> {
        r.reset()
        r.acceptWaveForm(clip, clip.size)
        val words = JSONObject(r.finalResult).optJSONArray("result")
        // Word times count on from one clip to the next; make them relative to this one.
        val length = clip.size / RATE.toDouble()
        val before = given[r] ?: 0.0
        given[r] = before + length
        if (words == null || words.length() == 0) return emptyList()
        val last = words.getJSONObject(words.length() - 1).getDouble("end")
        val base = if (last > length + 0.1) before else 0.0
        return (0 until words.length()).map {
            val w = words.getJSONObject(it)
            mapOf("w" to w.getString("word"), "c" to w.getDouble("conf"),
                "s" to w.getDouble("start") - base, "e" to w.getDouble("end") - base)
        }
    }
}
