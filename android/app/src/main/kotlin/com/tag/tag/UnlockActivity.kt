package com.tag.tag

import android.app.Activity
import android.app.KeyguardManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager

/**
 * Invisible activity that turns the screen on over the lock screen and asks
 * Android to dismiss the keyguard. With no secure lock (swipe), the phone
 * unlocks straight away; with a PIN, pattern, fingerprint or face lock,
 * Android shows its own prompt — apps cannot bypass it.
 */
class UnlockActivity : Activity() {

    private var reported = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD)
        }
        val km = getSystemService(KeyguardManager::class.java)
        if (!km.isKeyguardLocked) return done(true)
        if (Build.VERSION.SDK_INT >= 26) {
            km.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = done(true)
                override fun onDismissCancelled() = done(false)
                override fun onDismissError() = done(false)
            })
        } else {
            window.decorView.postDelayed({ done(!km.isKeyguardLocked) }, 4000)
        }
    }

    private fun done(ok: Boolean) {
        if (reported) return
        reported = true
        TagVoiceService.instance?.onUnlockResult(ok)
        finish()
    }

    override fun onDestroy() {
        if (!reported) TagVoiceService.instance?.onUnlockResult(false)
        reported = true
        super.onDestroy()
    }
}
