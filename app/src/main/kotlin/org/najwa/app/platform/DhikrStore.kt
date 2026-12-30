package org.najwa.app.platform

import android.content.Context
import org.najwa.core.Adhkar
import org.najwa.core.Dhikr
import org.najwa.core.DhikrDeck
import org.najwa.core.DhikrMoment
import org.najwa.core.DhikrPlace
import org.najwa.core.DhikrPlan
import org.najwa.core.DhikrTap
import org.najwa.core.LockFont
import org.najwa.core.Preferences
import org.najwa.core.find
import java.time.Instant
import java.time.LocalDate

/** How the pages of the adhkar are read. Kept with their progress, so that it travels in the person's own backup. */
data class AdhkarLook(val font: LockFont=LockFont.GEEZA,val scale: Float=1f,val spacing: Float=1f,val list: Boolean=false,val autoNext: Boolean=true,
                      val source: Boolean=true,val colors: Boolean=true,val awake: Boolean=false,val haptics: Boolean=true) {
    companion object {
        val FONTS=listOf(LockFont.GEEZA,LockFont.NASKH,LockFont.DAMASCUS,LockFont.NILE,LockFont.PLAIN)
        val SCALE=.7f..2.2f
        val SPACING=.3f..2.4f
        private fun prefs(context: Context)=context.getSharedPreferences("adhkar",Context.MODE_PRIVATE)
        fun read(context: Context)=prefs(context).let {s->
            AdhkarLook(FONTS.firstOrNull {it.name==s.getString("look_font",null)} ?: LockFont.GEEZA,s.getFloat("textScale",1f).coerceIn(SCALE),s.getFloat("look_spacing",1f).coerceIn(SPACING),
                // The view chosen before 1.13 was kept in a file of its own, which no backup holds: it moves here.
                if(s.contains("look_list")) s.getBoolean("look_list",false) else context.getSharedPreferences("adhkar_view",Context.MODE_PRIVATE).getBoolean("list",false).also {if(it)s.edit().putBoolean("look_list",true).apply()},
                s.getBoolean("look_next",true),s.getBoolean("look_source",true),s.getBoolean("look_colors",true),s.getBoolean("look_awake",false),s.getBoolean("look_haptics",true))
        }
        fun write(context: Context,l: AdhkarLook)=prefs(context).edit().putString("look_font",l.font.name).putFloat("textScale",l.scale.coerceIn(SCALE)).putFloat("look_spacing",l.spacing.coerceIn(SPACING))
            .putBoolean("look_list",l.list).putBoolean("look_next",l.autoNext).putBoolean("look_source",l.source).putBoolean("look_colors",l.colors).putBoolean("look_awake",l.awake)
            .putBoolean("look_haptics",l.haptics).apply()
    }
}

/** The dhikr of the moment in the widget, and what a touch on it does. */
object DhikrNow {
    private fun prefs(context: Context)=context.getSharedPreferences("dhikr_widget",Context.MODE_PRIVATE)
    enum class Touch {COUNTED,COMPLETE,NOTHING}

    /** With details hidden no count stands in a widget, so a touch there brings another dhikr. */
    fun tap(p: Preferences)=if(p.hideDetails && p.dhikr.tap==DhikrTap.COUNT) DhikrTap.NEXT else p.dhikr.tap
    /** The plan where others can read or hear it: with details hidden, without the words the person wrote, loved or not. */
    fun forAll(p: Preferences)=if(p.hideDetails) p.dhikr.copy(own=emptyList()) else p.dhikr

    /** The moment as the widgets show it: who is excused has no adhkar after a prayer. */
    fun moment(context: Context,p: Preferences,now: Instant): DhikrMoment? =
        DhikrDeck.moment(now,p,excused=p.dhikr.aroundPrayer && p.prayerLog && runCatching {PrayerLogStore(context).read().excusedNow(WorshipDay.today(context,now))}.getOrDefault(false))

    // How many times «next» was pressed today.
    fun skip(context: Context,p: Preferences,now: Instant=Instant.now()): Int {
        val (day,n)=prefs(context).getString("skip",null)?.split('|')?.takeIf {it.size==2} ?: return 0
        return if(day==now.atZone(p.city.zoneId).toLocalDate().toString()) n.toIntOrNull() ?: 0 else 0
    }
    @Synchronized fun next(context: Context,p: Preferences,now: Instant=Instant.now()) {
        prefs(context).edit().putString("skip","${now.atZone(p.city.zoneId).toLocalDate()}|${(skip(context,p,now)+1)%100_000}").remove("hold").apply()
    }

    // The dhikr under the finger stays while it is counted: nobody counts words that change every minute.
    private const val WAIT=180L
    private const val REST=45L
    fun held(context: Context,now: Instant): Pair<String,Instant>? {
        val raw=prefs(context).getString("hold",null) ?: return null
        val until=raw.substringBefore('|').toLongOrNull()?.let(Instant::ofEpochSecond) ?: return null
        return if(until>now && until<now.plusSeconds(2*WAIT)) raw.substringAfter('|') to until else null
    }
    private fun hold(context: Context,text: String,until: Instant)=prefs(context).edit().putString("hold","${until.epochSecond}|$text").apply()

