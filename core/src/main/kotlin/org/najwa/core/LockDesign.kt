package org.najwa.core

import java.time.DayOfWeek
import java.time.Instant
import java.util.Base64
import java.util.UUID

// What the person puts on the Lock Screen and in the «your design» widget: designs made in Najwa, and how one changes with the day.

/** One thing a place in a design can hold. */
enum class LockSlot {
    NONE, PRAYER, ADHAN, COUNTDOWN, IQAMA, AFTER, SILENCE, RAWATIB, HIJRI, WEEKDAY, CITY, SUNRISE, LAST_THIRD,
    PRAYED, HASANAT, PAGES, ADHKAR, TASBEEH, STREAK, DHIKR, TEXT,
    /** Friday's reading of Al-Kahf, brought by the day itself (see [LockMoment]) and not listed among the choices. */
    KAHF;
    /** What someone else could read about the person's worship: hidden with «hide details». */
    val personal get() = this in setOf(PRAYED,RAWATIB,HASANAT,PAGES,ADHKAR,TASBEEH,STREAK,KAHF)
}

/** How the wide place is laid out, and how many places the person fills in it. */
enum class LockRect(val places: Int, private vararg val first: LockSlot) {
    /** A large line with a small one above and below, two or three equal columns, stacked lines, the day's five times, the day as an arc, words alone. */
    HERO(4,LockSlot.PRAYER,LockSlot.COUNTDOWN,LockSlot.ADHAN,LockSlot.IQAMA), COLUMNS(3,LockSlot.ADHAN,LockSlot.IQAMA,LockSlot.AFTER),
    LINES(3,LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.CITY), TIMES(1,LockSlot.HIJRI), ARC(2,LockSlot.PRAYER,LockSlot.COUNTDOWN), WORDS(1,LockSlot.DHIKR),
    /** One value beside a fine ring, the Hijri day as a block, the night as a vault in thirds, the week's prayers day by day. */
    SOLO(2,LockSlot.COUNTDOWN,LockSlot.PRAYER), DATE(2,LockSlot.WEEKDAY), NIGHT(1,LockSlot.LAST_THIRD), WEEK(1,LockSlot.PRAYED);
    /** What shows each shape at its best. */
    val start: List<LockSlot> get() = padSlots(first.toList(),4)
}
/** How the round place is drawn; the last three: the day's five prayers on their orbit, tonight's moon, the night in thirds. */
enum class LockRound {
    RING, DIAL, MARK, STACK, SOLID, ORBIT, MOON, NIGHT;
    val start: List<LockSlot> get() = when(this) {
        MARK -> listOf(LockSlot.NONE,LockSlot.NONE); MOON -> listOf(LockSlot.HIJRI,LockSlot.NONE); NIGHT -> listOf(LockSlot.LAST_THIRD,LockSlot.NONE)
        else -> listOf(LockSlot.ADHAN,LockSlot.PRAYER)
    }
}
enum class LockFont { ROUNDED, PLAIN, SERIF, NASKH, GEEZA, DAMASCUS, NILE }
enum class LockWeight { LIGHT, REGULAR, BOLD }
enum class LockAlign { LEADING, CENTER }

/** A time of the day at which a design gives its place to what is needed then, and takes it back after. The first that holds is shown. */
enum class LockMoment { PRAYER, ADHKAR, FRIDAY, NIGHT }

private fun padSlots(s: List<LockSlot>, n: Int) = (s+List(n) {LockSlot.NONE}).take(n)
private fun shortText(s: String, n: Int) = if(s.codePointCount(0,s.length) <= n) s else s.substring(0,s.offsetByCodePoints(0,n))

