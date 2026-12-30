package org.najwa.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.*
import org.junit.Test

/** The changing adhkar: none comes back too soon, a ready plan changes only what it says, and every link leads to its words. */
class DhikrPlanTest {
    private val zone = ZoneId.of("Asia/Riyadh")
    private val start = Instant.ofEpochSecond(1_798_000_020)
    private fun day(n: Int) = LocalDate.of(2026,12,24).plusDays(n.toLong())
    private val quiet = DhikrPlan(moment = false,start = day(0).toEpochDay().toInt())
    private val every = Adhkar.quranDuas+Adhkar.sunnahDuas+Adhkar.shortDhikr+DhikrCategory.entries.flatMap(Adhkar::items)
    private fun words(p: DhikrPlan, days: IntRange) = days.flatMap {n->val w = DhikrWalk(p,day(n)); (0 until 1440/p.minutes).map {w.at(it).text}}
    /** The fewest others between two showings of the same dhikr. */
    private fun gap(list: List<String>): Int {
        val last = mutableMapOf<String,Int>(); var least = Int.MAX_VALUE
        list.forEachIndexed {i,t->last[t]?.let {least = minOf(least,i-it)}; last[t] = i}
        return least
    }

    /** The first numbers of SplitMix64 from the seed as both apps begin, and Swift's own way of drawing from them. */
    @Test fun theSameLotAsOnTheIphone() {
        val mask = (java.math.BigInteger.ONE shl 64)-java.math.BigInteger.ONE
        fun big(x: ULong) = java.math.BigInteger(x.toString())
        val rng = SeededRandom(1uL); var state = big(1uL)+big(0x9E3779B97F4A7C15uL)
        fun next(): java.math.BigInteger {
            state = (state+big(0x9E3779B97F4A7C15uL)) and mask; var z = state
            z = ((z xor (z shr 30))*big(0xBF58476D1CE4E5B9uL)) and mask; z = ((z xor (z shr 27))*big(0x94D049BB133111EBuL)) and mask
            return z xor (z shr 31)
        }
        repeat(50) {assertEquals(next(),big(rng.next()))}
        // Drawing below a bound takes the upper half of the full product.
        for(bound in listOf(2,3,7,65,1000)) repeat(40) {assertEquals((next()*java.math.BigInteger.valueOf(bound.toLong())) shr 64,java.math.BigInteger.valueOf(rng.below(bound).toLong()))}
    }
    @Test fun theListsAreTheSameAsOnTheIphone() {
        assertEquals(10,Adhkar.shortDhikr.size); assertEquals(25,Adhkar.quranDuas.size-Adhkar.daily.count {!it.source.contains("·")}); assertEquals(15,Adhkar.sunnahDuas.size-Adhkar.daily.count {it.source.contains("·")})
        assertTrue(every.all {it.text.isNotBlank() && it.source.isNotBlank() && it.count > 0})
        assertEquals(2,Adhkar.adhan.count {it.guide != null}); assertTrue(Adhkar.morning.all {it.guide == null})
    }
    @Test fun noneComesBackBeforeHalfOfTheOthers() {
        for((n,cycle,minutes) in listOf(Triple(10,DhikrCycle.DAY,1),Triple(5,DhikrCycle.DAY,5),Triple(65,DhikrCycle.DAY,1),Triple(20,DhikrCycle.WEEK,1),Triple(7,DhikrCycle.WEEK,10))) {
            val p = quiet.copy(perDay = n,cycle = cycle,minutes = minutes)
            for(d in 0 until 4) {
                val w = DhikrWalk(p,day(d)); val one = (0 until 1440/minutes).map {w.at(it).text}
                assertTrue("$n $cycle $minutes day $d",gap(one) > w.mine.size/2)
                assertEquals("all of the day's are seen",w.mine.map {it.text}.toSet(),one.toSet())
            }
        }
        assertTrue("the same list goes on over midnight",gap(words(quiet.copy(cycle = DhikrCycle.DAY),0..2)) > 5)
        for(d in 0 until 6) assertTrue("midnight after day $d",gap(words(quiet.copy(perDay = 20,cycle = DhikrCycle.WEEK,minutes = 1),d..d+1).subList(1430,1450)) > 3)
    }
    @Test fun aShapeThatHoldsLessStillWaitsAsLong() {
        val p = quiet.copy(perDay = 12,minutes = 1); val fits = {d: Dhikr->readLength(d.text) < 90}
        for(d in 0 until 4) {
            val w = DhikrWalk(p,day(d),fits = fits); val all = (0 until 1440).map(w::at)
            assertTrue(all.all(fits)); assertTrue(gap(all.map {it.text}) > w.mine.size/2)
            val whole = DhikrWalk(p,day(d)); assertEquals(whole.mine.size,w.mine.size)
            w.mine.zip(whole.mine).forEach {(a,b)->if(fits(b)) assertEquals(b,a)}
        }
    }
    @Test fun theHoursAdhkarAreSpacedToo() {
        val p = DhikrPlan()
        for(c in listOf(DhikrCategory.MORNING,DhikrCategory.EVENING)) {
            val w = DhikrWalk(p,day(0),c); assertTrue(w.every > 1); assertTrue(w.now.isNotEmpty()); assertTrue(gap((0 until 200).map {w.at(it).text}) > 5)
        }
        assertEquals("before sleep only when they were asked for",0,DhikrWalk(p,day(0),DhikrCategory.SLEEP).every)
        val alone = p.copy(momentAlone = true)
        for(c in listOf(DhikrCategory.MORNING,DhikrCategory.EVENING,DhikrCategory.SLEEP)) {
            val w = DhikrWalk(alone,day(0),c); val own = Adhkar.items(c).map {it.text}.toSet()
            assertEquals(1,w.every); assertTrue((0 until 100).all {w.at(it).text in own})
        }
    }
    @Test fun nextAlwaysBringsAnotherAndTheClockTurnsIt() {
        val p = quiet.copy(perDay = 2)
        for(s in 0 until 60) assertNotEquals(DhikrDeck.at(start,p,zone,s),DhikrDeck.at(start,p,zone,s+1))
        for(m in DhikrPlan.MINUTE_CHOICES) for(s in listOf(0L,1,59,3_599,40_000,86_399)) {
            val q = DhikrPlan(minutes = m); val t = start.plusSeconds(s); val c = DhikrDeck.changeAfter(t,q,zone)
            assertTrue(c > t && c.epochSecond-t.epochSecond <= m*60); assertNotEquals(DhikrDeck.step(t,q,zone),DhikrDeck.step(c,q,zone))
        }
    }
    @Test fun aReadyPlanKeepsEverythingElse() {
        val p = DhikrPlan(perDay = 17,cycle = DhikrCycle.MONTH,tap = DhikrTap.COUNT,target = 100,paper = DhikrPaper.DAWN,scale = 1.2,showSource = false,own = listOf("دعائي"),
            loved = listOf(Adhkar.shortDhikr[0].text),hidden = setOf(Adhkar.quranDuas[0].text))
        for(r in DhikrReady.entries) {
            val q = r.applied(p); assertEquals(r,DhikrReady.current(q)); assertEquals(q,r.applied(q))
            assertEquals("$r changed more than it says",p,q.copy(sources = p.sources,moment = p.moment,momentAlone = p.momentAlone)); assertTrue(r.count(p) > 0)
        }
        assertEquals(DhikrReady.MIXED,DhikrReady.current(DhikrPlan())); assertEquals(Adhkar.quranDuas.size-1,DhikrReady.QURAN.count(p))
        assertNull(DhikrReady.current(p.copy(sources = setOf(DhikrSource.QURAN,DhikrSource.SHORT))))
        for(r in DhikrReady.entries-DhikrReady.LOVED) for(d in DhikrDeck.pool(r.applied(DhikrPlan()))) {assertNotNull(AdhkarBook.known[d.text]); assertTrue(d.source.isNotEmpty())}
    }
    @Test fun lovedAreKeptOnceAndLetGo() {
        val a = Adhkar.quranDuas[3]; val b = Adhkar.shortDhikr[2]
        var p = DhikrPlan(hidden = setOf(a.text)).loving(a.text,true).loving(b.text,true).loving(a.text,true)
        assertEquals(listOf(a.text,b.text),p.loved); assertFalse(a.text in p.hidden); assertEquals(listOf(a,b),p.lovedAdhkar)
        p = DhikrReady.LOVED.applied(p); assertEquals(setOf(a.text,b.text),DhikrDeck.pool(p).map {it.text}.toSet())
        p = p.loving(a.text,false).loving(b.text,false); assertEquals("never a plan of nothing",setOf(DhikrSource.SHORT),p.sources)
        assertTrue(p.copy(loved = listOf("ليس في نجوى")).lovedAdhkar.isEmpty()); assertEquals("",p.copy(loved = listOf("ليس في نجوى"),own = listOf("ليس في نجوى")).lovedAdhkar.first().source)
    }
    @Test fun lovedOfTheMorningWaitsForTheMorning() {
        val dawn = Adhkar.morning.first {AdhkarBook.hour(it.text) == DhikrCategory.MORNING}
        val p = DhikrPlan(moment = false).loving(dawn.text,true).loving(Adhkar.shortDhikr[0].text,true).loving(Adhkar.shortDhikr[1].text,true).copy(sources = setOf(DhikrSource.LOVED))
        val noon = DhikrWalk(p,day(0)); val early = DhikrWalk(p,day(0),DhikrCategory.MORNING)
        assertTrue((0 until 100).none {noon.at(it).text == dawn.text}); assertTrue((0 until 100).any {early.at(it).text == dawn.text})
        assertNull(AdhkarBook.hour(Adhkar.shortDhikr[0].text))
    }

