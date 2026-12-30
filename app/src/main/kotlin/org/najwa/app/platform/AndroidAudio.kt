package org.najwa.app.platform

import android.app.AutomaticZenRule
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.service.notification.Condition
import android.service.notification.ZenPolicy
import android.util.Log
import org.najwa.app.QuietRuleActivity
import org.najwa.app.R
import org.najwa.core.Ringer
import org.najwa.core.RingerPort

/**
 * The phone's ringer. The silence is a Do Not Disturb rule of Najwa's own, so that a Do Not Disturb of the person's, or a
 * schedule of theirs, neither ends with it nor is taken for it. On Android 8 and 9 such a rule is held by [QuietService].
 * Where a phone does not take the rule, the ringer itself is turned down, as it always was.
 */
class AndroidAudio(private val context: Context): RingerPort {
    private val audio=context.getSystemService(AudioManager::class.java)
    private val notifications=context.getSystemService(NotificationManager::class.java)
    val policyAccess get() = runCatching {notifications?.isNotificationPolicyAccessGranted == true}.getOrDefault(false)
    val fixed get() = runCatching {audio?.isVolumeFixed != false}.getOrDefault(true)
    override fun capable() = policyAccess && !fixed
    override fun current() = when(audio.ringerMode) { AudioManager.RINGER_MODE_SILENT->Ringer.SILENT; AudioManager.RINGER_MODE_VIBRATE->Ringer.VIBRATE; else->Ringer.NORMAL }
    private val quiet get()=runCatching {notifications.currentInterruptionFilter.let {it!=NotificationManager.INTERRUPTION_FILTER_ALL && it!=NotificationManager.INTERRUPTION_FILTER_UNKNOWN}}.getOrDefault(false)
    override fun othersQuiet() = quiet && rules().isEmpty()
    override fun set(mode: Ringer) {
        check(capable()) { "ringer_access_unavailable" }
        if(mode==Ringer.SILENT && ownSilence())return
        audio.ringerMode=when(mode) { Ringer.SILENT->AudioManager.RINGER_MODE_SILENT; Ringer.VIBRATE->AudioManager.RINGER_MODE_VIBRATE; Ringer.NORMAL->AudioManager.RINGER_MODE_NORMAL }
    }
    override fun giveBack(original: Ringer): Boolean {
        check(capable()) { "ringer_access_unavailable" }
        val own=rules().isNotEmpty()
        if(own) {
            letGo()
            check(rules().isEmpty()) {"rule_kept"}
            // With Najwa's rule gone, any quiet that remains is someone else's, and stays.
            if(settled {current()==original} || quiet)return true
        }
        set(original)
        return settled {current()==original}
    }
    override fun letGo() {rules().forEach {id->runCatching {notifications.removeAutomaticZenRule(id)}}}

    // ── The rule ──
    private fun rules(): Set<String> = runCatching {
        notifications.automaticZenRules.filterValues {it.conditionId==CONDITION}.keys
    }.getOrDefault(emptySet())
    /** True once the phone is silent by the rule. If it is not, nothing of the rule is left behind. */
    private fun ownSilence(): Boolean {
        val done=runCatching {
            letGo()
            if(Build.VERSION.SDK_INT<29) {olderRule();return@runCatching settled {current()==Ringer.SILENT}}
            // Alarms and what the person plays are heard, as in the phone's silent mode; no caller rings through, whoever they are.
            // The ringer under it is left as it was: a rule that turned it down could leave it down when another quiet follows.
            val policy=ZenPolicy.Builder().disallowAllSounds().allowAlarms(true).allowMedia(true).build()
            val id=notifications.addAutomaticZenRule(AutomaticZenRule(BeforeUnlock.strings(context).getString(R.string.silence_rule_name_23),null,
                ComponentName(context,QuietRuleActivity::class.java),CONDITION,policy,NotificationManager.INTERRUPTION_FILTER_PRIORITY,true))
            notifications.setAutomaticZenRuleState(id,Condition(CONDITION,"",Condition.STATE_TRUE))
            settled {current()==Ringer.SILENT}
        }.onFailure {Log.w("Najwa","rule",it)}.getOrDefault(false)
        if(!done)letGo()
        if(Build.VERSION.SDK_INT<29)own(context).edit().putBoolean(OWN,done).apply()
        return done
    }
    /** Before Android 10 a rule has no policy of its own: "alarms only" is the one that lets no caller through, whoever the phone's owner favours. */
    @Suppress("DEPRECATION") private fun olderRule() {
        notifications.addAutomaticZenRule(AutomaticZenRule(BeforeUnlock.strings(context).getString(R.string.silence_rule_name_23),
            ComponentName(context,QuietService::class.java),CONDITION,NotificationManager.INTERRUPTION_FILTER_ALARMS,true))
    }
    /** Android applies a rule a moment after it is asked to. */
    private fun settled(done: ()->Boolean): Boolean {
        val until=SystemClock.elapsedRealtime()+SETTLE_MS
        while(!done()) {if(SystemClock.elapsedRealtime()>=until)return false;SystemClock.sleep(40)}
        return true
    }
    companion object {
        internal val CONDITION: Uri=Uri.parse("condition://org.najwa/silence")
        private const val SETTLE_MS=2_000L
        private const val OWN="own"
        private fun own(context: Context)=context.createDeviceProtectedStorageContext().getSharedPreferences("quiet",Context.MODE_PRIVATE)
        /** Whether the silence stands apart from the person's own quiet on this phone: false once an older phone refused the rule. */
        fun apart(context: Context)=Build.VERSION.SDK_INT>=29 || own(context).getBoolean(OWN,true)
    }
}