data class LockDesign(
    val id: String = UUID.randomUUID().toString(),
    val name: String = "",
    val rect: LockRect = LockRect.HERO,
    /** Four at most, in reading order; those the layout does not use are kept. */
    val slots: List<LockSlot> = LockRect.HERO.start,
    val round: LockRound = LockRound.RING,
    /** In the middle, and the small word over it. */
    val roundSlots: List<LockSlot> = listOf(LockSlot.ADHAN,LockSlot.PRAYER),
    val inline: List<LockSlot> = listOf(LockSlot.PRAYER,LockSlot.ADHAN),
    val font: LockFont = LockFont.ROUNDED,
    val weight: LockWeight = LockWeight.REGULAR,
    val align: LockAlign = LockAlign.LEADING,
    /** 0.8 to 1.3 of the ordinary size. */
    val scale: Double = 1.0,
    /** Najwa's mark, the line of time passed, and a soft ground behind the wide place. */
    val mark: Boolean = true, val bar: Boolean = true, val ground: Boolean = false,
    /** The person's own words, for [LockSlot.TEXT]. */
    val text: String = "",
    /** The times of the day at which it gives its place to what is needed then (see [LockDay]). */
    val moments: Set<LockMoment> = emptySet(),
) {
    fun slot(i: Int) = slots.getOrElse(i) {LockSlot.NONE}
    fun roundSlot(i: Int) = roundSlots.getOrElse(i) {LockSlot.NONE}
    fun sanitized() = copy(id = if(id.isEmpty()) UUID.randomUUID().toString() else shortText(id,60), name = shortText(name,MAX_NAME), text = shortText(text,MAX_TEXT),
        scale = if(scale.isFinite()) scale.coerceIn(0.8,1.3) else 1.0, slots = padSlots(slots,4), roundSlots = padSlots(roundSlots,2), inline = padSlots(inline,2))
    /** Another shape: while the old one still holds what it began with, the new one begins with its own; what the person chose stays. */
    fun lay(r: LockRect) = copy(rect = r, slots = if(padSlots(slots,4) == rect.start) r.start else slots)
    fun lay(r: LockRound) = copy(round = r, roundSlots = if(roundSlots == round.start) r.start else roundSlots)

    /** Around the prayer, the prayer takes the design's place: a countdown before the adhan ([wearing]), then as in [facing]. */
    val turns get() = LockMoment.PRAYER in moments
    /**
     * How it stands at this stage: after the adhan the wait for the iqama, then the prayer alone with nothing that counts, and
     * after it the design as it was made. The face, weight, size and mark stay the person's own.
     */
    fun facing(phase: CountdownPhase?, silent: Boolean = false): LockDesign = when {
        !turns || phase == null || phase == CountdownPhase.ADHAN -> this
        phase == CountdownPhase.IQAMA -> copy(rect = LockRect.HERO, slots = listOf(LockSlot.PRAYER,LockSlot.COUNTDOWN,LockSlot.ADHAN,LockSlot.IQAMA), bar = true,
            round = if(round == LockRound.MARK || round == LockRound.STACK) LockRound.RING else round,
            roundSlots = listOf(LockSlot.COUNTDOWN,LockSlot.PRAYER), inline = listOf(LockSlot.PRAYER,LockSlot.COUNTDOWN))
        // The silence is spoken of only while the phone has it.
        else -> (if(silent) LockSlot.SILENCE else LockSlot.NONE).let {s->
            copy(rect = LockRect.HERO, slots = listOf(LockSlot.PRAYER,LockSlot.NONE,s,LockSlot.NONE), bar = false, round = LockRound.MARK,
                roundSlots = listOf(LockSlot.PRAYER,LockSlot.NONE), inline = listOf(LockSlot.PRAYER,s))
        }
    }
    /** The same look with what this moment needs in it. [hidden]: with «hide details» the round place keeps its own. */
    fun wearing(m: LockMoment, hidden: Boolean = false): LockDesign = when(m) {
        // One that counts to the prayer already goes on as it is.
        LockMoment.PRAYER -> if(rect == LockRect.HERO && slots.take(2) == listOf(LockSlot.PRAYER,LockSlot.COUNTDOWN)) this
            else copy(rect = LockRect.HERO, slots = LockRect.HERO.start, round = LockRound.RING, roundSlots = listOf(LockSlot.COUNTDOWN,LockSlot.PRAYER),
                inline = listOf(LockSlot.PRAYER,LockSlot.COUNTDOWN), bar = true)
        LockMoment.ADHKAR -> copy(rect = LockRect.WORDS, slots = LockRect.WORDS.start, inline = listOf(LockSlot.DHIKR,LockSlot.NONE), bar = false,
            round = if(hidden) round else LockRound.RING, roundSlots = if(hidden) roundSlots else listOf(LockSlot.ADHKAR,LockSlot.NONE))
        LockMoment.FRIDAY -> copy(rect = LockRect.SOLO, slots = padSlots(listOf(LockSlot.KAHF,LockSlot.ADHAN),4), round = LockRound.RING,
            roundSlots = listOf(LockSlot.KAHF,LockSlot.NONE), inline = listOf(LockSlot.KAHF,LockSlot.NONE))
        LockMoment.NIGHT -> copy(rect = LockRect.NIGHT, slots = LockRect.NIGHT.start, round = LockRound.NIGHT, roundSlots = LockRound.NIGHT.start,
            inline = listOf(LockSlot.LAST_THIRD,LockSlot.NONE), bar = true)
    }

    /** L1|wide|its places|round|its places|line|face|weight|side|size|mark, bar, ground|moments|name|words. [words]: the person's own text goes with it only when they say so. */
    fun code(words: Boolean): String {
        val d = sanitized()
        fun list(s: List<LockSlot>) = s.joinToString(",") {it.name}
        val flags = (if(d.mark) 1 else 0)+(if(d.bar) 2 else 0)+(if(d.ground) 4 else 0)
        val raw = listOf("L1",d.rect.name,list(d.slots),d.round.name,list(d.roundSlots),list(d.inline),d.font.name,d.weight.name,d.align.name,
            Math.round(d.scale*100).toString(),flags.toString(),d.moments.map {it.name}.sorted().joinToString(","),
            FamilyKhatma.plain(d.name,MAX_NAME),if(words) cleanLines(d.text) else "").joinToString("|")
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.toByteArray(Charsets.UTF_8))
    }
    fun link(words: Boolean) = "najwa://design#"+code(words)

    companion object {
        const val MAX_DESIGNS = 24
        const val MAX_NAME = 40
        const val MAX_TEXT = 200
        /** Finds the link inside a whole message, or takes the bare code. Always a design of its own, never one that is already here. */
        fun decode(message: String): LockDesign? {
            if(message.length > 20_000) return null
            val code = message.trim().substringAfter("design#").takeWhile {it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' || it == '_'}
            if(code.isEmpty() || code.length > 3000) return null
            val raw = runCatching {Base64.getUrlDecoder().decode(code).toString(Charsets.UTF_8)}.getOrNull() ?: return null
            val f = raw.split("|",limit = 14)
            if(f.size != 14 || f[0] != "L1") return null
            fun list(s: String, most: Int) = s.split(",").map {n->LockSlot.entries.firstOrNull {it.name == n} ?: return@list null}.takeIf {it.size in 1..most}
            fun <E: Enum<E>> of(all: List<E>, n: String) = all.firstOrNull {it.name == n}
            val times = f[11].split(",").filter {it.isNotEmpty()}
            val moments = times.mapNotNull {of(LockMoment.entries,it)}
            val size = f[9].toIntOrNull()?.takeIf {it in 80..130} ?: return null
            val flags = f[10].toIntOrNull()?.takeIf {it in 0..7} ?: return null
            if(moments.size != times.size) return null
            return LockDesign(name = FamilyKhatma.plain(f[12],MAX_NAME), rect = of(LockRect.entries,f[1]) ?: return null, slots = list(f[2],4) ?: return null,
                round = of(LockRound.entries,f[3]) ?: return null, roundSlots = list(f[4],2) ?: return null, inline = list(f[5],2) ?: return null,
                font = of(LockFont.entries,f[6]) ?: return null, weight = of(LockWeight.entries,f[7]) ?: return null, align = of(LockAlign.entries,f[8]) ?: return null,
                scale = size/100.0, mark = flags and 1 > 0, bar = flags and 2 > 0, ground = flags and 4 > 0, text = cleanLines(f[13]), moments = moments.toSet()).sanitized()
        }
        /** Words without hidden characters: the lines stay, five at most, but no marks that turn the text around. */
        private fun cleanLines(s: String) = shortText(shortText(s,400).lines().map {cleanName(it,MAX_TEXT)}.filter {it.isNotEmpty()}.take(5).joinToString("\n"),MAX_TEXT)

        /** Najwa's own designs, to use as they are or to start from. Their names are `lock_ready_<id>`. */
        val ready: List<LockDesign> = run {
            fun s(vararg x: LockSlot) = padSlots(x.toList(),4)
            fun two(a: LockSlot, b: LockSlot = LockSlot.NONE) = listOf(a,b)
            listOf(
                LockDesign("next","",LockRect.HERO,s(LockSlot.PRAYER,LockSlot.COUNTDOWN,LockSlot.ADHAN,LockSlot.IQAMA),LockRound.RING,two(LockSlot.ADHAN,LockSlot.PRAYER),two(LockSlot.PRAYER,LockSlot.ADHAN)),
                LockDesign("times","",LockRect.TIMES,s(LockSlot.HIJRI),LockRound.DIAL,two(LockSlot.COUNTDOWN,LockSlot.PRAYER),two(LockSlot.PRAYER,LockSlot.COUNTDOWN),bar=false),
                LockDesign("arc","",LockRect.ARC,s(LockSlot.PRAYER,LockSlot.COUNTDOWN),LockRound.DIAL,two(LockSlot.ADHAN,LockSlot.PRAYER),two(LockSlot.HIJRI)),
                LockDesign("day","",LockRect.COLUMNS,s(LockSlot.PRAYED,LockSlot.HASANAT,LockSlot.PAGES),LockRound.STACK,two(LockSlot.PRAYED),two(LockSlot.PRAYED,LockSlot.HASANAT),weight=LockWeight.BOLD,bar=false,ground=true),
                LockDesign("date","",LockRect.LINES,s(LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.CITY),LockRound.STACK,two(LockSlot.HIJRI),two(LockSlot.WEEKDAY,LockSlot.HIJRI),font=LockFont.SERIF,bar=false),
                LockDesign("calm","",LockRect.WORDS,s(LockSlot.DHIKR),LockRound.MARK,two(LockSlot.NONE),two(LockSlot.DHIKR),font=LockFont.NASKH,align=LockAlign.CENTER,mark=false,bar=false),
                LockDesign("silence","",LockRect.HERO,s(LockSlot.PRAYER,LockSlot.COUNTDOWN,LockSlot.SILENCE),LockRound.RING,two(LockSlot.SILENCE),two(LockSlot.PRAYER,LockSlot.SILENCE),moments=setOf(LockMoment.PRAYER)),
                LockDesign("flow","",LockRect.TIMES,s(LockSlot.HIJRI),LockRound.ORBIT,two(LockSlot.ADHAN,LockSlot.PRAYER),two(LockSlot.PRAYER,LockSlot.ADHAN),bar=false,moments=LockMoment.entries.toSet()),
                LockDesign("focus","",LockRect.SOLO,s(LockSlot.COUNTDOWN,LockSlot.PRAYER),LockRound.ORBIT,two(LockSlot.ADHAN,LockSlot.PRAYER),two(LockSlot.PRAYER,LockSlot.ADHAN),weight=LockWeight.BOLD),
                LockDesign("hijri","",LockRect.DATE,s(LockSlot.WEEKDAY),LockRound.MOON,two(LockSlot.HIJRI),two(LockSlot.HIJRI,LockSlot.WEEKDAY),font=LockFont.NASKH),
                LockDesign("night","",LockRect.NIGHT,s(LockSlot.LAST_THIRD),LockRound.NIGHT,two(LockSlot.LAST_THIRD),two(LockSlot.LAST_THIRD)),
                LockDesign("week","",LockRect.WEEK,s(LockSlot.PRAYED),LockRound.STACK,two(LockSlot.STREAK),two(LockSlot.PRAYED,LockSlot.STREAK),weight=LockWeight.BOLD,bar=false),
                LockDesign("clear","",LockRect.WORDS,s(LockSlot.COUNTDOWN),LockRound.SOLID,two(LockSlot.ADHAN,LockSlot.PRAYER),two(LockSlot.PRAYER,LockSlot.COUNTDOWN),weight=LockWeight.BOLD,align=LockAlign.CENTER,ground=true),
            )
        }
    }
}

