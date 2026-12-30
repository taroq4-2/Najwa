package org.najwa.core

import java.time.Instant
import org.junit.Assert.*
import org.junit.Test

class NavigationWidgetTest {
    @Test fun detailBackUsesActualEntryAndRepeatedNavigationDoesNotGrowTrail() {
        val settings=Trails().touch(4)
        val silent=settings.go(Screen.SILENCE)
        val permissions=silent.go(Screen.PERMISSIONS)
        assertEquals(silent,permissions.back());assertEquals(settings,silent.back())
        assertEquals(permissions,permissions.go(Screen.PERMISSIONS))
        assertEquals(silent.trail,permissions.go(Screen.SILENCE).trail)
        // From home the silence page goes back home.
        val fromHome=Trails().go(Screen.SILENCE)
        assertEquals(0,fromHome.tab);assertEquals(Screen.HOME,fromHome.back()!!.screen);assertNull(Trails().back())
    }
    @Test fun eachSectionKeepsItsPlaceAndASecondTouchReturnsToItsFirstPage() {
        val quiz=Trails().touch(3).go(Screen.QUIZ)
        val away=quiz.touch(0)
        assertEquals(Screen.HOME,away.screen);assertEquals("back to the challenge",Screen.QUIZ,away.touch(3).screen)
        val lessons=away.touch(3).touch(3)
        assertEquals(Screen.LEARN,lessons.screen)
        assertNull("back from the page it opens on leaves the app",Trails(tab=2).back(2));assertEquals("and every other section goes back to it",Screen.ADHKAR,Trails(tab=2).touch(0).back(2)!!.screen)
        assertEquals("back from a section's first page is home, as it was left",Screen.QIBLA,Trails().go(Screen.QIBLA).touch(3).back()!!.screen)
        assertEquals(quiz,quiz.touch(9))
    }
    @Test fun aLinkOpensThePageWithItsOwnWayBack() {
        val session=Trails().open(Screen.TAHFIZ_SESSION)
        assertEquals(listOf(Screen.QURAN,Screen.TAHFIZ,Screen.TAHFIZ_STUDENT,Screen.TAHFIZ_SESSION),session.trail)
        Screen.entries.forEach {to->
            var t: Trails?=Trails().touch(2).open(to);assertEquals(to,t!!.screen);assertEquals(to.tab,t.tab)
            assertEquals(Screen.forTab(to.tab),t.trail.first());assertEquals(t.trail.toSet().size,t.trail.size)
            var steps=0;while(t!=null) {t=t.back();assertTrue(steps++<9)}
            assertEquals(Trails().open(to),Trails.from(Trails().open(to).saved()))
        }
        assertEquals(Trails(),Trails.from(emptyList()));assertEquals(Trails(),Trails.from(listOf("77","HOME,GONE","MUSHAF","","x",",")))
    }
    @Test fun everySubpageReturnsToHomeWithoutLoops() {
        Screen.entries.forEach {initial->
            var screen=initial
            val visited=mutableSetOf<Screen>()
            while(screen.parent!=null) {assertTrue(visited.add(screen));screen=screen.parent!!}
            assertEquals(Screen.HOME,screen)
        }
    }
    @Test fun settingsDetailsReturnToTheirListFirst() {
        listOf(Screen.ABOUT,Screen.CONTACT,Screen.PRIVACY).forEach {assertEquals(Screen.SETTINGS,it.parent)};assertEquals(Screen.ABOUT,Screen.SOURCES.parent)
        assertEquals(Screen.SETTINGS,Screen.INFORMATION.parent)
        assertEquals(Screen.SETTINGS,Screen.WIDGET.parent)
        assertEquals(Screen.SILENCE,Screen.PERMISSIONS.parent)
    }
    @Test fun savedNavigationAndTabsStayConsistent() {
        Screen.entries.forEach {assertEquals(it,Screen.fromSaved(it.name))}
        assertEquals(Screen.HOME,Screen.fromSaved("deleted_screen"))
        assertEquals(Screen.SETTINGS,Screen.forTab(Screen.PRIVACY.tab))
        // Five sections: home, mushaf, adhkar, Basira, settings; silence is reached from settings.
        assertEquals(listOf(Screen.HOME,Screen.QURAN,Screen.ADHKAR,Screen.LEARN,Screen.SETTINGS),(0 until Screen.TABS).map {Screen.forTab(it)})
        assertEquals(Screen.SETTINGS,Screen.SILENCE.parent)
        assertEquals(Screen.forTab(Screen.SETTINGS.tab),Screen.forTab(Screen.SILENCE.tab))
        assertEquals(Screen.QURAN.tab,Screen.MUSHAF.tab)
    }
    @Test fun widgetSkipsSunriseAndAdvancesAtPrayerBoundary() {
        val p=Preferences()
        val day=PrayerCalculator().calculate(java.time.LocalDate.of(2026,11,7),p)
        val fajr=day.events.first {it.prayer==Prayer.FAJR}
        assertEquals(Prayer.FAJR,widgetPrayer(fajr.time.minusSeconds(1),p)!!.prayer)
        assertEquals(CountdownPhase.IQAMA,widgetPrayer(fajr.time,p)!!.phase)
        assertEquals(Prayer.FAJR,widgetPrayer(fajr.time,p)!!.prayer)
        // Iqama (20 min) → prayer in progress until the Fajr silence window (35 min) ends.
        val prayer=widgetPrayer(fajr.time.plusSeconds(20*60),p)!!
        assertEquals(CountdownPhase.PRAYER,prayer.phase)
        assertEquals(Prayer.FAJR,prayer.prayer)
        assertEquals(fajr.time.plusSeconds(35*60),prayer.time)
        assertEquals(Prayer.DHUHR,widgetPrayer(fajr.time.plusSeconds(35*60),p)!!.prayer)
        // The home screen keeps its two phases.
        assertEquals(Prayer.DHUHR,prayerCountdown(day.events,fajr.time.plusSeconds(20*60),p)!!.prayer)
    }
    @Test fun widgetAdvancesToTomorrowAfterIsha() {
        val p=Preferences()
        val isha=PrayerCalculator().calculate(java.time.LocalDate.of(2026,11,7),p).events.last()
        assertEquals(CountdownPhase.PRAYER,widgetPrayer(isha.time.plusSeconds(15*60),p)!!.phase)
        val next=widgetPrayer(isha.time.plusSeconds(30*60),p)!!
        assertEquals(Prayer.FAJR,next.prayer)
        assertTrue(next.time>isha.time)
    }
    @Test fun widgetUsesCurrentCityTimeFormatAndIqamaSettings() {
        val p=Preferences(hour24=true,iqamaNotifications=true)
        val data=widgetPrayer(Instant.parse("2026-11-07T09:00:00Z"),p)!!
        assertEquals(p.city.name,data.city)
        assertEquals(displayTime(data.time,p),data.timeLabel)
        assertEquals(displayTime(data.time.plusSeconds(900),p),data.iqamaLabel)
        assertNull(widgetPrayer(Instant.parse("2026-11-07T09:00:00Z"),p.copy(showIqamaCountdown=false))!!.iqamaLabel)
    }
    @Test fun polarUnavailableTimesDoNotProduceBrokenCountdown() {
        val p=Preferences(city=City("القطب",89.0,0.0,"UTC"))
        assertNull(widgetPrayer(Instant.parse("2026-06-21T12:00:00Z"),p))
    }
}
