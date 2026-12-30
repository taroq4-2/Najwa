package org.najwa.core

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class TahfizCircleTest {
    private val d=LocalDate.of(2026,12,1)
    private fun s(id: String="a",name: String="أحمد")=Student(id,name,started=d)
    private fun session(day: Int,page: Int,kind: SessionKind=SessionKind.NEW,score: Int=90)=TahfizSession(d.plusDays(day.toLong()),page,kind,score,10,0,0,60)

    @Test fun mergeKeepsEverySessionOnceAndTheBetterPage() {
        val shared=session(0,604)
        val mine=s().copy(sessions=listOf(shared,session(1,603)),pages=mapOf(604 to PageProgress(2,d.plusDays(3),2,90),603 to PageProgress(1,d.plusDays(2),1,85)),slips=mapOf(10 to 1))
        val theirs=s(name="أحمد ع").copy(sessions=listOf(shared,session(2,604,SessionKind.REVIEW)),pages=mapOf(604 to PageProgress(3,d.plusDays(6),3,95),602 to PageProgress(1,d.plusDays(4),1,80)),
            slips=mapOf(10 to 3,11 to 1),started=d.minusDays(5))
        val m=TahfizCircle.merge(mine,theirs)
        assertEquals("أحمد",m.name)
        assertEquals(3,m.sessions.size)
        assertEquals(3,m.pages[604]!!.rung); assertNotNull(m.pages[603]); assertNotNull(m.pages[602])
        assertEquals(3,m.slips[10]); assertEquals(1,m.slips[11])
        assertEquals(d.minusDays(5),m.started)
        assertEquals(m,TahfizCircle.merge(m,m))
    }
    @Test fun aTieTakesTheLaterReview() {
        val a=s().copy(pages=mapOf(604 to PageProgress(2,d.plusDays(3),2,90)))
        val b=s().copy(pages=mapOf(604 to PageProgress(2,d.plusDays(5),2,70)))
        assertEquals(d.plusDays(5),TahfizCircle.merge(a,b).pages[604]!!.due)
    }
    @Test fun theOldestWaitingReviewComesFirst() {
        val today=d.plusDays(10)
        val late=s("b","بلال").copy(pages=mapOf(604 to PageProgress(1,d.plusDays(2),1,90)))
        val soon=s("c","تميم").copy(pages=mapOf(604 to PageProgress(1,d.plusDays(9),1,90),603 to PageProgress(1,d.plusDays(9),1,90)))
        val none=s("a","أحمد")
        val rows=TahfizCircle.today(listOf(none,soon,late),today)
        assertEquals(listOf("بلال","تميم","أحمد"),rows.map {it.student.name})
        assertEquals(8,rows[0].overdueDays); assertEquals(2,rows[1].due)
    }
    @Test fun theWeekCountsOnlyTheLastSevenDays() {
        val today=d.plusDays(10)
        val st=s().copy(sessions=listOf(session(1,604),session(5,603),session(9,602),session(10,604,SessionKind.REVIEW,70),session(10,0,SessionKind.LINKS,100)))
        val w=TahfizCircle.week(listOf(st),today).single()
        assertEquals(2,w.newPages); assertEquals(1,w.reviews); assertEquals(1,w.links); assertEquals(3,w.days)
        assertEquals(Math.round((90+90+70+100)/4.0).toInt(),w.average)
    }
}
