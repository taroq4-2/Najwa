package org.najwa.core

import java.time.LocalDate
import org.junit.Assert.*
import org.junit.Test

class Release20Test {
    private val day = LocalDate.of(2026, 12, 16)

    @Test fun twelveRakahsInFive() {
        assertEquals(12, Ratiba.entries.sumOf {it.rakahs})
        assertEquals(Ratiba.DHUHR_BEFORE, Ratiba.of(Prayer.DHUHR, true))
        assertNull(Ratiba.of(Prayer.ASR, false))
    }

    @Test fun allFiveMarkTheDayAndOneLessClearsIt() {
        var log = PrayerLog()
        Ratiba.entries.dropLast(1).forEach {log = log.withRatiba(day, it, true)}
        assertEquals(10, log.rawatibRakahs(day))
        assertFalse(SunnahPrayer.RAWATIB in log.sunnah[day].orEmpty())
        log = log.withRatiba(day, Ratiba.ISHA_AFTER, true)
        assertTrue(SunnahPrayer.RAWATIB in log.sunnah[day].orEmpty())
        assertEquals(1, log.rawatibDays(day))
        log = log.withRatiba(day, Ratiba.FAJR_BEFORE, false)
        assertFalse(SunnahPrayer.RAWATIB in log.sunnah[day].orEmpty())
    }

    @Test fun thePillMarksAllAndClearsAll() {
        val on = PrayerLog().withAllRawatib(day, true)
        assertEquals(12, on.rawatibRakahs(day))
        val off = on.withAllRawatib(day, false)
        assertEquals(0, off.rawatibRakahs(day))
        assertFalse(SunnahPrayer.RAWATIB in off.sunnah[day].orEmpty())
    }

    @Test fun streakCountsWholeDays() {
        var log = PrayerLog()
        (0L..2L).forEach {log = log.withAllRawatib(day.minusDays(it), true)}
        assertEquals(3, log.rawatibStreak(day))
        assertEquals(3, log.rawatibStreak(day.plusDays(1)))
    }

    @Test fun remindersFollowAdhanAndIqama() {
        val p = Preferences(rawatibReminder = true)
        val prayerDay = PrayerCalculator().calculate(day, p)
        val reminders = reminderSchedule(listOf(prayerDay), p).filter {it.reminder == Reminder.RAWATIB_BEFORE || it.reminder == Reminder.RAWATIB_AFTER}
        assertEquals(5, reminders.size)
        val fajr = prayerDay.events.first {it.prayer == Prayer.FAJR}
        assertEquals(fajr.time.plusSeconds(60), reminders.first {it.event.prayer == Prayer.FAJR}.at)
        val maghrib = prayerDay.events.first {it.prayer == Prayer.MAGHRIB}
        assertEquals(p.iqamaAt(maghrib).plusSeconds(15 * 60L), reminders.first {it.event.prayer == Prayer.MAGHRIB}.at)
        assertTrue(reminderSchedule(listOf(prayerDay), Preferences()).none {it.reminder == Reminder.RAWATIB_AFTER})
    }

    @Test fun scoreWeighsEachMark() {
        assertEquals(100, TahfizScore.of(List(10) {AyahMark.CLEAN}))
        assertEquals(0, TahfizScore.of(listOf(AyahMark.MISSED)))
        assertEquals(88, TahfizScore.of(listOf(AyahMark.CLEAN, AyahMark.HESITATION)))
    }

    @Test fun ladderClimbsAndFalls() {
        assertEquals(2, TahfizScore.nextRung(0, 100))
        assertEquals(1, TahfizScore.nextRung(0, 85))
        assertEquals(0, TahfizScore.nextRung(0, 50))
        assertEquals(4, TahfizScore.nextRung(3, 96))
        assertEquals(2, TahfizScore.nextRung(3, 50))
        assertEquals(1, TahfizScore.nextRung(1, 10))
        assertEquals(Tahfiz.TOP, TahfizScore.nextRung(Tahfiz.TOP, 100))
    }

    @Test fun reciteMovesThePageAndRemembersSlips() {
        val kid = Student("k", "Yusuf")
        assertEquals(604, kid.nextNew())
        val marks = mapOf(6230 to AyahMark.CLEAN, 6231 to AyahMark.HESITATION, 6232 to AyahMark.CLEAN, 6233 to AyahMark.CLEAN)
        val after = kid.recite(604, marks, day, 120)
        val page = after.pages.getValue(604)
        assertEquals(94, page.lastScore)
        assertEquals(1, page.rung)
        assertEquals(day.plusDays(1), page.due)
        assertEquals(1, after.slips[6231])
        assertEquals(603, after.nextNew())
        assertEquals(listOf(604), after.due(day.plusDays(1)))
        assertEquals(1, after.newThisWeek(day))
        assertEquals(listOf(6231), after.weakest(marks.keys))
        // Failing the review keeps it memorized, back to daily review.
        val failed = after.recite(604, marks.mapValues {AyahMark.MISSED}, day.plusDays(1))
        assertEquals(1, failed.pages.getValue(604).rung)
        assertEquals(SessionKind.REVIEW, failed.sessions.last().kind)
        assertEquals(2, failed.streak(day.plusDays(1)))
    }

