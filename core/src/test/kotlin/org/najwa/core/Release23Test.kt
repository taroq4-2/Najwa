package org.najwa.core

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs
import org.junit.Assert.*
import org.junit.Test

/** The rules Najwa 1.13 brings to Android, held to the same tests as the iOS core. */
class Release23Test {
    private val calc = PrayerCalculator()
    private val riyadh = City("الرياض",24.7136,46.6753,"Asia/Riyadh")
    private val london = City("London",51.5074,-0.1278,"Europe/London")
    private val istanbul = City("Istanbul",41.0082,28.9784,"Europe/Istanbul")
    private fun first(month: Int, d: Int, p: Preferences): LocalDate {
        var day = LocalDate.of(2027,1,1)
        while(!(hijriMonth(day,p) == month && hijriDay(day,p) == d)) day = day.plusDays(1)
        return day
    }
    private fun event(day: LocalDate, prayer: Prayer, p: Preferences) = calc.calculate(day,p).events.first {it.prayer == prayer}
    private fun midnight(day: LocalDate, p: Preferences) = day.atStartOfDay(p.city.zoneId).toInstant()

    // ── What an update keeps and what a new install begins with ──

    @Test fun theNewDefaultsAreForNewInstallsOnly() {
        val old = Preferences(); val new = freshPreferences()
        assertEquals(mapOf(Prayer.FAJR to 20,Prayer.DHUHR to 15,Prayer.ASR to 15,Prayer.MAGHRIB to 5,Prayer.ISHA to 15),old.iqamaMinutes)
        assertEquals(mapOf(Prayer.FAJR to 25,Prayer.DHUHR to 20,Prayer.ASR to 20,Prayer.MAGHRIB to 10,Prayer.ISHA to 20),new.iqamaMinutes)
        assertEquals(HomeBlock.entries.toList(),old.homeOrder)
        assertEquals(HomeBlock.entries.toSet(),new.homeOrder.toSet()); assertEquals(HomeBlock.TOOLS,new.homeOrder.first()); assertEquals(HomeBlock.QUIZ,new.homeOrder.last())
        assertFalse(old.timerAdhan); assertEquals(0,old.timerIqamaLead); assertTrue(new.timerAdhan); assertEquals(5,new.timerIqamaLead)
        // Nothing that rings, reminds or silences is on until it is asked for.
        assertFalse(new.anyOn); assertFalse(old.anyOn)
    }
    @Test fun oldNamesKeepTheirPlace() {
        // Notification numbers and saved lists are built on these.
        assertEquals(17,Reminder.ZAKAT.ordinal); assertEquals(18,Reminder.FITR.ordinal); assertEquals(9,HomeBlock.RAWATIB.ordinal); assertEquals(6,PrayerAction.REMINDER.ordinal)
    }

    // ── Times ──

    @Test fun indonesiaHasItsOwnTimetable() {
        assertEquals(Method.INDONESIA,suggestedMethod("ID")); assertEquals(Method.SINGAPORE,suggestedMethod("SG")); assertEquals(Method.SINGAPORE,suggestedMethod("BN"))
        val p = Preferences(city = City("Jakarta",-6.2088,106.8456,"Asia/Jakarta"),method = Method.INDONESIA)
        val sg = p.copy(method = Method.SINGAPORE); val day = LocalDate.of(2026,12,15)
        fun shift(prayer: Prayer) = (event(day,prayer,p).time.epochSecond-event(day,prayer,sg).time.epochSecond)/60
        assertEquals(20.0,Method.INDONESIA.fajr,0.0); assertEquals(18.0,Method.INDONESIA.isha,0.0)
        assertTrue(Prayer.entries.filter {it != Prayer.SUNRISE}.all {shift(it) in 1..4}); assertTrue(shift(Prayer.SUNRISE) in -4..0)
    }
    @Test fun thePolarEstimateIsAskedForAndNamed() {
        var p = Preferences(city = City("Tromsø",69.65,18.96,"Europe/Oslo"))
        val june = LocalDate.of(2027,6,21); val march = LocalDate.of(2027,3,21)
        assertTrue(calc.calculate(june,p).events.isEmpty())
        val plain = calc.calculate(march,p)
        p = p.copy(polarEstimate = true)
        val d = calc.calculate(june,p)
        assertTrue(d.complete); assertEquals(DayIssue.POLAR_ESTIMATE,d.issue)
        assertEquals(d.events.map {it.time}.sorted(),d.events.map {it.time})
        assertEquals("a day that can be worked out is untouched",plain,calc.calculate(march,p))
    }

