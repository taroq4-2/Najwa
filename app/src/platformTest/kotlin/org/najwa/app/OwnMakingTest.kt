package org.najwa.app

import android.content.Context
import android.widget.FrameLayout
import android.widget.ImageView
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.QuizModel
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.Instant

/** What people make themselves: widgets from an empty board, lessons for their children; and the library of adhkar. */
@RunWith(RobolectricTestRunner::class) @Config(sdk=[35],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class OwnMakingTest {
    private val app=RuntimeEnvironment.getApplication() as NajwaApplication
    @Before fun clean() {listOf(CanvasStore.FILE,KidsStore.FILE,"quiz.json","quiz-runs.json",TahfizStore.FILE).forEach {java.io.File(app.filesDir,it).delete()};app.getSharedPreferences("tahfiz_gate",Context.MODE_PRIVATE).edit().clear().commit()}

    // ── Boards ──
    @Test fun aBoardComesBackFromItsFileAsItWasMade() {
        val part=CanvasPart(kind=CanvasKind.DRAW,x=300.0,y=200.0,w=250.0,h=90.0,turn=33.0,color=0x80123456.toInt(),color2=-1,alpha=70,line=9.0,shadow=40,strokes=listOf(CanvasStroke(listOf(0f,0f,.5f,1f,1f,0f))),locked=true)
        val d=CanvasDesign(name="لوحتي",frame=CanvasFrame.CARD,ground=CanvasGround(1,null,45,60,10,4.0,2,CanvasPattern.WAVES,3,150,"a.png",40),parts=listOf(part,CanvasPart(text="سطر\nوسطر",value=CanvasValue.ISHA,say=CanvasSay.BOTH,font=LockFont.NILE,bold=true,align=CanvasAlign.END,hidden=true)),door="log").sanitized()
        CanvasStore.save(app,listOf(d));assertEquals(listOf(d),CanvasStore.all(app))
    }
    @Test fun everyBoardToBeginWithIsDrawnInEverySizeAndTellsItself() {
        val now=Instant.parse("2026-12-29T12:00:00Z");val p=Preferences()
        for((name,d) in CanvasDesign.starts())for((w,h) in listOf(300f to 150f,140f to 140f,360f to 80f,110f to 240f)) {
            val data=CanvasArt.data(app,d,now,p);val v=CanvasWidget.view(app,1,d,data,w,h).apply(app,FrameLayout(app))
            assertNotNull(name,v.findViewById<ImageView>(R.id.canvas_art).drawable);if(name!="blank")assertTrue(name,CanvasArt.spoken(app,d,data).length>4)
            assertTrue("it is drawn again in its time",data.nextChange(CanvasArt.asDesign(d))>now)
        }
    }
    @Test fun everyKindOfPieceEveryValueAndEveryShapeCanBeDrawn() {
        val now=Instant.parse("2026-12-29T03:00:00Z")
        val parts=CanvasValue.entries.flatMap {v->CanvasSay.entries.map {CanvasPart(kind=CanvasKind.VALUE,value=v,say=it,turn=20.0)}}+CanvasShape.entries.flatMap {listOf(CanvasPart(kind=CanvasKind.SHAPE,shape=it),CanvasPart(kind=CanvasKind.SHAPE,shape=it,line=6.0,color2=5,shadow=50))}+
            CanvasValue.shares.flatMap {listOf(CanvasPart(kind=CanvasKind.BAR,value=it),CanvasPart(kind=CanvasKind.RING,value=it))}+CanvasPart(kind=CanvasKind.PICTURE,picture="missing.png")+CanvasPart(kind=CanvasKind.SIGN)+CanvasPart(kind=CanvasKind.DRAW)
        for(some in parts.chunked(CanvasDesign.MAX_PARTS))for(g in CanvasPattern.entries) {
            val d=CanvasDesign(ground=CanvasGround(pattern=g),parts=some);CanvasWidget.view(app,1,d,CanvasArt.data(app,d,now,Preferences()),280f,140f).apply(app,FrameLayout(app))
        }
    }
    @Test fun whatIsPersonalIsNotToldOnABoardWithHiddenDetails() {
        val d=CanvasDesign(parts=listOf(CanvasPart(kind=CanvasKind.TEXT,text="سر"),CanvasPart(kind=CanvasKind.VALUE,value=CanvasValue.PRAYED,say=CanvasSay.BOTH)));val said=CanvasArt.spoken(app,d,CanvasArt.data(app,d,Instant.now(),Preferences(hideDetails=true)))
        assertFalse("سر" in said);assertFalse(said.any(Char::isDigit))
    }
    @Test fun aBoardSpoiledInItsFileNeitherCrashesNorTakesTheOthers() {
        CanvasStore.save(app,listOf(CanvasDesign(name="سليمة")));val f=java.io.File(app.filesDir,CanvasStore.FILE);val j=org.json.JSONObject(f.readText())
        j.getJSONArray("boards").put(org.json.JSONObject("""{"id":"x","frame":"?","parts":[{"kind":"VALUE","x":1e99,"w":-5,"strokes":[[1]],"turn":"a"},5],"ground":{"round":900}}""")).put(7);f.writeText(j.toString())
        val all=CanvasStore.all(app);assertEquals(2,all.size);assertEquals("سليمة",all[0].name);assertTrue(all[1].parts.all {it.w>=CanvasPart.MIN && it.x in 0.0..1000.0});assertEquals(100,all[1].ground.round)
    }

    // ── Lessons for children ──
    private val lesson=KidsLesson(title="الوضوء",text="نبدأ بالنية",questions=listOf(KidsQuestion(text="بماذا نبدأ؟",options=listOf("بالنية","بالقدمين"),answer=0,note="أحسنت"),KidsQuestion(text="How many?",options=listOf("1","2","3"),answer=2),KidsQuestion(text="ناقص",options=listOf("أ",""))))
    @Test fun aLessonIsKeptSharedAndAskedWithoutTouchingTheChallenge() = kotlinx.coroutines.runBlocking {
        KidsStore.save(app,lesson);val l=KidsStore.all(app).single();assertEquals(lesson.sanitized(),l);assertEquals("only what is whole is asked",2,l.ready.size)
        QuizModel.restore(app,QuizState());assertTrue(QuizModel.own(app,l.id))
        val before=QuizModel.state;var to: Screen?=null
        while(to==null) {val r=QuizModel.runs.getValue(QuizRun.Kind.OWN);assertTrue(r.isValid);QuizModel.answer(app,QuizRun.Kind.OWN,r.question.answer);to=QuizModel.next(app,QuizRun.Kind.OWN)}
        assertEquals(Screen.QUIZ_END,to);assertEquals("nothing of it is counted among Najwa's questions",before,QuizModel.state);assertEquals(3,KidsStore.find(app,l.id)!!.stars)
        val sent=KidsStore.importText(KidsStore.exportText(l))!!;assertNotEquals(l.id,sent.id);assertEquals(l.questions.map {it.text},sent.questions.map {it.text});assertEquals(0,sent.stars);assertNull(KidsStore.importText("{}"));assertNull(KidsStore.importText("x"))
    }
    @Test fun aLessonLeftOnTheWayIsStillThereAfterTheAppIsClosed() = kotlinx.coroutines.runBlocking {
        KidsStore.save(app,lesson);QuizModel.restore(app,QuizState());QuizModel.own(app,lesson.id);val r=QuizModel.runs.getValue(QuizRun.Kind.OWN)
        Thread.sleep(900) // the model's own writing ends first
        QuizStore.saveRuns(app,mapOf(QuizRun.Kind.OWN to r));assertEquals(r,QuizStore.runs(app)[QuizRun.Kind.OWN])
    }

    // ── The library ──
    @Test fun theLibraryHoldsMoreThanThreeHundredEachWithItsSource() {
        val all=DhikrLibrary.all(app);assertTrue("${DhikrLibrary.count(app)}",DhikrLibrary.count(app)>300);assertTrue(DhikrDoor.entries.all {d->all.any {it.door==d}})
        for(d in all) {
            assertTrue(d.dhikr.text,d.dhikr.source.any(Char::isDigit) && d.dhikr.text.any {it in '\u064B'..'\u0652'} && !d.dhikr.text.contains('"') && d.dhikr.count in 1..100)
            if(d.door!=DhikrDoor.QURAN)assertTrue(d.dhikr.source,listOf("البخاري","مسلم").any {it in d.dhikr.source} || "صحّحه الألباني" in d.dhikr.source || "حسّنه الألباني" in d.dhikr.source)
        }
        assertEquals("none is there twice",all.size,all.map {DhikrLibrary.letters(it.dhikr.text)}.toSet().size);assertTrue(all.none {n->DhikrLibrary.daily.any {DhikrLibrary.letters(it.text)==DhikrLibrary.letters(n.dhikr.text)}})
    }
    @Test fun itsVersesAreTheMushafs() {
        val mushaf=app.assets.open("quran/quran-hafs.txt").bufferedReader().readLines().filter {!it.startsWith("#")}.map {bare(it.substringAfterLast('|'))}
        for(d in DhikrLibrary.all(app).filter {it.door==DhikrDoor.QURAN})assertTrue(d.dhikr.text,mushaf.any {bare(d.dhikr.text) in it})
    }
    /** The letters alone; the mushaf writes «ءَا» where today's hand writes «آ». */
    private fun bare(s: String)=s.replace("ءَا","").filter {it in 'ء'..'ي' && it !in "اآأإـ"}
    @Test fun aWordFindsItsDhikrWithoutMarks() {assertTrue(DhikrLibrary.search(app,"الاستسقاء").isNotEmpty());assertTrue(DhikrLibrary.search(app,"عضدي ونصيري").isNotEmpty());assertTrue(DhikrLibrary.searchDaily("اعوذ برب الفلق").isNotEmpty());assertTrue(DhikrLibrary.search(app,"zzz").isEmpty())}

    // ── The parent's code ──
    @Test fun afterFiveWrongCodesEvenTheRightOneWaits() {
        TahfizStore.setCode(app,"4321");repeat(4) {assertFalse(TahfizStore.tryCode(app,"0000"))};assertEquals(0,TahfizStore.codeWait(app));assertFalse(TahfizStore.tryCode(app,"1111"))
        assertTrue(TahfizStore.codeWait(app) in 1..30_000);assertFalse("while it lasts nothing is tried",TahfizStore.tryCode(app,"4321"))
        org.robolectric.shadows.ShadowSystemClock.advanceBy(java.time.Duration.ofSeconds(31));assertEquals(0,TahfizStore.codeWait(app))
        assertFalse(TahfizStore.tryCode(app,"2222"));assertTrue("longer the next time",TahfizStore.codeWait(app)>30_000)
        org.robolectric.shadows.ShadowSystemClock.advanceBy(java.time.Duration.ofSeconds(61));assertTrue(TahfizStore.tryCode(app,"4321"));assertFalse(TahfizStore.tryCode(app,"0000"));assertEquals("begun anew",0,TahfizStore.codeWait(app))
    }
    // ── The next prayer at the head of home, and the phone's leave to work ──
    @Test fun theCardsStyleIsKeptAndOlderFilesHaveItWhole() {
        assertEquals(HeroStyle.SHORT,PreferencesCodec.decode(PreferencesCodec.encode(Preferences(homeHero=HeroStyle.SHORT))).homeHero)
        assertEquals(HeroStyle.FULL,PreferencesCodec.decode(PreferencesCodec.encode(Preferences()).apply {remove("homeHero")}).homeHero)
    }
    @Test fun theOrdinaryBatterySettingIsNoFault() {
        app.runtime.update(app.runtime.preferences.copy(adhanNotifications=true));assertFalse(HealthIssue.BATTERY in healthIssues(app,app.runtime))
        org.robolectric.Shadows.shadowOf(app.getSystemService(android.app.ActivityManager::class.java)).setBackgroundRestricted(true);assertTrue(HealthIssue.BATTERY in healthIssues(app,app.runtime))
    }
}
