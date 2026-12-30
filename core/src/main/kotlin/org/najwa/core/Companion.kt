package org.najwa.core

import java.nio.charset.StandardCharsets
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField
import java.time.temporal.ChronoUnit
import java.util.Base64
import java.util.UUID

// ───────────────────────────── Hijri helpers ─────────────────────────────

/** Umm al-Qura date shifted by the person's local correction; null outside the supported range. */
fun hijriDate(date: LocalDate, p: Preferences): HijrahDate? =
    runCatching {HijrahDate.from(date).plus(p.hijriOffset.toLong(),ChronoUnit.DAYS)}.getOrNull()
fun hijriMonth(date: LocalDate, p: Preferences) = hijriDate(date,p)?.get(ChronoField.MONTH_OF_YEAR)
fun hijriDay(date: LocalDate, p: Preferences) = hijriDate(date,p)?.get(ChronoField.DAY_OF_MONTH)
fun isRamadan(date: LocalDate, p: Preferences) = hijriMonth(date,p)==9

/** Why [date] is a recommended (sunnah) fasting day, or null. Eid days and Ramadan are excluded. */
enum class FastReason { ARAFAH, TASUA, ASHURA, WHITE_DAYS, MONDAY, THURSDAY }
fun fastingReason(date: LocalDate, p: Preferences): FastReason? {
    val month=hijriMonth(date,p) ?: return null
    val day=hijriDay(date,p) ?: return null
    if(month==9 || month==10 && day==1 || month==12 && day in 10..13) return null
    return when {
        month==12 && day==9 -> FastReason.ARAFAH
        month==1 && day==9 -> FastReason.TASUA
        month==1 && day==10 -> FastReason.ASHURA
        day in 13..15 -> FastReason.WHITE_DAYS
        date.dayOfWeek==DayOfWeek.MONDAY -> FastReason.MONDAY
        date.dayOfWeek==DayOfWeek.THURSDAY -> FastReason.THURSDAY
        else -> null
    }
}

// ───────────────────────────── Extra times ─────────────────────────────

/** Duha (15 minutes after sunrise), the middle of the night and the start of its last third. */
data class ExtraTimes(val duha: Instant, val midnight: Instant, val lastThird: Instant)
private fun PrayerDay.at(prayer: Prayer) = events.first {it.prayer==prayer}.time
fun extraTimes(today: PrayerDay, tomorrow: PrayerDay?): ExtraTimes? {
    if(!today.complete || tomorrow?.complete!=true) return null
    val maghrib=today.at(Prayer.MAGHRIB)
    val night=Duration.between(maghrib,tomorrow.at(Prayer.FAJR))
    return ExtraTimes(today.at(Prayer.SUNRISE).plusSeconds(15*60),maghrib.plus(night.dividedBy(2)),maghrib.plus(night.multipliedBy(2).dividedBy(3)))
}

// ───────────────────────────── Reminders ─────────────────────────────

enum class Reminder { SUHOOR, TARAWEEH, SUNRISE, DUHA, QIYAM, MORNING_ADHKAR, EVENING_ADHKAR, KAHF, FASTING, LOG_CHECK, WIRD, AFTER_PRAYER, SLEEP_ADHKAR, WEEKLY, RAMADAN, RAWATIB_BEFORE, RAWATIB_AFTER, ZAKAT,
    // New kinds go last: a reminder's notification is known by its place here.
    FITR, SHAWWAL, MEMO, CIRCLE, DAY_HARVEST, QUIZ }

/** The zakat year comes round on this day (its Hijri month and day; the 30th falls on the 29th in a short month). */
fun zakatDue(date: LocalDate, p: Preferences): Boolean {
    // The year must have gone round first: the day it begins, and the months after it, owe nothing.
    if(p.zakatSince>0 && date.toEpochDay()-p.zakatSince<353) return false
    val hawl=Zakat.cleanHawl(p.zakatHawl).takeIf {it>0} ?: return false
    val month=hijriMonth(date,p) ?: return false
    val day=hijriDay(date,p) ?: return false
    if(month!=hawl/100) return false
    if(day==hawl%100) return true
    // A 30th that this month does not have: the month's last day stands in for it.
    return hawl%100==30 && day==29 && hijriMonth(date.plusDays(1),p)!=month
}