    // ── Silence ──

    @Test fun tarawihLengthensOnlyTheIshaOfRamadan() {
        var p = Preferences(ramadanMode = true)
        val eve = first(9,1,p).minusDays(1); val last = first(10,1,p).minusDays(1)
        fun isha(d: LocalDate) = event(d,Prayer.ISHA,p)
        assertEquals("off until chosen",p.windowFor(isha(eve)),p.silenceFor(isha(eve)))
        p = p.copy(taraweehSilence = true,taraweehSilenceMinutes = 120)
        assertEquals("the first tarawih is on the eve",120,p.silenceFor(isha(eve)))
        assertEquals(p.windowFor(isha(eve.minusDays(1))),p.silenceFor(isha(eve.minusDays(1))))
        assertEquals("no tarawih on the eve of Eid",p.windowFor(isha(last)),p.silenceFor(isha(last)))
        assertEquals(p.windowFor(event(eve.plusDays(3),Prayer.FAJR,p)),p.silenceFor(event(eve.plusDays(3),Prayer.FAJR,p)))
        // The countdown and the after-prayer card end with the prayer, not with tarawih.
        val e = isha(eve); assertEquals(CountdownPhase.ADHAN,widgetPrayer(e.time.plusSeconds(p.windowFor(e)*60L+60),p)!!.phase)
    }
    @Test fun fridaySilenceIsAsChosenAndOthersOutlastTheIqama() {
        val friday = LocalDate.of(2026,12,25)
        var p = Preferences(fridaySilenceMinutes = 15,iqamaMinutes = defaultIqamaMinutes()+(Prayer.DHUHR to 45)).normalized()
        assertEquals(15,p.windowFor(event(friday,Prayer.DHUHR,p)))
        for(wait in listOf(1,60,114,115,116,118,120)) {
            p = Preferences(iqamaMinutes = defaultIqamaMinutes()+(Prayer.ISHA to wait)).normalized()
            assertTrue("$wait",p.silenceFor(event(LocalDate.of(2026,12,15),Prayer.ISHA,p)) >= wait+SILENCE_AFTER_IQAMA_MINUTES)
        }
    }
    @Test fun aPauseAndAnExcuseStopTheSilenceAlone() {
        val day = LocalDate.of(2026,12,24); var p = Preferences(autoSilent = true,adhanNotifications = true); val events = calc.calculate(day,p).events
        fun silences(rests: Boolean = false) = prayerSchedule(events,p,rests).filter {it.action == PrayerAction.SILENCE}.map {it.event.prayer}
        assertEquals(5,silences().size); assertEquals(0,silences(rests = true).size)
        p = p.copy(silencePausedUntil = event(day,Prayer.ASR,p).time.epochSecond)
        assertEquals("the one at its very end is silent again",listOf(Prayer.ASR,Prayer.MAGHRIB,Prayer.ISHA),silences())
        assertEquals(5,prayerSchedule(events,p,true).count {it.action == PrayerAction.ADHAN})
    }
    @Test fun aSilenceCanBeLengthenedWhileItLasts() {
        val store = MemoryJournal(); val phone = MemoryAudio(); val alarm = MemoryAlarm(); var now = 1_000_000L
        val sessions = SilenceSessionManager(store,phone,alarm,{now})
        assertNull("nothing to lengthen",sessions.extend(10))
        val s = sessions.start("manual:1",now,30,Ringer.SILENT)!!
        now += 60_000
        val longer = sessions.extend(10)!!
        assertEquals(s.deadline+600_000L,longer.deadline); assertEquals(longer.deadline,alarm.at); assertEquals(s.original,longer.original)
        repeat(40) {sessions.extend(10)}
        assertTrue(alarm.at <= now+MAX_SILENCE_MINUTES*60_000L)
        phone.mode = Ringer.VIBRATE
        assertNull("changed by hand: it is the person's again",sessions.extend(10))
    }
    @Test fun aRunningSilenceFollowsItsPrayerAndIsNeverShortened() {
        val store = MemoryJournal(); val phone = MemoryAudio(); val alarm = MemoryAlarm(); val now = 1_000_000L
        val sessions = SilenceSessionManager(store,phone,alarm,{now})
        val s = sessions.start("ASR:1",now,30,Ringer.SILENT)!!
        assertEquals("earlier: not shortened",s.deadline,sessions.follow("ASR:1",s.deadline-600_000)!!.deadline)
        assertNull("another prayer's",sessions.follow("MAGHRIB:2",s.deadline+600_000))
        assertEquals(s.deadline+600_000,sessions.follow("ASR:1",s.deadline+600_000)!!.deadline); assertEquals(s.deadline+600_000,alarm.at)
        phone.mode = Ringer.NORMAL
        assertNull("changed by hand",sessions.follow("ASR:1",s.deadline+900_000))
    }
    private class MemoryJournal: JournalStore { var j = SessionJournal(); override fun read() = j; override fun write(value: SessionJournal) { j = value } }
    private class MemoryAudio: RingerPort { var mode = Ringer.NORMAL; override fun capable() = true; override fun current() = mode; override fun set(mode: Ringer) { this.mode = mode } }
    private class MemoryAlarm: RestoreAlarm { var at = 0L; override fun schedule(id: String, deadline: Long) { at = deadline }; override fun cancel() { at = 0 } }