// ───────────────────────────── A design through the day ─────────────────────────────

/** When each moment of the day begins and ends. [log]: a prayer recorded in it is over, as in the countdown itself. */
class LockDay(on: Set<LockMoment>, around: Instant, p: Preferences, log: PrayerLog? = null, calculator: PrayerCalculator = PrayerCalculator()) {
    data class Span(val moment: LockMoment, val start: Instant, val end: Instant)
    val spans: List<Span> = buildList {
        val days = if(on.isEmpty()) emptyList() else calculator.around(around,p)
        fun add(m: LockMoment, from: Instant?, to: Instant?) { if(m in on && from != null && to != null && from < to) add(Span(m,from,to)) }
        /** The end of the prayer itself, where Najwa counts it. */
        fun over(e: PrayerEvent) = if(p.showIqamaCountdown) e.time.plusSeconds(p.windowFor(e)*60L) else e.time
        days.forEachIndexed {i,day->
            day.prayers.forEach {e->
                val done = p.prayerLog && log?.prayed(day.date,e.prayer) == true
                add(LockMoment.PRAYER,e.time.minusSeconds(LEAD_MINUTES*60L),if(done) e.time else over(e))
            }
            // As the changing adhkar themselves: a little past sunrise, and past Maghrib.
            add(LockMoment.ADHKAR,day.time(Prayer.FAJR),day.time(Prayer.SUNRISE)?.plusSeconds(3600))
            add(LockMoment.ADHKAR,day.time(Prayer.ASR),day.time(Prayer.MAGHRIB)?.plusSeconds(3600))
            if(day.date.dayOfWeek == DayOfWeek.FRIDAY) add(LockMoment.FRIDAY,day.time(Prayer.SUNRISE),day.time(Prayer.MAGHRIB))
            day.prayers.firstOrNull {it.prayer == Prayer.ISHA}?.let {isha->days.getOrNull(i+1)?.let {add(LockMoment.NIGHT,over(isha),it.time(Prayer.FAJR))}}
        }
    }
    fun moment(at: Instant): LockMoment? = LockMoment.entries.firstOrNull {m->spans.any {it.moment == m && it.start <= at && at < it.end}}
    /** Every instant at which another moment takes its place, for the widget to be drawn exactly then. */
    fun changes(after: Instant, until: Instant): List<Instant> = spans.flatMap {listOf(it.start,it.end)}.distinct()
        .filter {it > after && it <= until && moment(it) != moment(it.minusSeconds(1))}.sorted()
    companion object {
        /** How long before the adhan the countdown comes. */
        const val LEAD_MINUTES = 30
        /** The next time this moment is seen, well inside it: to show the person how their design will look then. */
        fun sample(m: LockMoment, on: Set<LockMoment>, after: Instant, p: Preferences): Instant? {
            repeat(5) {turn->
                val day = LockDay(on+m,after.plusSeconds(turn*2*86_400L),p)
                day.spans.filter {it.moment == m && it.end > after}.sortedBy {it.start}.forEach {s->
                    val length = s.end.epochSecond-s.start.epochSecond
                    (if(m == LockMoment.PRAYER) listOf(0.0) else listOf(0.4,0.5,0.25,0.75,0.1,0.9))
                        .map {s.start.plusSeconds(maxOf((length*it).toLong(),600L))}.firstOrNull {it > after && day.moment(it) == m}?.let {return it}
                }
            }
            return null
        }
    }
}

