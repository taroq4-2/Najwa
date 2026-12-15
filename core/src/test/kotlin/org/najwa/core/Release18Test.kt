package org.najwa.core

import java.time.LocalDate
import java.util.Base64
import org.junit.Assert.*
import org.junit.Test

/** 1.8: the shared khatma, the lawful excuse, the mushaf's own index, the rites, and an iqama at a fixed hour. */
class Release18Test {
    private val day=LocalDate.of(2026,11,24)
    private val riyadh=City("الرياض",24.7136,46.6753,"Asia/Riyadh","SA")
    private val p=Preferences(city=riyadh)
    private fun event(date: LocalDate,prayer: Prayer,prefs: Preferences=p)=PrayerCalculator().calculate(date,prefs).events.first {it.prayer==prayer}

    // ── Shared khatma ──
    private fun family()=FamilyKhatma("abcdef123","ختمة العائلة",FamilyKhatma.split(listOf("أحمد","سارة","عمر")),end=day.plusDays(10))
    @Test fun thirtyJuzAreSharedAndNoneIsLost() {
        for(n in 1..30) {
            val shares=FamilyKhatma.split((1..n).map {"p$it"})
            assertEquals((1..30).toList(),shares.flatMap {it.juz})
            assertTrue(shares.maxOf {it.juz.size}-shares.minOf {it.juz.size}<=1)
        }
        assertTrue(family().isValid)
    }
    @Test fun theLinkCarriesTheKhatmaAndNotThePages() {
        val k=family().withJuz(3,true).copy(read=setOf(1,2),mine=0)
        val back=FamilyKhatma.decode("السلام عليكم\n${k.link}\nمن نجوى")!!
        assertEquals(k.copy(mine=null,read=emptySet()),back)
        assertEquals(k.id,FamilyKhatma.decode(k.code)?.id)
    }
    @Test fun aBadLinkIsRefused() {
        fun code(raw: String)=Base64.getUrlEncoder().withoutPadding().encodeToString(raw.toByteArray())
        val all=(1..30).joinToString(",")
        assertNotNull(FamilyKhatma.decode(code("K1|abcdef|x|||a=$all")))
        listOf("","K2|abcdef|x|||a=$all","K1|abcdef|x|||a=1,2","K1|abcdef|x|||a=$all,30","K1|a|x|||a=$all","K1|abcdef||||a=$all",
            "K1|abcdef|x|2026-99-01||a=$all","K1|abcdef|x||31|a=$all","K1|abcdef|x|||=$all").forEach {assertNull(it,FamilyKhatma.decode(code(it)))}
        assertNull(FamilyKhatma.decode("x".repeat(50_000)))
    }
    @Test fun whatTwoPhonesKnowIsJoined() {
        val mine=family().copy(mine=1,read=juzPages(11).toSet()-201-202).withJuz(12,true)
        val theirs=family().withJuz(1,true)
        val joined=mine.merged(theirs)
        assertEquals(setOf(1,12),joined.done);assertEquals(1,joined.mine);assertEquals(mine.read,joined.read)
        assertEquals(mine,mine.merged(theirs.copy(id="another1")))
    }
    @Test fun aJuzIsFinishedByItsPages() {
        var k=family().copy(mine=0)
        juzPages(1).forEach {k=k.marked(it)}
        assertEquals(setOf(1),k.done);assertEquals(juzPages(2).first,k.left.first())
        k=k.unmarked(7)
        assertFalse(1 in k.done);assertEquals(7,k.left.first())
    }
    @Test fun theNextRoundMovesTheShares() {
        val k=family().copy(mine=2);val next=k.nextRound()
        assertNotEquals(k.id,next.id);assertTrue(next.isValid);assertEquals(k.shares[0].juz,next.shares[2].juz);assertTrue(next.done.isEmpty())
    }