    @Test fun theSilenceIsToldHonestly() {
        val day = LocalDate.of(2026,12,24); var p = Preferences(city = riyadh); val e = event(day,Prayer.ASR,p); val end = e.time.plusSeconds(p.silenceFor(e)*60L); val on = SilenceState(automatic = true)
        val maghrib = event(day,Prayer.MAGHRIB,p)
        assertEquals(SilenceFact.Next(e),SilenceFact.at(e.time.minusSeconds(1),p,on))
        assertEquals(SilenceFact.Due(end),SilenceFact.at(e.time,p,on))
        assertEquals(SilenceFact.On(end),SilenceFact.at(e.time.plusSeconds(30),p,SilenceState(end,true,e.time.plusSeconds(4))))
        assertEquals("ended early by the person: the next one",SilenceFact.Next(maghrib),SilenceFact.at(e.time.plusSeconds(300),p,SilenceState(automatic = true,answered = e.time.plusSeconds(4))))
        assertEquals(SilenceFact.On(end),SilenceFact.at(e.time,p,SilenceState(end))); assertEquals(SilenceFact.Off,SilenceFact.at(e.time,p,SilenceState()))
        p = p.copy(enabled = p.enabled-Prayer.ASR); assertEquals(SilenceFact.Next(maghrib),SilenceFact.at(e.time,p,on))
        val back = e.time.plusSeconds(20*3600); p = Preferences(city = riyadh,silencePausedUntil = back.epochSecond)
        assertEquals(SilenceFact.Paused(Instant.ofEpochSecond(p.silencePausedUntil)),SilenceFact.at(e.time,p,on))
        assertTrue(Instant.ofEpochSecond(back.epochSecond) in SilenceFact.moments(e.time,back.plusSeconds(60),p,on))
        assertTrue((SilenceFact.at(back,p,on) as SilenceFact.Next).event.time > back)
    }

    // ── The prayer's own time ──