/** The night the vault shows: the one being lived, or by day the one that is coming. */
class LockNight private constructor(val maghrib: Instant, val fajr: Instant) {
    val lastThird: Instant get() = maghrib.plusSeconds((fajr.epochSecond-maghrib.epochSecond)*2/3)
    /** 0..1 from Maghrib to Fajr; null by day. */
    fun share(at: Instant): Double? = if(at < maghrib) null
        else ((at.epochSecond-maghrib.epochSecond).toDouble()/(fajr.epochSecond-maghrib.epochSecond)).coerceAtMost(1.0)
    companion object {
        fun at(at: Instant, p: Preferences, calculator: PrayerCalculator = PrayerCalculator()): LockNight? = calculator.around(at,p).zipWithNext().firstNotNullOfOrNull {(a,b)->
            val m = a.time(Prayer.MAGHRIB); val f = b.time(Prayer.FAJR)
            if(m != null && f != null && m < f && f > at) LockNight(m,f) else null
        }
    }
}

/** The moon as it stands in its month, near enough to draw it: 0 new, 0.25 half and growing, 0.5 full, 0.75 half and waning. */
fun moonPhase(at: Instant): Double {
    // Mean months since the new moon of 6 January 2000, 18:14 UTC.
    val months = (at.epochSecond-947_182_440L)/(29.530588853*86_400)
    return months-kotlin.math.floor(months)
}