    /** What a widget of this size shows now. [plan] leaves out what others should not read. */
    fun shown(context: Context,p: Preferences,plan: DhikrPlan,now: Instant,width: Float,height: Float,extra: Int=0,moment: DhikrMoment?=moment(context,p,now)): Dhikr {
        val counts=tap(p)==DhikrTap.COUNT
        if(counts)held(context,now)?.let {(text,_)->named(text,plan,moment)?.takeIf {DhikrArt.fits(context,plan,it,width,height,true)}?.let {return it}}
        return DhikrDeck.at(now,plan,p.city.zoneId,skip(context,p,now)+extra,moment) {DhikrArt.fits(context,plan,it,width,height,counts)}
    }
    /** The one of this moment, for the assistant; without the person's own words where details are hidden. */
    fun current(context: Context,p: Preferences,now: Instant=Instant.now()): Dhikr=DhikrDeck.at(now,forAll(p),p.city.zoneId,skip(context,p,now),moment(context,p,now)) {true}
    /** The hour's own first: «three times» belongs to it. */
    fun named(words: String,plan: DhikrPlan,moment: DhikrMoment?): Dhikr? = moment?.let {m->Adhkar.items(m.category).firstOrNull {it.text==words}} ?: plan.find(words)

    /** When the widget changes next: the turn of the minutes, a prayer's own adhkar beginning or ending, or the end of a count. */
    fun changeAfter(context: Context,p: Preferences,now: Instant): Instant {
        val turn=DhikrDeck.changeAfter(now,p.dhikr,p.city.zoneId)
        val prayers=if(p.dhikr.aroundPrayer) runCatching {org.najwa.core.DhikrPrayer.moments(now,turn,p)}.getOrDefault(emptyList()) else emptyList()
        return (listOfNotNull(turn,held(context,now)?.second)+prayers.filter {it>now}).min()
    }

    private fun place(d: Dhikr,moment: DhikrMoment?)=moment?.let {m->Adhkar.items(m.category).indexOfFirst {it.text==d.text && it.count==d.count}.takeIf {it>=0}?.let {DhikrPlace(m.category,it)}}
    /** The short adhkar, and the person's own words when they are as short. */
    private fun short(d: Dhikr,plan: DhikrPlan)=Adhkar.shortDhikr.any {it.text==d.text} || (d.text in plan.own && d.text.split(Regex("\\s+")).count {it.isNotEmpty()}<=6)

    /**
     * How many times a dhikr was said in the widget, of how many; null for one that is not counted. What is among the adhkar of
     * the hour shows their own count; a short dhikr, the number chosen in the plan.
     */
    fun said(context: Context,d: Dhikr,moment: DhikrMoment?,plan: DhikrPlan,day: LocalDate): DhikrSaid? {
        place(d,moment)?.let {return DhikrSaid(d.count-AdhkarProgressStore.left(context,it,day,moment?.prayer),d.count)}
        if(!short(d,plan))return null
        val t=prefs(context).getString("tally",null)?.split('|',limit=4)?.takeIf {it.size==4 && it[0]==day.toString() && it[3]==d.text} ?: return DhikrSaid(0,plan.target)
        val count=t[1].toIntOrNull() ?: 0;val target=(t[2].toIntOrNull() ?: plan.target).coerceAtLeast(1)
        return if(count<target || target==plan.target) DhikrSaid(count.coerceIn(0,target),target) else DhikrSaid(0,plan.target)
    }
    /** One touch, recorded once: among the adhkar of the hour when it is one of them, else as a tasbeeh of the day. */
    @Synchronized fun say(context: Context,p: Preferences,words: String,now: Instant=Instant.now()): Touch {
        val moment=moment(context,p,now);val plan=p.dhikr;val day=WorshipDay.today(context,now)
        val d=named(words,plan,moment) ?: return Touch.NOTHING
        val before=said(context,d,moment,plan,day)
        val touch=when {
            before==null || before.full -> Touch.NOTHING
            else -> place(d,moment)?.let {if(AdhkarProgressStore.say(context,it,day,moment?.prayer)==0) Touch.COMPLETE else Touch.COUNTED} ?: run {
                prefs(context).edit().putString("tally","$day|${before.count+1}|${before.target}|${d.text}").apply()
                TasbeehStore.addOne(context,day)
                // As in the tasbeeh itself: only a full round is written among the day's records, and only of what Najwa has a text for.
                if(before.count+1<before.target) Touch.COUNTED else {if(WorshipSettingsStore.read(context).enabled)WorshipRecorder.onDhikrRound(context,d,before.target,day);Touch.COMPLETE}
            }
        }
        when(touch) {
            Touch.COUNTED -> hold(context,d.text,now.plusSeconds(WAIT))
            Touch.COMPLETE -> hold(context,d.text,now.plusSeconds(REST))
            // Said in full: the next touch goes on to another, and this one begins again when it returns.
            Touch.NOTHING -> {if(prefs(context).getString("tally","").orEmpty().endsWith("|"+d.text))prefs(context).edit().remove("tally").apply();next(context,p,now)}
        }
        return touch
    }
}
