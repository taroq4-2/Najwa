package org.najwa.app

import android.content.Context
import android.content.ContextWrapper
import java.io.File
import java.time.LocalDate
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.najwa.app.platform.*
import org.najwa.core.*

/** Settings that come from an older version, a newer one, a damaged file or a hostile one. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[28,35],application=android.app.Application::class,shadows=[WindowsAtomicFile::class])
class PreferencesUpgradeTest {
    @get:Rule val folder=TemporaryFolder()
    private val data by lazy {folder.newFolder("data")}
    private val files by lazy {File(data,"files").apply {mkdirs()}}
    private val context: Context by lazy {object: ContextWrapper(RuntimeEnvironment.getApplication()) {
        override fun getFilesDir()=files
        override fun getDataDir()=data
    }}
    private val file get()=File(files,"preferences.json")
    /** As the published 1.7.2 wrote it on a phone, with an iqama of its own for Fajr. */
    private val published="""{"city":"جدة","lat":21.5433,"lon":39.1728,"zone":"Asia\/Riyadh","method":"MWL","hanafi":false,"high":"MIDDLE","fajr":18,"isha":17,"theme":"DARK","hour24":false,"auto":true,"enabled":["FAJR","ASR"],"duration":15,"mode":"VIBRATE","adhanNotifications":true,"iqamaNotifications":true,"fridayReminder":true,"fridayLeadMinutes":45,"showLockScreenDetails":true,"adhanPrayers":["FAJR","DHUHR"],"iqamaPrayers":["FAJR"],"iqamaMinutes":{"FAJR":22,"DHUHR":15,"ASR":15,"MAGHRIB":5,"ISHA":15},"schema":8,"showIqamaCountdown":true,"widgetTheme":"LIGHT","widgetOpacity":40,"silenceMinutes":{"FAJR":35,"DHUHR":30,"ASR":30,"MAGHRIB":20,"ISHA":30},"offsets":{"ASR":-7},"hijriOffset":1,"preAdhanReminder":true,"preAdhanMinutes":12,"jumuah":true,"fridaySilenceMinutes":60,"dynamicColor":true,"elevation":600,"ramadanMode":true,"liveIqama":true,"prayerLog":true,"activeMosque":"","wirdReminderAfter":"ASR","digits":"ARABIC"}"""

    @Test fun thePublishedVersionsFileKeepsEveryChoice() {
        file.writeText(published)
        val p=PreferencesStore(context).read()
        assertEquals("جدة",p.city.name);assertEquals(Method.MWL,p.method);assertEquals(ThemeChoice.DARK,p.theme);assertTrue(p.autoSilent)
        assertEquals(setOf(Prayer.FAJR,Prayer.ASR),p.enabled);assertEquals(Ringer.VIBRATE,p.mode);assertEquals(45,p.fridayLeadMinutes);assertTrue(p.showLockScreenDetails)
        assertEquals(setOf(Prayer.FAJR,Prayer.DHUHR),p.adhanPrayers);assertEquals(22,p.iqamaMinutes[Prayer.FAJR]);assertEquals(mapOf(Prayer.ASR to -7),p.offsets)
        assertEquals(WidgetTheme.LIGHT,p.widgetTheme);assertEquals(40,p.widgetOpacity);assertEquals(1,p.hijriOffset);assertTrue(p.dynamicColor);assertEquals(600,p.elevation)
        assertEquals(Prayer.ASR,p.wirdReminderAfter);assertEquals(Digits.ARABIC,p.digits)
        // Nothing of 1.13 changes under their hands: the timer stays what it was, home keeps its order.
        assertFalse(p.timerAdhan);assertFalse(p.timerPrayer);assertTrue(p.liveIqama);assertEquals(0,p.timerIqamaLead);assertFalse(p.alertPicture)
        assertEquals(HomeBlock.entries.toList(),p.homeOrder);assertFalse(p.alarmAdhan);assertEquals(Accent.JADE,p.accent)
        PreferencesStore(context).write(p);assertEquals(p,PreferencesStore(context).read())
    }
    @Test fun aNewInstallBeginsWithTheNewValuesAndKeepsThem() {
        val store=PreferencesStore(context)
        assertEquals(freshPreferences().normalized(),store.read().normalized());store.begin();assertTrue(file.exists())
        // Later, with other files beside it, it is still what it began with.
        File(files,"alarm-plan.json").writeText("{}")
        assertEquals(25,PreferencesStore(context).read().iqamaMinutes[Prayer.FAJR]);assertTrue(PreferencesStore(context).read().timerAdhan)
    }
    @Test fun someoneWhoHadNajwaAndChangedNothingKeepsTheOldValues() {
        File(data,"shared_prefs").mkdirs();File(data,"shared_prefs/quran.xml").writeText("<map/>")
        val store=PreferencesStore(context)
        assertEquals(Preferences(),store.read());store.begin();assertFalse("nothing is written for them",file.exists())
    }
    @Test fun everyNewSettingComesBack() {
        val p=freshPreferences().copy(homeCity=Cities.all.last(),recentCities=Cities.all.takeLast(3),travelSeen="Europe/London",phoneZone="Asia/Riyadh",polarEstimate=true,
            placeSetups=mapOf("21.5,39.2" to PlaceSetup("m",mapOf(Prayer.FAJR to 330),mapOf(Prayer.ASR to 3),600,defaultIqamaMinutes(),40),"41.0,29.0" to PlaceSetup()),
            accent=Accent.ROSE,fastingSuhoor=true,fastPlanned=LocalDate.of(2027,1,12),lastTenQiyam=true,fitrReminder=true,memoReminder=true,memoReminderAfter=Prayer.FAJR,
            circleReminder=true,circleReminderAfter=Prayer.ISHA,zakatHawl=915,zakatSince=20_000,quizReminder=true,quizReminderAt=61,ramadanAsked=1448,
            timerAdhanLead=9,timerIqamaLead=12,timerPrayers=setOf(Prayer.FAJR),timerContinuous=false,timerLook=TimerLook.RING,timerAlert=false,
            alarmAdhan=true,alarmIqama=true,alarmPrayers=setOf(Prayer.ASR),wakeAlarm=true,wakeBefore=Prayer.SUNRISE,wakeMinutes=0,silenceButton=true,
            taraweehSilence=true,taraweehSilenceMinutes=200,silencePausedUntil=System.currentTimeMillis()/1000+86_400,silenceRestsExcused=true,adhanMutedUntil=System.currentTimeMillis()/1000+3600,
            lockDesigns=LockDesign.ready.take(3),dhikr=DhikrPlan(perDay=17,own=listOf("دعائي"),around=false,accent=Accent.SKY,scale=1.25,seed=-5L,tap=DhikrTap.COUNT)).normalized()
        val store=PreferencesStore(context);store.write(p)
        assertEquals(p,store.read());assertEquals(p,store.import(store.export(p)))
    }
    /** Each value in turn: gone, of another kind, far too small and far too large. The rest of the file is what it was. */
    @Test fun oneDamagedValueNeverLosesTheRest() {
        val whole=PreferencesCodec.encode(PreferencesCodec.decode(JSONObject(published)))
        val good=PreferencesCodec.decode(whole)
        val wrong=listOf<Any?>(null,JSONObject.NULL,-1_000_000_000_000L,1_000_000_000_000L,-1,Double.MAX_VALUE,"؟؟؟","NOON",true,JSONArray().put(7).put("NOON").put(JSONObject.NULL),JSONObject().put("FAJR","x").put("ASR",-99999).put("lat",900))
        for(key in whole.keys().asSequence().toList()) for(bad in wrong) {
            val j=JSONObject(whole.toString()).put(key,bad)
            val p=PreferencesCodec.decode(j)
            if(key!="method")assertEquals("$key = $bad",good.method,p.method)
            if(key !in setOf("city","lat","lon","zone"))assertEquals("$key = $bad",good.city.latitude,p.city.latitude,0.0)
            if(key!="widgetOpacity")assertEquals("$key = $bad",40,p.widgetOpacity)
            if(key!="adhanNotifications")assertTrue("$key = $bad",p.adhanNotifications)
            PreferencesCodec.decode(PreferencesCodec.encode(p))
        }
    }
    @Test fun aFileThatCannotBeReadIsKeptAside() {
        PreferencesStore(context).write(Preferences(autoSilent=true));file.writeText("{\"city\":\"جدة\",\"lat")
        val store=PreferencesStore(context)
        assertEquals(Preferences(),store.read());assertTrue(store.damaged);store.read()
        assertEquals("kept once",1,files.list()!!.count {it.contains("damaged")})
        store.write(Preferences(hour24=true));assertEquals("{\"city\":\"جدة\",\"lat",File(files,"preferences.json.damaged-1").readText())
        assertTrue(PreferencesStore(context).read().hour24)
    }
}
