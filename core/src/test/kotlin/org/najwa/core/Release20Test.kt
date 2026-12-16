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
}
