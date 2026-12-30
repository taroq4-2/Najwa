package org.najwa.core

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

/** «بصيرة» and the challenge, as they are proven on the iPhone: lessons, tests, memory, families and certificates. */
class QuizTest {
    private val day = LocalDate.of(2026,12,24)
    private fun q(id: String, t: QuizTopic = QuizTopic.FIQH, l: QuizLevel = QuizLevel.EASY, answer: Int = 0) = QuizQuestion(id,t,l,"؟",listOf("أ","ب","ج","د"),answer,"م")

    // ── Lessons ──
    private fun lesson(id: String, title: String = "درس", text: String = "كلام قصير") = Lesson(id,title,"للصغير",listOf(LearnBlock(text=text,refs=listOf("4:103/14-20","muslim:8","s0")),LearnBlock(verse="51:56")),"عمل",listOf(LearnBook("كتاب","مؤلف","ص ١")))
    private fun library() = LearnLibrary(listOf(
        LearnDoor("a","باب","س","star",listOf(LearnBranch("a.1","فرع","س",listOf(lesson("a.1.1","الصلاة"),lesson("a.1.2"))),LearnBranch("a.2","فرع","س",listOf(lesson("a.2.1",text="عن الصَّلَاةِ"))))),
        LearnDoor("b","باب","س","star",listOf(LearnBranch("b.1","فرع","س",listOf(lesson("b.1.1"),lesson("a.1.1"))))),
        LearnDoor("c","باب","س","star",listOf(LearnBranch("c.1","فرع","س",listOf(Lesson("c.1.1","بلا مصدر","",listOf(LearnBlock(text="كلام")),"")))))))
    @Test fun references() {
        assertEquals(LearnRef.Verse(4,103,103),LearnRef.of("4:103/14-20"));assertEquals(LearnRef.Verse(112,1,4),LearnRef.of("112:1-4"))
        assertEquals(LearnRef.Hadith("abudawud",4252),LearnRef.of("abudawud:4252"));assertEquals(LearnRef.Source(2),LearnRef.of("s2"))
        for(bad in listOf("","115:1","2:0","2:5-3","ahmad:3","muslim:0","s","s-1","2","2:3:4","x:y")) assertNull(bad,LearnRef.of(bad))
    }
    @Test fun aStatementWithoutItsSourceIsNeverShown() {
        val l = library()
        assertEquals("a door left with nothing sound does not appear",listOf("a","b"),l.doors.map {it.id})
        assertEquals("an id is kept once",listOf("a.1.1","a.1.2","a.2.1","b.1.1"),l.order)
        assertFalse(LearnBlock(hadith="muslim:8").isValid);assertFalse(LearnBlock(text="كلام").isValid)
        assertNull(LearnBook("","","","http://shamela.ws").page);assertNull(LearnBook("","","","tel:123").page)
    }
    @Test fun theNextLesson() {
        val l = library(); var s = LearnState()
        assertEquals("a.1.1",l.next(s)?.id)
        s = s.copy(last="a.1.2"); assertEquals("one opened and not finished comes first","a.1.2",l.next(s)?.id)
        s = s.finish("a.1.2",day); assertEquals("a.2.1",l.next(s)?.id)
        s = s.finish("a.2.1",day); assertEquals("what was passed over in the same door, before another door","a.1.1",l.next(s)?.id)
        s = s.finish("a.1.1",day); assertEquals("b.1.1",l.next(s)?.id)
        s = s.finish("b.1.1",day); assertNull(l.next(s))
        assertEquals("a.2.1",l.after("a.1.2")?.id);assertNull(l.after("b.1.1"));assertEquals(3,l.progress(l.doors[0],s).first);assertEquals(4,s.today(day))
    }
    @Test fun searchingLessons() {
        val l = library()
        assertEquals("with or without vowels, titles first",listOf("a.1.1","a.2.1"),l.search("الصلاه").map {it.id});assertTrue(l.search("  ").isEmpty());assertTrue(l.search("ليس هنا").isEmpty())
    }
    @Test fun lessonStateIsCleaned() {
        val c = LearnState(done=mapOf("a.1.1" to day,"" to day),saved=listOf("a","a","","b"),last="x".repeat(90),kids=true).sanitized()
        assertEquals(mapOf("a.1.1" to day),c.done);assertEquals(listOf("a","b"),c.saved);assertNull(c.last);assertTrue(c.kids)
    }