    @Test fun fromFatihahWalksForward() {
        assertEquals(1, Student("a", "Maryam", direction = TahfizDirection.FROM_FATIHAH).nextNew())
    }

    @Test fun theNewScreensHaveParents() {
        assertEquals(Screen.HOME, Screen.RAWATIB.parent)
        assertEquals(Screen.TAHFIZ, Screen.TAHFIZ_STUDENT.parent)
        assertEquals(Screen.TAHFIZ_STUDENT, Screen.TAHFIZ_SESSION.parent)
        assertEquals(Screen.QURAN, Screen.QURAN_SETTINGS.parent)
    }

    // ── 1.11: the circle's links, forecast, milestones and calendar ──

    /** Pages 1..3 hold verses 0..9, 10..19, 20..29; verses 0..14 are surah 1, the rest surah 2. */
    private val versesOf = {page: Int -> (page - 1) * 10 until page * 10}
    private val surahOf = {verse: Int -> if(verse < 15) 1 else 2}
    private fun held(vararg pages: Int) = Student("k", "Yusuf", direction = TahfizDirection.FROM_FATIHAH,
        pages = pages.associateWith {PageProgress(3, day.plusDays(5), 2, 90)}, started = day.minusDays(30))

    @Test fun linksStayInsideMemorizedPagesAndSurahs() {
        val s = held(1, 2).copy(slips = mapOf(12 to 3))
        val qs = TahfizLinks.pick(s, versesOf, surahOf, 5, kotlin.random.Random(7))
        assertEquals(5, qs.size)
        assertTrue(qs.all {it.answer == it.cue + 1 && it.answer in 0..19 && surahOf(it.cue) == surahOf(it.answer)})
        assertTrue(qs.none {it.cue == 14})
        // The join the child slips on is always asked.
        assertTrue(qs.any {it.answer == 12})
        assertTrue(TahfizLinks.pick(held(), versesOf, surahOf).isEmpty())
    }

    @Test fun linksHealOrCountSlipsAndLeaveTheLadder() {
        val s = held(1, 2).copy(slips = mapOf(12 to 2, 5 to 1))
        val after = s.reciteLinks(mapOf(12 to AyahMark.CLEAN, 5 to AyahMark.CLEAN, 7 to AyahMark.MISSED), 1, day, 60)
        assertEquals(mapOf(12 to 1, 7 to 1), after.slips)
        assertEquals(s.pages, after.pages)
        assertEquals(SessionKind.LINKS, after.sessions.last().kind)
        assertEquals(67, after.sessions.last().score)
        assertTrue(after.linkedToday(day))
        assertEquals(0, after.newThisWeek(day))
    }

    @Test fun paceAndFinishDate() {
        val fresh = Student("k", "Yusuf", newPerWeek = 2, started = day)
        assertEquals(2.0, fresh.pace(day), 0.0)
        assertEquals(day.plusDays(35), fresh.finishBy(day, 10))
        assertNull(fresh.finishBy(day, 0))
        val sessions = (0 until 8).map {TahfizSession(day.minusDays(it * 3L), 600 - it, SessionKind.NEW, 90, 10, 0, 0, 60)}
        val busy = fresh.copy(started = day.minusDays(40), sessions = sessions)
        assertEquals(2.0, busy.pace(day), 0.001)
        val faster = busy.copy(sessions = sessions + (0 until 8).map {TahfizSession(day.minusDays(it * 3L + 1), 500 - it, SessionKind.NEW, 96, 10, 0, 0, 60)})
        assertEquals(4.0, faster.pace(day), 0.001)
    }

    @Test fun milestonesFollowTheChildsOrder() {
        val juz = listOf(1..2, 3..3)
        val surahs = listOf(1..1, 1..2, 3..3)
        val none = held()
        assertTrue(TahfizMilestones.of(none, juz, surahs).isEmpty())
        val one = held(1)
        assertEquals(listOf(Milestone(MilestoneKind.FIRST_PAGE), Milestone(MilestoneKind.SURAH, 1)), TahfizMilestones.of(one, juz, surahs))
        val two = held(1, 2)
        assertEquals(listOf(Milestone(MilestoneKind.SURAH, 2), Milestone(MilestoneKind.JUZ, 1)), TahfizMilestones.earned(one, two, juz, surahs))
        val days = (0 until 7).map {TahfizSession(day.minusDays(it.toLong()), 1, SessionKind.REVIEW, 96, 10, 0, 0, 60)}
        val steady = two.copy(sessions = days + days.take(3).map {it.copy(page = 2)})
        assertEquals(7, steady.bestStreak())
        val got = TahfizMilestones.of(steady, juz, surahs)
        assertTrue(Milestone(MilestoneKind.STREAK_7, 7) in got && Milestone(MilestoneKind.EXCELLENT_10, 10) in got)
    }

    @Test fun calendarKeepsTheBestScoreOfEachDay() {
        val s = held(1).copy(sessions = listOf(TahfizSession(day, 1, SessionKind.REVIEW, 70, 10, 2, 0, 60),
            TahfizSession(day, 1, SessionKind.REVIEW, 92, 10, 0, 0, 60), TahfizSession(day.minusDays(2), 1, SessionKind.REVIEW, 81, 10, 1, 0, 60)))
        val cal = s.calendar(day, 4)
        assertEquals(listOf(null, 81, null, 92), cal)
    }
}
