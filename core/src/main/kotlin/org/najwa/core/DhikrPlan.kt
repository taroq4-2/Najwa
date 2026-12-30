package org.najwa.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs

// The adhkar that change on the widgets: the person's plan, the deck it draws from, and the walk through a day.

/** Where the changing adhkar are taken from. */
enum class DhikrSource { QURAN, SUNNAH, SHORT, OWN, LOVED }
/** When the same adhkar come round again: every day; each day of the week or the month has its own; so many days as the person says; or on through the whole list. */
enum class DhikrCycle { DAY, WEEK, MONTH, CUSTOM, THROUGH }
/** COUNT says a short dhikr and counts it; one that is not counted gives way to another. */
enum class DhikrTap { NEXT, COUNT, OPEN }
/** What lies behind it on the Home Screen. */
enum class DhikrPaper { GLASS, DEEP, PAPER, DAWN }

data class DhikrPlan(
    val sources: Set<DhikrSource> = setOf(DhikrSource.QURAN,DhikrSource.SUNNAH,DhikrSource.SHORT),
    /** The person's own words, never given a source by Najwa. */
    val own: List<String> = emptyList(),
    /** Adhkar the person loved, by their text, the latest first. */
    val loved: List<String> = emptyList(),
    /** Adhkar left out one by one, by their text. */
    val hidden: Set<String> = emptySet(),
    /** Adhkar chosen one by one from their pages, by their text: they come every day, beyond the number. */
    val picked: List<String> = emptyList(),
    val perDay: Int = 10,
    val cycle: DhikrCycle = DhikrCycle.THROUGH,
    val customDays: Int = 3,
    /** Minutes each one stays. */
    val minutes: Int = 5,
    /** In the morning and evening, their own adhkar come between the day's. */
    val moment: Boolean = true,
    /** Those of the prayer around it ([aroundPrayer]). */
    val around: Boolean? = null,
    /** In their time only they show, and at night those said before sleep. */
    val momentAlone: Boolean = false,
    val tap: DhikrTap = DhikrTap.NEXT,
    /** How many times a short dhikr is said when it is counted from the widget. */
    val target: Int = 33,
    /** The day the plan began, and what the order is drawn from: «mix again» changes it. */
    val start: Int = 0,
    val seed: Long = 1,
    val font: LockFont = LockFont.NASKH,
    val scale: Double = 1.0,
    val align: LockAlign = LockAlign.CENTER,
    /** Null follows Najwa's colour. */
    val accent: Accent? = null,
    val paper: DhikrPaper = DhikrPaper.GLASS,
    val showSource: Boolean = true,
    val showMark: Boolean = true,
) {
    /** The adhkar of the prayer come in their time. Until it is chosen, it goes with those of the morning and evening. */
    val aroundPrayer: Boolean get() = around ?: moment
    /** Days before the same ones come round; null when the list is walked to its end. */
    val length: Int? get() = when(cycle) { DhikrCycle.DAY -> 1; DhikrCycle.WEEK -> 7; DhikrCycle.MONTH -> 30; DhikrCycle.CUSTOM -> customDays; DhikrCycle.THROUGH -> null }

    fun sanitized(): DhikrPlan {
        fun short(s: String, n: Int) = if(s.codePointCount(0,s.length) <= n) s else s.substring(0,s.offsetByCodePoints(0,n))
        val m = minutes.coerceIn(0,1440)
        return copy(
            perDay = perDay.coerceIn(1,MAX_PER_DAY), customDays = customDays.coerceIn(2,365), minutes = MINUTE_CHOICES.minBy {abs(it-m)},
            scale = if(scale.isFinite()) scale.coerceIn(0.8,1.4) else 1.0, start = start.coerceIn(0,60_000), target = target.coerceIn(1,1000),
            own = own.map {short(it.trim(),300)}.filter {it.isNotEmpty()}.distinct().take(MAX_OWN),
            hidden = hidden.sorted().take(300).toSet(),
            picked = picked.filter {AdhkarBook.entry(it) != null}.distinctBy(::dhikrKey),
            loved = loved.map {short(it,2000)}.filter {it.isNotEmpty()}.distinct().take(MAX_LOVED),
        )
    }
    companion object {
        val MINUTE_CHOICES = listOf(1,2,5,10,15,30,60,180)
        val TARGET_CHOICES = listOf(3,10,33,100)
        const val MAX_OWN = 60
        const val MAX_LOVED = 200
        const val MAX_PER_DAY = 60
    }
}

