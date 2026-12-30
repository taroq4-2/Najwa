package org.najwa.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.Adhkar
import org.najwa.app.ui.DhikrTell
import org.najwa.app.ui.plainKey
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant

/** The changing adhkar and the one count behind the pages, the tasbeeh and the widget. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class DhikrPlatformTest {
    private lateinit var app: NajwaApplication
    /** Ten in the morning of today: no hour has its own adhkar then, so the result never depends on when the tests run. */
    private val now: Instant by lazy {app.runtime.preferences.city.zoneId.let {java.time.LocalDate.now(it).atTime(10,0).atZone(it).toInstant()}}
    private val today get()=WorshipDay.today(app,now)
    private val short="سُبْحَانَ اللَّهِ وَبِحَمْدِهِ"
    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication
        WorshipStore.clear(app);WorshipSettingsStore.write(app,WorshipSettings())
        (WorshipBackup.PREFERENCES+"dhikr_widget").forEach {app.getSharedPreferences(it,0).edit().clear().commit()}
    }
    private fun counting(target: Int=3)=app.runtime.preferences.copy(hideDetails=false,dhikr=DhikrPlan(tap=DhikrTap.COUNT,target=target,moment=false,around=false))

    @Test fun aTouchInTheWidgetIsCountedOnceAndStopsAtItsTarget() {
        val p=counting()
        assertEquals(DhikrNow.Touch.COUNTED,DhikrNow.say(app,p,short,now));assertEquals(DhikrNow.Touch.COUNTED,DhikrNow.say(app,p,short,now))
        val d=p.dhikr.find(short)!!
        assertEquals(2,DhikrNow.said(app,d,null,p.dhikr,today)!!.count)
        assertEquals(DhikrNow.Touch.COMPLETE,DhikrNow.say(app,p,short,now))
        assertTrue(DhikrNow.said(app,d,null,p.dhikr,today)!!.full)
        assertEquals("the day's tasbeeh has them all",3,TasbeehStore.today(app,today))
        // One more touch brings another dhikr, and counts nothing.
        val before=DhikrNow.skip(app,p,now)
        assertEquals(DhikrNow.Touch.NOTHING,DhikrNow.say(app,p,short,now))
        assertEquals(before+1,DhikrNow.skip(app,p,now));assertEquals(3,TasbeehStore.today(app,today))
    }
    @Test fun theDhikrUnderTheFingerStaysWhileItIsCounted() {
        val p=counting(33);DhikrNow.say(app,p,short,now)
        repeat(3) {i->assertEquals(short,DhikrNow.shown(app,p,p.dhikr,now.plusSeconds(60L*i),320f,150f,moment=null).text)}
        assertNull(DhikrNow.held(app,now.plusSeconds(181)))
    }
    @Test fun aLongDuaIsNotCountedButPassesOn() {
        val p=counting();val dua=Adhkar.quranDuas.first()
        assertNull(DhikrNow.said(app,dua,null,p.dhikr,today));assertEquals(DhikrNow.Touch.NOTHING,DhikrNow.say(app,p,dua.text,now));assertEquals(0,TasbeehStore.today(app,today))
    }
    @Test fun hiddenDetailsHideTheCountAndThePersonsWords() {
        val p=counting().copy(hideDetails=true,dhikr=DhikrPlan(tap=DhikrTap.COUNT,own=listOf("كلماتي"),sources=setOf(DhikrSource.OWN)))
        assertEquals(DhikrTap.NEXT,DhikrNow.tap(p));assertTrue(DhikrNow.forAll(p).own.isEmpty())
        assertTrue(DhikrArt.secret(p,Dhikr("كلماتي",1,"")))
    }
    @Test fun nextIsOfTheDayAlone() {
        val p=counting();DhikrNow.next(app,p,now);DhikrNow.next(app,p,now)
        assertEquals(2,DhikrNow.skip(app,p,now));assertEquals(0,DhikrNow.skip(app,p,now.plusSeconds(86_400)))
    }

    @Test fun aPageIsCountedFromOutsideInItsOwnCount() {
        val i=Adhkar.morning.indexOfFirst {it.count==3};val at=DhikrPlace(DhikrCategory.MORNING,i)
        assertEquals(3,AdhkarProgressStore.left(app,at,today));assertEquals(2,AdhkarProgressStore.say(app,at,today));assertEquals(1,AdhkarProgressStore.say(app,at,today))
        assertEquals(0,AdhkarProgressStore.say(app,at,today));assertEquals("never below nothing",0,AdhkarProgressStore.say(app,at,today))
        assertEquals(0,AdhkarProgressStore.remaining(app,"morning",Adhkar.morning.size,today)!![i])
    }
    @Test fun theMosqueBeginsAgainAfterAWholeReading() {
        val c=DhikrCategory.MOSQUE;AdhkarProgressStore.saveRemaining(app,c.key,Adhkar.mosque.map {0},today)
        assertTrue(AdhkarProgressStore.beginsAgain(app,c,null,today));assertEquals(Adhkar.mosque[0].count,AdhkarProgressStore.left(app,DhikrPlace(c,0),today))
        AdhkarProgressStore.saveRemaining(app,"morning",Adhkar.morning.map {0},today);assertFalse(AdhkarProgressStore.beginsAgain(app,DhikrCategory.MORNING,null,today))
    }

    @Test fun theTasbeehTakesTheWordsOfADhikr() {
        TasbeehStore.write(app,TasbeehStore.State(phrase=2,count=12,target=100))
        val words=Adhkar.shortDhikr.first {AdhkarBook.tasbeehWords(it.text)!=null && it.text !in Adhkar.tasbeeh}.text
        TasbeehStore.start(app,words);TasbeehStore.read(app).let {assertEquals(words,it.currentWords);assertEquals(0,it.count);assertEquals(100,it.target)}
        repeat(4) {TasbeehStore.tap(app,today)}
        // Asked for again, its count goes on; one of the seven phrases is chosen by its place.
        TasbeehStore.start(app,words);assertEquals(4,TasbeehStore.read(app).count)
        TasbeehStore.start(app,Adhkar.tasbeeh[3]);TasbeehStore.read(app).let {assertEquals("",it.words);assertEquals(3,it.phrase);assertEquals(0,it.count)}
    }
    @Test fun whatWasChosenBeforeIsKept() {
        app.getSharedPreferences("adhkar_view",0).edit().putBoolean("list",true).commit();app.getSharedPreferences("adhkar",0).edit().putFloat("textScale",1.3f).commit()
        val l=AdhkarLook.read(app);assertTrue(l.list);assertEquals(1.3f,l.scale,.001f);assertEquals(LockFont.GEEZA,l.font);assertTrue(l.colors)
        AdhkarLook.write(app,l.copy(list=false,spacing=9f));AdhkarLook.read(app).let {assertFalse(it.list);assertEquals(2.4f,it.spacing,.001f)}
    }

    @Test fun aLinkNamesTheDhikrWithoutItsWords() {
        val mine="دعائي الخاص";val plan=DhikrPlan(own=listOf(mine));val link=NajwaLink.dhikr(dhikrKey(mine))
        assertFalse(mine in link)
        assertEquals(mine,plan.linked((NajwaLink.parse(link) as Door.OneDhikr).key)?.text)
        assertNull(DhikrPlan().linked(dhikrKey(mine)))
    }
    @Test fun everyDhikrOfThePlanIsDrawnWhole() {
        val plan=DhikrPlan(sources=setOf(DhikrSource.QURAN,DhikrSource.SUNNAH,DhikrSource.SHORT))
        val all=DhikrDeck.pool(plan)
        assertTrue(all.size>60)
        LockFont.entries.filter {it!=LockFont.SERIF}.forEach {f->all.forEach {d->assertTrue("$f: ${d.text.take(30)}",DhikrArt.fitsAnywhere(app,plan.copy(font=f),d))}}
    }
    @Test fun theWidgetIsDrawnInEverySizeAndPaper() {
        val p=counting();val look=p.dhikr
        DhikrPaper.entries.forEach {paper->listOf(150f to 150f,320f to 150f,320f to 324f).forEach {(w,h)->listOf(true,false).forEach {day->
            val plan=look.copy(paper=paper);val d=DhikrNow.shown(app,p.copy(dhikr=plan),plan,now,w,h,moment=null)
            val b=DhikrArt.widget(DhikrArt.Look(app,plan,p,day),d,w,h,DhikrSaid(1,3),density=2f)
            assertEquals((w*2).toInt(),b.width);assertEquals((h*2).toInt(),b.height)
        }}}
        assertNotNull(DhikrWidget.view(app,p,7,320f,150f,now,false).apply(app,null))
    }
    @Test fun searchReadsWordsWithoutTheirMarks() {
        assertEquals("سبحان الله وبحمده",plainKey(short));assertEquals("البقره 201",plainKey("البقرة ٢٠١"))
        assertTrue(DhikrTell.name(Adhkar.quranDuas[0]).length<=28)
    }
}