    @Test fun thePrayersTimeMinuteByMinute() {
        val base = Preferences(city = riyadh); val away = base.copy(city = london)
        for((iso,p) in listOf("2026-12-24" to base,"2026-12-25" to base,"2027-02-20" to base,"2026-12-24" to base.copy(iqamaClock = mapOf(Prayer.ISHA to 23*60+55)),"2027-03-28" to away,"2027-06-21" to away)) {
            val day = LocalDate.parse(iso); val all = (-1L..1L).flatMap {calc.calculate(day.plusDays(it),p).prayers}; assertEquals(15,all.size)
            val seen = mutableSetOf<Prayer>(); var t = midnight(day,p); val end = midnight(day.plusDays(1),p)
            while(t <= end) {
                val want = all.lastOrNull {e->e.time <= t && t < e.time.plusSeconds(maxOf(p.windowFor(e),p.iqamaFor(e))*60L)}
                val got = PrayerNow.at(t,p,calculator = calc)
                assertEquals("$iso $t",want,got?.event)
                got?.let {seen += it.event.prayer; assertTrue(it.end >= it.iqama)}
                t = t.plusSeconds(120)
            }
            assertEquals(iso,dailyPrayers.toSet(),seen)
        }
        val f = event(LocalDate.of(2026,12,25),Prayer.DHUHR,base); val j = PrayerNow.of(f,base)
        assertEquals(f.time,j.iqama); assertEquals(3600,j.end.epochSecond-f.time.epochSecond)
    }
    @Test fun recordedOrExcusedItIsOver() {
        var p = Preferences(city = london,method = Method.MWL,silenceMinutes = defaultSilenceMinutes()+(Prayer.ISHA to 120))
        val date = LocalDate.of(2027,6,21); val isha = event(date,Prayer.ISHA,p).time
        assertNotEquals("after midnight",date,isha.atZone(p.city.zoneId).toLocalDate())
        assertEquals(isha,PrayerNow.at(isha,p,log = PrayerLog())?.event?.time)
        val log = PrayerLog().withStatus(date,Prayer.ISHA,PrayerStatus.JAMAAH)
        assertNull(PrayerNow.at(isha,p,log = log)); assertNull(PrayerNow.at(isha,p,log = PrayerLog().startExcuse(date)))
        p = p.copy(prayerLog = false); assertNotNull(PrayerNow.at(isha,p,log = log))
    }

    // ── Reminders ──

