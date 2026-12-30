package org.najwa.app

import android.widget.RemoteViews
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant

/** Every home widget, at its smallest places, in seven languages and with larger words: nothing is cut to «…». */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class],qualifiers="w411dp-h891dp-xhdpi")
class WidgetFitTest {
    private lateinit var app: NajwaApplication
    private val city=City("المدينة المنورة",21.5,39.2,"Asia/Riyadh")
    @Before fun prepare() {app=RuntimeEnvironment.getApplication() as NajwaApplication}
    private fun sweep(tags: List<String>,scale: Float) {
        RuntimeEnvironment.setFontScale(scale)
        val lost=mutableListOf<String>();var before=0
        for(tag in tags) {
            app.getSharedPreferences("interface-language",0).edit().putString("language",tag).commit()
            app.getSystemService(android.app.LocaleManager::class.java).applicationLocales=android.os.LocaleList.forLanguageTags(tag)
            val p=Preferences(city=city);app.runtime.update(p)
            val events=PrayerCalculator().calculate(Instant.parse("2026-11-07T09:00:00Z").atZone(city.zoneId).toLocalDate(),p).events
            val moments=listOf(events.first {it.prayer==Prayer.MAGHRIB}.time.minusSeconds(300),events.first {it.prayer==Prayer.ISHA}.time.plusSeconds(300),events.first {it.prayer==Prayer.DHUHR}.time.plusSeconds(1500))
            fun check(name: String,w: Int,h: Int,v: RemoteViews) {
                before+=WidgetFit.cut(WidgetFit.laid(app,v,w,h)).size
                WidgetFit.cut(WidgetFit.laid(app,WidgetFit.fit(app,v,w,h),w,h)).forEach {t->lost+="$tag x$scale $name ${w}x$h ${runCatching {app.resources.getResourceEntryName(t.id)}.getOrDefault("?")} ${t.width}x${t.height} lines ${t.layout.lineCount}/${t.maxLines} bottom ${t.layout.height} size ${t.textSize}: ${t.text}"}
            }
            for(now in moments) {
                for((w,h) in listOf(50 to 50,110 to 100,110 to 250,260 to 110,180 to 210,180 to 260,280 to 180,360 to 240))check("prayer",w,h,PrayerWidget.views(app,p,now,w,h))
                val next=widgetPrayer(now,p)
                check("list",180,200,PrayerWidget.listViews(app,p,now,next,widgetColors(app,p)));check("minimal",110,80,PrayerWidget.minimalViews(app,p,now,next))
            }
            for(h in listOf(200,260,345,440))check("day",250,h,DayWidget.render(app,p,moments[0],h))
            check("now",150,130,QuickWidgets.now(app,p));check("adhkar",150,130,QuickWidgets.adhkar(app,p));check("hasanat",110,100,QuickWidgets.hasanat(app,p));check("veiled",150,100,QuickWidgets.veiled(app,p));check("verse",250,110,QuickWidgets.verse(app,p))
            check("log",180,120,PrayerLogWidget.views(app));check("tasbeeh",110,160,TasbeehWidget.views(app));check("quran",150,130,QuranWidget.views(app))
        }
        println("cut before fitting: $before");assertTrue(lost.distinct().joinToString("\n"),lost.isEmpty())
    }
    @Test fun arabicUrduAndEnglish()=sweep(listOf("ar","ur","en"),1f)
    @Test fun theOthers()=sweep(listOf("in","tr","bn","hi"),1f)
    @Test fun largerWords()=sweep(listOf("ar","bn","tr","en"),1.3f)
}