/** Prayers after which the Quran portion can be reminded. */
val WIRD_PRAYERS=setOf(Prayer.FAJR,Prayer.ASR,Prayer.ISHA)
const val WIRD_DELAY_MINUTES=45

/** Gentle reminders around the prayers (Ramadan, sunnah, adhkar). Each is opt-in. */
fun reminderSchedule(days: List<PrayerDay>, p: Preferences): List<ScheduledPrayer> = buildList {
    val ordered=days.sortedBy {it.date}
    ordered.forEachIndexed {index,day->
        if(!day.complete) return@forEachIndexed
        fun event(prayer: Prayer)=day.events.first {it.prayer==prayer}
        fun add(prayer: Prayer,reminder: Reminder,at: Instant) = add(ScheduledPrayer(event(prayer),PrayerAction.REMINDER,at,reminder))
        val fajr=event(Prayer.FAJR).time; val sunrise=event(Prayer.SUNRISE).time
        val asr=event(Prayer.ASR).time; val maghrib=event(Prayer.MAGHRIB).time; val isha=event(Prayer.ISHA).time
        val tomorrow=ordered.getOrNull(index+1)?.takeIf {it.date==day.date.plusDays(1)}
        val ramadanFast=p.ramadanMode && p.suhoorReminder && isRamadan(day.date,p)
        val sunnahFast=p.fastingReminders && p.fastingSuhoor && fastingReason(day.date,p)!=null
        if(ramadanFast || sunnahFast || day.date==p.fastPlanned) add(Prayer.FAJR,Reminder.SUHOOR,fajr.minusSeconds(p.suhoorMinutes*60L))
        // The taraweeh night belongs to the next Ramadan day (the Hijri date turns at maghrib).
        if(p.ramadanMode && p.taraweehReminder && isRamadan(day.date.plusDays(1),p)) add(Prayer.ISHA,Reminder.TARAWEEH,isha.plusSeconds(p.taraweehMinutes*60L))
        if(p.sunriseReminder) add(Prayer.SUNRISE,Reminder.SUNRISE,sunrise.minusSeconds(p.sunriseLeadMinutes*60L))
        if(p.duhaReminder) add(Prayer.SUNRISE,Reminder.DUHA,sunrise.plusSeconds(15*60))
        // The night belongs to the day after it: the last ten begin on the eve of the 21st.
        val lastTen=p.ramadanMode && p.lastTenQiyam && isRamadan(day.date.plusDays(1),p) && (hijriDay(day.date.plusDays(1),p) ?: 0)>=21
        if((p.qiyamReminder || lastTen) && tomorrow!=null) extraTimes(day,tomorrow)?.let {add(Prayer.ISHA,Reminder.QIYAM,it.lastThird)}
        if(p.adhkarReminders) {
            val morning=fajr.plusSeconds(30*60).let {if(it>=sunrise) sunrise.minusSeconds(10*60) else it}
            if(morning>fajr) add(Prayer.FAJR,Reminder.MORNING_ADHKAR,morning)
            val evening=asr.plusSeconds(30*60)
            if(evening<maghrib) add(Prayer.ASR,Reminder.EVENING_ADHKAR,evening)
        }
        if(p.kahfReminder && p.isFriday(event(Prayer.DHUHR))) add(Prayer.SUNRISE,Reminder.KAHF,sunrise.plusSeconds(2*3600))
        if(p.fastingReminders && fastingReason(day.date.plusDays(1),p)!=null) add(Prayer.ISHA,Reminder.FASTING,isha.plusSeconds(30*60))
        // The evening of Eid: from tomorrow the six of Shawwal may be fasted. Said once.
        if(p.fastingReminders && hijriMonth(day.date,p)==10 && hijriDay(day.date,p)==1) add(Prayer.ISHA,Reminder.SHAWWAL,isha.plusSeconds(30*60))
        if(p.fitrReminder && isRamadan(day.date,p) && hijriDay(day.date,p)==28) add(Prayer.ASR,Reminder.FITR,asr.plusSeconds(30*60))
        if(p.memoReminder) add(p.memoReminderAfter,Reminder.MEMO,event(p.memoReminderAfter).time.plusSeconds(40*60))
        if(p.circleReminder) add(p.circleReminderAfter,Reminder.CIRCLE,event(p.circleReminderAfter).time.plusSeconds(50*60))
        if(p.quizReminder) quizMoment(day.date,ordered.flatMap {it.prayers},p)?.let {add(Prayer.FAJR,Reminder.QUIZ,it)}
        // The zakat year comes round: two hours after sunrise on its Hijri day.
        if(zakatDue(day.date,p)) add(Prayer.SUNRISE,Reminder.ZAKAT,sunrise.plusSeconds(2*3600))
        // The day's Quran portion, 45 minutes after the chosen prayer (clear of the half-hour reminders); posted only while pages remain.
        if(p.wirdReminder) add(p.wirdReminderAfter,Reminder.WIRD,event(p.wirdReminderAfter).time.plusSeconds(WIRD_DELAY_MINUTES*60L))
        // "May Allah accept it" as each prayer's silence window ends, or ten minutes after the iqama when silence is off.
        if(p.prayerLog && p.afterPrayerCard) dailyPrayers.forEach {prayer->
            val e=event(prayer)
            val at=if(p.isJumuah(e) || p.autoSilent && prayer in p.enabled) e.time.plusSeconds(p.windowFor(e)*60L)
                else e.time.plusSeconds((p.iqamaFor(e)+10)*60L)
            add(prayer,Reminder.AFTER_PRAYER,at)
        }
        // The confirmed sunnah prayers: before Fajr and Dhuhr just after the adhan, after Dhuhr, Maghrib and Isha after the iqama.
        if(p.rawatibReminder) {
            Ratiba.entries.forEach {r->
                val e=event(r.prayer)
                p.ratibaReminderAt(r,e)?.let {add(r.prayer,if(r.before) Reminder.RAWATIB_BEFORE else Reminder.RAWATIB_AFTER,it)}
            }
            // The day's harvest, an hour after the isha prayer and its sunnah: the hasanat and the house of the twelve rak'at.
            add(Prayer.ISHA,Reminder.DAY_HARVEST,isha.plusSeconds((p.windowFor(event(Prayer.ISHA))+60)*60L))
        }
        // Sleep adhkar, a chosen time after Isha.
        if(p.sleepReminder) add(Prayer.ISHA,Reminder.SLEEP_ADHKAR,isha.plusSeconds(p.sleepReminderMinutes*60L))
        // The week in one line, two hours after Jumu'ah.
        if(p.weeklySummary && p.isFriday(event(Prayer.DHUHR))) add(Prayer.DHUHR,Reminder.WEEKLY,event(Prayer.DHUHR).time.plusSeconds(2*3600))
        // Ramadan: the evening before it starts and its first morning. Offered until its reminders are on, or it was answered this year:
        // the mode alone, on from the start, says nothing.
        val year=hijriDate(day.date.plusDays(1),p)?.get(ChronoField.YEAR)
        if(!(p.ramadanMode && (p.suhoorReminder || p.taraweehReminder)) && year!=null && p.ramadanAsked!=year) {
            if(!isRamadan(day.date,p) && isRamadan(day.date.plusDays(1),p)) add(Prayer.MAGHRIB,Reminder.RAMADAN,maghrib.plusSeconds(30*60))
            if(isRamadan(day.date,p) && hijriDay(day.date,p)==1) add(Prayer.SUNRISE,Reminder.RAMADAN,sunrise.plusSeconds(3600))
        }
        if(p.prayerLog && p.logCheckIn) {
            // Before each prayer's time runs out: Fajr before sunrise, the others before the next adhan, Isha before midnight.
            val dhuhr=event(Prayer.DHUHR).time
            listOf(Prayer.FAJR to sunrise,Prayer.DHUHR to asr,Prayer.ASR to maghrib,Prayer.MAGHRIB to isha).forEach {(prayer,end)->
                val at=end.minusSeconds(20*60)
                if(at>event(prayer).time.plusSeconds(10*60)) add(prayer,Reminder.LOG_CHECK,at)
            }
            if(dhuhr>fajr && tomorrow!=null) extraTimes(day,tomorrow)?.let {it.midnight.minusSeconds(30*60)}?.takeIf {it>isha.plusSeconds(10*60)}?.let {add(Prayer.ISHA,Reminder.LOG_CHECK,it)}
        }
    }
}.sortedBy {it.at}

