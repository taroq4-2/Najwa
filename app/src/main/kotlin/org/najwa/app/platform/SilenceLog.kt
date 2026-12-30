package org.najwa.app.platform

import android.content.Context
import java.time.Instant

/** What the silence leaves behind, so Najwa only says what happened: when it was turned on, the last adhan it answered, and how the trial went. */
object SilenceLog {
    private fun store(context: Context)=context.getSharedPreferences("silence",Context.MODE_PRIVATE)
    /** Turned on, or changed: nothing before this is held against it. */
    fun since(context: Context): Instant = Instant.ofEpochMilli(store(context).getLong("since",0))
    fun begin(context: Context,now: Instant) {store(context).edit().putLong("since",now.toEpochMilli()).apply()}
    fun answered(context: Context): Instant? = store(context).getLong("answered",0).takeIf {it>0}?.let(Instant::ofEpochMilli)
    fun answer(context: Context,event: Instant) {store(context).edit().putLong("answered",event.toEpochMilli()).apply()}

    /** One minute of silence, half a minute from now. It says "it worked" only once the phone was read silent, and then read back as it was. */
    enum class Trial {NONE,WAITING,SILENT,WORKED,NOT_SILENT,NOT_BACK,LATE,ALREADY}
    data class TrialState(val state: Trial,val at: Instant)
    fun trial(context: Context,now: Instant): TrialState {
        val s=store(context);val at=Instant.ofEpochMilli(s.getLong("trialAt",0))
        val state=runCatching {Trial.valueOf(s.getString("trial",null) ?: "NONE")}.getOrDefault(Trial.NONE)
        // An alarm the phone never delivered is a failure too, and is said.
        return TrialState(when {
            state==Trial.WAITING && now>at.plusSeconds(90) -> Trial.LATE
            state==Trial.SILENT && now>at.plusSeconds(330) -> Trial.NOT_BACK
            else -> state
        },at)
    }
    fun trial(context: Context,state: Trial,at: Instant?=null) {store(context).edit().putString("trial",state.name).apply {if(at!=null)putLong("trialAt",at.toEpochMilli())}.apply()}
}
