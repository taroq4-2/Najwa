package org.najwa.app.platform

import android.content.Context
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle

// What the places of a design say at one moment. The drawing is in LockPen, LockWide and LockRound.

/** What a place says now. [until]: counts down by itself to this moment, and [text] is then its spoken form. [long]: adhkar and the person's own words. */
data class LockValue(val text: String,val label: String,val glyph: String,val share: Float?=null,val until: Instant?=null,val long: Boolean=false) {
    val isEmpty get()=text.isEmpty() && until==null
    companion object {val EMPTY=LockValue("","","ringed")}
}

/** One of the five prayers as the widget lists them. [hour]: without its morning or evening. */
data class LockCell(val prayer: Prayer,val name: String,val hour: String,val time: String,val active: Boolean,val passed: Boolean)
enum class LockWeekMark {PRAYED,OPEN,EXCUSED,AHEAD}

/** Everything a design can show at one moment. */
class LockData private constructor(val context: Context,val prefs: Preferences,val now: Instant,val text: String,private val log: PrayerLog,
                                   private val silence: SilenceState,private val skip: Int,private val app: Context) {
    val zone=prefs.city.zoneId
    val day: LocalDate=worshipDay(now,prefs)
    private val calculator=PrayerCalculator()
    private val days: List<PrayerDay> by lazy {runCatching {calculator.around(now,prefs)}.getOrDefault(emptyList())}
    private val events by lazy {days.flatMap {it.prayers}.sortedBy {it.time}}
    val today: PrayerDay? by lazy {runCatching {calculator.calculate(now.atZone(zone).toLocalDate(),prefs)}.getOrNull()}
    val countdown: WidgetPrayer? by lazy {
        prayerCountdown(days.flatMap {it.events},now,prefs,includePrayer=true) {prefs.prayerLog && log.prayed(prayerDate(it,prefs),it.prayer)}
    }
    /** The adhan of the prayer shown. */
    val adhan: Instant? by lazy {countdown?.let {c->when(c.phase) {
        CountdownPhase.ADHAN->c.time
        CountdownPhase.IQAMA->c.start
        CountdownPhase.PRAYER->events.lastOrNull {it.time<=now}?.time
    }}}
    val event: PrayerEvent? get()=countdown?.let {c->adhan?.let {PrayerEvent(c.prayer,it)}}
    val progress: Float get()=countdown?.let {c->c.start?.takeIf {it<c.time}?.let {s->((now.toEpochMilli()-s.toEpochMilli()).toFloat()/(c.time.toEpochMilli()-s.toEpochMilli())).coerceIn(0f,1f)}} ?: 0f
    val hasRange get()=countdown?.let {c->c.start!=null && c.start!!<c.time}==true
    val excused get()=prefs.prayerLog && log.excusedNow(day)
    val dhikr: Dhikr? by lazy {
        runCatching {DhikrDeck.at(now,DhikrNow.forAll(prefs),zone,skip,DhikrDeck.moment(now,prefs,excused)) {DhikrArt.fitsLock(context,DhikrPlan(),it)}}.getOrNull()
    }
    /** The day's records. The coming hours are told with those of now. */
    private val summary: DaySummary? by lazy {runCatching {DaySnapshot.get(app)}.getOrNull()}
    val night: LockNight? by lazy {runCatching {LockNight.at(now,prefs)}.getOrNull()}

    fun say(id: Int,vararg v: Any)=context.say(id,*v)
    fun number(n: Long)=Counts.format(app,n)
    fun digits(s: String)=Counts.digits(app,s)
    fun time(t: Instant?)=t?.let {context.prayerTime(it,prefs)} ?: "—"
    private fun of(a: Int,b: Int)=number(a.toLong())+"/"+number(b.toLong())
    val brand get()=say(R.string.system_brand)
    val prayerName get()=if(prefs.hideDetails) brand else event?.let {context.prayerName(it,prefs)} ?: say(R.string.system_unavailable)
    private val heading get()=say(when(countdown?.phase) {CountdownPhase.IQAMA->R.string.system_iqama_remaining;CountdownPhase.PRAYER->if(countdown?.jumuah==true)R.string.stage_jumuah_23 else R.string.widget_prayer_now;else->R.string.system_next})
    /** Hidden details show the name of Najwa in place of what is personal. */
    fun veils(s: LockSlot)=prefs.hideDetails && (s.personal || s==LockSlot.TEXT)

    fun value(slot: LockSlot): LockValue {
        if(veils(slot))return LockValue(brand,"","lock")
        val c=countdown;val p=prefs
        return when(slot) {
            LockSlot.NONE->LockValue.EMPTY
            LockSlot.PRAYER->LockValue(prayerName,heading,"mosque",progress)
            LockSlot.ADHAN->LockValue(time(adhan),say(R.string.system_adhan),"speaker",progress)
            LockSlot.COUNTDOWN->if(c==null || c.time<=now) LockValue(time(adhan),heading,"timer",progress) else LockValue(spoken(c.time),
                say(when(c.phase) {CountdownPhase.IQAMA->R.string.system_to_iqama;CountdownPhase.PRAYER->R.string.widget_prayer_ends;else->R.string.system_to_adhan}),"timer",progress,c.time)
            LockSlot.IQAMA->event?.let {e->
                // Friday's khutbah follows its adhan: no iqama to announce.
                val at=p.iqamaAt(e);if(at<=e.time || p.isJumuah(e)) LockValue.EMPTY else LockValue(time(at),say(R.string.system_iqama),"people")
            } ?: LockValue.EMPTY
            LockSlot.AFTER->adhan?.let {a->events.firstOrNull {it.time>a.plusSeconds(60)}}?.let {LockValue(time(it.time),if(p.hideDetails) brand else context.prayerName(it,p),"next")} ?: LockValue.EMPTY
            LockSlot.SILENCE->silenceValue()
            LockSlot.RAWATIB->log.rawatibRakahs(day).let {LockValue(of(it,Ratiba.DAY_RAKAHS),say(R.string.lock_slot_rawatib_23),"sun",it/Ratiba.DAY_RAKAHS.toFloat())}
            LockSlot.HIJRI->hijri.let {(d,m)->LockValue(if(m.isEmpty()) d else "$d $m",say(R.string.lock_slot_hijri_23),"moon")}
            LockSlot.WEEKDAY->LockValue(weekday(true),say(R.string.lock_slot_weekday_23),"calendar")
            LockSlot.CITY->LockValue(p.city.shown(context),say(R.string.lock_slot_city_23),"pin")
            LockSlot.SUNRISE->LockValue(time(today?.time(Prayer.SUNRISE)),context.prayerName(Prayer.SUNRISE),"sunrise")
            LockSlot.LAST_THIRD->{
                val all=days.zipWithNext().mapNotNull {(a,b)->extraTimes(a,b)?.lastThird}
                LockValue(time(all.firstOrNull {it>now} ?: all.lastOrNull()),say(R.string.lock_slot_last_third_23),"night")
            }
            LockSlot.PRAYED->dailyPrayers.count {log.prayed(day,it)}.let {LockValue(of(it,5),say(R.string.lock_slot_prayed_23),"check",it/5f)}
            LockSlot.HASANAT->LockValue(number(summary?.virtues?.hasanat ?: 0),say(R.string.lock_slot_hasanat_23),"sparkle",summary?.goal?.takeIf {summary?.goalKind==GoalKind.HASANAT}?.let {it.permille/1000f})
            LockSlot.PAGES->{val a=summary?.pages ?: 0;val g=summary?.pageGoal ?: 0;LockValue(if(g>0) of(a,g) else number(a.toLong()),say(R.string.lock_slot_pages_23),"book",if(g>0) (a/g.toFloat()).coerceAtMost(1f) else null)}
            LockSlot.ADHKAR->{
                val s=summary;val r=if(s==null) RoutineState(0,0) else if(s.next.kind==StepKind.SLEEP_ADHKAR) s.sleep else if(s.adhkarNow==StepKind.MORNING_ADHKAR) s.morning else s.evening
                LockValue(of(r.done,r.total),say(R.string.lock_slot_adhkar_23),if(s?.adhkarNow==StepKind.MORNING_ADHKAR) "sunrise" else "moon",if(r.total>0) r.done/r.total.toFloat() else null)
            }
            LockSlot.TASBEEH->TasbeehStore.read(app).let {t->LockValue(number(t.count.toLong()),say(R.string.lock_slot_tasbeeh_23),"beads",if(t.currentTarget>0) (t.count/t.currentTarget.toFloat()).coerceAtMost(1f) else null)}
            LockSlot.STREAK->LockValue(number(log.streak(day).toLong()),say(R.string.lock_slot_streak_23),"flame")
            LockSlot.KAHF->kahfRead(app,day).let {n->
                // Before its first page it is called by its name; then by the pages read of its twelve.
                LockValue(if(n==0) say(R.string.lock_slot_kahf_23) else of(n,12),say(if(n==0) R.string.lock_friday_23 else R.string.lock_slot_kahf_23),"book",n/12f)
            }
            LockSlot.DHIKR->dhikr?.let {LockValue(it.text,digits(it.source),"quote",long=true)} ?: LockValue.EMPTY
            LockSlot.TEXT->if(text.isEmpty()) LockValue.EMPTY else LockValue(text,"","words",long=true)
        }
    }

    private fun silenceValue(): LockValue = when(val f=SilenceFact.at(now,prefs,silence)) {
        is SilenceFact.On->LockValue(time(f.until),say(R.string.lock_silence_on_23),"moon")
        is SilenceFact.Due->LockValue(time(f.until),say(R.string.lock_silence_due_23),"moon")
        is SilenceFact.Next->LockValue(time(f.event.time),say(R.string.lock_silence_next_23),"moon")
        is SilenceFact.Paused->LockValue(digits(f.until.atZone(zone).format(DateTimeFormatter.ofPattern("d MMM",context.resources.configuration.locales[0]))),say(R.string.lock_silence_paused_23),"bell")
        SilenceFact.Off->LockValue(say(R.string.settings_off),say(R.string.lock_slot_silence_23),"bell")
    }

    /** The minutes and hours left, for one who hears them. */
    private fun spoken(to: Instant)=clock(to)
    /** The second it is, for a drawing inside Najwa that is drawn again with every one. On the phone's own screens the system runs the clock. */
    var live: Instant?=null
    /** The wait as a running clock shows it. */
    fun clock(to: Instant): String {
        val s=((to.toEpochMilli()-(live ?: now).toEpochMilli()+999)/1000).coerceAtLeast(0)
        return digits(if(s>=3600) "%d:%02d:%02d".format(java.util.Locale.ROOT,s/3600,s/60%60,s%60) else "%02d:%02d".format(java.util.Locale.ROOT,s/60,s%60))
    }
    /** The widest a running time will be from now on. */
    fun widest(to: Instant): String {val s=to.epochSecond-now.epochSecond;return digits(if(s>=36_000) "00:00:00" else if(s>=3600) "0:00:00" else "00:00")}

    /** The Hijri day and month apart, without the year, which a small place has no room for. */
    val hijri: Pair<String,String> by lazy {
        runCatching {
            val h=java.time.chrono.HijrahDate.from(now.atZone(zone).toLocalDate()).plus(prefs.hijriOffset.toLong(),java.time.temporal.ChronoUnit.DAYS)
            number(h.get(java.time.temporal.ChronoField.DAY_OF_MONTH).toLong()) to context.getString(HIJRI_MONTHS[h.get(java.time.temporal.ChronoField.MONTH_OF_YEAR)-1])
        }.getOrDefault("—" to "")
    }
    val weekdayName: String get()=now.atZone(zone).dayOfWeek.getDisplayName(TextStyle.FULL,context.resources.configuration.locales[0])
    /** «الجمعة ٢٥ ديسمبر», or without the month where there is no room for it. */
    fun weekday(month: Boolean,short: Boolean=false): String {
        val locale=context.resources.configuration.locales[0];val z=now.atZone(zone)
        return digits((if(short) z.dayOfWeek.getDisplayName(TextStyle.SHORT,locale) else weekdayName)+" "+(if(month) z.format(DateTimeFormatter.ofPattern("d MMMM",locale)) else z.dayOfMonth.toString()))
    }

    /** The day of the prayer shown: after Isha, tomorrow's Fajr takes the place of today's. */
    val cells: List<LockCell> by lazy {
        val c=countdown
        today?.prayers.orEmpty().map {e->
            val active=c?.prayer==e.prayer;val at=if(active && c!!.phase==CountdownPhase.ADHAN) c.time else e.time;val t=time(at)
            LockCell(e.prayer,context.prayerName(e,prefs),t.filter {it.isDigit() || it==':'},t,active,!active && e.time<=now)
        }
    }
    /** The last seven days of worship, today at the end, each with its five prayers. */
    val week: List<Pair<String,List<LockWeekMark>>> by lazy {
        val locale=context.resources.configuration.locales[0];val times=runCatching {calculator.calculate(day,prefs)}.getOrNull()
        (6 downTo 0).map {back->
            val d=day.minusDays(back.toLong())
            d.dayOfWeek.getDisplayName(TextStyle.NARROW_STANDALONE,locale) to dailyPrayers.map {q->
                if(log.prayed(d,q)) LockWeekMark.PRAYED else if(log.isExcused(d)) LockWeekMark.EXCUSED
                else if(back==0 && (times?.time(q) ?: Instant.MAX)>now) LockWeekMark.AHEAD else LockWeekMark.OPEN
            }
        }
    }

    private val silent get()=SilenceFact.at(now,prefs,silence) is SilenceFact.On
    /** The day as this design follows it. Friday's reading is over with its last page, and is not told at all with «hide details». */
    private fun moments(d: LockDesign): LockDay {
        var on=d.moments
        if(LockMoment.FRIDAY in on && (prefs.hideDetails || day.dayOfWeek==java.time.DayOfWeek.FRIDAY && kahfRead(app,day)==12))on=on-LockMoment.FRIDAY
        // Who is excused has no prayer to wait for.
        if(excused)on=on-LockMoment.PRAYER
        return LockDay(on,now,prefs,log)
    }
    /** The design as it stands at this moment of the day. A prayer already recorded is over. */
    fun worn(d: LockDesign): LockDesign {
        val m=runCatching {moments(d).moment(now)}.getOrNull()
        val w=m?.let {d.wearing(it,prefs.hideDetails)} ?: d
        // [facing] belongs to the prayer's own moment; another moment has its own words.
        return if(!d.turns || excused || (m!=null && m!=LockMoment.PRAYER)) w else w.copy(moments=d.moments).facing(countdown?.phase,silent)
    }
    /** What must be drawn again next: the stage's end, the day's change, the silence, another dhikr, or what moves by itself. */
    fun nextChange(d: LockDesign): Instant {
        val worn=worn(d);val slots=worn.slots.take(worn.rect.places)+worn.roundSlots+worn.inline
        val far=now.plusSeconds(6*3600)
        val moves=worn.rect in setOf(LockRect.ARC,LockRect.NIGHT) || worn.round in setOf(LockRound.ORBIT,LockRound.NIGHT)
        val runs=worn.bar || worn.round in setOf(LockRound.RING,LockRound.DIAL,LockRound.SOLID,LockRound.MARK) || worn.rect==LockRect.SOLO
        return (listOfNotNull(countdown?.time,events.firstOrNull {it.time>now}?.time,now.atZone(zone).toLocalDate().plusDays(1).atStartOfDay(zone).toInstant(),far,
            if(LockSlot.DHIKR in slots) DhikrNow.changeAfter(app,prefs,now) else null,
            // The line of the wait: never more often than every five minutes.
            if(runs) countdown?.let {c->c.start?.let {s->now.plusSeconds(((c.time.epochSecond-s.epochSecond)/60).coerceIn(300,900))}} else if(moves) now.plusSeconds(900) else null)+
            runCatching {moments(d).changes(now,far)}.getOrDefault(emptyList())+
            (if(LockSlot.SILENCE in slots || d.turns) SilenceFact.moments(now,far,prefs,silence) else emptyList())).filter {it>now}.min()
    }

    /** The page a touch opens: the first thing shown that has one of its own; home otherwise. What is hidden is not told by its page either. */
    fun link(d: LockDesign,wide: Boolean): String {
        val shown=if(wide) d.slots.take(d.rect.places) else if(d.round==LockRound.MARK || d.round==LockRound.STACK) d.roundSlots.take(1) else d.roundSlots
        val own=shown.firstOrNull {page(it)!=null && !veils(it)}
        return "najwa://"+(own?.let(::page) ?: if(wide && d.rect==LockRect.TIMES) "timetable" else "home")
    }
    fun page(s: LockSlot): String? = when(s) {
        LockSlot.NONE,LockSlot.PRAYER,LockSlot.ADHAN,LockSlot.COUNTDOWN,LockSlot.IQAMA,LockSlot.AFTER,LockSlot.CITY,LockSlot.TEXT->null
        LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.SUNRISE,LockSlot.LAST_THIRD->"timetable"
        LockSlot.SILENCE->"quiet"
        LockSlot.PRAYED,LockSlot.STREAK->"log"
        LockSlot.RAWATIB->"rawatib"
        LockSlot.HASANAT->"hasanat"
        LockSlot.PAGES->"reading"
        LockSlot.ADHKAR->"adhkar"
        LockSlot.TASBEEH->"tasbeeh"
        LockSlot.DHIKR->dhikr?.let {NajwaLink.dhikr(it.key).removePrefix("najwa://")} ?: "dhikr"
        LockSlot.KAHF->"surah/18"
    }

    /** What a screen reader says. A wait is told by the hour it ends: the minutes left would be old by the time they are read out. */
    fun spoken(d: LockDesign,wide: Boolean): String {
        fun one(s: LockSlot): String {
            val v=value(s);val c=countdown
            if(v.until!=null && c!=null)return if(c.phase==CountdownPhase.PRAYER) say(R.string.widget_prayer_until,time(c.time)) else say(if(c.phase==CountdownPhase.IQAMA) R.string.system_iqama else R.string.system_adhan)+" "+time(c.time)
            return listOf(v.label,v.text).filter {it.isNotEmpty()}.joinToString(": ")
        }
        val all=mutableListOf<String>()
        if(wide) {
            if(d.rect==LockRect.DATE)all+=value(LockSlot.HIJRI).text
            if(d.rect==LockRect.WEEK && !prefs.hideDetails) {
                val marks=week.flatMap {it.second}
                all+=say(R.string.lock_week_spoken_23,number(marks.count {it==LockWeekMark.PRAYED}.toLong()),number(marks.count {it==LockWeekMark.PRAYED || it==LockWeekMark.OPEN}.toLong()))
            }
            d.slots.take(d.rect.places).forEach {all+=one(it)}
            if(d.rect==LockRect.TIMES)cells.forEach {all+=if(prefs.hideDetails) it.time else it.name+" "+it.time}
        } else {all+=one(d.roundSlot(1));all+=one(d.roundSlot(0))}
        return all.filter {it.isNotEmpty()}.distinct().joinToString(" · ").ifEmpty {brand}
    }

    companion object {
        /** Pages of Al-Kahf (293 to 304) read in this day of worship. */
        fun kahfRead(context: Context,day: LocalDate)=runCatching {
            WorshipStore.entries(context,day).filter {it.action==WorshipStore.QURAN_RANGE}.flatMap {it.from until it.from+it.count.toInt().coerceAtMost(QuranStore.PAGES)}.toSet().count {it in 293..304}
        }.getOrDefault(0)
        /** A design that turns to the prayer counts to the iqama even where the other places do not. */
        fun of(context: Context,d: LockDesign,now: Instant=Instant.now(),p: Preferences=WorshipDay.preferences(context)): LockData {
            val app=context.applicationContext;val runtime=(app as? NajwaApplication)?.runtime
            val own=if(d.turns) p.copy(showIqamaCountdown=true) else p
            val log=if(!p.prayerLog) PrayerLog() else runCatching {runtime?.log() ?: PrayerLogStore(app).read()}.getOrDefault(PrayerLog())
            val silence=runCatching {runtime?.silence()}.getOrNull() ?: SilenceState()
            return LockData(context.prayerLanguage(),own,now,d.text,log,silence,runCatching {DhikrNow.skip(app,p,now)}.getOrDefault(0),app)
        }
    }
}
