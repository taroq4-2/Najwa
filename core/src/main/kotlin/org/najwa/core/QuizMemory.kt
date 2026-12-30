package org.najwa.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// What is remembered of each question: what was missed comes back after a while, what is known rests longer each time,
// and what is known in each subject is counted from it. Also a family's challenge, played in turns.

/** How well one question is known, and the day from which it may be asked again. */
data class QuizMemory(
    val topic: QuizTopic, val level: QuizLevel,
    /** Right answers one after another, each after its rest; 0 after a miss. */
    val step: Int,
    /** The day it may come back, counted from 1970. */
    val due: Int,
) {
    companion object {
        /** Days of rest after a miss, then after the first right answer, the second… */
        val RESTS = listOf(1,4,10,25,60,120)
        fun day(at: Long, zone: ZoneId = ZoneId.systemDefault()) = Instant.ofEpochMilli(at).atZone(zone).toLocalDate().toEpochDay().toInt()
        fun today() = LocalDate.now().toEpochDay().toInt()
        internal fun rest(step: Int) = RESTS[step.coerceIn(RESTS.indices)]
    }
}

/** Who plays together on one phone, and how much. */
data class QuizFamily(/** An empty name is shown by its place. */ val names: List<String> = listOf("",""), val level: QuizLevel = QuizLevel.EASY, /** Questions for each person. */ val each: Int = 5) {
    fun sanitized() = copy(names=names.take(PEOPLE.last).map {it.takeCodePoints(24)}.let {it+List(maxOf(0,PEOPLE.first-it.size)) {""}},each=if(each in LENGTHS) each else 5)
    companion object {
        val PEOPLE = 2..4; val LENGTHS = listOf(3,5,10)
        /** Each person's own answers, when [n] people answered in turn. */
        fun shares(answers: List<QuizAnswer>, n: Int): List<List<QuizAnswer>> = (0 until maxOf(n,0)).map {p->answers.filterIndexed {i,_->i%n==p}}
        /** Those with the most right answers; nobody when all are even, nor when naming them would only point at the one left out. */
        fun leaders(answers: List<QuizAnswer>, n: Int): Set<Int> {
            val right = shares(answers,n).map {l->l.count {it.right}}; val top = right.maxOrNull() ?: return emptySet()
            if(right.none {it<top}) return emptySet()
            return right.indices.filter {right[it]==top}.toSet().takeIf {it.size*2<=n}.orEmpty()
        }
    }
}

/**
 * A miss brings the question back soon. A right answer lets it rest longer, but only once its rest is over:
 * repeating it at once proves nothing more.
 */
fun QuizState.remember(a: QuizAnswer, day: Int): QuizState {
    val q = a.question; val old = memory[q.id]
    if(!a.right) return copy(memory=memory+(q.id to QuizMemory(q.topic,q.level,0,day+QuizMemory.rest(0))))
    if(old!=null && old.step>0 && old.due>day) return this
    val step = minOf((old?.step ?: 0)+1,QuizMemory.RESTS.lastIndex)
    return copy(memory=memory+(q.id to QuizMemory(q.topic,q.level,step,day+QuizMemory.rest(step))))
}
/** Asked, with nothing said about who knew it: a family's questions do not come back soon either. */
fun QuizState.saw(ids: List<String>) = copy(seen=seen-ids.toSet()+ids).sanitized()
/** The memory of an older version, made from the tests it kept. */
internal fun QuizState.recalled(): QuizState {
    if(memory.isNotEmpty() || results.isEmpty()) return this
    val s = results.fold(this) {s,r->r.answers.fold(s) {t,a->t.remember(a,QuizMemory.day(r.date))}}
    // Missed in a review or in the question of the day since then.
    return s.copy(memory=s.memory+missed.associate {it.id to QuizMemory(it.topic,it.level,0,0)})
}
/** How many questions are known in each subject, level by level, up to what the bank holds of them. */
fun QuizState.mastery(goals: Map<QuizTopic,List<Int>>): Map<QuizTopic,List<Int>> =
    goals.mapValues {(t,g)->g.mapIndexed {i,n->minOf(n,memory.values.count {it.step>0 && it.topic==t && it.level.ordinal==i})}}
fun wellKnown(n: Int, goal: Int) = goal>0 && n*5>=goal*4
/** The level to practise next: the first that is not yet well known. */
fun nextLevel(known: List<Int>, goals: List<Int>): QuizLevel {
    val there = QuizLevel.entries.filter {it.ordinal in goals.indices && it.ordinal in known.indices && goals[it.ordinal]>0}
    return there.firstOrNull {!wellKnown(known[it.ordinal],goals[it.ordinal])} ?: there.lastOrNull() ?: QuizLevel.EASY
}

// ── The challenge beside the rest of the day ──

/** The challenge over seven days. Told beside the week's worship and never added to it. */
data class QuizWeek(/** Questions of the day answered, and rightly; tests finished, and the best of them in a hundred. */ val answered: Int, val right: Int, val tests: Int, val best: Int?) {
    val isEmpty get() = answered==0 && tests==0
    companion object {
        fun build(s: QuizState, day: LocalDate, zone: ZoneId): QuizWeek {
            val daily = (0L..6L).mapNotNull {s.daily[day.minusDays(it)]}
            val tests = s.results.filter {Instant.ofEpochMilli(it.date).atZone(zone).toLocalDate() in day.minusDays(6)..day}
            return QuizWeek(daily.size,daily.count {it},tests.size,tests.maxOfOrNull {it.percent})
        }
    }
}