    // ── Links ──

    @Test fun everyDhikrIsFoundByItsLink() {
        for(d in every.filter {it.guide == null}) {
            assertTrue(d.key,d.key.all {it in 'a'..'z' || it in '0'..'9'})
            val back = DhikrPlan().linked(d.key); assertTrue(d.text,back != null && back.isSame(d.text)); assertTrue(back!!.source.isNotEmpty())
        }
        assertEquals(every.map {plainDhikr(it.text)}.toSet().size,every.map {it.key}.toSet().size)
        assertNull(DhikrPlan().linked("nothing")); assertNull(DhikrPlan().linked(""))
        every.filter {it.guide != null}.forEach {assertNull("what to do is not a dhikr",AdhkarBook.entry(it.text))}
        // Published FNV-1a value of the letter a, as on the iPhone.
        assertEquals(0xAF63DC4C8601EC8CuL.toString(36),dhikrKey("a")); assertEquals(dhikrKey("الْحَمْدُ لِلَّهِ"),dhikrKey("الْحَمْدُ  لِلَّهِ،"))
        val own = DhikrPlan(own = listOf("دعائي لأمي")); assertEquals(Dhikr("دعائي لأمي",1,""),own.linked(dhikrKey("دعائي لأمي"))); assertNull(DhikrPlan().linked(dhikrKey("دعائي لأمي")))
    }
    @Test fun countedInThePageOfTheHourThenOnTheTasbeeh() {
        val words = "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ"; val at = DhikrPlace(DhikrCategory.MORNING,Adhkar.morning.indexOfFirst {it.text == words}); assertTrue(at.index >= 0)
        assertEquals(100,DhikrPlan().linked(dhikrKey(words),listOf(DhikrCategory.MORNING))?.count); assertEquals(1,DhikrPlan().linked(dhikrKey(words))?.count)
        val now = listOf(DhikrCategory.MORNING); var done = false; val left = AdhkarLeft {place,_->if(done && place == at) 0 else 1}
        assertEquals(DhikrCounter.Page(at),counterFor(words,now,day(1),left))
        done = true; assertEquals(DhikrCounter.Tasbeeh(words),counterFor(words,now,day(1),left))
        val dawn = Adhkar.morning.first {it.text.startsWith("اللَّهُمَّ بِكَ أَصْبَحْنَا")}
        assertEquals(DhikrCategory.MORNING,(counterFor(dawn.text,listOf(DhikrCategory.EVENING),day(1),left) as DhikrCounter.Page).place.category)
        assertNull("a dua of the Quran is only read",counterFor(Adhkar.quranDuas[0].text,now,day(1),left)); assertNull(counterFor("كلماتي",now,day(1),left))
    }
    @Test fun anyDhikrGoesInAndOut() {
        for(begin in listOf(DhikrPlan(),DhikrPlan(sources = emptySet(),moment = false))) for(d in every.filter {it.guide == null}.distinctBy {it.text}) {
            var p = begin.puttingIn(d.text); assertTrue(d.text,p.shows(d.text).on)
            p = p.takingOut(d.text); assertEquals(d.text,DhikrShown.No,p.shows(d.text))
            p = p.puttingIn(d.text); assertTrue(d.text,p.shows(d.text).on); assertEquals(d.text,p,p.sanitized())
        }
    }
    private fun shown(p: DhikrPlan, m: DhikrMoment?, n: Int = 240) = (0 until n).map {DhikrDeck.at(start.plusSeconds(it*60L),p,zone,0,m)}
    @Test fun whatIsSaidIsWhatIsShown() {
        val sleep = "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا"; val base = DhikrPlan(minutes = 1); var p = base.puttingIn(sleep)
        assertEquals(DhikrShown.Daily,p.shows(sleep)); assertEquals("it says when it is said","عند النوم · البخاري",shown(p,null).first {it.text == sleep}.source)
        assertEquals("beyond the number",p.perDay+1,DhikrDeck.today(p,day(1)).size)
        p = p.takingOut(sleep); assertTrue(shown(p,null).none {it.text == sleep}); assertEquals(base,p)
        val words = "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا"
        assertEquals(DhikrShown.Moment(listOf(DhikrCategory.MORNING,DhikrCategory.EVENING)),p.shows(words)); assertTrue(shown(p,DhikrMoment.MORNING).any {it.text == words})
        p = p.takingOut(words); assertTrue(shown(p,DhikrMoment.MORNING).none {it.text == words})
        assertEquals(setOf(sleep),shown(DhikrPlan(sources = emptySet(),moment = false,minutes = 1).puttingIn(sleep),null).map {it.text}.toSet())
    }
    @Test fun wordsOfTheMorningComeInTheMorningAlone() {
        val d = Adhkar.morning.first {it.text.startsWith("اللَّهُمَّ بِكَ أَصْبَحْنَا")}; val p = DhikrPlan(moment = false,minutes = 1).puttingIn(d.text)
        assertEquals(DhikrShown.Moment(listOf(DhikrCategory.MORNING)),p.shows(d.text)); assertFalse(d in shown(p,null)); assertFalse(d in shown(p,DhikrMoment.EVENING))
        val morning = shown(p,DhikrMoment.MORNING,220); assertTrue(morning.count {it == d} in 11..29); morning.zipWithNext().forEach {(a,b)->assertNotEquals(a,b)}
        assertEquals("the day's own all come",p.perDay+1,morning.map {it.text}.toSet().size)
    }
    @Test fun aPlanFromElsewhereIsMended() {
        assertEquals(listOf("سُبْحَانَ اللَّهِ"),DhikrPlan(picked = listOf("كلام لا تعرفه نجوى","سُبْحَانَ اللَّهِ","سُبْحَانَ  اللَّهِ")).sanitized().picked)
        val q = DhikrPlan(loved = (0 until 500).map {"ذكر ${it%300}"}+"",target = 0,scale = Double.NaN,perDay = -4,minutes = 7).sanitized()
        assertEquals(DhikrPlan.MAX_LOVED,q.loved.size); assertEquals(1,q.target); assertEquals(1.0,q.scale,0.0); assertEquals(1,q.perDay); assertEquals(5,q.minutes)
    }

