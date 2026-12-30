package org.najwa.app.platform

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import org.najwa.core.TouchStrength

/**
 * What the finger feels with every count: a short pulse, and a longer one when the count is complete.
 * Android takes a short pulse with no stated purpose for the click of a key, and drops it on every phone whose touch
 * vibration is off, or when the count came from a widget while Najwa is closed; only the long one was ever felt there.
 * The count has a switch of its own in Najwa, so its pulse says what it is and does not hang on that setting.
 */
object CountTouch {
    fun felt(context: Context,done: Boolean) {
        val strength=(context.applicationContext as? org.najwa.app.NajwaApplication)?.runtime?.preferences?.touch ?: TouchStrength.MEDIUM
        felt(context,done,strength)
    }
    fun felt(context: Context,done: Boolean,strength: TouchStrength) {
        val effect=when(strength) {
            TouchStrength.LIGHT->if(done) VibrationEffect.createWaveform(longArrayOf(0,40,70,80),intArrayOf(0,110,0,110),-1) else VibrationEffect.createOneShot(16,95)
            TouchStrength.MEDIUM->if(done) VibrationEffect.createWaveform(longArrayOf(0,60,70,140),-1) else VibrationEffect.createOneShot(28,170)
            TouchStrength.STRONG->if(done) VibrationEffect.createWaveform(longArrayOf(0,90,70,220),intArrayOf(0,255,0,255),-1) else VibrationEffect.createOneShot(50,255)
        }
        runCatching {
            val vibrator=context.getSystemService(Vibrator::class.java) ?: return
            if(Build.VERSION.SDK_INT>=33)vibrator.vibrate(effect,VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            else @Suppress("DEPRECATION") vibrator.vibrate(effect,AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
        }
    }
}