    // ── Tests ──
    private fun bank(n: Int = 40) = QuizBank(QuizLevel.entries.flatMap {l->QuizTopic.entries.flatMap {t->(0 until n).map {q("${t.id}-${l.number}-$it",t,l,it%4)}}})
    @Test fun questionsDoNotComeBackBeforeTheRest() {
        val rng = SeededRandom(9uL); var s = QuizState(topics=setOf(QuizTopic.FIQH)); val seen = HashSet<String>(); val b = bank(20)
        repeat(2) {for(x in b.pick(s,QuizLevel.MEDIUM,null,rng)) {assertTrue(seen.add(x.id));s = s.note(QuizAnswer(x,x.answer))}}
        assertEquals(20,seen.size);assertEquals("then the oldest come round",10,b.pick(s,QuizLevel.MEDIUM,null,rng).size)
    }
    @Test fun answersMoveAboutAndStayRight() {
        val rng = SeededRandom(1uL); val x = q("x").copy(options=listOf("١","٢","٣","٤"),answer=2)
        val places = (0 until 60).map {x.mixed(rng).also {m->assertEquals("٣",m.options[m.answer])}.answer}.toSet()
        assertEquals(setOf(0,1,2,3),places)
    }
    @Test fun gradesAndRecords() {
        assertEquals(listOf(QuizGrade.EXCELLENT,QuizGrade.EXCELLENT,QuizGrade.VERY_GOOD,QuizGrade.VERY_GOOD,QuizGrade.GOOD,QuizGrade.PASS,QuizGrade.TRY_AGAIN,QuizGrade.TRY_AGAIN),listOf(100,90,89,80,70,60,59,0).map(QuizGrade::of))
        val list = (0 until 10).map {q("$it",QuizTopic.HADITH)}
        val r = QuizResult("r",1_798_000_000_000,QuizLevel.EASY,"اسم",list.mapIndexed {i,x->QuizAnswer(x,if(i<7) 0 else if(i==7) null else 1)},60)
        assertEquals(70,r.percent);assertTrue(r.passed);assertEquals(QuizGrade.GOOD,r.grade);assertEquals(11,r.serial.length)
        var s = QuizState().record(r)
        assertEquals(3,s.missed.size);assertEquals(7 to 10,s.tally[QuizTopic.HADITH]);assertEquals(70,s.best(QuizLevel.EASY));assertNull(s.best(QuizLevel.EXPERT))
        s = s.note(QuizAnswer(list[9],0)); assertEquals("answered right, it leaves the mistakes",2,s.missed.size)
        s = s.copy(daily=mapOf(day to true,day.minusDays(1) to false,day.minusDays(3) to true))
        assertEquals(2,s.streak(day));assertEquals(2,s.streak(day.plusDays(1)));assertEquals(0,s.streak(day.plusDays(2)))
    }
    @Test fun theDailyQuestionIsOneForEveryoneAndChanges() {
        val b = bank(3); val n = QuizTopic.entries.size*3*3
        assertEquals(b.daily(day),b.daily(day))
        val start = day.minusDays(day.toEpochDay()%n); assertEquals("none returns within a round of the list",n,(0 until n).mapNotNull {b.daily(start.plusDays(it.toLong()))?.id}.toSet().size)
    }