/** What to show, chosen at one touch. The number a day, the look, and what was written, loved or left out all stay as they are. */
enum class DhikrReady {
    MIXED, TASBIH, QURAN, SUNNAH, HOURS, LOVED;
    fun applied(plan: DhikrPlan) = plan.copy(sources = sources(plan), moment = this == MIXED || this == HOURS, momentAlone = this == HOURS)
    private fun sources(plan: DhikrPlan) = when(this) {
        MIXED -> setOf(DhikrSource.QURAN,DhikrSource.SUNNAH,DhikrSource.SHORT)+(if(plan.own.isEmpty()) emptySet() else setOf(DhikrSource.OWN))
        TASBIH, HOURS -> setOf(DhikrSource.SHORT)
        QURAN -> setOf(DhikrSource.QURAN)
        SUNNAH -> setOf(DhikrSource.SUNNAH)
        LOVED -> setOf(DhikrSource.LOVED)
    }
    /** How many adhkar it holds. */
    fun count(plan: DhikrPlan) = if(this == LOVED) plan.lovedAdhkar.count {it.text !in plan.hidden} else DhikrDeck.pool(applied(plan)).size
    companion object {
        /** The ready plan that is in use; null when the person made one of their own. */
        fun current(plan: DhikrPlan) = entries.firstOrNull {r->
            val p = r.applied(plan)
            p.sources == plan.sources && p.moment == plan.moment && (!p.moment || p.momentAlone == plan.momentAlone)
        }
    }
}

private const val STEP_MIX = 0x9E3779B9uL
private fun mixOf(seed: Long, turn: Long) = SeededRandom(seed.toULong()+turn.toULong()*STEP_MIX)

/** Which dhikr shows when. Nothing is kept: the same plan and moment always give the same dhikr, in the app and in the widget. */
object DhikrDeck {
    fun pool(plan: DhikrPlan): List<Dhikr> {
        val all = listed(plan); val picks = plan.picks
        return (if(picks.isEmpty()) all else all+picks.filter {p->all.none {it.isSame(p.text)}}).ifEmpty {Adhkar.shortDhikr}
    }
    /** Those the chosen sources bring, without the ones left out. */
    internal fun listed(plan: DhikrPlan): List<Dhikr> = buildList {
        if(DhikrSource.QURAN in plan.sources) addAll(Adhkar.quranDuas)
        if(DhikrSource.SUNNAH in plan.sources) addAll(Adhkar.sunnahDuas)
        if(DhikrSource.SHORT in plan.sources) addAll(Adhkar.shortDhikr)
        if(DhikrSource.OWN in plan.sources) addAll(plan.own.map {Dhikr(it,1,"")})
        if(DhikrSource.LOVED in plan.sources) addAll(plan.lovedAdhkar)
    }.filter {it.text !in plan.hidden}.distinctBy {it.text}

