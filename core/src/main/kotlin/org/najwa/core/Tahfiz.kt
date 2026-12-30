package org.najwa.core

import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlin.random.Random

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

/** A new page, a page reviewed, or a round of ayah links across what is memorized. */
enum class SessionKind { NEW, REVIEW, LINKS }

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
    /** Values from a file, brought back inside what the app offers. */
    fun sanitized(): Student {
        fun real(d: LocalDate)=d.year in 1900..2200
        return copy(
            // The id names the folder of the recordings: letters, digits and hyphens only, and never nothing.
            id=id.filter {it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it=='-'}.take(64).ifEmpty {"child"},
            name=cleanName(name,40),color=color.coerceIn(0,7),newPerWeek=newPerWeek.coerceIn(1,7),
            promise=cleanName(promise,80),promiseAt=promiseAt.coerceIn(0,Tahfiz.PAGES),started=started?.takeIf(::real),
            pages=pages.filter {(page,p)->page in 1..Tahfiz.PAGES && real(p.due)}
                .mapValues {(_,p)->p.copy(rung=p.rung.coerceIn(0,Tahfiz.TOP),sessions=p.sessions.coerceIn(0,10_000),lastScore=p.lastScore.coerceIn(0,100))},
            slips=slips.filter {(verse,n)->verse in 0 until 6236 && n>0}.mapValues {minOf(it.value,10_000)},
            sessions=sessions.filter {real(it.date) && it.page in 1..Tahfiz.PAGES}.takeLast(400).map {it.copy(score=it.score.coerceIn(0,100),
                ayat=it.ayat.coerceIn(0,6236),slips=it.slips.coerceIn(0,6236),prompts=it.prompts.coerceIn(0,6236),seconds=it.seconds.coerceIn(0,86_400))})
    }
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

    /** The longest run of days in a row with a session, ever. */
    fun bestStreak(): Int {
        val days = sessions.map {it.date}.toSortedSet()
        var best = 0; var run = 0; var last: LocalDate? = null
        for(d in days) {run = if(last != null && last.plusDays(1) == d) run + 1 else 1; best = maxOf(best, run); last = d}
        return best
    }
    /** New pages a week at the pace of the last four weeks; the parent's plan until there is a pace to speak of. */
    fun pace(today: LocalDate): Double {
        val recent = sessions.filter {it.kind == SessionKind.NEW && it.score >= Tahfiz.PASS && !it.date.isBefore(today.minusDays(27))}
        val since = started?.let {ChronoUnit.DAYS.between(it, today).toInt() + 1} ?: 0
        if(recent.size < 2 || since < 7) return newPerWeek.toDouble()
        return recent.size * 7.0 / minOf(28, since)
    }
    /** When [left] more pages will be memorized at this pace, or null when nothing is left. */
    fun finishBy(today: LocalDate, left: Int): LocalDate? {
        if(left <= 0) return null
        val weekly = pace(today).coerceAtLeast(.25)
        return today.plusDays(Math.ceil(left * 7 / weekly).toLong())
    }
    /** The best score of each of the last [days] days, oldest first; null on a day with no session. */
    fun calendar(today: LocalDate, days: Int = 28): List<Int?> = (days - 1 downTo 0).map {back ->
        val d = today.minusDays(back.toLong())
        sessions.filter {it.date == d}.maxOfOrNull {it.score}
    }
    /**
     * A round of ayah links, marked join by join ([marks] keyed by the answer's mushaf index). Pages keep their place on
     * the ladder; the slips move: a join missed is counted, a join now clean takes one count away.
     */
    fun reciteLinks(marks: Map<Int, AyahMark>, page: Int, today: LocalDate, seconds: Int = 0): Student {
        require(page in 1..Tahfiz.PAGES && marks.isNotEmpty())
        val score = TahfizScore.of(marks.values)
        val newSlips = slips.toMutableMap()
        marks.forEach {(verse, mark) ->
            if(mark != AyahMark.CLEAN) newSlips[verse] = (newSlips[verse] ?: 0) + 1
            else newSlips[verse]?.let {n -> if(n <= 1) newSlips.remove(verse) else newSlips[verse] = n - 1}
        }
        val session = TahfizSession(today, page, SessionKind.LINKS, score, marks.size, marks.count {it.value == AyahMark.MISSED || it.value == AyahMark.HESITATION},
            marks.count {it.value == AyahMark.PROMPTED}, seconds.coerceAtLeast(0))
        return copy(slips = newSlips, sessions = (sessions + session).takeLast(400), started = started ?: today)
    }
    /** Whether a round of links makes sense: two memorized pages at least. */
    val canLink get() = memorized >= 2
    /** Links done on [today]. */
    fun linkedToday(today: LocalDate) = sessions.any {it.kind == SessionKind.LINKS && it.date == today}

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

