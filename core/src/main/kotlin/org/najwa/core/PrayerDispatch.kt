package org.najwa.core

import java.time.Instant

/** Shared by real scheduled broadcasts and the end-to-end scheduled test.
 * [silence]: minutes of silence from an adhan; the scheduled test promises its own length. */
class PrayerDispatch(private val sessions: SilenceSessionManager,private val silence: (PrayerEvent,Preferences)->Int={e,p->p.silenceFor(e)},private val notify: (ScheduledPrayer,Preferences)->Unit) {
    fun deliver(tasks: List<ScheduledPrayer>,p: Preferences,onFailure: (ScheduledPrayer,Exception)->Unit = {_,e->throw e}) {
        tasks.sortedBy {if(it.action==PrayerAction.SILENCE)1 else 0}.forEach {task->
            try {
                if(task.action==PrayerAction.SILENCE)sessions.start(task.event.id,task.event.time.toEpochMilli(),silence(task.event,p),p.mode,wait=true)
                else notify(task,p)
            } catch(e: Exception) {onFailure(task,e)}
        }
    }
}

/** Recover an interrupted plan and validate the incoming timestamp independently
 * of which future alarm was last registered. Stale broadcasts cannot run new settings. */
fun dispatchablePrayers(saved: List<ScheduledPrayer>,current: List<ScheduledPrayer>,now: Instant,p: Preferences,incomingAt: Long?=null,exact: Boolean=true): List<ScheduledPrayer> {
    val candidates=if(saved.isEmpty() && incomingAt!=null)current.filter {it.at.toEpochMilli()==incomingAt} else saved
    return duePrayers(candidates,current,now,if(exact)NOTIFICATION_GRACE_MS else INEXACT_GRACE_MS) {p.silenceFor(it)}
}
