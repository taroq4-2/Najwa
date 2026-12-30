package org.najwa.app

import android.app.Application
import android.content.Context
import android.util.Log
import org.json.JSONObject
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.Instant
import java.util.concurrent.Executors
import kotlinx.coroutines.asCoroutineDispatcher

internal val prayerExecutor = Executors.newSingleThreadExecutor()
internal val prayerDispatcher = prayerExecutor.asCoroutineDispatcher()

/** Minutes used by the quick-settings tile and the "Silence now" shortcut. */
const val MANUAL_SILENCE_MINUTES = 30

class NajwaApplication: Application() {
    /** Reads the settings and the records, which stay shut until the phone is first unlocked: nothing asks for it before that. */
    val runtime: NajwaRuntime get()=held ?: synchronized(this) {held ?: NajwaRuntime(this).also {held=it}}
    @Volatile private var held: NajwaRuntime?=null
    override fun onCreate() { super.onCreate(); if(BeforeUnlock.unlocked(this)) {runtime;runCatching {org.najwa.app.platform.Counts.arabicDigits(this)}} }
    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        SystemLanguage.forget()
        if(BeforeUnlock.unlocked(this))prayerExecutor.execute { PrayerWidget.updateAll(this) }
    }
}
class NajwaRuntime(private val context: Context,private val clock: ()->Instant = Instant::now) {
    private val preferencesStore=PreferencesStore(context)
    private val diagnostic=JsonFile(context,"last-dispatch.json")
    val journal=AndroidJournal(context)
    val audio=AndroidAudio(context)
    val alarms=AndroidAlarms(context)
    val notifications=PrayerNotifications(context,clock)
    val calculator=PrayerCalculator()
    val sessions=SilenceSessionManager(journal,audio,alarms,{clock().toEpochMilli()})
    val mosques=MosqueStore(context)
    val prayerLog=PrayerLogStore(context)
    /** Messages are resolved in the app language when they are raised. */
    private fun text(id: Int,vararg args: Any): String = context.prayerLanguage().getString(id,*args)
    @Volatile var error: String?=null; private set
    private var preferencesAvailable=true
    /** The settings file was damaged and put aside: said until the person saves settings again. */
    private var preferencesDamaged=false
    @Volatile var preferences=runCatching { preferencesStore.read() }.getOrElse {
        Log.w(TAG,"preferences",it);preferencesAvailable=false;error=text(R.string.rt_read_settings);Preferences()
    }; private set
    init {
        preferencesDamaged=preferencesStore.damaged
        if(preferencesDamaged)error=text(R.string.rt_settings_damaged)
        else if(preferencesAvailable)runCatching {preferencesStore.begin()}.onFailure {Log.w(TAG,"begin",it)}
    }
    /** The automatic silence rests on a day of excuse, for whoever chose so. */
    private fun silenceRests(now: Instant)=preferences.silenceRestsExcused && preferences.prayerLog &&
        runCatching {prayerLog.read().excusedNow(WorshipDay.of(now,preferences,calculator))}.getOrDefault(false)
    @Volatile var nextScheduled: ScheduledPrayer?=null;private set
    @Volatile var nextNotification: ScheduledPrayer?=null;private set
    @Volatile var notice: String?=null;private set
    @Volatile private var dispatchText=runCatching {diagnostic.read()?.optString("text")?.takeIf {it.isNotBlank()}}.getOrNull()
    fun lastDispatch(): String? = dispatchText
    fun session(): Session? = try {journal.read().session} catch(e: Exception) {Log.w(TAG,"journal",e);error=text(R.string.rt_ringer_state);null}
    fun displayedSession(): Session? = journal.cachedSnapshot()?.session
    /** Technical details go to the log; people see one plain sentence per failure. */
    private fun attempt(label: Int,block: ()->Unit): Boolean = try {block();true} catch(e: Exception) {
        Log.w(TAG,context.resources.getResourceEntryName(label),e)
        error=listOfNotNull(error,text(label)).distinct().joinToString("\n");false
    }
    private fun begin(): Boolean {
        error=if(preferencesDamaged) text(R.string.rt_settings_damaged) else null
        // A notice describes the last action only (e.g. "silenced until 8:43"); it must not outlive it.
        notice=null
        if(!preferencesAvailable) return attempt(R.string.rt_read_settings) {preferences=preferencesStore.read();preferencesAvailable=true}
        return true
    }
    @Synchronized fun update(requested: Preferences) {
        if(!begin())return
        val p=requested.normalized()
        val hideDetails=preferences.lockDetails && !p.lockDetails;val veil=!preferences.hideDetails && p.hideDetails
        val disabled=preferences.autoSilent && !p.autoSilent
        val before=preferences
        if(!attempt(R.string.rt_save_settings) {preferencesStore.write(p)})return
        if(preferencesDamaged) {preferencesDamaged=false;error=null}
        preferences=p
        // What the silence is judged by begins again whenever it is changed.
        if(p.autoSilent && (!before.autoSilent || before.enabled!=p.enabled || before.silencePausedUntil!=p.silencePausedUntil || before.city!=p.city || before.method!=p.method || before.offsets!=p.offsets))SilenceLog.begin(context,clock())
        if(veil)attempt(R.string.rt_hide_alerts) {notifications.hideWritten(p,Instant.now())} else if(hideDetails)attempt(R.string.rt_hide_alerts) {notifications.hidePreviouslyPublicAlerts()}
        PrayerWidget.updateAll(context)
        if(disabled)attempt(R.string.rt_restore_ringer) {sessions.disable()}
        else if(before.iqamaMinutes!=p.iqamaMinutes || before.iqamaClock!=p.iqamaClock || before.silenceMinutes!=p.silenceMinutes || before.fridaySilenceMinutes!=p.fridaySilenceMinutes)attempt(R.string.rt_schedule) {
            // An iqama moved while the phone is silent for its prayer: the silence lasts to the prayer's new end.
            val now=clock()
            calculator.around(now,p).flatMap {it.events}.lastOrNull {it.prayer.isPrayer && it.time<=now}?.let {e->sessions.follow(e.id,e.time.plusSeconds(p.silenceFor(e)*60L).toEpochMilli())}
        }
        attempt(R.string.rt_schedule) {reschedule()}
    }
    /** Backup: the settings, plus the khatma, records, logs and mosques ([WorshipBackup]), as the JSON text to save. */
    fun exportSettings(): String =
        org.json.JSONObject(preferencesStore.export(preferences)).put("data",WorshipBackup.export(context)).toString(2)
    /** A file from the iPhone in Android's words, any other as it is; null when it cannot be one of Najwa's. */
    fun readable(raw: String): String? = runCatching {
        val j=org.json.JSONObject(raw)
        if(org.najwa.app.platform.IphoneBackup.isOne(j)) org.najwa.app.platform.IphoneBackup.toAndroid(context,j,preferences).toString() else raw
    }// The kind of the failure only: its message may hold the person's own words.
        .onFailure {Log.w(TAG,"readable "+it.javaClass.simpleName)}.getOrNull()
    /** Before 1.13 the city left behind on a journey had a place of its own. */
    private fun settleHome()=runCatching {
        val old=org.najwa.app.platform.TravelHome.read(context) ?: return@runCatching
        if(preferences.homeCity==null && old!=preferences.city)update(preferences.copy(homeCity=old))
        org.najwa.app.platform.TravelHome.clear(context)
    }
    /** Restores a backup made by [exportSettings]; false when the file is not a Najwa backup. Older files hold settings only. */
    fun importSettings(raw: String): Boolean {
        val text=readable(raw) ?: return false
        val restored=runCatching {preferencesStore.import(text,preferences)}.getOrElse {Log.w(TAG,"import "+it.javaClass.simpleName);return false}
        val data=runCatching {org.json.JSONObject(text).optJSONObject("data")}.getOrNull()
        // A copy of what is here now, put back if writing the file's data fails part-way.
        val before=runCatching {WorshipBackup.export(context)}.getOrNull()
        if(data!=null && !WorshipBackup.restore(context,data)) {
            before?.let {WorshipBackup.restore(context,it)}
            return false
        }
        // A copy from elsewhere never opens the lock screen: details hidden here stay hidden.
        val wanted=restored.copy(showLockScreenDetails=restored.showLockScreenDetails && preferences.showLockScreenDetails,hideDetails=restored.hideDetails || preferences.hideDetails).normalized()
        update(wanted)
        // Settings that could not be kept leave the records as they were, too.
        if(preferences!=wanted) {before?.takeIf {data!=null}?.let {WorshipBackup.restore(context,it)};return false}
        settleHome()
        return true
    }
    @Synchronized fun reconcile(refreshAlarms: Boolean=false) {
        val available=begin()
        // Opened by hand, not by a boot, an update or a change of the clock, which move the plan themselves.
        if(!refreshAlarms && alarms.exactAccess)runCatching {MakerLaunch.review(context,alarms.saved().filter {!it.flexible}.map {it.at.toEpochMilli()},clock().toEpochMilli())}
        attempt(R.string.rt_review_ringer) {sessions.reconcile()}
        runCatching {settleTrial()}
        if(available)settleHome()
        if(available)attempt(R.string.rt_schedule) {reschedule(refreshAlarms=refreshAlarms)}
    }
    @Synchronized fun restore() {
        begin()
        attempt(R.string.rt_restore_ringer) {session()?.let {sessions.restore(it.id,true)}}
        if(preferencesAvailable)attempt(R.string.rt_schedule) {reschedule()}
    }
    fun canSilenceNow(): Boolean = audio.capable() && alarms.exactAccess
    /** What is known of the phone's silence now; read, never guessed. */
    fun silence(): SilenceState {
        val active=activeSilence()?.takeIf {runCatching {audio.current()==it.applied}.getOrDefault(true)}
        return SilenceState(active?.let {Instant.ofEpochMilli(it.deadline)},preferences.autoSilent && preferences.enabled.isNotEmpty() && canSilenceNow(),SilenceLog.answered(context),silenceRests(clock()))
    }
    /** The last chosen adhan at which the phone should have gone silent and did not. */
    fun silenceMissed(): PrayerEvent? = if(silenceRests(clock())) null else missedSilence(clock(),preferences,SilenceLog.since(context),SilenceLog.answered(context),calculator)
    /** Ten minutes more for the silence that is on. */
    @Synchronized fun extendSilence(minutes: Int=10): Session? {
        if(!begin())return null
        var result: Session?=null
        attempt(R.string.rt_manual_failed) {result=sessions.extend(minutes);result?.let {notice=text(R.string.rt_manual_started,displayTimeFor(Instant.ofEpochMilli(it.deadline)))}}
        PrayerWidget.updateAll(context)
        return result
    }
    /** "Silence" in the adhan's own alert: until that prayer's quiet time ends. */
    @Synchronized fun silencePrayer(event: PrayerEvent): Session? {
        if(!begin())return null
        if(!canSilenceNow()) {error=text(R.string.rt_manual_unavailable);return null}
        val now=clock()
        val end=event.time.plusSeconds(preferences.silenceFor(event)*60L)
        val minutes=((java.time.Duration.between(now,end).seconds+59)/60).toInt()
        if(minutes<1)return null
        var result: Session?=null
        attempt(R.string.rt_manual_failed) {result=sessions.start("button:${event.id}:${now.toEpochMilli()}",now.toEpochMilli(),minutes.coerceAtMost(MAX_SILENCE_MINUTES),preferences.mode)}
        PrayerWidget.updateAll(context)
        return result?.takeIf {it.state==SessionState.ACTIVE}
    }
    /** The trial of the silence page: silent for a minute, half a minute from now, by the same alarm the adhan uses. */
    @Synchronized fun silenceTrial(): Boolean {
        if(!begin())return false
        if(!canSilenceNow()) {error=text(R.string.rt_manual_unavailable);return false}
        // A silence that is on is never cut short by a trial.
        if(activeSilence()!=null) {SilenceLog.trial(context,SilenceLog.Trial.ALREADY,clock());return false}
        return attempt(R.string.rt_trial_schedule) {
            val at=clock().plusSeconds(30)
            alarms.scheduleQuickTrial(at.toEpochMilli())
            SilenceLog.trial(context,SilenceLog.Trial.WAITING,at)
        }
    }
    private fun quickTrial(at: Long) {
        val now=clock()
        val waiting=SilenceLog.trial(context,now)
        if(waiting.at.toEpochMilli()!=at || waiting.state !in setOf(SilenceLog.Trial.WAITING,SilenceLog.Trial.LATE))return
        if(audio.current()==preferences.mode || audio.othersQuiet()) {SilenceLog.trial(context,SilenceLog.Trial.ALREADY);return}
        val s=sessions.start("trial:$at",now.toEpochMilli(),1,preferences.mode)
        // Read back from the phone, not assumed.
        SilenceLog.trial(context,if(s?.state==SessionState.ACTIVE && audio.current()==preferences.mode) SilenceLog.Trial.SILENT else SilenceLog.Trial.NOT_SILENT)
    }
    /** After every return of the sound: a trial has worked only if the phone is as it was before it. */
    private fun settleTrial() {
        val t=SilenceLog.trial(context,clock());if(t.state!=SilenceLog.Trial.SILENT && t.state!=SilenceLog.Trial.NOT_BACK)return
        val s=session() ?: return
        if(!s.eventId.startsWith("trial:"))return
        when(s.state) {
            SessionState.RESTORED -> SilenceLog.trial(context,if(audio.current()==s.original || audio.othersQuiet()) SilenceLog.Trial.WORKED else SilenceLog.Trial.NOT_BACK)
            SessionState.RESTORE_FAILED,SessionState.PERMISSION_REVOKED -> SilenceLog.trial(context,SilenceLog.Trial.NOT_BACK)
            // The person changed the mode by hand in the middle: nothing is claimed.
            SessionState.USER_OVERRIDE -> SilenceLog.trial(context,SilenceLog.Trial.NONE)
            else -> {}
        }
    }
    /** An active ringer session the person can end now (prayer or manual). */
    fun activeSilence(): Session? = runCatching {journal.read().session}.getOrNull()
        ?.takeIf {it.state==SessionState.ACTIVE && it.deadline>clock().toEpochMilli()}
    /** "Silence now" from the tile, shortcut or app: mutes for [minutes] and schedules the ringer's return. */
    @Synchronized fun manualSilence(minutes: Int=MANUAL_SILENCE_MINUTES): Session? {
        if(!begin())return null
        if(!canSilenceNow()) {error=text(R.string.rt_manual_unavailable);return null}
        var result: Session?=null
        attempt(R.string.rt_manual_failed) {
            val now=clock().toEpochMilli()
            result=sessions.start("manual:$now",now,minutes,preferences.mode)
            result?.takeIf {it.state==SessionState.ACTIVE}?.let {
                notice=text(R.string.rt_manual_started,displayTimeFor(Instant.ofEpochMilli(it.deadline)))
            }
        }
        PrayerWidget.updateAll(context)
        return result?.takeIf {it.state==SessionState.ACTIVE}
    }
    private fun displayTimeFor(at: Instant)=context.prayerLanguage().prayerTime(at,preferences)
    @Synchronized fun trial() {
        if(!begin())return
        attempt(R.string.rt_trial_start) {
            check(audio.capable() && alarms.exactAccess)
            val now=clock().toEpochMilli()
            sessions.start("trial:$now",now,1,preferences.mode)
            notice=text(R.string.rt_trial_started_23)
        }
    }
    @Synchronized fun scheduledTrial() {
        if(!begin())return
        val now=clock()
        attempt(R.string.rt_trial_schedule) {
            if(!audio.capable() || !alarms.exactAccess ||
                !notifications.enabled(PrayerNotifications.ADHAN) || !notifications.enabled(PrayerNotifications.IQAMA)) {
                error=text(R.string.trial_permissions_required)
                return@attempt
            }
            val active=session()
            if(error!=null)return@attempt
            val ongoingSession=active!=null && active.state !in setOf(SessionState.IDLE,SessionState.RESTORED,SessionState.USER_OVERRIDE)
            val ongoingTrial=alarms.trialEvent()?.time?.plusSeconds(300)?.isAfter(now)==true
            val prayerDueSoon=nextScheduled?.at?.let {it<=now.plusSeconds(330)}==true
            if(ongoingSession || ongoingTrial || prayerDueSoon) {
                error=text(R.string.trial_existing_schedule)
                return@attempt
            }
            notifications.cancelTest()
            alarms.scheduleTrial(now.plusSeconds(30).toEpochMilli())
            notice=text(R.string.trial_scheduled_23)
        }
    }
    /** Posts a sample adhan/iqama notification. The caller shows a localized result. */
    @Synchronized fun testNotification(adhan: Boolean): Boolean {
        if(!begin())return false
        val channel=if(adhan)PrayerNotifications.ADHAN else PrayerNotifications.IQAMA
        if(!notifications.enabled(channel))return false
        var delivered=false
        attempt(R.string.rt_test_notification) {
            val now=clock()
            // A card that is already there would be drawn again without its sound, and a second try would seem broken.
            notifications.cancelTest()
            delivered=notifications.show(ScheduledPrayer(PrayerEvent(Prayer.DHUHR,now),if(adhan)PrayerAction.ADHAN else PrayerAction.IQAMA,now),preferences,true)==NotificationDelivery.POSTED
        }
        return delivered
    }
    private fun record(tasks: List<ScheduledPrayer>,now: Instant,delivery: Map<String,String>) {
        if(tasks.isEmpty())return
        val strings=context.prayerLanguage()
        val text=tasks.joinToString(" · ") { task ->
            val prayer=strings.prayerName(task.event.prayer)
            val label=when(task.action) {
                PrayerAction.ADHAN->strings.getString(R.string.diag_adhan,prayer)
                PrayerAction.IQAMA->strings.getString(R.string.diag_iqama,prayer)
                PrayerAction.PRE_ADHAN->strings.getString(R.string.diag_pre_adhan,prayer)
                PrayerAction.SILENCE->strings.getString(R.string.diag_silence)
                PrayerAction.FRIDAY->strings.getString(R.string.diag_friday)
                PrayerAction.LIVE->strings.getString(R.string.diag_live,prayer)
                PrayerAction.REMINDER,PrayerAction.RENEW->strings.getString(R.string.diag_reminder)
            }
            val result=delivery[task.id] ?: strings.getString(when(session()?.state) {
                SessionState.ACTIVE->R.string.diag_active
                SessionState.RESTORED->R.string.diag_restored
                SessionState.USER_OVERRIDE->R.string.diag_override
                SessionState.PERMISSION_REVOKED->R.string.diag_revoked
                SessionState.RESTORE_FAILED,SessionState.INTERRUPTED,SessionState.PREPARED,SessionState.APPLYING->R.string.diag_review
                else->R.string.diag_no_session
            })
            "$label: $result"
        }
        val line=strings.getString(R.string.diag_line,text,strings.prayerTime(tasks.first().at,preferences),strings.prayerTime(now,preferences))
        dispatchText=line
        diagnostic.write(JSONObject().put("text",line))
    }
    private fun dispatch(tasks: List<ScheduledPrayer>,p: Preferences,test: Boolean=false) {
        val delivery=mutableMapOf<String,String>()
        PrayerDispatch(sessions,{e,prefs->if(test) TRIAL_SILENCE_MINUTES else prefs.silenceFor(e)}) {task,prefs->
            delivery[task.id]=text(when(notifications.show(task,prefs,test)) {
                NotificationDelivery.POSTED->R.string.diag_posted
                NotificationDelivery.POSTED_HISTORY_UNAVAILABLE->R.string.diag_posted_no_history
                NotificationDelivery.BLOCKED->R.string.diag_blocked
                NotificationDelivery.ALREADY_POSTED->R.string.diag_already
            })
        }.deliver(tasks,p) {task,e->
            Log.w(TAG,"dispatch ${task.id}",e)
            error=text(R.string.rt_dispatch_prayer,context.prayerLanguage().prayerName(task.event.prayer))
            delivery[task.id]=text(R.string.diag_failed)
        }
        // An adhan is answered when its silence was taken up: by going silent, by lengthening a silence, or by finding the phone silent already.
        if(!test)tasks.filter {it.action==PrayerAction.SILENCE}.maxByOrNull {it.event.time}?.let {task->
            if(runCatching {journal.read().let {task.event.id in it.handled || it.waiting?.eventId==task.event.id}}.getOrDefault(false))SilenceLog.answer(context,task.event.time)
        }
        record(tasks,clock(),delivery)
        if(p.broadcastEvents && !test)tasks.forEach {runCatching {broadcastPrayerEvent(context,it)}}
        if(tasks.isNotEmpty())PrayerWidget.updateAll(context)
    }
    /** The real alarms follow the settings, the city and the record of prayers. */
    /** The one clock of the app: what an alarm or a button asks the time of. */
    fun now(): Instant = clock()
    fun syncAlarms() {runCatching {org.najwa.app.platform.PrayerAlarms.sync(context,preferences,clock(),calculator,log(),alarms.exactAccess)}.onFailure {Log.w(TAG,"alarms",it)}}
    private fun reschedule(incomingAt: Long?=null,allowRinger: Boolean=true,refreshAlarms: Boolean=false) {
        nextScheduled=null
        nextNotification=null
        syncAlarms()
        val now=clock()
        // Without exact-alarm access, notifications still go out on approximate alarms;
        // only silence (which must also restore the ringer on time) needs exact access.
        val exact=alarms.exactAccess
        // Keep notification jobs even when their permission is currently off. They
        // must not decide whether the same prayer's silent job is scheduled.
        val tasks=upcomingPrayerSchedule(calculator,now,preferences,silenceRests(now)).filter {exact || it.action!=PrayerAction.SILENCE}
        val due=dispatchablePrayers(alarms.saved(),tasks,now,preferences,incomingAt,exact)
            .filter {allowRinger || it.action!=PrayerAction.SILENCE}
        // Deliver before replacing the persisted plan. Session/notification journals
        // make recovery idempotent if the process stops between these two operations.
        attempt(R.string.rt_dispatch) {dispatch(due,preferences)}
        // A prayer that found the person's own Do Not Disturb on is looked at again until it ends.
        if(allowRinger)attempt(R.string.rt_review_ringer) {
            val chosen=tasks.filter {it.action==PrayerAction.SILENCE}.map {it.event.id}.toSet()
            alarms.recheck(if(exact) sessions.recheck(preferences.mode) {it in chosen} else null)
        } else alarms.recheck(journal.cachedSnapshot()?.waiting?.takeIf {exact && it.deadline>now.toEpochMilli()}?.let {now.plusSeconds(300).toEpochMilli()})
        val future=tasks.filter {it.at>now}
        val window=future.filter {it.at<=now.plusSeconds(86_400)}
        val next=window.ifEmpty { nextPrayers(future,now) }
        val planned=next+listOfNotNull(planRenewal(next,now,preferences))
        if(attempt(R.string.rt_plan) {alarms.prayers(planned,refreshAlarms)}) {
            runCatching {BeforeUnlock.keep(context,future,preferences,notifications,PrayerAlarms.planned(context),now.toEpochMilli())}.onFailure {Log.w(TAG,"before unlock",it)}
            nextScheduled=future.firstOrNull()
            val available=mutableMapOf<PrayerAction,Boolean>()
            nextNotification=future.firstOrNull {task->
                available.getOrPut(task.action) {
                    when(task.action) {
                        PrayerAction.ADHAN -> notifications.enabled(PrayerNotifications.ADHAN)
                        PrayerAction.IQAMA -> notifications.enabled(PrayerNotifications.IQAMA)
                        PrayerAction.FRIDAY -> notifications.enabled(PrayerNotifications.FRIDAY)
                        PrayerAction.PRE_ADHAN -> notifications.enabled(PrayerNotifications.PRE_ADHAN)
                        PrayerAction.LIVE -> notifications.enabled(PrayerNotifications.LIVE)
                        PrayerAction.REMINDER -> notifications.enabled(PrayerNotifications.REMINDERS)
                        PrayerAction.SILENCE,PrayerAction.RENEW -> false
                    }
                }
            }
        }
    }
    @Synchronized fun receive(action: String?,id: String,at: Long,allowRinger: Boolean=true) {
        if(action !in listOf("org.najwa.restore","org.najwa.prayer","org.najwa.trial","org.najwa.recheck"))return
        val available=begin()
        if(allowRinger) {
            if(action=="org.najwa.restore")attempt(R.string.rt_restore_ringer) {sessions.restore(id)}
            else attempt(R.string.rt_review_ringer) {sessions.reconcile()}
        } else if(action=="org.najwa.restore") {
            attempt(R.string.rt_defer_restore) {
                val active=session()?.takeIf {it.id==id && it.state in listOf(SessionState.ACTIVE,SessionState.APPLYING)}
                if(active!=null && at>=active.deadline && alarms.exactAccess) {
                    val now=clock()
                    // One quick retry, then space attempts to avoid frequent wakeups.
                    val delay=if(now.toEpochMilli()<=active.deadline)30L else 300L
                    alarms.deferRestore(id,active.deadline,now.plusSeconds(delay).toEpochMilli())
                }
            }
        }
        if(!allowRinger && action=="org.najwa.prayer") {
            notice=text(R.string.system_background_unavailable)
        }
        if(action=="org.najwa.trial" && id.startsWith("quick:")) {if(available && allowRinger)attempt(R.string.rt_trial_delayed_23) {quickTrial(at)}}
        else if(action=="org.najwa.trial" && available && allowRinger)attempt(R.string.rt_trial_delayed_23) {
            val event=alarms.trialEvent()
            if(event!=null && alarms.exactAccess && audio.capable()) {
                val trial=preferences.copy(autoSilent=true,adhanNotifications=true,iqamaNotifications=true,fridayReminder=false,preAdhanReminder=false,
                    adhanPrayers=dailyPrayers,iqamaPrayers=dailyPrayers,jumuah=false,
                    enabled=setOf(event.prayer),silenceMinutes=preferences.silenceMinutes.mapValues {TRIAL_SILENCE_MINUTES},iqamaMinutes=preferences.iqamaMinutes.mapValues {1},iqamaClock=emptyMap())
                val tasks=prayerSchedule(listOf(event),trial)
                val due=dispatchablePrayers(emptyList(),tasks,clock(),trial,at)
                dispatch(due,trial,true)
            }
        }
        runCatching {settleTrial()}
        if(available)attempt(R.string.rt_schedule) {reschedule(if(action=="org.najwa.prayer")at else null,allowRinger)}
        PrayerWidget.updateAll(context)
        checkHealthInBackground()
    }
    /** Tells the person (at most daily) when a permission change would silence their alerts. */
    fun checkHealthInBackground() = runCatching {notifyHealthProblem(context,healthIssues(context,this),session()?.state==SessionState.PERMISSION_REVOKED)}

