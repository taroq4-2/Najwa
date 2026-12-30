package org.najwa.core

/** The bottom bar has five sections: home (0), the mushaf (1), adhkar (2), Basira (3) and settings (4). Silence lives in settings. */
enum class Screen(val tab: Int) {
    HOME(0), SILENCE(4), SETTINGS(4), PERMISSIONS(4), NOTIFICATIONS(4),
    WIDGET(4), INFORMATION(4), ABOUT(4), CONTACT(4), PRIVACY(4), CALCULATION(4), APPEARANCE(4), QIBLA(0), BACKUP(4),
    MOSQUES(4), SOUND(4), SUNNAH(4), ADVANCED(4), TASBEEH(0), ADHKAR(2), TIMETABLE(0), PRAYER_LOG(0), QURAN(1), MUSHAF(1),
    FAMILY(1), FAMILY_KHATMA(1), READING_STATS(1), MANASIK(0), RITE(0), IHRAM_RULES(0), COMPANION(4),
    RAWATIB(0), QURAN_SETTINGS(1), TAHFIZ(1), TAHFIZ_STUDENT(1), TAHFIZ_SESSION(1), TAHFIZ_LINKS(1), ZAKAT(0),
    // 1.13
    LEARN(3), QUIZ(3), TIMER(4), HASANAT(0), IQAMA(4), HOME_LAYOUT(4), STUDIO(4), DHIKR_PLAN(4), PHONE_LINKS(4), KHATMA_PLAN(4), ADHKAR_SETTINGS(4), SOURCES(4),
    LEARN_DOOR(3), LESSON(3), LEARN_SAVED(3), QUIZ_RUN(3), QUIZ_END(3), QUIZ_ANSWERS(3), QUIZ_HISTORY(3), QUIZ_TOPIC(3), QUIZ_SHELF(3), QUIZ_PAPER(3),
    /** The person's own widgets, made from an empty board. */ BOARDS(4),
    /** Lessons and questions a parent makes. */ KIDS(3),
    /** Every dhikr there is, by its occasion. */ LIBRARY(2);
    val parent: Screen? get() = when(this) {
        HOME -> null
        SETTINGS, QIBLA, TASBEEH, ADHKAR, TIMETABLE, PRAYER_LOG, QURAN, MANASIK, RAWATIB, ZAKAT, LEARN, HASANAT -> HOME
        SILENCE -> SETTINGS
        PERMISSIONS -> SILENCE
        NOTIFICATIONS, WIDGET, INFORMATION, ABOUT, CONTACT, PRIVACY, CALCULATION, APPEARANCE, BACKUP, MOSQUES, SOUND, SUNNAH, ADVANCED, COMPANION,
        TIMER, IQAMA, HOME_LAYOUT, STUDIO, DHIKR_PLAN, PHONE_LINKS, KHATMA_PLAN, ADHKAR_SETTINGS -> SETTINGS
        SOURCES -> ABOUT
        BOARDS -> WIDGET
        LIBRARY -> ADHKAR
        MUSHAF, FAMILY, READING_STATS, QURAN_SETTINGS, TAHFIZ -> QURAN
        TAHFIZ_STUDENT -> TAHFIZ
        TAHFIZ_SESSION, TAHFIZ_LINKS -> TAHFIZ_STUDENT
        FAMILY_KHATMA -> FAMILY
        RITE, IHRAM_RULES -> MANASIK
        QUIZ, LEARN_DOOR, LEARN_SAVED -> LEARN
        LESSON -> LEARN_DOOR
        QUIZ_RUN, QUIZ_END, QUIZ_HISTORY, QUIZ_TOPIC, QUIZ_SHELF, KIDS -> QUIZ
        QUIZ_ANSWERS -> QUIZ_END
        QUIZ_PAPER -> QUIZ_SHELF
    }
    /** The first page of its section. */
    val isRoot get() = this == forTab(tab)
    companion object {
        fun fromSaved(value: String) = entries.firstOrNull {it.name==value} ?: HOME
        const val TABS = 5
        fun forTab(index: Int) = when(index) {1->QURAN;2->ADHKAR;3->LEARN;4->SETTINGS;else->HOME}
    }
}

/**
 * Where the person is. Each section keeps its own trail: leaving Basira in the challenge comes back to the challenge, and a
 * second touch on the open section returns to its first page.
 */
