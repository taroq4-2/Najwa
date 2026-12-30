package org.najwa.app

import android.content.Intent
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.Adhkar
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.LocalDate

/** Najwa 1.8 on Android: the stores, the small widgets, the daily copy and the first guess of a city. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class Release18PlatformTest {
    private lateinit var app: NajwaApplication
    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication
        WorshipStore.clear(app)
        WorshipSettingsStore.write(app,WorshipSettings())
        (WorshipBackup.PREFERENCES+"verse-of-day").forEach {app.getSharedPreferences(it,0).edit().clear().commit()}
        FamilyStore.all(app).forEach {FamilyStore.remove(app,it.id)}
    }

    @Test fun theNewSettingsAreKeptAndCarriedByABackup() {
        val p=app.runtime.preferences.copy(iqamaClock=mapOf(Prayer.FAJR to 330,Prayer.ISHA to 1230),simpleMode=true)
        app.runtime.update(p)
        assertEquals(p.iqamaClock,PreferencesStore(app).read().iqamaClock)
        val text=app.runtime.exportSettings()
        app.runtime.update(p.copy(iqamaClock=emptyMap(),simpleMode=false))
        assertTrue(app.runtime.importSettings(text))
        assertEquals(p.iqamaClock,app.runtime.preferences.iqamaClock)
        assertTrue(app.runtime.preferences.simpleMode)
    }

    @Test fun aBackupNeverOpensTheLockScreen() {
        app.runtime.update(app.runtime.preferences.copy(showLockScreenDetails=true))
        val text=app.runtime.exportSettings()
        app.runtime.update(app.runtime.preferences.copy(showLockScreenDetails=false))
        assertTrue(app.runtime.importSettings(text))
        assertFalse(app.runtime.preferences.showLockScreenDetails)
    }

    @Test fun excusedDaysAreStoredAndRestored() {
        val today=LocalDate.now()
        app.runtime.setExcuse(true,today)
        assertTrue(app.runtime.log().isExcused(today))
        val text=app.runtime.exportSettings()
        app.runtime.setExcuse(false,today)
        app.runtime.setExcusedDay(today,false,today)
        assertFalse(app.runtime.log().isExcused(today))
        assertTrue(app.runtime.importSettings(text))
        assertTrue(app.runtime.log().isExcused(today))
    }

    @Test fun aFamilyKhatmaIsKeptWithItsPages() {
        val k=FamilyKhatma(FamilyKhatma.newId(),"العائلة",FamilyKhatma.split(listOf("أ","ب","ج")),mine=0)
        FamilyStore.put(app,k)
        FamilyStore.change(app,k.id) {it.marked(1)}
        assertEquals(setOf(1),FamilyStore.find(app,k.id)?.read)
        val text=app.runtime.exportSettings()
        FamilyStore.remove(app,k.id)
        assertNull(FamilyStore.find(app,k.id))
        assertTrue(app.runtime.importSettings(text))
        assertEquals("العائلة",FamilyStore.find(app,k.id)?.name)
    }

    @Test fun aWeekOfDailyCopiesIsKeptAndNothingElseIsTouched() {
        val days=(1..9).map {"najwa-auto-2026-12-%02d-ab12.json".format(it)}
        // The copies of another phone in the same folder are its own to keep or drop.
        val others=listOf("najwa-backup-2026-01-01.json","photo.jpg","najwa-auto-notes.txt","najwa-auto-2026-11-01-cd34.json")
        assertEquals(listOf(days[2],days[1],days[0]),AutoBackup.surplus(days+others,"najwa-auto-2026-12-10-ab12.json"))
        // The day's second copy replaces its first, so nothing more goes.
        assertEquals(emptyList<String>(),AutoBackup.surplus(days.takeLast(7),days.last()))
        // A record damaged on the fifth: the seven made up to that day stay beside the new seven, and the folder stops growing there.
        val month=(1..25).map {"najwa-auto-2026-12-%02d-ab12.json".format(it)}
        val kept=month.toSet()-AutoBackup.surplus(month+others,"najwa-auto-2026-12-26-ab12.json",LocalDate.of(2026,12,10)).toSet()
        assertEquals((4..10).toList()+(20..25).toList(),kept.map {it.substring(19,21).toInt()}.sorted())
        assertEquals(emptyList<String>(),AutoBackup.surplus(month.take(3),"najwa-auto-2026-12-04-ab12.json",LocalDate.of(2026,12,3)))
    }

    @Test fun aDailyCopyOpensWithThePasswordAlone() {
        val salt=BackupCrypto.salt()
        val text=BackupCrypto.encrypt("{\"a\":1}",salt,BackupCrypto.derive("sample-pass".toCharArray(),salt))
        assertTrue(BackupCrypto.isEncrypted(text))
        assertEquals("{\"a\":1}",BackupCrypto.decrypt(text,"sample-pass".toCharArray()))
        assertNull(BackupCrypto.decrypt(text,"other-pass".toCharArray()))
    }

    @Test fun theVerseOfTheDayIsShortKnownAndStaysForTheDay() {
        val d=Mushaf.load(app)
        val start=LocalDate.of(2026,12,14).toEpochDay()
        val verses=(0L until 60L).map {VerseOfDay.pick(d,start+it)}
        assertTrue(verses.all {it.page in 1..604 && it.text.length in 25..400 && it.reference.contains(": ")})
        assertTrue("a different verse on most days",verses.map {it.reference}.distinct().size>=55)
        assertTrue(verses.all {v->d.page(v.page).any {d.displayText(it)==v.text}})
        assertEquals(VerseOfDay.today(app),VerseOfDay.today(app))
    }

    private fun shown(v: android.widget.RemoteViews): View=v.apply(app,FrameLayout(app))
    private fun View.text(id: Int)=findViewById<TextView>(id).text.toString()

    @Test fun theThreeSmallWidgetsDraw() {
        val p=app.runtime.preferences
        listOf(QuickWidgets.now(app,p),QuickWidgets.verse(app,p),QuickWidgets.adhkar(app,p)).forEach {
            val view=shown(it)
            assertTrue(view.text(R.id.quick_label).isNotBlank());assertTrue(view.text(R.id.quick_text).isNotBlank())
        }
        // The text stays readable on a background made fully transparent or not.
        shown(QuickWidgets.verse(app,p.copy(widgetOpacity=0,widgetTheme=WidgetTheme.LIGHT)))
    }

    @Test fun aTapOnTheAdhkarWidgetCountsOnlyTheDhikrShown() {
        val items=Adhkar.morning
        fun tap(index: Int) {
            AdhkarWidget().onReceive(app,Intent(app,AdhkarWidget::class.java).setAction(AdhkarWidget.TAP).putExtra("category","morning").putExtra("index",index))
            prayerExecutor.submit {}.get()
        }
        tap(0)
        val after=AdhkarProgressStore.remaining(app,"morning",items.size)!!
        assertEquals(items[0].count-1,after[0])
        // Ayat al-Kursi is said once: a second tap that was already on its way leaves the next dhikr alone.
        tap(0)
        assertEquals(after,AdhkarProgressStore.remaining(app,"morning",items.size))
        tap(1)
        assertEquals(items[1].count-1,AdhkarProgressStore.remaining(app,"morning",items.size)!![1])
    }

    @Test fun theFirstCityComesFromThePhonesClock() {
        assertEquals("EG",CityCatalog.guess(app,"Africa/Cairo")?.countryCode)
        assertEquals("Asia/Karachi",CityCatalog.guess(app,"Asia/Karachi")?.zone)
        assertEquals("Asia/Dubai",CityCatalog.guess(app,"Asia/Dubai")?.zone)
        assertNull(CityCatalog.guess(app,"Etc/UTC"))
    }

    @Test fun theSecondCityIsOneTapAwayWhenTravelling() {
        val home=Cities.all.first {it.zone=="Asia/Riyadh"};val away=Cities.all.first {it.zone=="Europe/London"}
        TravelHome.clear(app)
        app.runtime.update(app.runtime.preferences.copy(city=home,secondCity=away))
        NotificationActionReceiver().onReceive(app,Intent(app,NotificationActionReceiver::class.java).setAction(PrayerNotifications.USE_SECOND))
        prayerExecutor.submit {}.get()
        // A write the computer refused is said, so that it is not taken for the app's own fault.
        assertEquals(app.runtime.error.orEmpty(),away.name,app.runtime.preferences.city.name)
        // The city left behind is kept in the settings now, and one tap goes back to it.
        assertEquals(home.name,app.runtime.preferences.homeCity?.name)
        NotificationActionReceiver().onReceive(app,Intent(app,NotificationActionReceiver::class.java).setAction(PrayerNotifications.RETURN_HOME))
        prayerExecutor.submit {}.get()
        assertEquals(home.name,app.runtime.preferences.city.name)
        assertNull(app.runtime.preferences.homeCity)
    }

    @Test fun theHomeCityOfAnOlderVersionIsStillReturnedTo() {
        val home=Cities.all.first {it.zone=="Asia/Riyadh"};val away=Cities.all.first {it.zone=="Europe/London"}
        TravelHome.save(app,home)
        app.runtime.update(app.runtime.preferences.copy(city=away,homeCity=null))
        NotificationActionReceiver().onReceive(app,Intent(app,NotificationActionReceiver::class.java).setAction(PrayerNotifications.RETURN_HOME))
        prayerExecutor.submit {}.get()
        assertEquals(home.name,app.runtime.preferences.city.name)
        assertNull(TravelHome.read(app))
    }
}