/**
 * "Wasl al-Ayat": the test a teacher gives at random. The parent reads out the end of one memorized ayah and the child
 * must carry on with the next, the joins where memorization breaks most. [cue] and [answer] are mushaf verse indexes.
 */
data class LinkQuestion(val cue: Int, val answer: Int)

object TahfizLinks {
    const val COUNT = 5
    /**
     * Up to [count] joins inside the memorized pages: the ayat this child slips on come first, then joins spread at
     * random. [versesOf] gives the verse indexes of a page, [surahOf] a verse's surah (a join never crosses a surah).
     */
    fun pick(s: Student, versesOf: (Int) -> IntRange, surahOf: (Int) -> Int, count: Int = COUNT, random: Random = Random.Default): List<LinkQuestion> {
        val joins = s.pages.filter {it.value.memorized}.keys.sorted().flatMap {page ->
            versesOf(page).toList().zipWithNext().filter {(a, b) -> surahOf(a) == surahOf(b)}.map {(a, b) -> LinkQuestion(a, b)}
        }
        if(joins.isEmpty()) return emptyList()
        val weak = joins.filter {(s.slips[it.answer] ?: 0) > 0}.sortedByDescending {s.slips[it.answer]}.take((count + 1) / 2)
        val rest = (joins - weak.toSet()).shuffled(random)
        return (weak + rest).take(count).shuffled(random)
    }
}

/** What a child has reached that deserves a word from the parent. [value] is the surah, the juz or the count. */
enum class MilestoneKind { FIRST_PAGE, SURAH, JUZ, PAGES_50, HALF, KHATM, STREAK_7, STREAK_30, EXCELLENT_10 }
data class Milestone(val kind: MilestoneKind, val value: Int = 0)

object TahfizMilestones {
    /** Every milestone reached, in the order a child usually meets them. [juzPages] and [surahPages] are page ranges. */
    fun of(s: Student, juzPages: List<IntRange>, surahPages: List<IntRange>): List<Milestone> = buildList {
        val held = s.pages.filter {it.value.memorized}.keys
        if(held.isNotEmpty()) add(Milestone(MilestoneKind.FIRST_PAGE))
        val surahs = surahPages.withIndex().filter {(_, r) -> r.all {it in held}}.map {it.index + 1}
        val juzs = juzPages.withIndex().filter {(_, r) -> r.all {it in held}}.map {it.index + 1}
        // In the child's own order, so the latest reached comes last.
        (if(s.direction == TahfizDirection.FROM_NAS) surahs.reversed() else surahs).forEach {add(Milestone(MilestoneKind.SURAH, it))}
        (if(s.direction == TahfizDirection.FROM_NAS) juzs.reversed() else juzs).forEach {add(Milestone(MilestoneKind.JUZ, it))}
        if(held.size >= 50) add(Milestone(MilestoneKind.PAGES_50, 50))
        if(held.size >= Tahfiz.PAGES / 2) add(Milestone(MilestoneKind.HALF))
        if(held.size >= Tahfiz.PAGES) add(Milestone(MilestoneKind.KHATM))
        val best = s.bestStreak()
        if(best >= 7) add(Milestone(MilestoneKind.STREAK_7, 7))
        if(best >= 30) add(Milestone(MilestoneKind.STREAK_30, 30))
        if(s.sessions.count {it.score >= Tahfiz.EXCELLENT} >= 10) add(Milestone(MilestoneKind.EXCELLENT_10, 10))
    }
    /** What [after] has that [before] had not: the milestones a session just earned. */
    fun earned(before: Student, after: Student, juzPages: List<IntRange>, surahPages: List<IntRange>) =
        of(after, juzPages, surahPages) - of(before, juzPages, surahPages).toSet()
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
