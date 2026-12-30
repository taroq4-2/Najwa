package org.najwa.app

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Intent
import android.media.AudioManager
import android.os.UserManager
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager
import java.time.Instant
import java.time.LocalDate

/** A phone that restarted and is still locked: the sound, the coming silences, the cards and the alarms. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class BeforeUnlockTest {
    private lateinit var app: NajwaApplication
    private lateinit var nm: NotificationManager
    private lateinit var audio: AudioManager
    private var now=Instant.parse("2026-11-07T00:00:00Z")
    private val p=Preferences(autoSilent=true,adhanNotifications=true,iqamaNotifications=true,wakeAlarm=true)
    private val events by lazy {PrayerCalculator().calculate(LocalDate.of(2026,11,7),p).events.filter {it.prayer.isPrayer}}
    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication
        nm=app.getSystemService(NotificationManager::class.java);audio=app.getSystemService(AudioManager::class.java)
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        shadowOf(nm).setNotificationPolicyAccessGranted(true);shadowOf(nm).setNotificationsEnabled(true)
        audio.ringerMode=AudioManager.RINGER_MODE_NORMAL
    }
    @After fun open()=locked(false)
    private fun locked(on: Boolean) {shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(!on)}
    private fun begin(): NajwaRuntime=NajwaRuntime(app) {now}.also {it.update(p)}
    private fun work(at: Instant,restore: String?=null) {now=at;BeforeUnlock.work(app,restore) {now.toEpochMilli()}}
    private fun session()=AndroidJournal(app).read().session
    private fun alarms()=shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms.filter {shadowOf(it.operation).savedIntent.action?.startsWith("org.najwa.locked")==true}

    @Test fun theSoundComesBackThoughNoOneUnlocksThePhone() {
        val fajr=events.first();now=fajr.time.minusSeconds(60);val runtime=begin()
        now=fajr.time.plusSeconds(20);runtime.receive("org.najwa.prayer","batch",now.toEpochMilli())
        assertEquals(AudioManager.RINGER_MODE_SILENT,audio.ringerMode)
        locked(true);assertFalse(BeforeUnlock.unlocked(app))
        work(fajr.time.plusSeconds(300))
        assertEquals("still in the prayer",SessionState.ACTIVE,session()!!.state)
        val back=alarms().filter {shadowOf(it.operation).savedIntent.action==BeforeUnlock.RESTORE}
        assertEquals(listOf(session()!!.deadline,session()!!.deadline+120_000),back.map {it.triggerAtTime}.sorted())
        work(Instant.ofEpochMilli(session()!!.deadline),session()!!.id)
        assertEquals(AudioManager.RINGER_MODE_NORMAL,audio.ringerMode);assertEquals(SessionState.RESTORED,session()!!.state)
    }
    @Test fun theComingPrayerIsCalledAndSilencedOnceOnly() {
        now=events[0].time.plusSeconds(3600);begin();val dhuhr=events[1]
        locked(true);work(dhuhr.time.minusSeconds(600))
        assertEquals("the next moment is kept",dhuhr.time.toEpochMilli(),alarms().single {shadowOf(it.operation).savedIntent.action==BeforeUnlock.WORK}.triggerAtTime)
        work(dhuhr.time)
        val id=300+dhuhr.prayer.ordinal*2
        assertEquals("حان وقت أذان الظهر",nm.activeNotifications.single {it.id==id}.notification.extras.getString("android.title"))
        assertEquals(AudioManager.RINGER_MODE_NORMAL,audio.ringerMode)
        nm.cancelAll();work(dhuhr.time.plusSeconds(20))
        assertTrue("said once",nm.activeNotifications.isEmpty());assertEquals(AudioManager.RINGER_MODE_SILENT,audio.ringerMode)
        // Unlocked a moment later: Najwa's own work neither says it again nor loses the silence.
        locked(false);now=dhuhr.time.plusSeconds(40)
        val runtime=NajwaRuntime(app) {now};runtime.reconcile(refreshAlarms=true);BeforeUnlock.handOver(app)
        assertTrue(nm.activeNotifications.none {it.id==id});assertEquals(SessionState.ACTIVE,runtime.session()!!.state);assertTrue(alarms().isEmpty())
        now=Instant.ofEpochMilli(runtime.session()!!.deadline);runtime.receive("org.najwa.restore",runtime.session()!!.id,now.toEpochMilli())
        assertEquals(AudioManager.RINGER_MODE_NORMAL,audio.ringerMode)
    }
    @Test fun anAlarmRingsRestsAndIsHandedOver() {
        now=events[4].time.plusSeconds(3600);begin()
        val wake=PrayerAlarms.planned(app).first {it.kind==AlarmKind.WAKE}
        locked(true);work(wake.at)
        fun rings()=generateSequence {shadowOf(app).nextStartedService}.count {it.component?.className==AdhanPlayer::class.java.name && it.getBooleanExtra("alarm",false)}
        assertEquals(1,rings());work(wake.at.plusSeconds(30));assertEquals("once",0,rings())
        BeforeUnlock.snooze(app,wake.key,System.currentTimeMillis());locked(false);BeforeUnlock.handOver(app)
        val put=PrayerAlarms.planned(app).single {it.snoozed}
        assertEquals(wake.event,put.event);assertTrue(put.at>Instant.now().plusSeconds(500))
        assertTrue(BeforeUnlock.delivered(app,wake.key));assertFalse(BeforeUnlock.delivered(app,put.key))
    }
    @Test fun whatIsKeptTellsNothingRecordedAndHidesWhatThePersonHides() {
        now=events[0].time.minusSeconds(60);val runtime=NajwaRuntime(app) {now};runtime.update(p.copy(hideDetails=true))
        runtime.setQada(77)
        val text=java.io.File(BeforeUnlock.storage(app).filesDir,"before-unlock.json").readText()
        assertFalse("حان وقت" in text);assertFalse("77" in text.replace(Regex("\\d{5,}"),""));assertFalse("lat" in text)
    }
    @Test fun theJournalMovesWithItsSilence() {
        java.io.File(app.filesDir,"session.json").writeText("""{"handled":["x"],"session":{"id":"i","event":"e","original":"NORMAL","applied":"SILENT","start":1,"deadline":2,"state":"ACTIVE","detail":""}}""")
        java.io.File(BeforeUnlock.storage(app).filesDir,"session.json").delete()
        assertEquals("i",AndroidJournal(app).read().session!!.id)
        locked(true);assertEquals("i",AndroidJournal(app).read().session!!.id);assertEquals(listOf("x"),AndroidJournal(app).read().handled)
    }
    @Test fun nothingAsksForTheSettingsWhileThePhoneIsLocked() {
        locked(true);app.onConfigurationChanged(app.resources.configuration)
        LockedReceiver().onReceive(app,Intent(Intent.ACTION_LOCKED_BOOT_COMPLETED))
        prayerExecutor.submit {}.get(10,java.util.concurrent.TimeUnit.SECONDS)
    }
    @Test fun anUnhurriedReminderIsGatheredWithOtherWork() {
        now=events[4].time.minusSeconds(600);NajwaRuntime(app) {now}.update(p.copy(wirdReminder=true,wirdReminderAfter=Prayer.ISHA,prayerLog=true,logCheckIn=true))
        val all=shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms.filter {shadowOf(it.operation).savedIntent.action=="org.najwa.prayer"}
        fun window(at: Instant)=all.single {it.triggerAtTime==at.toEpochMilli()}.windowLengthMs
        assertEquals(600_000L,window(events[4].time.plusSeconds(WIRD_DELAY_MINUTES*60L)))
        assertNotEquals(600_000L,window(events[4].time))
    }
}
