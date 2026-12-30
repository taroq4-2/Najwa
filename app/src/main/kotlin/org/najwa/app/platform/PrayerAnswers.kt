package org.najwa.app.platform

import android.content.Context
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import java.time.LocalDate

/** What is asked of Najwa from outside its pages, by a tile, a shortcut or the assistant: the same answer everywhere. */
object PrayerAnswers {
    class Now(val prayer: Prayer,val day: LocalDate,val name: String,val done: Boolean)
    /** The prayer whose time it is, and whether it is recorded; null when none has its time now, or on a day of excuse. */
    fun now(context: Context,at: Instant=Instant.now()): Now? {
        val runtime=(context.applicationContext as NajwaApplication).runtime;val p=runtime.preferences;val today=WorshipDay.today(context,at);val prayer=WorshipDay.currentPrayer(context,at) ?: return null
        val log=runtime.log();if(!p.prayerLog || log.excusedNow(today))return null
        val day=dayOf(prayer,today,at,p)
        return Now(prayer,day,name(context,prayer,day,p),log.prayed(day,prayer))
    }
    /** Before Fajr, «Fajr» means the one coming, not yesterday's. */
    private fun dayOf(prayer: Prayer,today: LocalDate,at: Instant,p: Preferences)=if(prayer==Prayer.FAJR) at.atZone(p.city.zoneId).toLocalDate() else today
    private fun event(context: Context,prayer: Prayer,day: LocalDate,p: Preferences)=runCatching {(context.applicationContext as NajwaApplication).runtime.calculator.calculate(day,p).events.firstOrNull {it.prayer==prayer}}.getOrNull()
    fun name(context: Context,prayer: Prayer,day: LocalDate,p: Preferences): String {
        val strings=context.prayerLanguage();return event(context,prayer,day,p)?.let {strings.prayerName(it,p)} ?: strings.prayerName(prayer)
    }
    /** Records it and says what was done. [named] null: the prayer whose time it is now. Never takes away what is recorded. */
    fun mark(context: Context,named: Prayer?,at: Instant=Instant.now()): String {
        val runtime=(context.applicationContext as NajwaApplication).runtime;val p=runtime.preferences;val strings=context.prayerLanguage()
        if(!p.prayerLog)return strings.say(R.string.widget_log_disabled)
        val today=WorshipDay.today(context,at);val prayer=named ?: WorshipDay.currentPrayer(context,at) ?: return strings.say(R.string.mark_none_23)
        val day=dayOf(prayer,today,at,p);val time=event(context,prayer,day,p)?.time;val name=name(context,prayer,day,p)
        if(time==null || time>at)return strings.say(R.string.intent_mark_early_23,name)
        if(!runtime.log().prayed(day,prayer)) {
            runtime.setStatus(day,prayer,PrayerStatus.ON_TIME)
            context.getSystemService(android.app.NotificationManager::class.java).let {m->m.cancel(520+prayer.ordinal);m.cancel(LOG_CHECK_ID+prayer.ordinal);m.cancel(AFTER_PRAYER_ID+prayer.ordinal)}
            PrayerWidget.updateAll(context)
        }
        return strings.say(R.string.intent_mark_done_23,name)
    }
    /** The prayer a confirmation speaks of. */
    fun asked(context: Context,named: Prayer?): String {
        val p=(context.applicationContext as NajwaApplication).runtime.preferences;val prayer=named ?: WorshipDay.currentPrayer(context) ?: return context.prayerLanguage().say(R.string.mark_none_23)
        return name(context,prayer,dayOf(prayer,WorshipDay.today(context),Instant.now(),p),p)
    }
    /** «When is Maghrib?»: today's, or tomorrow's once it has passed. Null: the next prayer. */
    fun time(context: Context,named: Prayer?,at: Instant=Instant.now()): String {
        val runtime=(context.applicationContext as NajwaApplication).runtime;val p=runtime.preferences;val strings=context.prayerLanguage()
        val date=at.atZone(p.city.zoneId).toLocalDate()
        val e=(0L..1L).flatMap {n->runCatching {runtime.calculator.calculate(date.plusDays(n),p).events}.getOrDefault(emptyList())}.filter {if(named==null) it.prayer!=Prayer.SUNRISE else it.prayer==named}.firstOrNull {it.time>at}
            ?: return strings.say(R.string.intent_next_none_23)
        val name=strings.prayerName(e,p);val adhan=strings.prayerTime(e.time,p)
        return when {
            e.prayer==Prayer.SUNRISE->strings.say(R.string.intent_next_dialog_23,name,adhan)
            // On Friday there is no iqama to give: the khutbah follows the adhan.
            e.prayer==Prayer.DHUHR && e.time.atZone(p.city.zoneId).dayOfWeek==java.time.DayOfWeek.FRIDAY->strings.say(R.string.intent_time_jumuah_23,name,adhan)
            else->strings.say(R.string.intent_time_dialog_23,name,adhan,strings.prayerTime(p.iqamaAt(e),p))
        }
    }
}