// ───────────────────────────── Calculation method by country ─────────────────────────────

/** The usual authority for a country, where one is clear; null leaves the choice to the person. */
fun suggestedMethod(countryCode: String?): Method? = when(countryCode?.uppercase()) {
    "SA","YE","BH" -> Method.UMM_AL_QURA
    "AE" -> Method.DUBAI
    "KW" -> Method.KUWAIT
    "QA" -> Method.QATAR
    "EG","SD","LY","SY","LB","JO","PS","IQ" -> Method.EGYPTIAN
    "TR" -> Method.TURKEY
    "MY" -> Method.MALAYSIA
    "MA" -> Method.MOROCCO
    "TN" -> Method.TUNISIA
    "SG","BN" -> Method.SINGAPORE
    "ID" -> Method.INDONESIA
    "PK","IN","BD","AF" -> Method.KARACHI
    "US","CA" -> Method.ISNA
    "GB","IE" -> Method.MOONSIGHTING
    "FR" -> Method.FRANCE
    "IR" -> Method.TEHRAN
    "DZ","OM","MR","DE","NL","BE","AT","CH","SE","NO","DK","IT","ES","RU","AU","NZ" -> Method.MWL
    else -> null
}

// ───────────────────────────── Mosque profiles ─────────────────────────────

/** A mosque's iqama times (minutes after adhan), switchable and shareable as a link or QR code. */
data class Mosque(val id: String, val name: String, val iqamaMinutes: Map<Prayer,Int>, val jumuahSilence: Int? = null) {
    init { require(name.isNotBlank()); require(iqamaMinutes.keys==dailyPrayers && iqamaMinutes.values.all {it in 1..120}) }
}