    /** Another city, with what belongs to each place kept for the return; while travelling, the city left behind is home. */
    @Synchronized fun chooseCity(city: City,confirmed: Boolean=true,travelling: Boolean=false) {
        val old=preferences;val phone=java.time.ZoneId.systemDefault()
        if(!confirmed) {
            // The first choice also takes the usual calculation of its country, unless one was picked by hand.
            update(old.copy(city=city,method=if(org.najwa.app.platform.MethodChoice.byHand(context)) old.method else suggestedMethod(city.countryCode) ?: old.method,phoneZone=phone.id,travelSeen=null));return
        }
        val home=if(old.homeCity==null && (travelling || old.travel(phone,clock())==Travel.AWAY) && old.city!=city) old.city else old.homeCity?.takeIf {it!=city}
        update(old.movedTo(city,mosqueList().map {it.id}.toSet(),phone).copy(homeCity=home))
    }

    // ── Mosque profiles ──
    fun mosqueList(): List<Mosque> = mosques.all()
    @Synchronized fun saveMosque(m: Mosque,apply: Boolean) {
        mosques.upsert(m)
        if(apply || preferences.activeMosque==m.id)applyMosque(m)
    }
    @Synchronized fun applyMosque(m: Mosque) = update(preferences.copy(iqamaMinutes=m.iqamaMinutes,iqamaClock=emptyMap(),activeMosque=m.id,
        fridaySilenceMinutes=m.jumuahSilence ?: preferences.fridaySilenceMinutes))
    @Synchronized fun deleteMosque(id: String) {
        mosques.delete(id)
        if(preferences.activeMosque==id)update(preferences.copy(activeMosque=null))
    }