    // ── Excuse and make-up prayers ──
    private fun PrayerLog.full(date: LocalDate)=dailyPrayers.fold(this) {log,prayer->log.withStatus(date,prayer,PrayerStatus.ON_TIME)}
    @Test fun anExcuseNeitherBreaksNorAddsToAStreak() {
        var log=listOf(1L,2,6,7).fold(PrayerLog()) {l,i->l.full(day.minusDays(i))}
        assertEquals(2,log.streak(day))
        for(i in 3L..5L) log=log.withExcused(day.minusDays(i),true,day)
        assertEquals(4,log.streak(day));assertEquals(4,log.prayerStreak(Prayer.FAJR,day));assertEquals(4,log.bestStreak())
        assertEquals(20,log.expected(day,7))
        assertEquals(2,log.withExcused(day.minusDays(4),false,day).streak(day))
    }
    @Test fun anExcuseFromItsStartToItsEnd() {
        var log=PrayerLog().startExcuse(day.minusDays(3))
        assertTrue(log.excusedNow(day));assertFalse(log.isExcused(day.minusDays(4)))
        log=log.endExcuse(day)
        assertNull(log.excusedSince);assertFalse("its remaining prayers are asked about",log.excusedNow(day))
        assertTrue(log.isExcused(day));assertTrue(log.isExcused(day.minusDays(3)));assertFalse(log.isExcused(day.plusDays(1)))
        assertEquals("on and off in one day is a slip",PrayerLog(),PrayerLog().startExcuse(day).endExcuse(day))
    }
    @Test fun aDayTakenOutOfAnExcuseThatGoesOn() {
        val log=PrayerLog().startExcuse(day.minusDays(4)).withExcused(day.minusDays(2),false,day)
        assertFalse(log.isExcused(day.minusDays(2)));assertTrue(log.isExcused(day.minusDays(3)))
        assertTrue(log.isExcused(day.minusDays(1)));assertTrue(log.excusedNow(day))
    }
    @Test fun aMissedPrayerIsOwedOnce() {
        assertEquals("not missed",0,PrayerLog().oweMissed(day,Prayer.ASR,day).qada)
        var log=PrayerLog().withStatus(day,Prayer.ASR,PrayerStatus.MISSED).oweMissed(day,Prayer.ASR,day).oweMissed(day,Prayer.ASR,day)
        assertEquals(1,log.qada);assertTrue(log.isOwed(day,Prayer.ASR))
        log=log.withStatus(day,Prayer.ASR,PrayerStatus.LATE)
        assertEquals(0,log.qada);assertFalse(log.isOwed(day,Prayer.ASR))
        // Made up first, corrected later: nothing is taken away twice.
        log=log.withQada(5).withStatus(day,Prayer.FAJR,PrayerStatus.MISSED).oweMissed(day,Prayer.FAJR,day)
        log=log.withQada(log.qada-1).withStatus(day,Prayer.FAJR,PrayerStatus.LATE)
        assertEquals(5,log.qada)
    }