    private fun turn(plan: DhikrPlan, day: LocalDate): Long {
        val since = (day.toEpochDay()-plan.start).coerceAtLeast(0)
        return plan.length?.let {since%it} ?: since
    }
    /** The day's own adhkar, in the day's order. */
    fun today(plan: DhikrPlan, day: LocalDate): List<Dhikr> {
        val picks = plan.picks
        val listed = if(picks.isEmpty()) listed(plan) else listed(plan).filter {d->picks.none {it.isSame(d.text)}}
        // Nothing but what was chosen by hand: that is the day's.
        if(listed.isEmpty() && picks.isNotEmpty()) return picks
        val all = listed.ifEmpty {Adhkar.shortDhikr}
        val n = minOf(plan.perDay,all.size); val turn = turn(plan,day)
        // The list is mixed once for each time it is gone through, so that nothing returns before all have been seen.
        val picked = mutableListOf<Dhikr>(); var at = turn*n
        while(picked.size < n) {
            val mixed = all.shuffledBy(mixOf(plan.seed,at/all.size))
            val from = (at%all.size).toInt(); val take = minOf(n-picked.size,all.size-from)
            mixed.subList(from,from+take).forEach {if(it !in picked) picked += it}
            at += take
            // A lap that begins inside a day may repeat one of the day's: the next ones fill the place.
            if(at > (turn+3)*all.size+n) break
        }
        return picked+picks
    }
    /** The rest of the list on this day, those whose turn is furthest away first. */
    internal fun others(plan: DhikrPlan, day: LocalDate, than: List<Dhikr>): List<Dhikr> {
        val all = pool(plan); val taken = than.map {it.text}.toSet()
        if(all.size <= taken.size) return emptyList()
        val turn = turn(plan,day)
        val mixed = all.shuffledBy(mixOf(plan.seed,turn*than.size/all.size))
        val from = ((turn*than.size+all.size/2)%all.size).toInt()
        return (mixed.drop(from)+mixed.take(from)).filter {it.text !in taken}
    }
    /** Seconds since midnight on the clock of the place. */
    private fun clock(at: Instant, zone: ZoneId) = Math.floorMod(at.epochSecond+zone.rules.getOffset(at).totalSeconds,86_400L)
    /** How many adhkar have had their time since midnight. */
    fun step(at: Instant, plan: DhikrPlan, zone: ZoneId): Int = (clock(at,zone)/60/plan.minutes.coerceAtLeast(1)).toInt()
    /** The next moment at which another one shows. */
    fun changeAfter(at: Instant, plan: DhikrPlan, zone: ZoneId): Instant {
        val stay = plan.minutes.coerceAtLeast(1)*60L
        return Instant.ofEpochSecond(at.epochSecond+stay-clock(at,zone)%stay)
    }
    /**
     * The dhikr that shows at this moment. [skip] is how many times «next» was pressed today. [fits] says what a shape can hold
     * whole: in place of one that it cannot, another of the plan stands (see [DhikrWalk]).
     */
    fun at(at: Instant, plan: DhikrPlan, zone: ZoneId, skip: Int = 0, moment: DhikrMoment? = null, fits: ((Dhikr)->Boolean)? = null): Dhikr {
        if(moment != null) DhikrPrayer.at(at,moment,plan,skip,fits)?.let {return it}
        return DhikrWalk(plan,at.atZone(zone).toLocalDate(),moment?.hour,fits).at(step(at,plan,zone)+skip)
    }
    /**
     * The morning's adhkar from Fajr to sunrise and a little past it, the evening's from Asr to Maghrib and a little past it, and those
     * before sleep from an hour after Isha to Fajr. Those of a prayer, in their time, come before them all.
     */
    fun moment(at: Instant, p: Preferences, excused: Boolean = false, calculator: PrayerCalculator = PrayerCalculator()): DhikrMoment? {
        DhikrPrayer.moment(at,p,excused,calculator)?.let {return it}
        val day = calculator.calculate(at.atZone(p.city.zoneId).toLocalDate(),p)
        fun inside(a: Prayer, b: Prayer): Boolean {
            val x = day.time(a) ?: return false; val y = day.time(b) ?: return false
            return at >= x && at < y.plusSeconds(3600)
        }
        if(inside(Prayer.FAJR,Prayer.SUNRISE)) return DhikrMoment.MORNING
        if(inside(Prayer.ASR,Prayer.MAGHRIB)) return DhikrMoment.EVENING
        day.time(Prayer.FAJR)?.let {if(at < it) return DhikrMoment.SLEEP}
        day.time(Prayer.ISHA)?.let {if(at >= it.plusSeconds(3600)) return DhikrMoment.SLEEP}
        return null
    }
}

/** Whose adhkar come now: the morning's or the evening's among the day's own, or those of a prayer from the moment they are due. */
data class DhikrMoment(val category: DhikrCategory,
                       /** Set for a prayer's adhkar alone: when they begin, and when they give way. */
                       val from: Instant? = null, val to: Instant? = null,
                       /** The prayer they belong to: their count begins again with each. */
                       val prayer: Prayer? = null) {
    /** The morning, the evening or the time before sleep; null around a prayer. */
    val hour: DhikrCategory? get() = if(from == null) category else null
    companion object {
        val MORNING = DhikrMoment(DhikrCategory.MORNING); val EVENING = DhikrMoment(DhikrCategory.EVENING); val SLEEP = DhikrMoment(DhikrCategory.SLEEP)
    }
}