    // ── Prayer log ──
    fun log(): PrayerLog = prayerLog.read()
    @Synchronized fun setPrayed(date: java.time.LocalDate,prayer: Prayer,prayed: Boolean) {
        val log=prayerLog.read()
        if(log.prayed(date,prayer)!=prayed)prayerLog.write(log.toggled(date,prayer))
        followed(date,prayer)
    }
    /** What a recorded prayer changes, wherever it was recorded: its alerts, its iqama alarm, and everything that shows the day. */
    private fun followed(date: java.time.LocalDate,prayer: Prayer) {
        if(prayerLog.read().status(date,prayer)!=null)org.najwa.app.platform.PrayerFollow.settled(context,date,prayer)
        if(preferences.alarmIqama)syncAlarms()
        org.najwa.app.platform.PrayerLogWidget.update(context)
        org.najwa.app.platform.DayWidget.update(context)
        org.najwa.app.platform.NajwaTile.refresh(context)
    }
    /** Records how a prayer was prayed (null clears the mark). */
    @Synchronized fun setStatus(date: java.time.LocalDate,prayer: Prayer,status: PrayerStatus?) {
        prayerLog.write(prayerLog.read().withStatus(date,prayer,status))
        followed(date,prayer)
    }
    @Synchronized fun setSunnah(date: java.time.LocalDate,prayer: SunnahPrayer,done: Boolean) =
        changeLog {if(prayer==SunnahPrayer.RAWATIB) it.withAllRawatib(date,done) else it.withSunnah(date,prayer,done)}
    /** One of the confirmed sunnah prayers; the day's worship summary and widgets follow. */
    @Synchronized fun setRatiba(date: java.time.LocalDate,ratiba: org.najwa.core.Ratiba,done: Boolean) {
        changeLog {it.withRatiba(date,ratiba,done)}
        runCatching {context.getSystemService(android.app.NotificationManager::class.java).cancel(org.najwa.app.platform.RAWATIB_NOTIFICATION+ratiba.ordinal)}
    }
    /** The lawful excuse: turned on or off from today, or one day marked in the log. */
    @Synchronized fun setExcuse(on: Boolean,today: java.time.LocalDate) = changeLog {if(on) it.startExcuse(today) else it.endExcuse(today)}.also {if(on)org.najwa.app.platform.PrayerFollow.rested(context)}
    @Synchronized fun setExcusedDay(date: java.time.LocalDate,on: Boolean,today: java.time.LocalDate) = changeLog {it.withExcused(date,on,today)}
    /** A missed prayer joins those to make up, once. */
    @Synchronized fun oweMissed(date: java.time.LocalDate,prayer: Prayer,today: java.time.LocalDate) = changeLog {it.oweMissed(date,prayer,today)}
    private fun changeLog(change: (PrayerLog)->PrayerLog) {
        prayerLog.write(change(prayerLog.read()))
        org.najwa.app.platform.PrayerLogWidget.update(context)
        org.najwa.app.platform.DayWidget.update(context)
        // The silence that rests on days of excuse is planned again from the day the excuse begins or ends.
        if(preferences.silenceRestsExcused && preferences.autoSilent)SilenceLog.begin(context,clock())
        if(preferences.silenceRestsExcused && preferencesAvailable)attempt(R.string.rt_schedule) {reschedule()}
    }
    /** The make-up prayer total; a decrease counts toward today's qada share. */
    /** One made up by mistake: owed again, and no longer counted for today. */
    @Synchronized fun undoQada(today: java.time.LocalDate) {if(org.najwa.app.platform.QadaPlan.undo(context,today))changeLog {it.copy(qada=(it.qada+1).coerceAtMost(100_000))}}
    /** The number owed, typed as it is. A correction, not prayers made up: today's share is untouched. */
    @Synchronized fun correctQada(value: Int) = changeLog {it.copy(qada=value.coerceIn(0,100_000),owed=it.owed.mapValues {false})}
    @Synchronized fun setQada(value: Int) {
        val before=prayerLog.read()
        val after=before.withQada(value)
        prayerLog.write(after)
        org.najwa.app.platform.QadaPlan.onTotalChanged(context,before.qada,after.qada)
        org.najwa.app.platform.DayWidget.update(context)
    }
    private companion object {
        const val TAG="Najwa"
        /** What the scheduled test says on its page: the ringer is back five minutes after its adhan. */
        const val TRIAL_SILENCE_MINUTES=5
    }
}