    // ── The mushaf's index and search ──
    @Test fun everyPageBelongsToAJuz() {
        assertEquals((1..604).toSet(),(1..30).flatMap {juzPages(it)}.toSet())
        assertEquals(240,MushafText.quarters.size);assertEquals(MushafText.quarters.sorted(),MushafText.quarters.toList())
        assertEquals(22,juzPages(2).first);assertEquals(582,juzPages(30).first)
    }
    private fun jumps(q: String)=MushafText.jumps(q,{if(it==2)286 else if(it==18)110 else 10}) {if("كهف" in it || "kahf" in it) listOf(18) else emptyList()}
    @Test fun goingSomewhereByName() {
        assertEquals(listOf(MushafText.Jump.Verse(2,255)),jumps("2:255"));assertEquals(listOf(MushafText.Jump.Verse(2,255)),jumps("٢:٢٥٥"))
        assertEquals(listOf(MushafText.Jump.Verse(18,10)),jumps("الكهف ١٠"));assertEquals(listOf(MushafText.Jump.Verse(18,10)),jumps("kahf 10"))
        assertEquals(listOf(MushafText.Jump.Juz(5)),jumps("جزء ٥"));assertEquals(listOf(MushafText.Jump.Hizb(12)),jumps("hizb 12"))
        assertEquals(listOf(MushafText.Jump.Page(300)),jumps("صفحة 300"));assertEquals(listOf(MushafText.Jump.Page(300)),jumps("300"))
        assertEquals(listOf(MushafText.Jump.Surah(18),MushafText.Jump.Page(18),MushafText.Jump.Juz(18)),jumps("18"))
        assertTrue(jumps("2:900").isEmpty());assertTrue(jumps("صفحة 900").isEmpty());assertTrue(jumps("99999999999999").isEmpty())
    }
    @Test fun surahsAreFoundAsPeopleTypeThem() {
        assertTrue(MushafText.surahMatches("الكهف","Al-Kahf","kahf"));assertTrue(MushafText.surahMatches("آل عمران","Aal-i-Imraan","عمران"))
        assertTrue(MushafText.surahMatches("الكهف","Al-Kahf","سورة الكهف"));assertTrue(MushafText.surahMatches("يس","Yaseen","يس"))
        assertFalse(MushafText.surahMatches("الكهف","Al-Kahf","بقرة"))
    }
    @Test fun todaysSpellingFindsTheUthmaniOne() {
        val verse="وَأَقِيمُواْ ٱلصَّلَوٰةَ وَءَاتُواْ ٱلزَّكَوٰةَ"
        fun found(q: String)=MushafText.Entry(verse).matches(MushafText.key(q).trim(),MushafText.looseQuery(q).takeIf {it.length>=3})
        assertTrue(found("الصلاة"));assertTrue(found("وآتوا الزكاة"));assertFalse(found("الصيام"))
        assertEquals("ٱلصَّلَوٰةَ",verse.substring(MushafText.match("الصلاة",verse)!!).trim())
    }
    @Test fun theKhatmaMovesWithPagesInARow() {
        assertTrue(KhatmaRule.advances(50,51,false));assertTrue(KhatmaRule.advances(50,53,false))
        assertFalse(KhatmaRule.advances(50,54,false));assertFalse(KhatmaRule.advances(50,50,false));assertFalse(KhatmaRule.advances(50,604,false))
        assertTrue(KhatmaRule.advances(0,120,true));assertFalse(KhatmaRule.advances(0,604,true));assertTrue(KhatmaRule.advances(603,604,false))
    }
    @Test fun reviewsSpreadOutWhenRecitedWell() {
        var m=MemoPlan.reviewed(null,day,true)
        assertEquals(day.plusDays(1),m.due)
        assertEquals("twice in a day is one",m,MemoPlan.reviewed(m,day,true))
        m=MemoPlan.reviewed(m,day.plusDays(1),true);assertEquals(day.plusDays(4),m.due)
        assertEquals(0,MemoPlan.reviewed(m,day.plusDays(4),false).step)
    }

    // ── Iqama ──
    @Test fun anIqamaAtAFixedHour() {
        val dhuhr=event(day,Prayer.DHUHR);val local=dhuhr.time.atZone(riyadh.zoneId)
        val clock=local.hour*60+local.minute+25
        val q=p.copy(iqamaClock=mapOf(Prayer.DHUHR to clock))
        assertEquals(25,q.iqamaFor(dhuhr));assertTrue(q.silenceFor(dhuhr)>=25)
        // The adhan has moved past the hour: the usual minutes hold.
        assertEquals(p.iqamaMinutes.getValue(Prayer.DHUHR),q.copy(iqamaClock=mapOf(Prayer.DHUHR to clock-30)).iqamaFor(dhuhr))
    }
    @Test fun fridayHasNoIqamaAfterTheAdhan() {
        val friday=LocalDate.of(2026,11,27);val noon=event(friday,Prayer.DHUHR)
        val q=p.copy(adhanNotifications=true,iqamaNotifications=true)
        val tasks=prayerSchedule(listOf(noon,event(friday,Prayer.ASR)),q)
        assertTrue(tasks.none {it.action==PrayerAction.IQAMA && it.event==noon});assertTrue(tasks.any {it.action==PrayerAction.IQAMA && it.event.prayer==Prayer.ASR})
        assertNotEquals(CountdownPhase.IQAMA,prayerCountdown(listOf(noon,event(friday,Prayer.ASR)),noon.time.plusSeconds(60),q)?.phase)
    }