/** What is said after the adhan until the iqama, and after the prayer once its time ends, from Najwa's own adhkar. */
object DhikrPrayer {
    /** How long those after the prayer stay. */
    const val STAY_MINUTES = 20
    /** Each gives way after five minutes at most, or a short wait for the iqama would pass with one. */
    private fun pace(plan: DhikrPlan) = plan.minutes.coerceIn(1,5)*60L
    /** Words to say only: not what the listener is told to do, nor what no widget has room for. */
    fun items(c: DhikrCategory, plan: DhikrPlan = DhikrPlan()) = Adhkar.items(c).filter {it.guide == null && readLength(it.text) < 260 && it.text !in plan.hidden}

    private fun spans(now: Instant, p: Preferences, calculator: PrayerCalculator): List<DhikrMoment> {
        val list = calculator.around(now,p).flatMap {it.prayers}.sortedBy {it.time}
        return list.flatMapIndexed {i,e->
            val iqama = p.iqamaAt(e); val end = maxOf(iqama,e.time.plusSeconds(p.windowFor(e)*60L)); val next = list.getOrNull(i+1)?.time ?: Instant.MAX
            // On Friday the khutbah follows the adhan: nothing comes between them.
            listOf(DhikrMoment(DhikrCategory.ADHAN,e.time,minOf(iqama,next),e.prayer),DhikrMoment(DhikrCategory.AFTER,end,minOf(end.plusSeconds(STAY_MINUTES*60L),next),e.prayer))
                .filter {it.from!! < it.to!!}
        }
    }
    /** [excused]: no adhkar after a prayer that is not prayed. */
    fun moment(at: Instant, p: Preferences, excused: Boolean = false, calculator: PrayerCalculator = PrayerCalculator()): DhikrMoment? {
        if(!p.dhikr.aroundPrayer) return null
        val s = spans(at,p,calculator).lastOrNull {it.from!! <= at && at < it.to!!} ?: return null
        return s.takeIf {!(excused && it.category == DhikrCategory.AFTER) && items(it.category,p.dhikr).isNotEmpty()}
    }
    /** The moments at which another one comes, or they give way. */
    fun moments(now: Instant, end: Instant, p: Preferences, calculator: PrayerCalculator = PrayerCalculator()): List<Instant> {
        if(!p.dhikr.aroundPrayer) return emptyList()
        return spans(now,p,calculator).flatMap {s->generateSequence(s.from!!) {it.plusSeconds(pace(p.dhikr))}.takeWhile {it < s.to!!}.toList()+s.to!!}
            .filter {it > now && it <= end}.distinct().sorted()
    }
    /**
     * All of them first, in their order; then one of the day's own between each two. Null where the day's own has its turn, and
     * where nothing of theirs fits a shape.
     */
    fun at(at: Instant, m: DhikrMoment, plan: DhikrPlan, skip: Int, fits: ((Dhikr)->Boolean)? = null): Dhikr? {
        val from = m.from ?: return null
        val all = items(m.category,plan).filter {fits?.invoke(it) ?: true}
        if(all.isEmpty()) return null
        val turn = ((at.epochSecond-from.epochSecond).coerceAtLeast(0)/pace(plan)).toInt()
        if(turn < all.size) return all[Math.floorMod(turn+skip,all.size)]
        val late = turn-all.size
        return if(late%2 == 0) null else all[Math.floorMod(late/2+skip,all.size)]
    }
}

/**
 * A day's adhkar in one shape of a widget: which stands at each step, so that none comes back before half of the others were seen.
 *
 * Every shape has the same places in the day. Where one is too long for a shape, another of the plan that fits stands in its place,
 * so the widgets show the same dhikr whenever they can. Nothing is kept: the same plan, day and step always give the same dhikr.
 */
