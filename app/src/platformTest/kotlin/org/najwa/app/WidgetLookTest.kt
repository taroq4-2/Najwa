package org.najwa.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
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
import java.time.Instant

/** One widget dressed otherwise than the rest, or telling of another city. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[26,36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class WidgetLookTest {
    private lateinit var app: NajwaApplication
    private lateinit var manager: AppWidgetManager
    private val cairo=City("القاهرة",30.0444,31.2357,"Africa/Cairo",countryCode="EG")
    private val now=Instant.parse("2026-11-07T09:00:00Z")
    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication;manager=AppWidgetManager.getInstance(app)
        app.getSharedPreferences("interface-language",0).edit().putString("language","ar").commit()
    }
    private fun place(kind: WidgetKind): Int {
        val id=shadowOf(manager).createWidget(kind.cls as Class<out android.appwidget.AppWidgetProvider>,R.layout.quick_widget)
        assertTrue("$kind",id in kind.ids(app));return id
    }

    @Test fun aLookIsKeptForItsOwnWidgetAlone() {
        val one=WidgetLook(WidgetTheme.LIGHT,40,Accent.GOLD,true)
        WidgetLooks.write(app,7,one);WidgetLooks.write(app,8,WidgetLook(second=true))
        assertEquals(one,WidgetLooks.read(app,7));assertEquals(WidgetLook(second=true),WidgetLooks.read(app,8));assertEquals(WidgetLook(),WidgetLooks.read(app,9))
        // What was never chosen follows the general settings, also when they change later.
        val p=Preferences(widgetTheme=WidgetTheme.DARK,widgetOpacity=90,accent=Accent.SKY)
        assertEquals(p,WidgetLook().on(p))
        val q=one.on(p);assertEquals(Triple(WidgetTheme.LIGHT,40,Accent.GOLD),Triple(q.widgetTheme,q.widgetOpacity,q.accent))
        WidgetLooks.write(app,7,WidgetLook());assertTrue(WidgetLooks.read(app,7).plain)
    }
    @Test fun spoiltLooksAreReadAsNone() {
        val store=app.getSharedPreferences("widget_looks",0)
        listOf("","|","||||||||","NOPE|abc|PINK|9","LIGHT|-900|JADE|2","LIGHT|99999999999|JADE").forEach {store.edit().putString("w3",it).commit();val l=WidgetLooks.read(app,3);assertTrue(it,(l.opacity ?: 0) in 0..100)}
    }
    @Test fun theSecondCityHasItsOwnTimesAndNoneOfWhatWasMeasuredHere() {
        val here=Preferences(offsets=mapOf(Prayer.FAJR to 9),elevation=700,secondCity=cairo)
        val there=WidgetLook(second=true).on(here)
        assertEquals("Africa/Cairo",there.city.zone);assertTrue(there.offsets.isEmpty());assertEquals(0,there.elevation);assertEquals(Method.EGYPTIAN,there.method)
        assertFalse(there.showIqamaCountdown)
        // A second city that was taken away leaves the widget with the first.
        assertEquals(here.city,WidgetLook(second=true).on(here.copy(secondCity=null)).city)
        val shown=WidgetKind.TIMES.draw(app,1,there,now,300,150).apply(app,FrameLayout(app))
        assertEquals("القاهرة",shown.findViewById<TextView>(R.id.widget_city).text.toString())
        val fajr=PrayerCalculator().calculate(java.time.LocalDate.of(2026,11,7),there).events.first {it.prayer==Prayer.FAJR}
        assertEquals(app.prayerLanguage().prayerTime(fajr.time,there),shown.findViewById<TextView>(R.id.widget_p0_time).text.toString())
    }
    @Test fun everyKindIsDrawnInEveryLook() {
        val p=Preferences(secondCity=cairo)
        val looks=listOf(WidgetLook(),WidgetLook(WidgetTheme.LIGHT,0,Accent.ROSE,true),WidgetLook(WidgetTheme.DARK,100,Accent.VIOLET),WidgetLook(WidgetTheme.AUTO,55,Accent.GOLD))
        assertEquals(14,WidgetKind.entries.size)
        for(k in WidgetKind.entries)for(l in looks) {
            val v=k.draw(app,1,l.on(p),now,300,if(k==WidgetKind.DAY)360 else 170).apply(app,FrameLayout(app));assertNotNull("$k $l",v)
            val back=listOf(R.id.quick_background,R.id.widget_backdrop,R.id.lock_card).firstNotNullOfOrNull {v.findViewById<ImageView?>(it)}
            if(k.card && k!=WidgetKind.DHIKR)assertEquals("$k",l.on(p).widgetOpacity*255/100,back!!.imageAlpha)
        }
    }
    @Test fun eachWidgetOnTheScreenWearsItsOwn() {
        val a=place(WidgetKind.LOG);val b=place(WidgetKind.LOG);val c=place(WidgetKind.QURAN)
        assertEquals(setOf(a,b,c),WidgetKind.placed(app).map {it.first}.toSet());assertEquals(WidgetKind.QURAN,WidgetKind.of(app,c));assertNull(WidgetKind.of(app,4040))
        WidgetLooks.write(app,b,WidgetLook(WidgetTheme.LIGHT,20,Accent.JADE))
        PrayerLogWidget.update(app)
        fun alpha(id: Int)=shadowOf(manager).getViewFor(id).findViewById<ImageView>(R.id.quick_background).imageAlpha
        assertEquals(20*255/100,alpha(b));assertEquals(PreferencesStore(app).read().widgetOpacity*255/100,alpha(a))
        WidgetLooks.write(app,4040,WidgetLook(second=true));WidgetLooks.tidy(app)
        assertTrue(WidgetLooks.read(app,4040).plain);assertFalse(WidgetLooks.read(app,b).plain)
    }
    @Test fun anotherVerseComesWithTheButtonAndStaysForTheDay() {
        val first=VerseOfDay.today(app);val second=VerseOfDay.next(app)
        assertNotEquals(first.text,second.text);assertEquals(second,VerseOfDay.today(app))
        assertEquals(12,(1..12).map {VerseOfDay.next(app).text}.toSet().size)
        val v=WidgetKind.VERSE.draw(app,1,Preferences(),now,200,110).apply(app,FrameLayout(app))
        assertEquals("آية أخرى",v.findViewById<View>(R.id.quick_next).contentDescription)
    }
    /** On Android 12 and later the look is reached from the widget's own menu, and nothing else differs. */
    @Test fun theDescriptionsDifferOnlyInTheirLook() {
        val old=java.io.File("src/main/res/xml");val new=java.io.File("src/main/res/xml-v31").listFiles()!!;assertEquals(12,new.size)
        val added=Regex("""android:(configure|widgetFeatures)="[^"]*"""");val space=Regex("\\s+")
        new.forEach {assertEquals(it.name,space.replace(java.io.File(old,it.name).readText()," ").trim(),space.replace(added.replace(it.readText(),"")," ").trim())}
    }
    @Test fun theLookPageAnswersOnlyForOurWidgets() {
        val stranger=org.robolectric.Robolectric.buildActivity(WidgetLookActivity::class.java,android.content.Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,555)).create()
        assertTrue(stranger.get().isFinishing);assertEquals(android.app.Activity.RESULT_CANCELED,shadowOf(stranger.get()).resultCode)
        val id=place(WidgetKind.TIMES)
        val ours=org.robolectric.Robolectric.buildActivity(WidgetLookActivity::class.java,android.content.Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id)).create()
        assertFalse(ours.get().isFinishing)
    }
}