    // ── Hajj and Umrah ──
    @Test fun theRitesInTheirOrder() {
        assertEquals(listOf("IHRAM","ENTER","TAWAF","MAQAM","SAI","HAIR"),Manasik.steps(ManasikState()).map {it.rite.name})
        for(kind in Manasik.Kind.entries) for(late in listOf(false,true)) {
            val s=ManasikState(hajj=true,kind=kind,late=late);val steps=Manasik.steps(s)
            assertEquals("no rite twice",steps.size,steps.map {it.id}.toSet().size)
            assertEquals("days in order",steps.map {it.part.ordinal},steps.map {it.part.ordinal}.sorted())
            assertEquals(kind!=Manasik.Kind.IFRAD,steps.any {it.rite==Manasik.Rite.HADY});assertEquals(late,steps.any {it.part==Manasik.Part.DAY13})
            assertEquals(1,steps.count {it.rite==Manasik.Rite.ARAFAH})
        }
        val ifrad=ManasikState(hajj=true,kind=Manasik.Kind.IFRAD)
        assertEquals(2,Manasik.steps(ifrad).count {it.rite==Manasik.Rite.SAI})
        assertEquals(1,Manasik.steps(ifrad.with(Manasik.Step(Manasik.Part.ARRIVAL,Manasik.Rite.SAI),true)).count {it.rite==Manasik.Rite.SAI})
    }
    @Test fun roundsAreCountedAndTakenBack() {
        val tawaf=Manasik.Step(Manasik.Part.UMRAH,Manasik.Rite.TAWAF)
        var s=ManasikState();repeat(9) {s=s.tap(tawaf)}
        assertEquals(7,s.count(tawaf));assertTrue(tawaf.id in s.done)
        s=s.untap(tawaf);assertEquals(6,s.count(tawaf));assertFalse(tawaf.id in s.done)
        s=s.tap(tawaf).with(tawaf,false);assertEquals(0,s.count(tawaf))
        assertEquals(ManasikState(),ManasikState(done=setOf("X.Y"),counts=mapOf("bad" to 3)).sanitized())
    }
    @Test fun theGuideIsApprovedForEveryone() {
        // Approved by the owner on 16 December 2026: shown to all, with no trial switch needed.
        assertTrue(Manasik.APPROVED);assertTrue(Manasik.visible(Preferences()));assertTrue(Manasik.visible(Preferences(manasikTrial=true)))
        val eighth=Manasik.eighth(day,p)!!
        assertEquals(8,hijriDay(eighth,p));assertEquals(12,hijriMonth(eighth,p));assertFalse(eighth.isBefore(day))
    }
}

class Release19Test {
    @Test fun homeKeepsEveryPartOnceInTheChosenOrder() {
        val p=Preferences(homeOrder=listOf(HomeBlock.TIMES,HomeBlock.TIMES,HomeBlock.DUA))
        assertEquals(HomeBlock.entries.size,p.homeBlocks.size)
        assertEquals(listOf(HomeBlock.TIMES,HomeBlock.DUA),p.homeBlocks.take(2))
        assertEquals(HomeBlock.entries,Preferences().homeBlocks)
    }
}
