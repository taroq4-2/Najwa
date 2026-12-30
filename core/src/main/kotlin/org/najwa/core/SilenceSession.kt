package org.najwa.core

import java.util.UUID

enum class Ringer { SILENT, VIBRATE, NORMAL }
enum class SessionState { IDLE, PREPARED, APPLYING, ACTIVE, RESTORED, USER_OVERRIDE, RESTORE_FAILED, INTERRUPTED, PERMISSION_REVOKED }
data class Session(val id: String, val eventId: String, val original: Ringer, val applied: Ringer, val startedAt: Long, val deadline: Long, val state: SessionState, val detail: String = "")
/** A prayer whose adhan found the person's own Do Not Disturb on: it is silenced if that ends before the prayer does. */
data class Waiting(val eventId: String, val scheduledAt: Long, val minutes: Int) { val deadline get() = scheduledAt+minutes*60_000L }
data class SessionJournal(val session: Session? = null, val handled: List<String> = emptyList(), val waiting: Waiting? = null)
interface JournalStore { fun read(): SessionJournal; fun write(value: SessionJournal) }
interface RingerPort {
    fun capable(): Boolean; fun current(): Ringer; fun set(mode: Ringer)
    /** Do Not Disturb is on by someone else's hand: the person's own, or a schedule of theirs. Najwa neither adds to it nor ends it. */
    fun othersQuiet(): Boolean = false
    /** Undoes what [set] did. True once nothing of Najwa's is left on the phone, though another's quiet may still hold. */
    fun giveBack(original: Ringer): Boolean { set(original); return current() == original }
    /** The person took the sound into their own hands: what Najwa still holds is let go, and the sound itself is not touched. */
    fun letGo() {}
}
interface RestoreAlarm { fun schedule(id: String, deadline: Long); fun cancel() }