    @Test fun remindersOfTheirOwnDays() {
        val p = Preferences(ramadanMode = true,lastTenQiyam = true,fitrReminder = true); val zone = p.city.zoneId
        fun kinds(from: LocalDate): List<Pair<Reminder,LocalDate>> = (0L..1L).flatMap {reminderSchedule(calc.around(midnight(from.plusDays(it),p),p),p)}.distinct()
            .filter {it.reminder in setOf(Reminder.QIYAM,Reminder.FITR)}.map {it.reminder!! to it.at.atZone(zone).toLocalDate()}
        val start = first(9,1,p)
        assertTrue("not before the last ten",kinds(start).none {it.first == Reminder.QIYAM && hijriDay(it.second,p)!! < 21})
        assertTrue(kinds(start.plusDays(21)).any {it.first == Reminder.QIYAM})
        assertTrue(kinds(start.plusDays(26)).any {it.first == Reminder.FITR && hijriDay(it.second,p) == 28})
        assertTrue(kinds(first(1,5,p)).isEmpty())
    }
    @Test fun oneFastPlannedHasItsSuhoorAndEidItsWord() {
        val day = LocalDate.of(2027,1,12); val p = Preferences(fastPlanned = day,suhoorMinutes = 50)
        val s = reminderSchedule(calc.around(midnight(day,p),p),p).filter {it.reminder == Reminder.SUHOOR}
        assertEquals(1,s.size); assertEquals(event(day,Prayer.FAJR,p).time.minusSeconds(50*60),s[0].at)
        val eid = first(10,1,p); val q = Preferences(fastingReminders = true)
        assertEquals(1,reminderSchedule(calc.around(midnight(eid,q),q),q).count {it.reminder == Reminder.SHAWWAL})
        assertEquals(0,reminderSchedule(calc.around(midnight(eid.plusDays(5),q),q),q).count {it.reminder == Reminder.SHAWWAL})
    }
    @Test fun aReminderFarAwayIsPlannedAgainTomorrow() {
        // On Saturday morning the reading of Friday lies beyond the days worked out.
        val saturday = LocalDate.of(2026,12,26); val p = Preferences(kahfReminder = true); val now = midnight(saturday,p).plusSeconds(9*3600)
        val planned = upcomingPrayerSchedule(calc,now,p).filter {it.at > now}
        assertTrue(planned.isEmpty())
        val again = planRenewal(planned,now,p)!!
        assertEquals(PrayerAction.RENEW,again.action); assertTrue(again.at > now && again.at <= now.plusSeconds(86_400))
        assertNull("nothing is on: nothing is planned",planRenewal(emptyList(),now,Preferences()))
        val busy = Preferences(adhanNotifications = true); assertNull(planRenewal(upcomingPrayerSchedule(calc,now,busy).filter {it.at > now},now,busy))
        // Followed from day to day it reaches the reminder.
        var t = now; var found = false
        repeat(8) {
            val next = upcomingPrayerSchedule(calc,t,p).filter {it.at > t}
            if(next.any {it.at <= t.plusSeconds(86_400) && it.reminder == Reminder.KAHF}) found = true else planRenewal(next,t,p)?.let {t = it.at}
        }
        assertTrue(found)
    }
    @Test fun afterJumuahItsSunnahIsRemembered() {
        val friday = LocalDate.of(2026,12,25); val p = Preferences(rawatibReminder = true); val e = event(friday,Prayer.DHUHR,p)
        val at = reminderSchedule(listOf(calc.calculate(friday,p)),p)
        assertTrue(at.none {it.reminder == Reminder.RAWATIB_BEFORE && it.event.prayer == Prayer.DHUHR})
        assertEquals(e.time.plusSeconds(p.windowFor(e)*60L),at.first {it.reminder == Reminder.RAWATIB_AFTER && it.event.prayer == Prayer.DHUHR}.at)
        assertEquals(1,at.count {it.reminder == Reminder.DAY_HARVEST})
    }
    @Test fun theQuestionNeverComesDuringAPrayerOrItsSilence() {
        for(c in listOf(riyadh,london,City("Jakarta",-6.2,106.8,"Asia/Jakarta"),City("Oslo",59.9,10.75,"Europe/Oslo"))) {
            var none = 0; var all = 0
            for(month in 1..12) {
                val base = Preferences(city = c,quizReminder = true); val day = LocalDate.of(2026,month,21); val events = (-1L..1L).flatMap {calc.calculate(day.plusDays(it),base).prayers}
                for(minute in 0 until 1440 step 7) {
                    val p = base.copy(quizReminderAt = minute); all++
                    val at = quizMoment(day,events,p); if(at == null) {none++; continue}
                    assertEquals("${c.name} $month $minute",day,at.atZone(c.zoneId).toLocalDate())
                    events.forEach {e->assertFalse("${c.name} $month $minute ${e.prayer}",at >= e.time.minusSeconds(600) && at < e.time.plusSeconds(p.silenceFor(e)*60L))}
                }
            }
            assertTrue(c.name,none < all/50)
        }
        val p = Preferences(quizReminder = true,quizReminderAt = 600); val day = LocalDate.of(2026,12,15); val events = calc.calculate(day,p).prayers
        assertEquals("a free minute is kept as chosen",10*3600,quizMoment(day,events,p)!!.atZone(p.city.zoneId).toLocalTime().toSecondOfDay())
        // Given the whole day with its sunrise, it tells the same time: sunrise has no length to ask for.
        for(minute in 0 until 1440 step 60) p.copy(quizReminderAt = minute).let {q->assertEquals(quizMoment(day,events,q),quizMoment(day,calc.calculate(day,q).events,q))}
    }

    // ── The timer and the alarms ──