/** A name from a link or a file without hidden characters: no line breaks, no marks that turn the text around. The joiners stay: Urdu, Hindi and Bengali names are spelled with them. */
fun cleanName(text: String, limit: Int): String = text.take(limit*4).filterNot {
    it.isISOControl() || it=='\u200B' || it=='\u200E' || it=='\u200F' || it in '\u202A'..'\u202E' || it in '\u2066'..'\u2069' || it=='\uFEFF'
}.trim().take(limit).trim()

object MosqueCode {
    /** Opens a small page that shows the times and hands them to Najwa. The data stays in the fragment,
     * which browsers never send to the server. */
    const val WEB_PREFIX="https://taroq4-2.github.io/Najwa/m.html#"
    const val APP_PREFIX="najwa://mosque#"
    private val order=listOf(Prayer.FAJR,Prayer.DHUHR,Prayer.ASR,Prayer.MAGHRIB,Prayer.ISHA)
    fun encode(m: Mosque): String {
        val raw="N1|${m.name.replace('|',' ').trim().take(60)}|${order.joinToString(",") {m.iqamaMinutes.getValue(it).toString()}}|${m.jumuahSilence ?: ""}"
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.toByteArray(StandardCharsets.UTF_8))
    }
    fun link(m: Mosque)=WEB_PREFIX+encode(m)
    /** Accepts a shared link, an app link or the bare code. */
    fun decode(text: String): Mosque? = runCatching {
        val code=text.trim().substringAfterLast('#').substringAfterLast("d=").trim()
        val raw=String(Base64.getUrlDecoder().decode(code),StandardCharsets.UTF_8).split('|')
        require(raw.size>=3 && raw[0]=="N1")
        val minutes=raw[2].split(',').map {it.trim().toInt()}
        require(minutes.size==5)
        Mosque(UUID.nameUUIDFromBytes(code.toByteArray()).toString(),cleanName(raw[1],60),order.zip(minutes).toMap(),raw.getOrNull(3)?.toIntOrNull()?.takeIf {it in 5..120})
    }.getOrNull()
}

// ───────────────────────────── Prayer log ─────────────────────────────

/** How a prayer was prayed. [MISSED] is recorded explicitly (a blank day means "not marked yet"). */
enum class PrayerStatus { JAMAAH, ON_TIME, LATE, MISSED; val prayed get()=this!=MISSED }
/** Voluntary prayers that can be ticked per day. */
enum class SunnahPrayer { RAWATIB, DUHA, WITR, QIYAM }

/** A private, on-device record of prayers marked as prayed, how they were prayed, sunnah prayers,
 * plus a count of prayers to make up. [days] keeps the prayed set (older logs only have this). */