data class Trails(val tab: Int = 0, val trails: List<List<Screen>> = (0 until Screen.TABS).map {listOf(Screen.forTab(it))}) {
    val trail get() = trails[tab]
    val screen get() = trail.last()
    private fun with(index: Int, trail: List<Screen>) = trails.mapIndexed {i,t->if(i==index) trail else t}
    /** A touch on a section of the bar. */
    fun touch(index: Int) = when {
        index !in 0 until Screen.TABS -> this
        index != tab -> copy(tab=index)
        else -> copy(trails=with(index,listOf(Screen.forTab(index))))
    }
    /** From a page to another: a section's own first page changes the section, anything else opens over the page that asked for it. */
    fun go(to: Screen): Trails {
        if(to.isRoot) return copy(tab=to.tab,trails=with(to.tab,listOf(to)))
        if(to == screen) return this
        val at=trail.indexOf(to)
        return copy(trails=with(tab,if(at>=0) trail.take(at+1) else trail+to))
    }
    /** The page itself becomes another: what was finished here is not come back to. */
    fun turn(to: Screen): Trails {
        if(to.isRoot || trail.size<2) return go(to)
        val before=trail.dropLast(1);val at=before.indexOf(to)
        return copy(trails=with(tab,if(at>=0) before.take(at+1) else before+to))
    }
    /** From outside (a link, a notification, a widget): the page in its own section, with the way back it would have had there. */
    fun open(to: Screen): Trails {
        val way=generateSequence(to) {it.parent}.takeWhile {it.tab==to.tab}.toList().asReversed()
        val root=Screen.forTab(to.tab)
        return copy(tab=to.tab,trails=with(to.tab,if(way.first()==root) way else listOf(root)+way))
    }
    /** Null where the way back leaves the app: the first page of the section it opens on ([start]), which every other section goes back to. */
    fun back(start: Int = 0): Trails? = when {
        trail.size>1 -> copy(trails=with(tab,trail.dropLast(1)))
        tab != start -> copy(tab=start)
        else -> null
    }
    fun saved() = listOf(tab.toString())+trails.map {t->t.joinToString(",") {it.name}}
    companion object {
        fun from(saved: List<String>): Trails {
            val tab=saved.firstOrNull()?.toIntOrNull()?.takeIf {it in 0 until Screen.TABS} ?: 0
            return Trails(tab,(0 until Screen.TABS).map {i->
                val names=saved.getOrNull(i+1)?.split(",").orEmpty()
                names.mapNotNull {n->Screen.entries.firstOrNull {it.name==n}}.takeIf {it.size==names.size && it.firstOrNull()==Screen.forTab(i)} ?: listOf(Screen.forTab(i))
            })
        }
    }
}

/** ADHAN: waiting for the next adhan. IQAMA: adhan called, waiting for iqama.
 * PRAYER (widget only): iqama reached, prayer in progress until the prayer's silence window ends. */
enum class CountdownPhase { ADHAN, IQAMA, PRAYER }

data class WidgetPrayer(val city: String,val prayer: Prayer,val time: java.time.Instant,val timeLabel: String,val iqamaLabel: String?,val phase: CountdownPhase=CountdownPhase.ADHAN,val start: java.time.Instant?=null,
    /** The khutbah and prayer of Friday: nothing there is an iqama. */ val jumuah: Boolean=false) {
    val heading get()=if(phase==CountdownPhase.IQAMA)"المتبقي على الإقامة" else "الصلاة القادمة"
}
fun widgetPrayer(now: java.time.Instant,p: Preferences,log: PrayerLog?=null): WidgetPrayer? {
    val calculator=PrayerCalculator()
    return prayerCountdown(calculator.around(now,p).flatMap {it.events},now,p,includePrayer=true) {p.prayerLog && log!=null && log.prayed(prayerDate(it,p,calculator),it.prayer)}
}
/** [prayed]: a prayer already recorded is over, so what follows is the next adhan. */
fun prayerCountdown(events: List<PrayerEvent>,now: java.time.Instant,p: Preferences,includePrayer: Boolean=false,prayed: (PrayerEvent)->Boolean={false}): WidgetPrayer? {
    val prayers=events.filter {it.prayer.isPrayer}.sortedBy {it.time}
    val previous=prayers.lastOrNull {it.time<=now}
    if(p.showIqamaCountdown && previous!=null && !prayed(previous)) {
        val iqama=p.iqamaAt(previous)
        if(now<iqama)return WidgetPrayer(p.city.name,previous.prayer,iqama,displayTime(iqama,p),displayTime(iqama,p),CountdownPhase.IQAMA,previous.time)
        // The prayer lasts until the window chosen for it (counted from adhan) ends; tarawih after it is not the prayer.
        val end=previous.time.plusSeconds(p.windowFor(previous)*60L)
        if(includePrayer && now<end)return WidgetPrayer(p.city.name,previous.prayer,end,displayTime(end,p),if(p.isJumuah(previous)) null else displayTime(iqama,p),CountdownPhase.PRAYER,iqama,p.isJumuah(previous))
    }
    val event=prayers.firstOrNull {it.time>now} ?: return null
    return WidgetPrayer(p.city.name,event.prayer,event.time,displayTime(event.time,p),
        if(p.showIqamaCountdown && !p.isJumuah(event))displayTime(p.iqamaAt(event),p) else null,
        CountdownPhase.ADHAN,previous?.time)
}
