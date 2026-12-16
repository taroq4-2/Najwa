package org.najwa.core

import java.time.LocalDate

/**
 * "Halaqat al-Bayt": a parent follows a child's memorization page by page. The child recites with the page veiled;
 * the parent marks each ayah (clean, a hesitation, a prompt, missed). Each session moves the page up or down a ladder
 * of mastery, schedules its next review, and remembers the exact ayat where the child slips, so the next session
 * starts with them. Everything stays on the phone.
 */
object Tahfiz {
    const val PAGES = 604
    /** Days until the next review, by rung of the ladder (rung 0: not memorized yet). */
    val INTERVALS = intArrayOf(0, 1, 2, 4, 7, 14, 30, 60)
    const val TOP = 7
    /** From this rung a page counts as memorized; from [MASTERED] as mastered. */
    const val MEMORIZED = 1
    const val MASTERED = 5
    const val PASS = 80
    const val EXCELLENT = 95
}

/** Where the path starts: from An-Nas back towards Al-Baqarah (the usual way for children), or from Al-Fatihah on. */
enum class TahfizDirection { FROM_NAS, FROM_FATIHAH }

/** How an ayah went when recited from memory. */
enum class AyahMark(val weight: Float) { CLEAN(1f), HESITATION(.75f), PROMPTED(.4f), MISSED(0f) }

enum class SessionKind { NEW, REVIEW }

data class PageProgress(val rung: Int, val due: LocalDate, val sessions: Int, val lastScore: Int) {
    val memorized get() = rung >= Tahfiz.MEMORIZED
    val mastered get() = rung >= Tahfiz.MASTERED
}

data class TahfizSession(val date: LocalDate, val page: Int, val kind: SessionKind, val score: Int, val ayat: Int,
                         val slips: Int, val prompts: Int, val seconds: Int)

/** One child. [slips] counts, per ayah (index in the whole mushaf), the sessions in which it was not clean. */
data class Student(
    val id: String,
    val name: String,
    val color: Int = 0,
    val direction: TahfizDirection = TahfizDirection.FROM_NAS,
    /** New pages to add in a week (1–7); reviews come on top. */
    val newPerWeek: Int = 3,
    val pages: Map<Int, PageProgress> = emptyMap(),
    val slips: Map<Int, Int> = emptyMap(),
    val sessions: List<TahfizSession> = emptyList(),
    /** What the parent promised, and at how many memorized pages. */
    val promise: String = "",
    val promiseAt: Int = 0,
    val started: LocalDate? = null,
) {
    init {
        require(name.isNotBlank() && name.length <= 40)
        require(newPerWeek in 1..7 && promiseAt in 0..Tahfiz.PAGES && color in 0..7)
        require(pages.keys.all {it in 1..Tahfiz.PAGES})
    }

    /** The pages in the order of this child's path. */
    fun path(): List<Int> = if(direction == TahfizDirection.FROM_NAS) (Tahfiz.PAGES downTo 1).toList() else (1..Tahfiz.PAGES).toList()
    val memorized get() = pages.values.count {it.memorized}
    val mastered get() = pages.values.count {it.mastered}
    /** The next page that has never been passed. */
    fun nextNew(): Int? = path().firstOrNull {pages[it]?.memorized != true}
    /** Memorized pages due on [today], most overdue first, then the weakest. */
    fun due(today: LocalDate): List<Int> = pages.filter {(_, p) -> p.memorized && !p.due.isAfter(today)}
        .entries.sortedWith(compareBy({it.value.due}, {it.value.rung})).map {it.key}
    /** Days in a row (ending today or yesterday) with at least one session. */
    fun streak(today: LocalDate): Int {
        val days = sessions.map {it.date}.toSet()
        var d = if(today in days) today else today.minusDays(1)
        var n = 0
        while(d in days && n < 1000) {n++; d = d.minusDays(1)}
        return n
    }
    /** New pages passed in the seven days ending on [today]. */
    fun newThisWeek(today: LocalDate) = sessions.count {it.kind == SessionKind.NEW && it.score >= Tahfiz.PASS && !it.date.isBefore(today.minusDays(6))}
    /** Whether a new page is still wanted this week. */
    fun wantsNew(today: LocalDate) = newThisWeek(today) < newPerWeek && nextNew() != null
    /** The ayat (mushaf indexes) of [verses] this child stumbles on most, worst first. */
    fun weakest(verses: Collection<Int>, limit: Int = 3) = verses.filter {(slips[it] ?: 0) > 0}.sortedByDescending {slips[it]}.take(limit)

    /**
     * One recitation of [page], marked ayah by ayah ([marks] keyed by mushaf index). Returns the child with the page
     * moved on the ladder, its next review set, the slips counted, and the session kept (the last 400).
     */
    fun recite(page: Int, marks: Map<Int, AyahMark>, today: LocalDate, seconds: Int = 0): Student {
        require(page in 1..Tahfiz.PAGES && marks.isNotEmpty())
        val score = TahfizScore.of(marks.values)
        val before = pages[page]
        val kind = if(before?.memorized == true) SessionKind.REVIEW else SessionKind.NEW
        val rung = TahfizScore.nextRung(before?.rung ?: 0, score)
        val due = if(rung == 0) today.plusDays(1) else today.plusDays(Tahfiz.INTERVALS[rung].toLong())
        val progress = PageProgress(rung, due, (before?.sessions ?: 0) + 1, score)
        val newSlips = slips.toMutableMap()
        marks.forEach {(verse, mark) -> if(mark != AyahMark.CLEAN) newSlips[verse] = (newSlips[verse] ?: 0) + 1}
        val session = TahfizSession(today, page, kind, score, marks.size, marks.count {it.value == AyahMark.MISSED || it.value == AyahMark.HESITATION},
            marks.count {it.value == AyahMark.PROMPTED}, seconds.coerceAtLeast(0))
        return copy(pages = pages + (page to progress), slips = newSlips, sessions = (sessions + session).takeLast(400),
            started = started ?: today)
    }
}

object TahfizScore {
    /** 0–100: each ayah weighs the same; a hesitation costs a quarter, a prompt more than half, a missed ayah all. */
    fun of(marks: Collection<AyahMark>): Int = if(marks.isEmpty()) 0 else Math.round(100f * marks.sumOf {it.weight.toDouble()}.toFloat() / marks.size)
    /** Excellent climbs two rungs on a new page and one on a review; a pass climbs one; below it drops one. */
    fun nextRung(rung: Int, score: Int): Int = when {
        score >= Tahfiz.EXCELLENT -> rung + (if(rung == 0) 2 else 1)
        score >= Tahfiz.PASS -> rung + 1
        rung == 0 -> 0
        else -> maxOf(1, rung - 1)   // once memorized, a weak session brings it back to daily review, never out of the hifz
    }.coerceIn(0, Tahfiz.TOP)
    enum class Grade { EXCELLENT, VERY_GOOD, GOOD, AGAIN }
    fun grade(score: Int) = when {
        score >= Tahfiz.EXCELLENT -> Grade.EXCELLENT
        score >= 88 -> Grade.VERY_GOOD
        score >= Tahfiz.PASS -> Grade.GOOD
        else -> Grade.AGAIN
    }
}