data class PrayerLog(val days: Map<LocalDate,Set<Prayer>> = emptyMap(), val qada: Int = 0,
                     val detail: Map<LocalDate,Map<Prayer,PrayerStatus>> = emptyMap(),
                     val sunnah: Map<LocalDate,Set<SunnahPrayer>> = emptyMap(),
                     /** Days of a lawful excuse: they neither break a streak nor add to it, and nothing is asked about them. */
                     val excused: Set<LocalDate> = emptySet(),
                     /** The first day of an excuse that has not ended. */
                     val excusedSince: LocalDate? = null,
                     /** The day an excuse ended: it stays excused, yet its remaining prayers are asked about again. */
                     val resumed: LocalDate? = null,
                     /** Missed prayers already counted among those to make up ("day:prayer"); true while correcting the log still takes it back. */
                     val owed: Map<String,Boolean> = emptyMap(),
                     /** The confirmed sunnah prayers one by one (see [Ratiba]). */
                     val rawatib: Map<LocalDate,Set<Ratiba>> = emptyMap()) {
    fun isExcused(day: LocalDate) = day in excused || excusedSince?.let {!day.isBefore(it)}==true
    /** Nothing is asked about this day's prayers. */
    fun excusedNow(day: LocalDate) = isExcused(day) && (excusedSince!=null || resumed!=day)
    fun startExcuse(day: LocalDate) = if(excusedSince==null) copy(excusedSince=day,resumed=null) else this
    fun endExcuse(today: LocalDate): PrayerLog {
        // Turned on and off in one day: a slip, nothing is kept.
        val kept=if(excusedSince!=null && excusedSince<today) keepExcuse(today) else this
        return kept.copy(excusedSince=null,resumed=if(today in kept.excused) today else kept.resumed)
    }
    /** One day, marked or cleared from the log. */
    fun withExcused(day: LocalDate, on: Boolean, today: LocalDate): PrayerLog {
        if(on) return copy(excused=trimExcused(excused+day,today))
        val ended=if(excusedSince!=null && !day.isBefore(excusedSince)) keepExcuse(today.minusDays(1)).copy(excusedSince=today) else this
        return ended.copy(excused=ended.excused-day,excusedSince=if(ended.excusedSince==day) null else ended.excusedSince)
    }
    private fun keepExcuse(last: LocalDate): PrayerLog {
        val from=excusedSince ?: return this
        val days=(0L until 400L).map {last.minusDays(it)}.takeWhile {!it.isBefore(from)}
        return copy(excused=trimExcused(excused+days,last))
    }
    private fun trimExcused(days: Set<LocalDate>, day: LocalDate) = days.filterTo(mutableSetOf()) {it>day.minusDays(400)}
    /** The prayers these days could count: an excused day asks for none. */
    fun expected(today: LocalDate, count: Int) = (0 until count).sumOf {val d=today.minusDays(it.toLong());if(isExcused(d)) days[d]?.size ?: 0 else 5}
    fun isOwed(date: LocalDate, prayer: Prayer) = owedKey(date,prayer) in owed
    /** Adds a missed prayer to those to make up, once. */
    fun oweMissed(date: LocalDate, prayer: Prayer, today: LocalDate): PrayerLog {
        if(status(date,prayer)!=PrayerStatus.MISSED || isOwed(date,prayer) || qada>=100_000) return this
        val oldest=today.minusDays(400).toString()
        return copy(qada=qada+1,owed=(owed+(owedKey(date,prayer) to true)).filterKeys {it.take(10)>oldest})
    }
    private fun owedKey(date: LocalDate, prayer: Prayer) = "$date:${prayer.name}"
    fun prayed(date: LocalDate, prayer: Prayer) = prayer in days[date].orEmpty()
    /** Null when nothing is recorded; a plain "prayed" from older logs reads as on time. */
    fun status(date: LocalDate, prayer: Prayer): PrayerStatus? =
        detail[date]?.get(prayer) ?: if(prayed(date,prayer)) PrayerStatus.ON_TIME else null
    fun toggled(date: LocalDate, prayer: Prayer): PrayerLog =
        withStatus(date,prayer,if(prayed(date,prayer)) null else PrayerStatus.ON_TIME)
    fun withStatus(date: LocalDate, prayer: Prayer, status: PrayerStatus?): PrayerLog {
        require(prayer.isPrayer)
        val set=days[date].orEmpty().let {if(status?.prayed==true) it+prayer else it-prayer}
        val marks=detail[date].orEmpty().let {if(status==null) it-prayer else it+(prayer to status)}
        val keep={d: LocalDate->d>date.minusDays(400)}
        // A missed prayer corrected in the log leaves the count of those to make up, unless some were made up since.
        val key=owedKey(date,prayer)
        val takenBack=status!=PrayerStatus.MISSED && owed[key]==true
        return copy(days=(if(set.isEmpty()) days-date else days+(date to set)).filterKeys(keep),
            detail=(if(marks.isEmpty()) detail-date else detail+(date to marks)).filterKeys(keep),
            qada=if(takenBack) (qada-1).coerceAtLeast(0) else qada,owed=if(takenBack) owed-key else owed)
    }
    fun withSunnah(date: LocalDate, prayer: SunnahPrayer, done: Boolean): PrayerLog {
        val set=sunnah[date].orEmpty().let {if(done) it+prayer else it-prayer}
        return copy(sunnah=(if(set.isEmpty()) sunnah-date else sunnah+(date to set)).filterKeys {it>date.minusDays(400)})
    }
    /** Which one was made up is not known, so a later correction of the log takes nothing more away. */
    fun withQada(value: Int) = value.coerceIn(0,100_000).let {copy(qada=it,owed=if(it<qada) owed.mapValues {false} else owed)}
    /** Prayers marked in the [count] days ending on [today]. */
    fun total(today: LocalDate, count: Int) = (0 until count).sumOf {days[today.minusDays(it.toLong())]?.size ?: 0}
    /** Prayers prayed in congregation in the [count] days ending on [today]. */
    fun jamaah(today: LocalDate, count: Int) = (0 until count).sumOf {i->detail[today.minusDays(i.toLong())]?.values?.count {it==PrayerStatus.JAMAAH} ?: 0}
    /** Days in the last [count] on which [prayer] was prayed. */
    fun prayerDays(prayer: Prayer, today: LocalDate, count: Int) = (0 until count).count {prayed(today.minusDays(it.toLong()),prayer)}
    /** Like [prayerDays], but today only counts once [prayer] is marked, so a prayer not yet due is not a miss. */
    fun recentDays(prayer: Prayer, today: LocalDate, count: Int): Int {
        val last=if(prayed(today,prayer)) today else today.minusDays(1)
        return (0 until count).map {last.minusDays(it.toLong())}.count {!isExcused(it) && prayed(it,prayer)}
    }
    /** The prayer most often left unmarked lately, when one clearly lags (null if all are equal). */
    fun weakest(today: LocalDate, count: Int = 14): Prayer? {
        val rates=dailyPrayers.associateWith {recentDays(it,today,count)}
        val low=rates.minByOrNull {it.value} ?: return null
        return low.key.takeIf {low.value<rates.values.max()}
    }
    /** Consecutive complete days (all five) ending today or yesterday. */
    fun streak(today: LocalDate): Int {
        var day=if(days[today]?.size==5) today else today.minusDays(1)
        var n=0
        repeat(400) {
            if(days[day]?.size==5) n++ else if(!isExcused(day)) return n
            day=day.minusDays(1)
        }
        return n
    }
    /** Consecutive days on which [prayer] was prayed, ending today or yesterday. */
    fun prayerStreak(prayer: Prayer, today: LocalDate): Int {
        var day=if(prayed(today,prayer)) today else today.minusDays(1)
        var n=0
        repeat(400) {
            if(prayed(day,prayer)) n++ else if(!isExcused(day)) return n
            day=day.minusDays(1)
        }
        return n
    }
    /** The longest run of complete days ever recorded. */
    fun bestStreak(): Int {
        var best=0;var run=0;var previous: LocalDate?=null
        for(day in days.filterValues {it.size==5}.keys.sorted()) {
            // Days of excuse in between neither break the run nor add to it.
            var gap=previous?.plusDays(1)
            while(gap!=null && gap<day && isExcused(gap)) gap=gap.plusDays(1)
            run=if(gap==day) run+1 else 1
            best=maxOf(best,run);previous=day
        }
        return best
    }
}