    // ── Memory ──
    @Test fun aMissComesBackSoonAndWhatIsKnownRestsLonger() {
        val x = q("a"); val right = QuizAnswer(x,0); val wrong = QuizAnswer(x,1); var s = QuizState().note(wrong,100)
        assertEquals(QuizMemory(QuizTopic.FIQH,QuizLevel.EASY,0,101),s.memory["a"])
        var d = 101
        for((step,rest) in listOf(1 to 4,2 to 10,3 to 25,4 to 60,5 to 120,5 to 120)) {s = s.note(right,d);assertEquals(step,s.memory["a"]?.step);assertEquals(d+rest,s.memory["a"]?.due);d += rest}
        s = s.note(wrong,d); assertEquals("a miss begins it again",0,s.memory["a"]?.step);assertEquals(listOf("a"),s.missed.map {it.id})
        // Reviewed the same evening it is known, and repeating it at once adds nothing.
        s = s.note(right,d); val once = s.memory["a"]; s = s.note(right,d+1); assertEquals(once,s.memory["a"]);assertEquals(1,once?.step);assertTrue(s.missed.isEmpty())
    }
    @Test fun masteryCountsWhatIsKnownNow() {
        var s = QuizState(); for(i in 0 until 20) s = s.note(QuizAnswer(q("f$i"),0),10); for(i in 0 until 3) s = s.note(QuizAnswer(q("s$i",QuizTopic.SEERAH,QuizLevel.EXPERT),i),10)
        val b = QuizBank((0 until 18).map {q("f$it")}+(0 until 7).map {q("s$it",QuizTopic.SEERAH,QuizLevel.EXPERT)})
        assertEquals(listOf(18,0,0,0),b.goals[QuizTopic.FIQH]);assertEquals(listOf(0,0,0,7),b.goals[QuizTopic.SEERAH]);assertEquals("the mushaf gives its own",listOf(15,15,15,15),b.goals[QuizTopic.QURAN])
        val known = s.mastery(b.goals)
        assertEquals("never above what there is",listOf(18,0,0,0),known[QuizTopic.FIQH]);assertEquals(listOf(0,0,0,1),known[QuizTopic.SEERAH]);assertEquals(listOf(0,0,0,0),known[QuizTopic.ADAB])
        assertEquals(QuizLevel.MEDIUM,nextLevel(listOf(15,0,0,0),listOf(15,60,60,60)));assertEquals(QuizLevel.EASY,nextLevel(listOf(15,0,0,0),listOf(60,60,60,60)))
        assertEquals(QuizLevel.EXPERT,nextLevel(listOf(12,12,12,12),listOf(15,15,15,15)));assertEquals(QuizLevel.EXPERT,nextLevel(listOf(0,0,0,1),listOf(0,0,0,7)));assertFalse(wellKnown(0,0))
    }
    @Test fun memoryDoesNotGrowForEver() {
        val ids = (0 until 4_400).map {"x$it"}; val s = QuizState(seen=ids,memory=ids.associateWith {QuizMemory(QuizTopic.QURAN,QuizLevel.EASY,1,5)}).sanitized()
        assertEquals(3_000,s.memory.size);assertNotNull(s.memory["x4399"]);assertNull(s.memory["x3"])
    }
    @Test fun correctionsReachWhatWasMissed() {
        var s = QuizState(count=10,topics=setOf(QuizTopic.FIQH)); for(id in listOf("fixed","gone")) s = s.note(QuizAnswer(q(id),1),1)
        val t = QuizBank(listOf(q("fixed").copy(source="المصدر الصحيح"))+(0 until 12).map {q("f$it")}).pick(s,QuizLevel.EASY,null,SeededRandom(4uL),day=9)
        assertEquals("المصدر الصحيح",t.first {it.id=="fixed"}.source);assertFalse(t.any {it.id=="gone"})
    }
    @Test fun familySharesAndLeaders() {
        fun a(vararg r: Boolean) = r.mapIndexed {i,x->QuizAnswer(q("$i"),if(x) 0 else 1)}
        val six = a(true,false,true,true,false,true)
        assertEquals(listOf(listOf(true,true,false),listOf(false,true,true)),QuizFamily.shares(six,2).map {s->s.map {it.right}});assertEquals("even",emptySet<Int>(),QuizFamily.leaders(six,2))
        assertEquals("two of three are not named, or the third would be pointed at",emptySet<Int>(),QuizFamily.leaders(six,3))
        assertEquals(setOf(3),QuizFamily.leaders(a(true,false,false,true,false,true,false,true),4));assertEquals(setOf(0),QuizFamily.leaders(six.take(2),2));assertEquals(emptySet<Int>(),QuizFamily.leaders(emptyList(),2))
    }
    @Test fun theWeekOfTheChallenge() {
        val zone = ZoneId.of("Asia/Riyadh"); assertTrue(QuizWeek.build(QuizState(),day,zone).isEmpty)
        fun test(back: Long, right: Int) = QuizResult("t$back",day.minusDays(back).atTime(12,0).atZone(ZoneId.of("UTC")).toInstant().toEpochMilli(),QuizLevel.EASY,"",(0 until 10).map {QuizAnswer(q("x"),if(it<right) 0 else 1)},60)
        val s = QuizState(daily=mapOf(day to true,day.minusDays(1) to false,day.minusDays(6) to true,day.minusDays(7) to true),results=listOf(test(0,7),test(3,9),test(9,10)))
        assertEquals(QuizWeek(3,2,2,90),QuizWeek.build(s,day,zone))
    }