/** «Surprise me»: designs whose three places go together, never the shape one has already. */
object LockSurprise {
    private class Theme(val wide: List<Pair<LockRect,List<LockSlot>>>, val round: List<Pair<LockRound,List<LockSlot>>>, val line: List<List<LockSlot>>)
    private val themes: List<Theme> = run {
        val n = LockSlot.NONE; val pr = LockSlot.PRAYER; val ad = LockSlot.ADHAN; val cd = LockSlot.COUNTDOWN; val iq = LockSlot.IQAMA; val af = LockSlot.AFTER
        val hj = LockSlot.HIJRI; val wd = LockSlot.WEEKDAY; val ct = LockSlot.CITY; val lt = LockSlot.LAST_THIRD; val dh = LockSlot.DHIKR
        fun l(vararg s: LockSlot) = s.toList()
        listOf(
            // The prayer itself: the line says something else than what stands under the clock.
            Theme(listOf(LockRect.HERO to l(pr,cd,ad,iq),LockRect.SOLO to l(cd,pr),LockRect.ARC to l(pr,cd),LockRect.LINES to l(ad,iq,af),LockRect.COLUMNS to l(ad,iq,af),LockRect.TIMES to l(hj)),
                listOf(LockRound.ORBIT to l(ad,pr),LockRound.RING to l(cd,pr),LockRound.DIAL to l(ad,pr),LockRound.SOLID to l(ad,pr),LockRound.MOON to l(hj,n)),listOf(l(hj,n),l(wd,n),l(wd,hj))),
            // The date and the place.
            Theme(listOf(LockRect.DATE to l(wd,n),LockRect.DATE to l(wd,ct),LockRect.LINES to l(hj,wd,ct),LockRect.HERO to l(hj,n,wd,n)),
                listOf(LockRound.MOON to l(hj,n),LockRound.ORBIT to l(ad,pr),LockRound.DIAL to l(cd,pr),LockRound.MOON to l(n,n)),listOf(l(pr,ad),l(pr,cd))),
            // The night.
            Theme(listOf(LockRect.NIGHT to l(lt),LockRect.SOLO to l(lt,ad),LockRect.LINES to l(lt,ad,af)),
                listOf(LockRound.NIGHT to l(lt,n),LockRound.MOON to l(hj,n),LockRound.ORBIT to l(ad,pr)),listOf(l(hj,n),l(pr,ad))),
            // The day's worship.
            Theme(listOf(LockRect.WEEK to l(LockSlot.PRAYED),LockRect.WEEK to l(LockSlot.STREAK),LockRect.COLUMNS to l(LockSlot.PRAYED,LockSlot.HASANAT,LockSlot.PAGES),
                    LockRect.LINES to l(LockSlot.PRAYED,LockSlot.PAGES,LockSlot.ADHKAR),LockRect.SOLO to l(LockSlot.PAGES,LockSlot.ADHKAR)),
                listOf(LockRound.RING to l(LockSlot.PRAYED,n),LockRound.DIAL to l(LockSlot.PAGES,n),LockRound.STACK to l(LockSlot.STREAK,n),LockRound.SOLID to l(LockSlot.ADHKAR,n)),listOf(l(pr,ad),l(pr,cd),l(hj,n))),
            // Words, and quiet round them.
            Theme(listOf(LockRect.WORDS to l(dh),LockRect.ARC to l(dh,pr),LockRect.WORDS to l(LockSlot.TEXT)),
                listOf(LockRound.MARK to l(n,n),LockRound.MOON to l(n,n),LockRound.ORBIT to l(ad,pr),LockRound.MARK to l(hj,n)),listOf(l(hj,n),l(pr,ad))),
        )
    }
    /** [allow]: what may fill a place on this phone. [arabic]: the page is written in Arabic letters, for which most of the faces are drawn. */
    fun design(old: LockDesign, seed: ULong, arabic: Boolean, allow: (LockSlot)->Boolean): LockDesign {
        val rng = SeededRandom(seed)
        fun fits(s: List<LockSlot>) = s.all {it == LockSlot.NONE || allow(it)}
        val open = themes.mapNotNull {t->
            val w = t.wide.filter {it.first != old.rect && fits(it.second)}; val r = t.round.filter {fits(it.second)}; val l = t.line.filter(::fits)
            if(w.isEmpty() || r.isEmpty() || l.isEmpty()) null else Theme(w,r,l)
        }
        val theme = open.pickBy(rng) ?: return old
        val wide = theme.wide.pickBy(rng)!!; val round = theme.round.pickBy(rng)!!; val line = theme.line.pickBy(rng)!!
        val words = LockSlot.DHIKR in wide.second
        val faces = when {
            words -> listOf(LockFont.NASKH,LockFont.NASKH,LockFont.NILE,LockFont.GEEZA)
            arabic -> listOf(LockFont.ROUNDED,LockFont.ROUNDED,LockFont.PLAIN,LockFont.SERIF,LockFont.NASKH,LockFont.GEEZA,LockFont.DAMASCUS)
            else -> listOf(LockFont.ROUNDED,LockFont.ROUNDED,LockFont.PLAIN,LockFont.SERIF)
        }
        val font = faces.pickBy(rng)!!
        // A thin face is lost over a photograph unless it is large.
        val weights = if(wide.first in setOf(LockRect.SOLO,LockRect.DATE,LockRect.WORDS)) listOf(LockWeight.REGULAR,LockWeight.BOLD,LockWeight.LIGHT)
            else listOf(LockWeight.REGULAR,LockWeight.REGULAR,LockWeight.BOLD)
        val weight = weights.pickBy(rng)!!
        val centred = wide.first in setOf(LockRect.HERO,LockRect.WORDS,LockRect.ARC,LockRect.LINES)
        val align = if(words || centred && rng.below(3) == 0) LockAlign.CENTER else LockAlign.LEADING
        val mark = !words && rng.below(4) > 0
        val bar = wide.first in setOf(LockRect.HERO,LockRect.ARC,LockRect.NIGHT) || !words && rng.below(2) == 0
        val ground = wide.first !in setOf(LockRect.ARC,LockRect.NIGHT) && rng.below(4) == 0
        return old.copy(rect = wide.first, slots = wide.second, round = round.first, roundSlots = round.second, inline = line, font = font, weight = weight, align = align,
            scale = 1.0, mark = mark, bar = bar, ground = ground).sanitized()
    }
}