class DhikrWalk private constructor(plan: DhikrPlan, day: LocalDate, moment: DhikrCategory?, fits: ((Dhikr)->Boolean)?, yesterday: Boolean) {
    constructor(plan: DhikrPlan, day: LocalDate, moment: DhikrCategory? = null, fits: ((Dhikr)->Boolean)? = null): this(plan,day,moment,fits,true)
    /** The day's own. */
    val mine: List<Dhikr>
    /** Those of the hour, which take every [every]-th step; none at 0, all at 1. */
    val now: List<Dhikr>
    val every: Int
    private val seed: ULong
    private val base: Long
    /** The first round of a day whose adhkar are not yesterday's: what was seen last in the evening comes last. */
    private val opening: List<Dhikr>

    init {
        val all = DhikrDeck.pool(plan); val list = DhikrDeck.today(plan,day)
        // What was chosen by hand comes at any time, and its source says when it is said.
        val picked = plan.picks.map {it.text}.toSet()
        fun fit(d: Dhikr) = fits?.invoke(d) ?: true
        fun stands(d: Dhikr): Boolean { val h = AdhkarBook.hour(d.text); return (h == null || h == moment || d.text in picked) && fit(d) }
        // The same adhkar every day go on over midnight as if there were none.
        val same = plan.cycle == DhikrCycle.DAY || list.size == all.size
        val places = if(same && list.size == all.size) all.shuffledBy(SeededRandom(plan.seed.toULong())) else list
        // Measured one by one, only as far as they are needed.
        val spare = DhikrDeck.others(plan,day,places).asSequence().filter(::stands).iterator()
        var own = places.mapNotNull {if(stands(it)) it else if(spare.hasNext()) spare.next() else null}
        // Hardly anything fits: the short adhkar help out, except beside what the person chose one by one.
        if(own.isEmpty() || own.size < 2 && list.size > 1 && !setOf(DhikrSource.OWN,DhikrSource.LOVED).containsAll(plan.sources))
            own = own+Adhkar.shortDhikr.filter {fit(it) && it !in own}.take((list.size-own.size).coerceAtLeast(1))
        mine = own.ifEmpty {listOf(places[0])}
        var hour = moment?.let {plan.timed(it).filter(::fit)}.orEmpty()
        if(plan.moment && plan.momentAlone && hour.size >= 4) every = 1 else {
            hour = hour.filter {d->mine.none {it.text == d.text}}
            every = if(hour.isEmpty()) 0 else maxOf(if(mine.size < 4) 3 else 2,(8+hour.size-1)/hour.size)
        }
        now = hour
        val steps = 1440/plan.minutes.coerceAtLeast(1)
        base = if(same) day.toEpochDay().coerceAtLeast(0)*steps else 0
        seed = if(same) plan.seed.toULong() else plan.seed.toULong()+day.toEpochDay().toULong()*STEP_MIX
        opening = if(same || !yesterday || mine.size < 2) emptyList() else {
            val before = DhikrWalk(plan,day.minusDays(1),null,fits,false)
            val seen = mutableMapOf<String,Int>()
            for(i in (steps-mine.size).coerceAtLeast(0) until steps) seen[before.at(i).text] = i
            val half = half(mine)
            mine.take(half).withIndex().sortedWith(compareBy({seen[it.value.text] ?: -1},{it.index})).map {it.value}+mine.drop(half)
        }
    }
    private fun half(d: List<Dhikr>) = (d.size+1)/2
    private var lastRound: Pair<Long,List<Dhikr>>? = null
    /** Mixed anew each time, the two halves apart: the one shown last in the first half waits for all of the second. */
    private fun round(r: Long): List<Dhikr> {
        if(r == 0L && opening.isNotEmpty()) return opening
        lastRound?.let {if(it.first == r) return it.second}
        val rng = SeededRandom(seed xor (r.toULong()*0xD6E8FEB86659FD93uL)); val half = half(mine)
        return (mine.take(half).shuffledBy(rng)+mine.drop(half).shuffledBy(rng)).also {lastRound = r to it}
    }
    fun at(step: Int): Dhikr {
        val s = step.coerceAtLeast(0)
        if(every > 0 && s%every == 0) return now[(s/every)%now.size]
        if(mine.size < 2) return mine[0]
        return round((base+s)/mine.size)[((base+s)%mine.size).toInt()]
    }
}
