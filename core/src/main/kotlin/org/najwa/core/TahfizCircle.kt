package org.najwa.core

import java.time.LocalDate

/**
 * A child's record carried between two phones (both parents, or home and the mosque), and the
 * teacher's view of a whole circle. Nothing goes through a server: the record travels as a file.
 */
object TahfizCircle {
    /**
     * Two copies of the same child's record joined into one. Every session either phone recorded is kept once;
     * each page takes the copy with more sessions behind it (the later review on a tie); each ayah keeps the
     * higher count of slips. The name, colour and plan come from [mine].
     */
    fun merge(mine: Student,theirs: Student): Student {
        val sessions=(mine.sessions+theirs.sessions).distinct().sortedBy {it.date}
        val pages=(mine.pages.keys+theirs.pages.keys).associateWith {page->
            val a=mine.pages[page]; val b=theirs.pages[page]
            when {
                a==null -> b!!
                b==null -> a
                a.sessions!=b.sessions -> if(a.sessions>b.sessions) a else b
                else -> if(b.due.isAfter(a.due)) b else a
            }
        }
        val slips=(mine.slips.keys+theirs.slips.keys).associateWith {maxOf(mine.slips[it] ?: 0,theirs.slips[it] ?: 0)}.filterValues {it>0}
        val started=listOfNotNull(mine.started,theirs.started).minOrNull()
        return mine.copy(pages=pages,slips=slips,sessions=sessions,started=started)
    }

    /** One child in the teacher's list for [today]. */
    data class Row(val student: Student,val due: Int,val overdueDays: Int,val wantsNew: Boolean,val lastSession: LocalDate?)

    /** The circle for today: the children with the oldest reviews waiting first, then those with the most due. */
    fun today(students: List<Student>,today: LocalDate): List<Row> = students.map {s->
        val due=s.due(today)
        val oldest=due.mapNotNull {s.pages[it]?.due}.minOrNull()
        Row(s,due.size,oldest?.let {java.time.temporal.ChronoUnit.DAYS.between(it,today).toInt()} ?: 0,s.wantsNew(today),s.sessions.maxOfOrNull {it.date})
    }.sortedWith(compareByDescending<Row> {it.overdueDays}.thenByDescending {it.due}.thenBy {it.student.name})

    /** The week of one child for the circle's report: pages passed, reviews, links rounds, average score. */
    data class Week(val name: String,val newPages: Int,val reviews: Int,val links: Int,val average: Int?,val memorized: Int,val days: Int)

    fun week(students: List<Student>,today: LocalDate): List<Week> = students.map {s->
        val w=s.sessions.filter {!it.date.isBefore(today.minusDays(6)) && !it.date.isAfter(today)}
        Week(s.name,w.count {it.kind==SessionKind.NEW && it.score>=Tahfiz.PASS},w.count {it.kind==SessionKind.REVIEW},w.count {it.kind==SessionKind.LINKS},
            w.takeIf {it.isNotEmpty()}?.map {it.score}?.average()?.let {Math.round(it).toInt()},s.memorized,w.map {it.date}.distinct().size)
    }.sortedByDescending {it.newPages*3+it.reviews+it.links}
}