    // ── Around a prayer ──

    @Test fun thePrayersAdhkarComeInTheirTime() {
        val p = Preferences(dhikr = DhikrPlan(minutes = 1)); val date = LocalDate.of(2026,12,24); val asr = PrayerCalculator().calculate(date,p).prayers.first {it.prayer == Prayer.ASR}
        val n = PrayerNow.of(asr,p)
        assertEquals(DhikrCategory.ADHAN,DhikrPrayer.moment(asr.time,p)!!.category); assertNull("the prayer itself is left alone",DhikrPrayer.moment(n.iqama.plusSeconds(1),p))
        val after = DhikrPrayer.moment(n.end,p)!!; assertEquals(DhikrCategory.AFTER,after.category); assertEquals(Prayer.ASR,after.prayer); assertEquals(20*60L,after.to!!.epochSecond-after.from!!.epochSecond)
        assertNull(DhikrPrayer.moment(n.end,p,excused = true)); assertNull(DhikrPrayer.moment(asr.time,p.copy(dhikr = DhikrPlan(moment = false))))
        assertEquals("then the evening's",DhikrMoment.EVENING,DhikrDeck.moment(after.to!!,p))
        // On Friday nothing comes between the adhan and the khutbah.
        val f = PrayerCalculator().calculate(LocalDate.of(2026,12,25),p).prayers.first {it.prayer == Prayer.DHUHR}; assertNull(DhikrPrayer.moment(f.time.plusSeconds(60),p))
        val from = start; val m = DhikrMoment(DhikrCategory.AFTER,from,from.plusSeconds(1200),Prayer.DHUHR)
        for(i in 0 until 20) assertTrue(readLength(DhikrDeck.at(from.plusSeconds(i*60L),DhikrPlan(),zone,0,m) {readLength(it.text) < 60}.text) < 60)
    }
}