    // ── Certificates ──
    private fun result(l: QuizLevel, percent: Int, name: String, n: Int, id: String = "r$n") = QuizResult(id,1_798_000_000_000+n*86_400_000L,l,name,(0 until 10).map {QuizAnswer(q("q$it",QuizTopic.FIQH,l,1),if(it<percent/10) 1 else 0)},100)
    private fun state(vararg r: QuizResult) = r.fold(QuizState()) {s,x->s.record(x)}
    private val now = 1_799_000_000_000
    @Test fun serialIsWhatWasPrintedBefore() {
        // Printed on certificates already shared, on the iPhone too: it may never change.
        val r = result(QuizLevel.EASY,80,"",1,"sample-3-17-20"); assertEquals("NJ-MURZD7QH",r.serial);assertEquals("NJ-MURZD7QH",r.copy(name="سارة",look="night").serial)
    }
    @Test fun fourLevelsGiveOneCertificate() {
        var s = state(result(QuizLevel.EASY,70,"سارة",1),result(QuizLevel.MEDIUM,80,"سارة",2),result(QuizLevel.ADVANCED,60,"سارة",3)); assertTrue(s.completions.isEmpty())
        s = s.record(result(QuizLevel.EXPERT,50,"سارة",4)); assertTrue("not passed",s.completions.isEmpty())
        s = s.record(result(QuizLevel.EASY,90,"سارة",5)).record(result(QuizLevel.EXPERT,60,"سارة",6))
        val c = s.completions.single(); assertEquals(listOf(90,80,60,60),c.steps.map {it.percent});assertEquals(listOf("r5","r2","r3","r6"),c.steps.map {it.result});assertEquals(73,c.percent);assertTrue(c.isValid)
        s = s.withCompletions(now).record(result(QuizLevel.EXPERT,100,"سارة",7)); assertEquals("issued once, and as it was",listOf(c),s.completions)
        // Asked for, a better one has its own number.
        val n = s.better(c,now)!!; assertEquals(listOf(90,80,60,100),n.steps.map {it.percent});assertNotEquals(c.serial,n.serial)
        s = s.copy(completions=s.completions+n); assertNull(s.better(n,now));assertNull(s.better(c,now))
    }
    @Test fun eachPersonHasTheirOwn() {
        var s = state(result(QuizLevel.EASY,70,"سارة",1),result(QuizLevel.MEDIUM,80,"عمر",2),result(QuizLevel.ADVANCED,60,"سارة",3),result(QuizLevel.EXPERT,60," سَارة ",4))
        assertTrue(s.completions.isEmpty());assertEquals(3,s.passedBy("سارة").size)
        s = s.sign("r2","سارة",now); assertEquals(1,s.completions.size);s = s.sign("r2","عمر",now);assertEquals("issued, it stays",1,s.completions.size)
    }
    @Test fun namelessCertificateTakesTheNameWrittenLater() {
        var s = state(result(QuizLevel.EASY,70,"",1),result(QuizLevel.MEDIUM,80,"",2),result(QuizLevel.ADVANCED,60,"",3),result(QuizLevel.EXPERT,60,"",4))
        val number = s.completions.single().serial; s = s.sign("r4","سارة",now)
        assertEquals(listOf("سارة"),s.completions.map {it.name});assertEquals(number,s.completions[0].serial);assertEquals(nameKey("سارة"),s.completions[0].owner)
    }
    @Test fun certificatesOutliveManyTests() {
        val list = listOf(result(QuizLevel.EASY,100,"سارة",0),result(QuizLevel.MEDIUM,70,"سارة",1))+(2 until 200).map {result(QuizLevel.EASY,if(it%2==0) 70 else 30,"سارة",it)}; val s = state(*list.toTypedArray())
        assertEquals(100,s.best(QuizLevel.EASY));assertEquals("the orbit stays lit",70,s.best(QuizLevel.MEDIUM));assertTrue(s.results.size<=100)
        assertEquals(list.takeLast(60).map {it.id},s.results.takeLast(60).map {it.id});assertEquals(s.results.map {it.date}.sorted(),s.results.map {it.date});assertEquals(s,s.sanitized())
    }
    @Test fun progressIsHonest() {
        val two = listOf(result(QuizLevel.EASY,50,"",1),result(QuizLevel.EASY,60,"",2),result(QuizLevel.MEDIUM,90,"",3))
        assertFalse(QuizProgress(two,QuizLevel.EASY).isLine);assertNull(QuizProgress(two,QuizLevel.EASY).change);assertEquals(listOf(QuizLevel.EASY,QuizLevel.MEDIUM),QuizProgress.levels(two))
        val six = listOf(40,50,60,80,90,100).mapIndexed {i,p->result(QuizLevel.EASY,p,"",i)}; val p = QuizProgress(six,QuizLevel.EASY)
        assertTrue(p.isLine);assertEquals(50 to 90,p.change);assertEquals(listOf(QuizProgress.Topic(QuizTopic.FIQH,50,90,60)),QuizProgress.topics(six,QuizLevel.EASY))
        assertTrue("five in each half is too few",QuizProgress.topics(six.take(1),QuizLevel.EASY).isEmpty());assertTrue(QuizProgress.topics(six,QuizLevel.MEDIUM).isEmpty())
    }
}