    @Test fun theTimerGoesFromTheAdhanToThePrayersEnd() {
        val day = LocalDate.of(2026,12,24); val p = freshPreferences().copy(city = riyadh); val e = event(day,Prayer.ASR,p); val t = p.timerFor(e)!!
        assertEquals(e.time.minusSeconds(300),t.from); assertEquals(p.iqamaAt(e),t.iqama); assertEquals(t.end,t.until)
        assertEquals(CountdownPhase.ADHAN,t.phase(e.time.minusSeconds(1))); assertEquals(CountdownPhase.IQAMA,t.phase(e.time)); assertEquals(CountdownPhase.PRAYER,t.phase(t.iqama))
        assertNull(t.phase(t.until)); assertNull(t.phase(t.from.minusSeconds(1))); assertEquals(listOf(t.from,e.time,t.iqama),t.moments())
        // An update changes nothing: the wait for the iqama alone, from the adhan.
        val old = Preferences(city = riyadh).timerFor(e)!!
        assertEquals(e.time,old.from); assertEquals(old.iqama,old.until)
        // On Friday there is no iqama to wait for.
        val f = event(LocalDate.of(2026,12,25),Prayer.DHUHR,p); val j = p.timerFor(f)!!
        assertTrue(j.jumuah); assertEquals(CountdownPhase.PRAYER,j.phase(f.time)); assertNull(Preferences(city = riyadh).timerFor(f))
        assertNull(p.copy(timerPrayers = setOf(Prayer.FAJR)).timerFor(e)); assertNull(p.copy(timerAdhan = false,liveIqama = false).timerFor(e))
        assertEquals(p.iqamaAt(e).minusSeconds(300),p.copy(timerAdhan = false).timerFor(e)!!.from)
    }
    @Test fun alarmsRingForWhatWasChosen() {
        val day = calc.calculate(LocalDate.of(2027,3,4),Preferences()); var p = Preferences()
        assertTrue(alarmsOf(day,p).isEmpty())
        p = p.copy(alarmAdhan = true,alarmIqama = true,wakeAlarm = true,wakeMinutes = 40)
        val all = alarmsOf(day,p); val fajr = day.time(Prayer.FAJR)!!
        assertEquals("Fajr alone until more are chosen",listOf(AlarmKind.ADHAN to fajr,AlarmKind.IQAMA to fajr.plusSeconds(20*60),AlarmKind.WAKE to fajr.minusSeconds(2400)),all.map {it.first to it.third})
        assertEquals("prayed already",0,alarmsOf(day,p) {_,_->true}.count {it.first == AlarmKind.IQAMA})
        // Muting the adhan leaves the alarms asked for by name.
        assertEquals(all,alarmsOf(day,p.copy(adhanMutedUntil = fajr.epochSecond+86_400)))
        assertEquals(day.time(Prayer.SUNRISE)!!.minusSeconds(2400),alarmsOf(day,p.copy(wakeBefore = Prayer.SUNRISE)).last().third)
    }

    // ── Places ──

