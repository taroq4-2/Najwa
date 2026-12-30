package org.najwa.app

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.media.AudioManager
import android.os.Looper
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.SettingsIndex
import org.najwa.app.ui.SettingsPage
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager
import java.time.Instant
import java.time.LocalDate

/** Najwa 1.13 on the phone itself: the live timer, the real alarms, the honest trial of the silence, and the settings' search. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class Release23PlatformTest {
    private lateinit var app: NajwaApplication
    private lateinit var alarm: AlarmManager
    private lateinit var audio: AudioManager
    private lateinit var notifications: NotificationManager
    private lateinit var runtime: NajwaRuntime
    private val riyadh=City("الرياض",24.7136,46.6753,"Asia/Riyadh")
    private val prefs=freshPreferences().copy(city=riyadh,autoSilent=false,timerAdhan=false,liveIqama=false)
    private var now=LocalDate.of(2026,11,4).atTime(9,0).atZone(riyadh.zoneId).toInstant()
    private fun event(prayer: Prayer,day: LocalDate=LocalDate.of(2026,11,4))=PrayerCalculator().calculate(day,prefs).events.first {it.prayer==prayer}

    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication
        alarm=app.getSystemService(AlarmManager::class.java);audio=app.getSystemService(AudioManager::class.java);notifications=app.getSystemService(NotificationManager::class.java)
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        shadowOf(notifications).setNotificationPolicyAccessGranted(true);shadowOf(notifications).setNotificationsEnabled(true)
        audio.ringerMode=AudioManager.RINGER_MODE_NORMAL
        listOf("alarms","silence").forEach {app.getSharedPreferences(it,0).edit().clear().commit()}
        runtime=NajwaRuntime(app) {now}
        NajwaApplication::class.java.getDeclaredField("held").apply {isAccessible=true}.set(app,runtime)
    }
    /** Alerts speak the app's own language, whatever the phone's is. */
    private fun said(id: Int)=app.prayerLanguage().say(id)
    private fun settle() {shadowOf(Looper.getMainLooper()).idle();prayerExecutor.submit {}.get(10,java.util.concurrent.TimeUnit.SECONDS)}
    private fun intents(action: String)=shadowOf(alarm).scheduledAlarms.filter {it.operation!=null && shadowOf(it.operation).savedIntent.action==action}
    private fun ring(a: RealAlarm) {now=a.at;NotificationActionReceiver().onReceive(app,shadowOf(intents(PrayerAlarms.RING).first {shadowOf(it.operation).savedIntent.getStringExtra("key")==a.key}.operation).savedIntent);settle()}

    @Test fun alarmsAreSetForWhatWasChosenAndTakenAwayWithIt() {
        runtime.update(prefs.copy(alarmAdhan=true,alarmIqama=true,alarmPrayers=setOf(Prayer.ASR),wakeAlarm=true,wakeMinutes=30))
        val planned=PrayerAlarms.planned(app);val asr=event(Prayer.ASR)
        assertTrue(planned.any {it.kind==AlarmKind.ADHAN && it.at==asr.time});assertTrue(planned.any {it.kind==AlarmKind.IQAMA && it.at==runtime.preferences.iqamaAt(asr)})
        assertTrue(planned.any {it.kind==AlarmKind.WAKE && it.at==event(Prayer.FAJR,LocalDate.of(2026,11,5)).time.minusSeconds(1800)})
        assertTrue(planned.all {it.prayer==Prayer.ASR || it.kind==AlarmKind.WAKE})
        assertEquals(planned.map {it.id}.toSet().size,intents(PrayerAlarms.RING).map {shadowOf(it.operation).requestCode}.toSet().size)
        runtime.update(runtime.preferences.copy(alarmAdhan=false,alarmIqama=false,wakeAlarm=false))
        assertTrue(PrayerAlarms.planned(app).isEmpty());assertTrue(intents(PrayerAlarms.RING).isEmpty())
    }
    @Test fun anAlarmRingsIsPutOffAndStopsAlone() {
        runtime.update(prefs.copy(alarmAdhan=true,alarmIqama=true,alarmPrayers=setOf(Prayer.ASR)))
        val adhan=PrayerAlarms.planned(app).first {it.kind==AlarmKind.ADHAN};val iqama=PrayerAlarms.planned(app).first {it.kind==AlarmKind.IQAMA}
        assertNotEquals(adhan.id,iqama.id)
        ring(adhan)
        // Rung once: it is no longer planned, and the adhan's own alert stays quiet beside it.
        assertFalse(adhan in PrayerAlarms.planned(app));assertTrue(PrayerAlarms.callsAdhan(app,event(Prayer.ASR)))
        val card=PrayerAlarms.notification(app,adhan,runtime.preferences)
        assertEquals(listOf(said(R.string.sound_stop_23),said(R.string.alarm_snooze)),card.actions.map {it.title.toString()});assertEquals(PrayerNotifications.ALARM,card.channelId)
        PrayerAlarms.snooze(app,adhan.key)
        val later=PrayerAlarms.planned(app).single {it.snoozed};assertEquals(now.plusSeconds(600),later.at)
        // The plan is made again many times a day: what was put off is not forgotten, and the iqama's alarm is untouched.
        runtime.syncAlarms();assertTrue(later in PrayerAlarms.planned(app));assertTrue(iqama in PrayerAlarms.planned(app))
        runtime.update(runtime.preferences.copy(alarmAdhan=false));assertFalse(later in PrayerAlarms.planned(app));assertTrue(iqama in PrayerAlarms.planned(app))
    }
    @Test fun aPrayedPrayerIsNotCalledAgainByItsIqamaAlarm() {
        val asr=event(Prayer.ASR);runtime.update(prefs.copy(prayerLog=true,alarmIqama=true,alarmPrayers=setOf(Prayer.ASR)))
        assertTrue(PrayerAlarms.planned(app).any {it.event==asr.time})
        now=asr.time.plusSeconds(60);runtime.setStatus(LocalDate.of(2026,11,4),Prayer.ASR,PrayerStatus.JAMAAH);runtime.reconcile()
        assertFalse(PrayerAlarms.planned(app).any {it.event==asr.time})
    }
    @Test fun theTimerGoesThroughItsStagesOnOneCard() {
        runtime.update(prefs.copy(timerAdhan=true,liveIqama=true,showLockScreenDetails=true))
        val e=event(Prayer.ASR);val p=runtime.preferences;val t=p.timerFor(e)!!
        fun card(at: Instant): Notification? {PrayerTimers.show(runtime.notifications,e,p,at);return shadowOf(notifications).getNotification(PrayerTimers.id(Prayer.ASR))}
        val names=said(R.string.en_prayer_asr)
        val before=card(t.from)!!;assertEquals(e.time.toEpochMilli(),before.`when`);assertTrue(before.extras.getString("android.title")!!.contains(names));assertTrue(before.flags and Notification.FLAG_ONGOING_EVENT!=0)
        val waiting=card(e.time.plusSeconds(120))!!;assertEquals(t.iqama.toEpochMilli(),waiting.`when`)
        val praying=card(t.iqama.plusSeconds(5))!!;assertFalse(praying.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER));assertTrue(praying.extras.getString("android.title")!!.contains(said(R.string.timer_praying)))
        assertNull(card(t.until));assertNull(shadowOf(notifications).getNotification(PrayerTimers.id(Prayer.ASR)))
    }
    /** The card on the lock screen tells the same wait as the page inside: the same minutes, and a line as full as its bar. */
    @Test fun theCardsLineAndMinutesAreThoseOfTheWaitItIsIn() {
        runtime.update(prefs.copy(timerAdhan=true,liveIqama=true,timerPrayer=true,showLockScreenDetails=true))
        val e=event(Prayer.ASR);val p=runtime.preferences;val t=p.timerFor(e)!!;val whole=(t.iqama.epochSecond-e.time.epochSecond).toInt()
        fun card(at: Instant): Notification {PrayerTimers.show(runtime.notifications,e,p,at);return shadowOf(notifications).getNotification(PrayerTimers.id(Prayer.ASR))}
        fun text(n: Notification)=n.extras.getCharSequence("android.text").toString()
        // A few seconds before the iqama the line is all but full, whatever comes after it.
        val end=card(t.iqama.minusSeconds(16));if(android.os.Build.VERSION.SDK_INT<36) {assertEquals(whole,end.extras.getInt(Notification.EXTRA_PROGRESS_MAX));assertEquals(whole-16,end.extras.getInt(Notification.EXTRA_PROGRESS))}
        assertTrue(text(end).startsWith(said(R.string.system_adhan)))
        assertTrue(text(card(t.iqama.minusSeconds(271))),text(card(t.iqama.minusSeconds(271))).contains(Counts.digits(app,"4")))
        val tick=shadowOf(app.getSystemService(android.app.AlarmManager::class.java)).scheduledAlarms.filter {it.operation!=null && shadowOf(it.operation).savedIntent.action==PrayerTimers.TICK}.minOf {it.triggerAtTime}
        assertEquals("with the running clock's own minutes",0L,(t.iqama.toEpochMilli()-tick)%60_000)
    }
    /** What the lock screen may not say, it does not say. */
    @Test fun hiddenDetailsAreHiddenOnTheTimerAndTheAlarm() {
        runtime.update(prefs.copy(timerAdhan=true,liveIqama=true,showLockScreenDetails=false))
        val e=event(Prayer.ASR);val p=runtime.preferences
        PrayerTimers.show(runtime.notifications,e,p,e.time.minusSeconds(60))
        val card=shadowOf(notifications).getNotification(PrayerTimers.id(Prayer.ASR))
        assertEquals(Notification.VISIBILITY_PRIVATE,card.visibility);assertEquals(said(R.string.system_brand),card.publicVersion.extras.getString("android.title"))
        val alarm=PrayerAlarms.notification(app,RealAlarm(AlarmKind.ADHAN,Prayer.ASR,e.time,e.time),p)
        assertEquals(Notification.VISIBILITY_PRIVATE,alarm.visibility);assertFalse(alarm.publicVersion.extras.getString("android.title")!!.contains(said(R.string.en_prayer_asr)));assertEquals(2,alarm.publicVersion.actions.size)
    }
    /** «Hide details» leaves nothing but the name of the app, even on an unlocked phone. */
    @Test fun withDetailsHiddenOnlyNajwaIsSaid() {
        val e=event(Prayer.ASR);val name=said(R.string.en_prayer_asr);fun words(n: Notification)=n.extras.let {x->listOf("android.title","android.text","android.subText","android.bigText","android.title.big").mapNotNull {x.getCharSequence(it)?.toString()}+n.actions.orEmpty().map {it.title.toString()}}
        runtime.update(prefs.copy(timerAdhan=true,liveIqama=true,adhanNotifications=true,showLockScreenDetails=true,hideDetails=true));val p=runtime.preferences
        PrayerTimers.show(runtime.notifications,e,p,e.time.minusSeconds(60));now=e.time;runtime.notifications.show(ScheduledPrayer(e,PrayerAction.ADHAN,e.time),p)
        val cards=shadowOf(notifications).allNotifications+PrayerAlarms.notification(app,RealAlarm(AlarmKind.ADHAN,Prayer.ASR,e.time,e.time),p)
        assertTrue(cards.size>=2)
        cards.forEach {n->assertTrue(words(n).toString(),words(n).none {name in it || p.city.name in it});assertEquals(said(R.string.system_brand),n.extras.getCharSequence("android.title").toString());assertNull(n.getLargeIcon())}
    }
    @Test fun aMutedAdhanArrivesWithoutItsSound() {
        val e=event(Prayer.ASR);runtime.update(prefs.copy(adhanNotifications=true,adhanMutedUntil=e.time.plusSeconds(600).epochSecond))
        now=e.time;runtime.notifications.show(ScheduledPrayer(e,PrayerAction.ADHAN,e.time),runtime.preferences)
        assertEquals(PrayerNotifications.ADHAN_VISUAL,shadowOf(notifications).allNotifications.single {it.channelId!=PrayerNotifications.LIVE}.channelId)
    }
    /** "It worked" is said only after the phone was read silent, and then read as it was. */
    @Test fun theTrialSaysOnlyWhatThePhoneSaid() {
        runtime.update(prefs)
        assertTrue(runtime.silenceTrial());assertEquals(SilenceLog.Trial.WAITING,SilenceLog.trial(app,now).state)
        assertEquals("nothing is claimed for an alarm that never came",SilenceLog.Trial.LATE,SilenceLog.trial(app,now.plusSeconds(200)).state)
        val at=SilenceLog.trial(app,now).at
        val job=shadowOf(alarm).scheduledAlarms.first {it.triggerAtTime==at.toEpochMilli()}
        now=at;shadowOf(alarm).fireAlarm(job);settle()
        assertEquals(SilenceLog.Trial.SILENT,SilenceLog.trial(app,now).state);assertNotEquals(AudioManager.RINGER_MODE_NORMAL,audio.ringerMode)
        now=at.plusSeconds(61);runtime.reconcile();settle()
        assertEquals(AudioManager.RINGER_MODE_NORMAL,audio.ringerMode);assertEquals(SilenceLog.Trial.WORKED,SilenceLog.trial(app,now).state)
    }
    @Test fun aTrialOfASilentPhoneClaimsNothing() {
        runtime.update(prefs);audio.ringerMode=AudioManager.RINGER_MODE_SILENT
        assertTrue(runtime.silenceTrial());val at=SilenceLog.trial(app,now).at
        now=at;shadowOf(alarm).fireAlarm(shadowOf(alarm).scheduledAlarms.first {it.triggerAtTime==at.toEpochMilli()});settle()
        assertNotEquals(SilenceLog.Trial.WORKED,SilenceLog.trial(app,now).state)
        now=at.plusSeconds(61);runtime.reconcile();settle()
        assertEquals("a phone that was silent stays silent",AudioManager.RINGER_MODE_SILENT,audio.ringerMode);assertNotEquals(SilenceLog.Trial.WORKED,SilenceLog.trial(app,now).state)
    }
    @Test fun aSilenceIsLengthenedByTenMinutes() {
        runtime.update(prefs);val s=runtime.manualSilence(30)!!
        assertEquals(now.toEpochMilli()+30*60_000L,s.deadline)
        assertEquals(s.deadline+10*60_000L,runtime.extendSilence(10)!!.deadline)
        assertEquals(Instant.ofEpochMilli(s.deadline+10*60_000L),runtime.silence().until)
    }
    @Test fun everyPageIsFoundByItsNameAndByTheWordsPeopleUse() {
        // The words are asked in Arabic, so the pages are named in Arabic.
        val arabic=app.createConfigurationContext(android.content.res.Configuration(app.resources.configuration).apply {setLocale(java.util.Locale("ar"))})
        val index=SettingsIndex(arabic)
        SettingsPage.entries.forEach {page->assertTrue(page.name,page in index.find(arabic.getString(page.title)))}
        mapOf("كيف أوقف صوت الأذان" to SettingsPage.SOUNDS,"الجوال لا يصمت" to SettingsPage.SILENCE,"dark mode" to SettingsPage.APPEARANCE,"نسخة احتياطية" to SettingsPage.DATA,"منبه الفجر" to SettingsPage.TIMER,"شفافية" to SettingsPage.WIDGETS,"QR" to SettingsPage.SHARE)
            .forEach {(q,page)->assertTrue("$q in ${index.find(q)}",page in index.find(q))}
        assertTrue(index.find("زقزقة").isEmpty())
        assertEquals(arabic.getString(R.string.silence_taraweeh_23),index.hit(SettingsPage.SILENCE,"نهاية التراويح"))
    }
    @Test fun thePictureOfAnAlertIsDrawnForEveryPrayer() {
        dailyPrayers.forEach {q->listOf(false,true).forEach {iqama->Accent.entries.forEach {a->assertEquals(96,AlertArt.bitmap(app,q,iqama,a,96).width)}}}
    }
}
