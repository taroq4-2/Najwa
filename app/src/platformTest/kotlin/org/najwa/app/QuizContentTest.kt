package org.najwa.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.QuizPaper
import org.najwa.app.ui.QuizPress
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.LocalDate

/** The lessons and the questions packed in the app, asked of the real mushaf; and what is kept of them on the phone. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class QuizContentTest {
    private lateinit var app: NajwaApplication
    private val m by lazy {Mushaf.load(app).words};private val bank by lazy {QuizStore.bank(app)}
    @Before fun prepare() {app=RuntimeEnvironment.getApplication() as NajwaApplication}
    private fun rng(n: Int)=SeededRandom(n.toULong())

    @Test fun passagesComeFromTheMushafAsTheyAre() {
        assertEquals(m.verses[m.surahs[111].start].text,m.passage("112:1"));assertEquals(5,m.passage("112:1-4")!!.split('\uFD3F').size)
        val whole=m.passage("4:103")!!;val part=m.passage("4:103","3-9")!!;assertTrue(part in whole);assertNotEquals(whole,part)
        assertNull(m.passage("112:5"));assertNull(m.passage("112:1","1-40"));assertNull(m.passage("112:1-2","1-2"))
    }
    /** Every reference opens, every verse is there, every hadith outside the two Sahihs has its grade. */
    @Test fun theAppsOwnLessons() {
        val l=LearnStore.library(app);assertEquals(29,l.doors.size);assertEquals(110,l.doors.sumOf {it.branches.size});assertEquals(367,l.order.size)
        for(id in l.order) {val x=l.lesson(id)!!
            for(b in x.body) {
                b.verse?.let {assertNotNull(id,m.passage(it,b.words))}
                for(r in b.refs+listOfNotNull(b.hadith))when(val ref=LearnRef.of(r)) {
                    is LearnRef.Verse->assertTrue(id,ref.to<=m.surahs[ref.sura-1].verses);is LearnRef.Hadith->if(ref.book!="bukhari" && ref.book!="muslim")assertNotNull("$id $r has no grade",l.grades[r])
                    is LearnRef.Source->assertTrue(id,ref.index<x.books.size);null->fail("$id $r")
                }
            }
            for(b in x.books)assertNotNull(id,b.page)
        }
    }
    @Test fun theAppsOwnQuestions() {
        val raw=JSONArray(app.assets.open("learn/quiz.json").use {it.readBytes()}.toString(Charsets.UTF_8));assertEquals(1261,raw.length());assertEquals("none is left out",raw.length(),bank.questions.size)
        assertTrue(bank.questions.all {it.isValid});val l=LearnStore.library(app);for(q in bank.questions)q.lesson?.let {assertNotNull(q.id,l.lesson(it))}
        for(q in bank.questions)q.verse?.let {assertNotNull(q.id,m.passage(it))}
        assertEquals(10,bank.forChildren(QuizState(),rng(3)).size);assertTrue(bank.forChildren(QuizState(),rng(3)).all {it.kid});assertEquals(445,bank.questions.count {it.kid})
    }
    @Test fun aTestHasItsNumberItsLevelAndNoRepeat() {
        for(level in QuizLevel.entries)for(count in QuizState.COUNTS) {val q=bank.pick(QuizState(count=count),level,m,rng(5))
            assertEquals(count,q.size);assertEquals(count,q.map {it.id}.toSet().size);assertTrue(q.all {it.level==level && it.isValid});assertEquals("every subject is asked about",QuizTopic.entries.toSet(),q.map {it.topic}.toSet())}
    }
    @Test fun questionsMadeFromTheMushafAreTrue() {
        val r=rng(3);val kinds=HashSet<Char>();val ids=HashSet<String>()
        for(level in QuizLevel.entries)for(q in QuizMaker.make(120,level,m,emptyMap(),emptySet(),r)) {
            assertTrue(q.id,q.isValid);ids+=q.id;val right=q.options[q.answer];val (sura,aya)=q.verse!!.split(':').map {it.toInt()};val s=m.surahs[sura-1];kinds+=q.id[2]
            when(q.id[2]) {
                's'->{assertEquals(s.name,right);assertEquals(m.verses[s.start+aya-1].text,q.quote);assertEquals(setOf(sura),m.verses.filter {it.text==q.quote}.map {it.sura}.toSet())}
                'n'->assertEquals(s.name,right)
                'v'->{assertEquals(m.verses[s.start+aya-1].text,right);assertEquals(m.verses[s.start+aya-2].text,q.quote);assertTrue(q.options.all {o->m.verses.any {it.text==o}})}
                'c'->assertEquals(QuranText.ayaNumber(s.verses),right);'p'->assertEquals(QuranText.ayaNumber(s.number),right)
                'j'->assertEquals(QuranText.ayaNumber((1..30).last {m.verseOfJuz(it)<=s.start}),right);else->fail(q.id)
            }
        }
        assertEquals(setOf('s','n','v','c','p','j'),kinds);assertTrue(ids.size>300)
    }
    /** Someone who learns from what was missed, over many tests: always new, misses back before long, and nothing worn out. */
    @Test fun everyTestIsNewAndMissesReturn() {
        for(level in QuizLevel.entries) {
            val r=rng(level.number*10);var s=QuizState();val mine=bank.questions.filter {it.level==level}.map {it.id}.toSet();val tests=maxOf(60,mine.size*2/3);val last=HashMap<String,Pair<Int,Boolean>>();val asked=HashMap<String,Int>();val missed=ArrayList<Int>();val known=ArrayList<Int>()
            for(n in 0 until tests) {val t=bank.pick(s,level,m,r,day=20_000+n);assertEquals(10,t.map {it.id}.toSet().size)
                if(n<9)assertTrue("$level $n",t.count {it.id !in last}>=7)
                for(x in t) {asked.merge(x.id,1,Int::plus);last[x.id]?.let {(d,ok)->(if(ok) known else missed)+=20_000+n-d};val right=r.below(100)<(if(x.id in last) 85 else 65);last[x.id]=20_000+n to right;s=s.note(QuizAnswer(x,if(right) x.answer else (x.answer+1)%4),20_000+n)}
            }
            assertTrue("$level: all asked",asked.keys.containsAll(mine));assertTrue(known.min()>=4);assertTrue(missed.min()>=1);assertTrue(missed.sorted()[missed.size/2]*2<known.sorted()[known.size/2]);assertTrue(asked.values.max()<=tests/5)
        }
    }
    @Test fun aFamilyIsAskedEvenly() {
        val r=rng(12)
        for(level in QuizLevel.entries)for(n in QuizFamily.PEOPLE)for(each in QuizFamily.LENGTHS)for(quran in listOf(m,null)) {val l=bank.family(QuizState(),n,each,level,quran,r);val name="$n people, $each each, $level"
            assertEquals(name,n*each,l.size);assertEquals(name,l.size,l.map {it.id}.toSet().size);assertTrue(l.chunked(n).all {it.map {q->q.topic}.toSet().size==1})}
    }
    @Test fun surahsAndPagesAreAskedAboutThemselves() {
        val offered=MushafQuiz.surahs(bank,m);for(n in listOf(1,2,18,36,67,78,114))assertTrue("$n",n in offered);for(n in listOf(103,108,110,112))assertFalse("$n",n in offered)
        for(n in 1..114) {val q=MushafQuiz.ask(n,bank,m,emptyList(),rng(n));if(n !in offered) {assertTrue("$n",q.isEmpty());continue}
            assertTrue("$n: ${q.size}",q.size in MushafQuiz.LEAST..MushafQuiz.MOST);assertTrue(q.all {it.isValid});assertTrue("$n",q.count {it.restsOnVerse}>=MushafQuiz.LEAST);assertTrue(q.all {it.options[it.answer]!=m.surahs[n-1].name})}
        assertTrue(MushafQuiz.ask(0,bank,m,emptyList(),rng(1)).isEmpty());assertTrue(MushafQuiz.ask(115,bank,m,emptyList(),rng(1)).isEmpty())
        assertFalse(MushafQuiz.enough(emptySet(),m));assertFalse(MushafQuiz.enough(setOf(0,605,-3),m));assertFalse("one long verse",MushafQuiz.enough(setOf(48),m))
        val pages=setOf(582,583);val q=MushafQuiz.ask(pages,m,emptyList(),rng(8));assertEquals(10,q.size);for(x in q) {val (s,a)=x.verse!!.split(':').map {it.toInt()};assertTrue(x.id,m.pageOf(m.surahs[s-1].start+a-1) in pages)}
    }

    // ── What is kept ──
    private fun answers(n: Int)=bank.questions.take(10).mapIndexed {i,q->QuizAnswer(q,if(i<n) q.answer else (q.answer+1)%4)}
    @Test fun theStateIsKeptWholeAndOneBrokenPartLosesItselfOnly() {
        val s=QuizState(name="سارة",count=20,seconds=30,topics=setOf(QuizTopic.FIQH,QuizTopic.SAHABA)).record(QuizResult("r1",1_798_000_000_000,QuizLevel.EASY,"سارة",answers(7),100,"night",listOf(QuizTopic.FIQH))).copy(daily=mapOf(LocalDate.of(2026,12,25) to true))
        assertEquals(s,QuizStore.state(JSONObject(QuizStore.json(s).toString())))
        val o=QuizStore.json(s).put("completions","x").put("look",7).put("family",JSONObject().put("names",JSONArray(listOf("أ",7,"ن".repeat(90),"ب","ج","د"))).put("each",4).put("level","x"))
        o.getJSONObject("memory").put("bad",JSONObject().put("t","nothing"));val odd=QuizStore.state(JSONObject(o.toString()))
        assertEquals(s.results,odd.results);assertEquals("woven",odd.look);assertTrue(odd.completions.isEmpty());assertEquals(5,odd.family.each);assertEquals(4,odd.family.names.size);assertEquals(s.memory,odd.memory)
        // Whoever had chosen every subject before there were more of them has them all still.
        val six=JSONObject().put("topics",JSONArray(listOf("quran","aqeedah","hadith","fiqh","seerah","adab")));assertEquals(QuizTopic.entries.toSet(),QuizStore.state(six).topics)
    }
    @Test fun questionsLeftOnTheWayAreKeptAndGoIntoTheBackup() {
        val q=bank.questions.take(6);val run=QuizRun(QuizRun.Kind.FAMILY,QuizLevel.EASY,q,players=listOf("أ","ب"),at=1,answers=listOf(QuizAnswer(q[0],null)),spent=3.5)
        QuizStore.saveRuns(app,mapOf(run.kind to run));assertEquals(mapOf(run.kind to run),QuizStore.runs(app))
        val s=QuizState(name="سارة");QuizStore.save(app,s);LearnStore.save(app,LearnState(kids=true,saved=listOf("salah.1.1")))
        val copy=WorshipBackup.export(app);QuizStore.save(app,QuizState());LearnStore.save(app,LearnState());assertTrue(WorshipBackup.restore(app,JSONObject(copy.toString())))
        assertEquals("سارة",QuizStore.load(app).name);assertEquals(listOf("salah.1.1"),LearnStore.load(app).saved)
    }
    @Test fun theReminderAsksOnceADay() {
        val day=LocalDate.of(2026,12,27);val p=Preferences();assertFalse(QuizReminder.words(app,day,p).isNullOrBlank())
        QuizStore.save(app,QuizState(daily=mapOf(day to false)));assertNull("answered, it is not asked again",QuizReminder.words(app,day,p))
    }
    /** The words of the certificate, for all its kinds: honest below sixty, never the word the owner took out, always the note at its foot. */
    @Test fun certificatesSayWhatTheyShould() {
        val p=Preferences()
        for(n in listOf(10,8,6,3)) {val d=QuizPaper.Test(QuizResult("r$n",1_798_000_000_000,QuizLevel.ADVANCED,"سارة",answers(n),60));val t=QuizPress.spoken(app,d,p)
            assertTrue(t,"سارة" in t && d.serial in t && "وثيقة تشجيعية يصدرها تطبيق نجوى، وليست مؤهلًا علميًا ولا إجازة" in t);assertFalse(t,"المختبَر" in t || "المختبر" in t);assertEquals(t,n<6,"وثيقة مشاركة" in t);assertTrue(t,"هـ" in t)}
        assertEquals("شهادة نجوى - متقدّم - سارة أحمد",QuizPress.fileName(app,QuizPaper.Test(QuizResult("r",0,QuizLevel.ADVANCED,"سارة/أحمد\u202E",answers(9),1))))
    }
}
