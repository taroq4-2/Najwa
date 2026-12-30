package org.najwa.app

import android.content.Intent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.LocalDate

/** What Najwa says and takes outside its own pages: answers, tiles, widgets. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class OutsideTest {
    private lateinit var app: NajwaApplication
    private val day=LocalDate.of(2026,12,27)
    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication
        app.getSystemService(android.app.LocaleManager::class.java).applicationLocales=android.os.LocaleList.forLanguageTags("ar")
        app.runtime.update(app.runtime.preferences.copy(prayerLog=true,hideDetails=false))
    }
    private fun at(h: Int,m: Int=0): Instant=day.atTime(h,m).atZone(app.runtime.preferences.city.zoneId).toInstant()
    private fun words(v: RemoteViews): String {
        val root=v.apply(app,FrameLayout(app));val out=mutableListOf<String>()
        fun walk(x: View) {if(x.visibility!=View.VISIBLE)return;x.contentDescription?.let {out+=it.toString()};if(x is TextView && x !is android.widget.Chronometer)out+=x.text.toString();if(x is ViewGroup)(0 until x.childCount).forEach {walk(x.getChildAt(it))}}
        walk(root);return out.joinToString(" ")
    }

    @Test fun aPrayerIsRecordedOnceItsTimeIsInAndNeverTakenAway() {
        PrayerAnswers.mark(app,null,at(13)).let {assertTrue(it,it.contains("الظهر"))};assertEquals(PrayerStatus.ON_TIME,app.runtime.log().status(day,Prayer.DHUHR))
        app.runtime.setStatus(day,Prayer.DHUHR,PrayerStatus.JAMAAH);PrayerAnswers.mark(app,Prayer.DHUHR,at(13));assertEquals(PrayerStatus.JAMAAH,app.runtime.log().status(day,Prayer.DHUHR))
        PrayerAnswers.mark(app,Prayer.MAGHRIB,at(13));assertNull(app.runtime.log().status(day,Prayer.MAGHRIB))
        // Between sunrise and noon no prayer has its time.
        PrayerAnswers.mark(app,null,at(9));assertNull(app.runtime.log().status(day,Prayer.FAJR))
    }
    @Test fun whenIsAPrayerSpeaksOfTheOneToCome() {
        val today=PrayerAnswers.time(app,Prayer.MAGHRIB,at(13));val next=PrayerAnswers.time(app,null,at(13));assertTrue(today,today.startsWith("المغرب"));assertTrue(next,next.startsWith("العصر"))
        assertTrue(PrayerAnswers.time(app,Prayer.DHUHR,at(20)).startsWith("الظهر"))
        // Friday the first of January: the khutbah, and no iqama.
        val friday=PrayerAnswers.time(app,Prayer.DHUHR,LocalDate.of(2027,1,1).atTime(8,0).atZone(app.runtime.preferences.city.zoneId).toInstant());assertFalse(friday,friday.contains("إقامة"))
    }
    @Test fun theLinksOfTheAssistant() {
        assertEquals(Door.Pray(null),NajwaLink.parse("najwa://pray"));assertEquals(Door.Pray(Prayer.MAGHRIB),NajwaLink.parse("najwa://pray/maghrib"));assertNull(NajwaLink.parse("najwa://pray/sunrise"));assertNull(NajwaLink.parse("najwa://pray/x"))
        assertEquals(Door.WhenIs(Prayer.SUNRISE),NajwaLink.parse("najwa://when/sunrise"));assertEquals(Door.WhenIs(null),NajwaLink.parse("najwa://when"));assertEquals(Door.SomeDhikr,NajwaLink.parse("najwa://remind"))
        // Without Najwa's own token a request is only a request.
        assertFalse(LaunchToken.matches(app,Intent(Intent.ACTION_VIEW,android.net.Uri.parse("najwa://pray"))))
    }
    @Test fun aTileHeldDownOpensItsPage() {
        val i=Intent(android.service.quicksettings.TileService.ACTION_QS_TILE_PREFERENCES).putExtra(Intent.EXTRA_COMPONENT_NAME,android.content.ComponentName(app,QiblaTile::class.java))
        assertEquals(Door.Page(Screen.QIBLA),doorOf(app,i));NajwaTile.all.forEach {(c,_,_)->assertNotNull(NajwaLink.parse("najwa://"+NajwaTile.pageOf(android.content.ComponentName(app,c))))}
    }
    @Test fun aLateTouchOnTheLogWidgetChangesNothing() {
        fun touch(day: LocalDate,was: String)=PrayerLogWidget().onReceive(app,Intent(PrayerLogWidget.TOGGLE).putExtra("prayer","FAJR").putExtra("day",day.toString()).putExtra("was",was)).also {
            prayerExecutor.submit {}.get();org.robolectric.shadows.ShadowLooper.idleMainLooper();Thread.sleep(150)}
        val today=WorshipDay.today(app);app.runtime.setStatus(today,Prayer.FAJR,null)
        touch(today.minusDays(1),"");assertNull(app.runtime.log().status(today,Prayer.FAJR))
        touch(today,"JAMAAH");assertNull(app.runtime.log().status(today,Prayer.FAJR))
        touch(today,"");assertEquals(PrayerStatus.ON_TIME,app.runtime.log().status(today,Prayer.FAJR))
        // The second of two quick touches still speaks of the empty mark it was made on.
        touch(today,"");assertEquals(PrayerStatus.ON_TIME,app.runtime.log().status(today,Prayer.FAJR))
    }
    @Test fun withDetailsHiddenNoWidgetNamesAPrayerOrACity() {
        val p=app.runtime.preferences.copy(hideDetails=true);val now=at(13);val colors=widgetColors(app,p);val names=listOf("الظهر","العصر","المغرب","العشاء","الفجر",p.city.name)
        val all=mapOf("list" to PrayerWidget.listViews(app,p,now,widgetPrayer(now,p),colors),"minimal" to PrayerWidget.minimalViews(app,p,now,widgetPrayer(now,p)),"veil" to QuickWidgets.veiled(app,p))+
            listOf(50 to 50,110 to 100,110 to 250,260 to 110,180 to 210,180 to 260,280 to 180,360 to 240).associate {(w,h)->"prayer $w" to PrayerWidget.views(app,p,now,w,h)}
        all.forEach {(name,v)->val said=words(v);names.forEach {assertFalse("$name: $said",said.contains(it))}}
        // And with them shown, they are named.
        assertTrue(words(PrayerWidget.listViews(app,p.copy(hideDetails=false),now,widgetPrayer(now,p),colors)).contains("العصر"))
    }
    @Test @Config(sdk=[36]) fun aRecordedPrayerTakesItsAlertsAndItsReminderWithIt() {
        val now=Instant.now();val today=WorshipDay.today(app,now);val m=app.getSystemService(android.app.NotificationManager::class.java)
        org.robolectric.Shadows.shadowOf(app).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS)
        val alarms=org.robolectric.Shadows.shadowOf(app.getSystemService(android.app.AlarmManager::class.java))
        fun reminders()=alarms.scheduledAlarms.count {a->a.operation?.let {org.robolectric.Shadows.shadowOf(it).savedIntent.action}==PrayerFollow.REMINDED}
        val event=PrayerEvent(Prayer.ASR,app.runtime.calculator.calculate(today,app.runtime.preferences).events.first {it.prayer==Prayer.ASR}.time)
        fun card()=org.robolectric.Shadows.shadowOf(m).getNotification(LOG_CHECK_ID+Prayer.ASR.ordinal)
        app.runtime.setStatus(today,Prayer.ASR,null);PrayerFollow.remind(app,event,now);assertEquals(1,reminders())
        PrayerFollow.reminded(app,event);assertTrue(card().extras.getString("android.title")!!.contains("العصر"))
        // Another day's prayer leaves today's alerts alone.
        app.runtime.setStatus(today.minusDays(1),Prayer.ASR,PrayerStatus.ON_TIME);assertNotNull(card())
        app.runtime.setStatus(today,Prayer.ASR,PrayerStatus.ON_TIME);assertNull(card());assertEquals(0,reminders())
        PrayerFollow.reminded(app,event);assertNull(card())
        // The days of excuse ask nothing either.
        app.runtime.setStatus(today,Prayer.ASR,null);PrayerFollow.reminded(app,event);assertNotNull(card())
        app.runtime.setExcuse(true,today);assertNull(card());PrayerFollow.reminded(app,event);assertNull(card())
    }
}