    @Test fun thePlaceKeepsItsMosqueAndCorrections() {
        val home = Preferences(iqamaClock = mapOf(Prayer.FAJR to 330),offsets = mapOf(Prayer.ASR to 3),activeMosque = "a",iqamaMinutes = defaultIqamaMinutes()+(Prayer.FAJR to 30),fridaySilenceMinutes = 40)
        var p = home.movedTo(istanbul,setOf("a","b"))
        assertTrue(p.iqamaClock.isEmpty()); assertTrue(p.offsets.isEmpty()); assertNull(p.activeMosque)
        p = p.copy(activeMosque = "b",iqamaMinutes = p.iqamaMinutes.mapValues {10},fridaySilenceMinutes = 20)
        // "Locate me" on return names a neighbouring town.
        val back = p.movedTo(City("Near",home.city.latitude+0.15,home.city.longitude,home.city.zone),setOf("a","b"))
        assertEquals(330,back.iqamaClock[Prayer.FAJR]); assertEquals(3,back.offsets[Prayer.ASR]); assertEquals("a",back.activeMosque)
        assertEquals(30,back.iqamaMinutes[Prayer.FAJR]); assertEquals(40,back.fridaySilenceMinutes)
        assertNull("a mosque deleted since is not followed",p.movedTo(home.city,setOf("b")).activeMosque)
        assertEquals("the city left is one tap away",listOf("Istanbul"),back.recentCities.take(1).map {it.name})
    }
    @Test fun citiesChosenLast() {
        var p = Preferences()
        for(i in 0 until 6) p = p.remembering(City("C$i",i*5.0,10.0,"UTC"))
        assertEquals(listOf("C4","C5","C3","C2"),p.remembering(City("C4",20.0,10.0,"UTC")).recentCities.map {it.name})
    }
    @Test fun travelIsNoticedOnceAndTheWayHomeToo() {
        val now = Instant.parse("2026-12-24T12:00:00Z"); val riyadhZone = ZoneId.of("Asia/Riyadh"); val home = Preferences(city = riyadh,phoneZone = "Asia/Riyadh")
        assertNull(home.travel(riyadhZone,now)); assertEquals(Travel.AWAY,home.travel(ZoneId.of("Europe/London"),now))
        // The same clock in another country: only the zone's name says so.
        assertEquals(Travel.AWAY,home.travel(ZoneId.of("Europe/Istanbul"),now)); assertNull(Preferences(city = riyadh).travel(ZoneId.of("Europe/Istanbul"),now))
        assertNull("dismissed for this zone",home.copy(travelSeen = "Europe/London").travel(ZoneId.of("Europe/London"),now))
        assertEquals(Travel.HOME,home.copy(city = london,homeCity = riyadh).travel(riyadhZone,now))
        assertNull(home.copy(travelSeen = "Asia/Riyadh").settled(riyadhZone,now).travelSeen)
    }
    /** Apart, the adhan's timer goes when it is called, and the iqama's own comes later; together, one goes on. */
    @Test fun twoTimersLeaveTheTimeBetweenThemEmpty() {
        val day = LocalDate.of(2026,12,24); val apart = freshPreferences().copy(city = riyadh,timerContinuous = false); val e = event(day,Prayer.ASR,apart)
        val t = apart.timerFor(e)!!
        assertEquals(apart.iqamaAt(e).minusSeconds(300),t.resume)
        assertEquals(CountdownPhase.ADHAN,t.phase(e.time.minusSeconds(1))); assertEquals(CountdownPhase.IQAMA,t.phase(e.time.plusSeconds(30)))
        assertNull(t.phase(e.time.plusSeconds(120))); assertEquals(CountdownPhase.IQAMA,t.phase(t.resume)); assertEquals(CountdownPhase.PRAYER,t.phase(t.iqama))
        assertEquals(listOf(t.from,e.time,t.resume,t.iqama),t.moments())
        val one = apart.copy(timerContinuous = true).timerFor(e)!!
        assertEquals(CountdownPhase.IQAMA,one.phase(e.time.plusSeconds(120))); assertEquals(listOf(one.from,e.time,one.iqama),one.moments())
    }
    /** The plan draws the timer at each of its stages, and leaves the adhan's moment to the adhan's own alert. */
    @Test fun thePlanDrawsTheTimerAtEachStage() {
        val day = LocalDate.of(2026,12,24); val p = freshPreferences().copy(city = riyadh); val events = calc.calculate(day,p).events
        fun live(q: Preferences) = prayerSchedule(events,q).filter {it.action == PrayerAction.LIVE && it.event.prayer == Prayer.ASR}.map {it.at}
        val t = p.timerFor(event(day,Prayer.ASR,p))!!
        assertEquals(t.moments(),live(p))
        assertEquals(t.moments()-t.event.time,live(p.copy(adhanNotifications = true)))
        // Whoever uses no alert and never asked for the timer has nothing of it.
        assertTrue(live(Preferences(city = riyadh)).isEmpty())
    }
    /** The settings are asked in the words people use. */
    @Test fun theSettingsAreFoundByTheirOwnWords() {
        assertEquals(listOf("صوت","اذان").map(::citySearchKey),SettingsSearch.terms("كيف أوقف صوت الأذان؟"))
        assertTrue(SettingsSearch.found(citySearchKey("يصمت"),citySearchKey("صمت الهاتف وقت الصلاة")))
        assertTrue(SettingsSearch.matches(SettingsSearch.terms("how do I change the iqama"),"iqama and prayer length"))
        assertEquals(listOf("كيف").map(::citySearchKey),SettingsSearch.terms("كيف"))
        assertFalse(SettingsSearch.matches(SettingsSearch.terms(""),"anything"))
    }
    /** One kind of digits in a line, by the app's language when nothing is chosen. */
    @Test fun digitsAreOfOneKind() {
        assertEquals("من ٥:٤٠ ص، ٣٥ دقيقة",Phrases.render("من 5:40 ص، ٣٥ دقيقة",Digits.AUTO,"ar"))
        assertEquals("5:40 · 35",Phrases.render("5:40 · ٣٥",Digits.LATIN,"ar"))
        assertEquals("14 দিনে 0",Phrases.render("১৪ দিনে 0",Digits.AUTO,"bn")); assertEquals("5:40",Phrases.render("5:40",Digits.AUTO,"en"))
        assertEquals("أندرويد ١٦ · Android 16 · AES-256",Phrases.render("أندرويد 16 · Android 16 · AES-256",Digits.AUTO,"ar"))
    }
    /** The same cases the iOS core is held to. */
    @Test fun whatIsCountedAgreesWithItsNumber() {
        mapOf("الإقامة بعد 10 دقيقة" to "الإقامة بعد 10 دقائق","٢٠ دقيقة" to "٢٠ دقيقة","بقي 20 صفحات" to "بقي 20 صفحة","٤ أيام · 30 أيام" to "٤ أيام · 30 يومًا","1 pages, 2 pages" to "1 page, 2 pages",
            "9 درسًا · 12 درسًا · 2 درسًا" to "9 دروس · 12 درسًا · درسان","1 lessons" to "1 lesson","5 دقيقتين" to "5 دقيقتين","الإقامة بعد ١ دقيقة" to "الإقامة بعد دقيقة واحدة","بعد 2 دقيقة" to "بعد دقيقتين",
            "11 دقيقة" to "11 دقيقة","٣٣ مرات · ١٠٠ مرات" to "٣٣ مرة · ١٠٠ مرة","10 ثانية" to "10 ثوانٍ","1 results, 1,001 pages" to "1 result, 1,001 pages").forEach {(a,b)->assertEquals(b,Phrases.agree(a))}
    }
    /** No direction is claimed where the place is known too loosely for how near the Kaaba is. */
    @Test fun theQiblaSaysOnlyWhatItKnows() {
        assertEquals(QiblaTrust.SURE,qiblaTrust(790.0,null)); assertEquals(QiblaTrust.SURE,qiblaTrust(69.0,null)); assertEquals(QiblaTrust.UNKNOWN,qiblaTrust(4.0,null))
        assertEquals(QiblaTrust.SURE,qiblaTrust(4.0,20.0)); assertEquals(QiblaTrust.UNKNOWN,qiblaTrust(4.0,2_000.0))
        assertEquals(QiblaTrust.BESIDE,qiblaTrust(.2,15.0)); assertEquals(QiblaTrust.UNKNOWN,qiblaTrust(.2,900.0))
    }
    /** The sa'i of Hajj may wait for the day of sacrifice in ifrad and qiran; a journey under way keeps its dates. */
    @Test fun theSaiMayWait() {
        fun sai(s: ManasikState)=Manasik.steps(s).filter {it.rite==Manasik.Rite.SAI}.map {it.part}
        val s=ManasikState(hajj=true,kind=Manasik.Kind.IFRAD)
        assertEquals(listOf(Manasik.Part.ARRIVAL,Manasik.Part.DAY10),sai(s)); assertEquals(listOf(Manasik.Part.DAY10),sai(s.copy(saiLater=true)))
        assertFalse(s.copy(saiLater=true).restarted().saiLater)
        val p=Preferences(city=riyadh)
        val first=(0L..400L).map {LocalDate.of(2026,1,1).plusDays(it)}.first {hijriMonth(it,p)==12 && hijriDay(it,p)==1}
        assertEquals(first.plusDays(7),Manasik.eighth(first.plusDays(12),p)); assertEquals(first.plusDays(7),Manasik.eighth(first.plusDays(18),p,true))
        assertTrue(Manasik.eighth(first.plusDays(18),p)!!>first.plusDays(300))
    }
    /** The very first khatma starts with a page of the first juz; a surah opened on its own is not one. */
    @Test fun aSurahOpenedAloneIsNotAKhatma() {
        assertTrue(KhatmaRule.advances(0,1,true)); assertTrue(KhatmaRule.advances(0,21,true)); assertFalse(KhatmaRule.advances(0,293,true)); assertFalse(KhatmaRule.advances(0,562,true))
        assertTrue(KhatmaRule.advances(100,101,false)); assertFalse(KhatmaRule.advances(100,99,false)); assertFalse(KhatmaRule.advances(100,293,false))
    }
}