/** All ringer writes are owned here. Callers serialize access to one instance. */
class SilenceSessionManager(private val store: JournalStore, private val audio: RingerPort, private val alarm: RestoreAlarm, private val now: ()->Long) {
    private fun update(journal: SessionJournal, session: Session) { store.write(journal.copy(session=session)) }
    private fun released(journal: SessionJournal, session: Session): Session { update(journal,session); alarm.cancel(); runCatching {audio.letGo()}; return session }
    /** The phone vibrates by Najwa, and the person's own Do Not Disturb came over it: which of the two rules cannot be read until theirs ends. */
    private fun covered(s: Session) = s.applied == Ringer.VIBRATE && audio.othersQuiet()
    /** [wait]: a prayer's own silence, which is tried again if the person's Do Not Disturb ends before the prayer does. */
    @Synchronized fun start(eventId: String, scheduledAt: Long, durationMinutes: Int, mode: Ringer, wait: Boolean = false): Session? {
        require(durationMinutes in 1..MAX_SILENCE_MINUTES && mode != Ringer.NORMAL)
        var journal = store.read()
        val time = now()
        val deadline=scheduledAt+durationMinutes*60_000L
        if(eventId in journal.handled || time < scheduledAt || time >= deadline) return journal.session
        if(!audio.capable()) return journal.session
        var old = journal.session
        if(old?.state in listOf(SessionState.PREPARED,SessionState.APPLYING,SessionState.RESTORE_FAILED,SessionState.PERMISSION_REVOKED,SessionState.INTERRUPTED)) return old
        if(old?.state == SessionState.ACTIVE && old.deadline <= time) { restore(old.id); journal=store.read(); old=journal.session }
        if(old?.state in listOf(SessionState.RESTORE_FAILED,SessionState.PERMISSION_REVOKED,SessionState.INTERRUPTED)) return old
        val current=audio.current()
        if(old?.state == SessionState.ACTIVE && current != old.applied && !covered(old))
            return released(journal,old.copy(state=SessionState.USER_OVERRIDE,detail="external_mode_change"))
        // Changing preference during an active lease applies to the next session only.
        if(old?.state == SessionState.ACTIVE) {
            val extended=old.copy(deadline=maxOf(old.deadline,deadline))
            alarm.schedule(extended.id,extended.deadline)
            try { store.write(journal.copy(session=extended,handled=(journal.handled+eventId).takeLast(64))) }
            catch(e: Exception) {
                // A failed extension commit must not leave the old record with a later alarm.
                try { alarm.schedule(old.id,old.deadline) } catch(_: Exception) { restore(old.id,true) }
                throw e
            }
            return extended
        }
        if(audio.othersQuiet()) {
            // Silent already, by the person's own Do Not Disturb. It is left alone, and looked at again until the prayer ends.
            store.write(if(wait) journal.copy(waiting=Waiting(eventId,scheduledAt,durationMinutes)) else journal.copy(handled=(journal.handled+eventId).takeLast(64)))
            return old
        }
        if(journal.waiting?.eventId == eventId) journal=journal.copy(waiting=null)
        if(current == mode) { store.write(journal.copy(handled=(journal.handled+eventId).takeLast(64))); return old }
        val prepared=Session(UUID.randomUUID().toString(),eventId,current,mode,time,deadline,SessionState.PREPARED)
        journal=journal.copy(session=prepared,handled=(journal.handled+eventId).takeLast(64))
        store.write(journal) // Must succeed before any audio write.
        val applying=prepared.copy(state=SessionState.APPLYING)
        var attempted=false
        try {
            alarm.schedule(prepared.id,prepared.deadline) // Restoration must be scheduled before muting.
            if(!audio.capable() || audio.current()!=current) {
                return released(journal,prepared.copy(state=SessionState.USER_OVERRIDE,detail="changed_before_apply"))
            }
            update(journal,applying)
            attempted=true
            audio.set(mode)
            val applied=audio.current()==mode
            val result=prepared.copy(state=if(applied) SessionState.ACTIVE else SessionState.INTERRUPTED,detail=if(applied) "" else "mode_not_applied")
            update(journal,result)
            return result
        } catch(e: Exception) {
            if(attempted) {
                // Keep the scheduled recovery if an immediate rollback or journal write fails.
                return restore(prepared.id,true)
            }
            val result=prepared.copy(state=SessionState.INTERRUPTED,detail=e.javaClass.simpleName)
            update(journal,result)
            return result
        }
    }
    @Synchronized fun restore(id: String, manual: Boolean = false): Session? {
        val journal=store.read(); val s=journal.session ?: return null
        if(s.id != id || s.state in listOf(SessionState.RESTORED,SessionState.USER_OVERRIDE,SessionState.IDLE)) return s
        if(!manual && s.state !in listOf(SessionState.ACTIVE,SessionState.APPLYING,SessionState.RESTORE_FAILED,SessionState.PERMISSION_REVOKED)) return s
        if(!manual && now() < s.deadline) { alarm.schedule(s.id,s.deadline); return s }
        // Turning the ringer up now would end the person's Do Not Disturb with it: theirs first, then the sound.
        if(covered(s) && audio.capable()) { runCatching {alarm.schedule(s.id,now()+COVERED_RETRY_MS)}; return s }
        val result=try {
            when {
                audio.current()!=s.applied -> s.copy(state=SessionState.USER_OVERRIDE,detail="external_mode_change")
                !audio.capable() -> s.copy(state=SessionState.PERMISSION_REVOKED)
                else -> s.copy(state=if(audio.giveBack(s.original)) SessionState.RESTORED else SessionState.RESTORE_FAILED)
            }
        } catch(e: Exception) { s.copy(state=SessionState.RESTORE_FAILED,detail=e.javaClass.simpleName) }
        if(result.state==SessionState.USER_OVERRIDE) return released(journal,result)
        update(journal,result)
        if(result.state==SessionState.RESTORED) alarm.cancel()
        return result
    }
    /** So many minutes more for the silence that is on, up to [MAX_SILENCE_MINUTES] from now; nothing when none is. The ringer itself is not touched. */
    @Synchronized fun extend(minutes: Int): Session? {
        require(minutes in 1..MAX_SILENCE_MINUTES)
        val journal=store.read(); val s=journal.session ?: return null
        val time=now()
        if(s.state != SessionState.ACTIVE || s.deadline <= time || audio.current() != s.applied) return null
        return lengthen(journal,s,s.deadline+minutes*60_000L)
    }
    /** The prayer [event] was silenced for now ends later (its iqama was moved): the silence lasts to its end. It is never made shorter. */
    @Synchronized fun follow(event: String,until: Long): Session? {
        val journal=store.read(); val s=journal.session ?: return null
        if(s.eventId!=event && !s.eventId.startsWith("button:$event:") || s.state != SessionState.ACTIVE || s.deadline <= now() || audio.current() != s.applied) return null
        return lengthen(journal,s,until)
    }
    private fun lengthen(journal: SessionJournal,s: Session,until: Long): Session {
        val extended=s.copy(deadline=minOf(until,now()+MAX_SILENCE_MINUTES*60_000L))
        if(extended.deadline <= s.deadline) return s
        alarm.schedule(s.id,extended.deadline)
        try { update(journal,extended) } catch(e: Exception) {
            try { alarm.schedule(s.id,s.deadline) } catch(_: Exception) { restore(s.id,true) }
            throw e
        }
        return extended
    }
    @Synchronized fun reconcile(): Session? {
        val j=store.read()
        // Nothing is remembered, as after the app's data were cleared in the middle of a prayer: a silence of Najwa's that is still
        // on would have no one left to end it.
        val s=j.session ?: run {runCatching {audio.letGo()};return null}
        if(s.state == SessionState.PREPARED || s.state == SessionState.INTERRUPTED) {
            // A crash around the ringer write leaves ambiguous ownership only if
            // the requested mode is still observed. Never write audio here.
            if(audio.current()!=s.applied) {
                return released(j,s.copy(state=SessionState.USER_OVERRIDE,detail="interrupted_mode_released"))
            }
            if(s.state==SessionState.PREPARED) {
                val r=s.copy(state=SessionState.INTERRUPTED,detail="prepared_after_restart")
                update(j,r)
                return r
            }
            return s
        }
        if(s.state == SessionState.PERMISSION_REVOKED || s.state == SessionState.RESTORE_FAILED) {
            // Once permission returns, end the suspended lease rather than keeping
            // the phone muted indefinitely. restore checks ownership before writing
            // and also retires the lease without a write if the user changed mode.
            if(audio.current()!=s.applied || audio.capable()) return restore(s.id,manual=true)
            return s
        }
        // Over, yet stopped before the last step: nothing of Najwa's may outlive its silence.
        if(s.state !in listOf(SessionState.ACTIVE,SessionState.APPLYING)) { runCatching {audio.letGo()}; return s }
        // A wall-clock rollback makes the recorded deadline unreliable. Safely end
        // the owned lease now; INTERRUPTED would make its restore alarm a no-op.
        if(now() < s.startedAt) return restore(s.id,manual=true)
        if(audio.current()!=s.applied && !covered(s)) return released(j,s.copy(state=SessionState.USER_OVERRIDE))
        if(!audio.capable()) { val r=s.copy(state=SessionState.PERMISSION_REVOKED); update(j,r); return r }
        if(now() >= s.deadline) return restore(s.id)
        try { alarm.schedule(s.id,s.deadline) } catch(_: Exception) {
            // If we still own the sound but cannot ensure a future restoration, end the lease now.
            return restore(s.id,true)
        }
        return s
    }
    /**
     * The prayer that waits for the person's own Do Not Disturb to end: silenced if it has, or looked at again at the
     * time returned. [chosen] says whether the settings still ask for that prayer's silence.
     */
    @Synchronized fun recheck(mode: Ringer, chosen: (String)->Boolean): Long? {
        val journal=store.read(); val w=journal.waiting ?: return null
        val time=now()
        if(time < w.scheduledAt || time >= w.deadline || w.eventId in journal.handled || !chosen(w.eventId)) { store.write(journal.copy(waiting=null)); return null }
        if(!audio.othersQuiet()) start(w.eventId,w.scheduledAt,w.minutes,mode,true)
        // Schedules end on round minutes: just after the next one that is a multiple of five.
        return if(store.read().waiting == null) null else ((time-WAIT_SLACK_MS)/WAIT_STEP_MS+1)*WAIT_STEP_MS+WAIT_SLACK_MS
    }
    @Synchronized fun disable(): Session? { val s=store.read().session ?: return null; return restore(s.id,manual=true) }
    private companion object { const val WAIT_STEP_MS=5*60_000L; const val WAIT_SLACK_MS=5_000L; const val COVERED_RETRY_MS=10*60_000L }
}
