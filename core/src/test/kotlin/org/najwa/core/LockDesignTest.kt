package org.najwa.core

import java.time.Instant
import java.time.LocalDate
import java.util.Base64
import org.junit.Assert.*
import org.junit.Test

/** The design that changes with the day, the one drawn by lot, and the one that comes by link. */
class LockDesignTest {
    private val friday = LocalDate.of(2027,1,1); private val p = Preferences(); private val all = LockMoment.entries.toSet()
    private fun time(d: LocalDate, q: Prayer): Instant = PrayerCalculator().calculate(d,p).time(q)!!

    @Test fun eachMomentComesInItsTime() {
        val asr = time(friday,Prayer.ASR); val day = LockDay(all,asr,p)
        fun at(q: Prayer, minutes: Long, d: Long = 0) = day.moment(time(friday.plusDays(d),q).plusSeconds(minutes*60))
        assertEquals(LockMoment.PRAYER,at(Prayer.ASR,-30)); assertNotEquals(LockMoment.PRAYER,at(Prayer.ASR,-31)); assertEquals(LockMoment.PRAYER,at(Prayer.ASR,5))
        assertEquals("the morning's adhkar last an hour past sunrise",LockMoment.ADHKAR,at(Prayer.SUNRISE,30))
        assertEquals(LockMoment.FRIDAY,at(Prayer.SUNRISE,61)); assertEquals("the evening's come before Friday's reading",LockMoment.ADHKAR,at(Prayer.MAGHRIB,-45))
        assertEquals(LockMoment.NIGHT,at(Prayer.ISHA,119)); assertEquals(LockMoment.NIGHT,at(Prayer.FAJR,-31,1)); assertEquals(LockMoment.PRAYER,at(Prayer.FAJR,-29,1))
        assertNull(at(Prayer.SUNRISE,90,1)); assertNull(LockDay(emptySet(),asr,p).moment(asr)); assertEquals(LockMoment.FRIDAY,LockDay(setOf(LockMoment.FRIDAY),asr,p).moment(asr))
    }
    @Test fun aPrayerRecordedIsOver() {
        val asr = time(friday,Prayer.ASR); val on = setOf(LockMoment.PRAYER)
        assertEquals(LockMoment.PRAYER,LockDay(on,asr,p).moment(asr.plusSeconds(300)))
        val day = LockDay(on,asr,p,PrayerLog().withStatus(friday,Prayer.ASR,PrayerStatus.ON_TIME))
        assertNull(day.moment(asr.plusSeconds(300))); assertEquals(LockMoment.PRAYER,day.moment(asr.minusSeconds(300)))
    }
    @Test fun changesAreExact() {
        val now = time(friday,Prayer.FAJR).minusSeconds(7200); val end = now.plusSeconds(30*3600); val day = LockDay(all,now,p); val changes = day.changes(now,end)
        assertEquals(changes.sorted(),changes); assertTrue(time(friday,Prayer.ASR).minusSeconds(1800) in changes)
        var shown = day.moment(now); var at = now; var seen = 0
        while(at <= end) {
            val m = day.moment(at)
            if(m != shown) {seen++; assertTrue("$at",changes.any {it <= at && it > at.minusSeconds(60)}); shown = m}
            at = at.plusSeconds(60)
        }
        assertEquals(changes.size,seen); assertTrue(seen > 8)
    }
    @Test fun eachMomentCanBeSeenBeforeItComes() {
        for(hour in 0 until 24*8 step 7) for(m in LockMoment.entries) {
            val now = time(friday,Prayer.FAJR).plusSeconds(hour*3600L); val d = LockDay.sample(m,all,now,p)!!
            assertTrue("$m after $hour",d > now && d < now.plusSeconds(8*86_400)); assertEquals(m,LockDay(all,d,p).moment(d))
        }
    }
    @Test fun aMomentKeepsTheLook() {
        val d = LockDesign.ready[2].copy(font = LockFont.NILE,weight = LockWeight.BOLD,align = LockAlign.CENTER,scale = 1.15,ground = true,name = "أ",text = "ب",moments = all)
        for(m in LockMoment.entries) {
            val w = d.wearing(m)
            assertEquals(listOf(d.id,d.name,d.text),listOf(w.id,w.name,w.text)); assertEquals(LockFont.NILE,w.font); assertEquals(1.15,w.scale,0.0); assertTrue(w.ground)
            assertNotEquals(d.rect,w.rect); assertEquals(w.slots,w.sanitized().slots)
        }
        assertEquals(d.round,d.wearing(LockMoment.ADHKAR,true).round); assertEquals(d.roundSlots,d.wearing(LockMoment.ADHKAR,true).roundSlots)
    }
    @Test fun aDesignTurnsToThePrayerAndBack() {
        val date = LockDesign.ready.first {it.id == "date"}; assertEquals("not unless asked to",date,date.facing(CountdownPhase.IQAMA))
        val d = date.copy(moments = setOf(LockMoment.PRAYER)); val wait = d.facing(CountdownPhase.IQAMA); val prayer = d.facing(CountdownPhase.PRAYER)
        assertEquals(listOf(LockSlot.PRAYER,LockSlot.COUNTDOWN,LockSlot.ADHAN,LockSlot.IQAMA),wait.slots); assertEquals(d.font,wait.font)
        assertFalse("nothing counts during the prayer",LockSlot.COUNTDOWN in prayer.slots+prayer.roundSlots+prayer.inline); assertFalse(prayer.bar)
        assertTrue(LockSlot.SILENCE in d.facing(CountdownPhase.PRAYER,true).slots); assertFalse(LockSlot.SILENCE in prayer.slots); assertEquals(d,d.facing(CountdownPhase.ADHAN))
    }
    @Test fun theNightItsThirdsAndTheMoon() {
        val maghrib = time(friday,Prayer.MAGHRIB); val fajr = time(friday.plusDays(1),Prayer.FAJR)
        for(at in listOf(maghrib.minusSeconds(3600),maghrib.plusSeconds(60),fajr.minusSeconds(60))) {assertEquals(maghrib,LockNight.at(at,p)?.maghrib); assertEquals(fajr,LockNight.at(at,p)?.fajr)}
        val n = LockNight.at(maghrib,p)!!; val days = PrayerCalculator().around(maghrib,p)
        assertEquals(extraTimes(days[1],days[2])!!.lastThird.epochSecond.toDouble(),n.lastThird.epochSecond.toDouble(),1.0); assertNull(n.share(maghrib.minusSeconds(1))); assertEquals(2/3.0,n.share(n.lastThird)!!,0.001)
        // Full on 3 January 2026 and new on 17 February 2026, the day of an eclipse of the sun.
        assertEquals(0.5,moonPhase(Instant.parse("2026-01-03T10:03:00Z")),0.035); val new = moonPhase(Instant.parse("2026-02-17T12:01:00Z")); assertTrue(minOf(new,1-new) < 0.035)
    }
    @Test fun anotherShapeBeginsAtItsBest() {
        var d = LockDesign.ready[0]
        for(r in LockRect.entries+LockRect.HERO) {d = d.lay(r); assertEquals(r.start,d.slots); assertEquals(d,d.sanitized())}
        for(r in LockRound.entries+LockRound.RING) {d = d.lay(r); assertEquals(r.start,d.roundSlots)}
        d = d.copy(slots = d.slots.toMutableList().also {it[2] = LockSlot.CITY}).lay(LockRect.NIGHT)
        assertEquals("what the person chose stays",listOf(LockSlot.PRAYER,LockSlot.COUNTDOWN,LockSlot.CITY,LockSlot.IQAMA),d.slots)
    }
    @Test fun theReadyDesignsAreAllDifferent() {
        assertEquals(13,LockDesign.ready.size); assertEquals(listOf("next","times","arc","day","date","calm"),LockDesign.ready.take(6).map {it.id})
        assertEquals("only the one that changes with the day begins like another",12,LockDesign.ready.map {it.rect to it.slots}.toSet().size)
        assertEquals(LockRect.entries.toSet(),LockDesign.ready.map {it.rect}.toSet()); assertEquals(listOf("silence","flow"),LockDesign.ready.filter {it.moments.isNotEmpty()}.map {it.id})
    }
    @Test fun aSurpriseIsAlwaysWholeAndNew() {
        var d = LockDesign(name = "لي",text = "كلماتي",moments = setOf(LockMoment.NIGHT)); val shapes = mutableSetOf<LockRect>(); val rounds = mutableSetOf<LockRound>(); val looks = mutableSetOf<LockDesign>()
        for(seed in 0 until 600) {
            val n = LockSurprise.design(d,seed.toULong(),seed%2 == 0) {true}
            assertNotEquals(d.rect,n.rect); assertEquals(d.id,n.id); assertEquals(d.moments,n.moments); assertEquals(n,n.sanitized()); assertTrue(n.rect == LockRect.WEEK || n.slot(0) != LockSlot.NONE); assertNotEquals(LockSlot.NONE,n.inline[0])
            if(seed%2 == 1 && LockSlot.DHIKR !in n.slots) assertTrue(n.font in setOf(LockFont.ROUNDED,LockFont.PLAIN,LockFont.SERIF))
            shapes += n.rect; rounds += n.round; looks += n; d = n
        }
        assertEquals(LockRect.entries.toSet(),shapes); assertEquals(LockRound.entries.toSet(),rounds); assertTrue(looks.size > 400)
        for(seed in 0 until 300) {
            val n = LockSurprise.design(LockDesign(),seed.toULong(),true) {!it.personal && it != LockSlot.TEXT}
            assertFalse((n.slots+n.roundSlots+n.inline).any {it.personal || it == LockSlot.TEXT}); assertNotEquals(LockRect.WEEK,n.rect)
        }
    }
    @Test fun aDesignTravelsWhole() {
        val d = LockDesign(name = "تصميم أمي",text = "سطر أول | ثانٍ\nسطر",scale = 1.15,moments = setOf(LockMoment.NIGHT,LockMoment.PRAYER),slots = listOf(LockSlot.TEXT,LockSlot.KAHF,LockSlot.NONE,LockSlot.CITY))
        for(r in listOf(d)+LockDesign.ready) {
            val got = LockDesign.decode("تصميم من نجوى:\n"+r.link(true)+"\nشكرًا")!!; assertEquals(r.copy(id = got.id),got); assertNotEquals(r.id,got.id); assertEquals(r.rect,LockDesign.decode(r.code(true))?.rect)
        }
        val bare = LockDesign.decode(d.link(false))!!; assertEquals("",bare.text); assertEquals(d.slots,bare.slots)
        assertFalse("the words do not leave unless agreed","سطر" in String(Base64.getUrlDecoder().decode(d.code(false)),Charsets.UTF_8))
        val long = d.copy(text = "ﷺ".repeat(200),name = "ﷺ".repeat(40)); assertTrue("it fits in a QR code",long.link(true).toByteArray().size < 2300); assertNotNull(LockDesign.decode(long.link(true)))
    }
    @Test fun aLinkFromAnywhereIsReadStrictly() {
        fun link(raw: String) = "najwa://design#"+Base64.getEncoder().encodeToString(raw.toByteArray())
        val good = "L1|HERO|PRAYER,ADHAN|RING|ADHAN|PRAYER|ROUNDED|BOLD|CENTER|100|3||اسم|"; assertNotNull(LockDesign.decode(link(good)))
        for((a,b) in listOf("L1" to "L2","HERO" to "HER0","PRAYER,ADHAN" to "PRAYER,X","PRAYER,ADHAN" to "","PRAYER,ADHAN" to "PRAYER,ADHAN,CITY,CITY,CITY","RING" to "","ROUNDED" to "Papyrus","|100|" to "|900|","|100|" to "|nan|","|3|" to "|8|","|3|" to "|-1|","|3||" to "|3|NOON|","|اسم|" to ""))
            assertNull("$a → $b",LockDesign.decode(link(good.replace(a,b))))
        listOf("","najwa://design#","najwa://design#%%%","السلام عليكم",link(good+"ن".repeat(30_000)),link(good+"n".repeat(4_000))).forEach {assertNull(LockDesign.decode(it))}
        val d = LockDesign.decode(link("L1|HERO|TEXT|RING|ADHAN|PRAYER|ROUNDED|BOLD|CENTER|100|3||a\u202Eb=~|x\u202Ey\u0007\n\n\n1\n2\n3\n4\n5\n6"))
        assertEquals("ab",d?.name); assertEquals("xy\n1\n2\n3\n4",d?.text)
    }
}
