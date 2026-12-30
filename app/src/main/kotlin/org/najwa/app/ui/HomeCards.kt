package org.najwa.app.ui

import android.content.Context
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.layout.layout
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import org.najwa.app.R
import org.najwa.core.*
import java.time.Duration
import java.time.Instant
import java.time.LocalDate

/** What home knows beyond the day's times. Everything has a quiet default, so a preview needs none of it. */
class HomeNow(
    /** The countdown said everywhere in the app; null: worked out from the day's times alone. */
    val countdown: WidgetPrayer?=null,
    val days: List<PrayerDay> = emptyList(),
    val log: PrayerLog=PrayerLog(),
    /** From Fajr to Fajr: after midnight, last night's day. */
    val worshipDay: LocalDate?=null,
    val travel: Travel?=null,
    val phoneZone: String="",
    val silence: SilenceState=SilenceState(),
    /** The automatic silence was due at the last adhan and the phone was not silenced. */
    val silenceMissed: Boolean=false,
    /** The page of silence asks for something of the phone first. */
    val silenceReady: Boolean=true,
    val alarmsAllowed: Boolean=true,
    val discover: List<NewFeature> = emptyList(),
    /** It is time to pray: the question of the day waits, and asks nothing. */
    val praying: Boolean=false,
    val quizDay: LocalDate?=null,
    val onSave: ((Preferences)->Unit)?=null,
    val onChooseCity: (City)->Unit={},
    val onEndExcuse: ()->Unit={},
    val onStatusOn: (LocalDate,Prayer,PrayerStatus?)->Unit={_,_,_->},
    val onDoor: (Door)->Unit={},
    val onDiscoverClosed: ()->Unit={},
    val onAlarmAccess: ()->Unit={},
    val notice: (String)->Unit={},
)

/** A card that says one thing and offers one way to deal with it. */
@Composable fun NeedCard(glyph: String,text: String,color: Color,detail: String?=null,action: String?=null,onAction: (()->Unit)?=null,onOpen: (()->Unit)?=null) {
    val c=LocalPalette.current
    val shape=RoundedCornerShape(22.dp)
    Row(Modifier.fillMaxWidth().padding(bottom=12.dp).clip(shape).background(c.surface).background(color.copy(alpha=if(c.dark) .14f else .09f)).border(1.dp,color.copy(alpha=.30f),shape)
        .then(if(onOpen!=null) Modifier.clickable(role=Role.Button,onClick=onOpen) else Modifier).padding(horizontal=14.dp,vertical=12.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        Glyph(glyph,color,Modifier.size(21.dp))
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
            Text(text,color=c.text,fontSize=14.sp,lineHeight=20.sp,fontWeight=FontWeight.Bold)
            if(detail!=null)Text(detail,color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
        }
        if(action!=null && onAction!=null)Pill(action,onAction) else if(onOpen!=null)Glyph("chevron",c.secondary,Modifier.size(16.dp))
    }
}
/** A small button beside a line of text. */
@Composable fun Pill(text: String,onClick: ()->Unit,modifier: Modifier=Modifier,filled: Boolean=false,glyph: String?=null) {
    val c=LocalPalette.current
    Row(modifier.heightIn(min=48.dp).clip(CircleShape).clickable(role=Role.Button,onClick=onClick).padding(vertical=5.dp).background(if(filled) c.accent.light else c.selected,CircleShape).padding(horizontal=16.dp,vertical=8.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp,Alignment.CenterHorizontally)) {
        val ink=if(filled) Color.White else c.mint
        if(glyph!=null)Glyph(glyph,ink,Modifier.size(16.dp))
        Text(text,color=ink,fontSize=13.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
    }
}

/** Cards that come only when something needs the person, and leave with it. */
@Composable fun HomeNeeds(p: Preferences,now: Instant,x: HomeNow,today: PrayerDay,alertsOff: Boolean,onAllow: ()->Unit,onSilence: ()->Unit,onCity: ()->Unit) {
    val c=LocalPalette.current
    x.travel?.let {TravelCard(it,p,x,onCity)}
    // Alerts are wanted but the phone does not allow them: said where it matters, with the way to fix it.
    if(alertsOff)NeedCard("belloff",stringResource(if(p.adhanNotifications) R.string.home_alerts_off else R.string.status_needs_reminders_23),c.coral,action=stringResource(R.string.settings_fix),onAction=onAllow)
    if(today.issue==DayIssue.POLAR_ESTIMATE)NeedCard("sunset",stringResource(R.string.polar_note_23),c.amber)
    PlayerCard(p,x)
    if(p.adhanMuted(now))NeedCard("belloff",stringResource(R.string.adhan_muted_23,localizedUiTime(Instant.ofEpochSecond(p.adhanMutedUntil),p)),c.amber,
        action=stringResource(R.string.adhan_unmute_23),onAction=x.onSave?.let {save->{save(p.copy(adhanMutedUntil=0))}})
    // An excuse left open keeps the log at rest: seen here, and ended with a tap.
    val since=x.log.excusedSince
    if(p.prayerLog && since!=null)NeedCard("leaf",stringResource(R.string.excuse_title),c.mint,detail=stringResource(R.string.excuse_since,localizedUiDate(since)),
        action=stringResource(R.string.excuse_end_23),onAction=x.onEndExcuse)
    if(x.silenceMissed)NeedCard("sleep",stringResource(R.string.silence_missed_23),c.amber,onOpen=onSilence)
}

/**
 * A message that arrives during the adhan cuts it, unless Najwa plays it itself. New installs begin so; whoever comes from an
 * older version is told once, and chooses.
 */
@Composable private fun PlayerCard(p: Preferences,x: HomeNow) {
    val context=LocalContext.current;val c=LocalPalette.current
    val met=remember {context.getSharedPreferences("discover",Context.MODE_PRIVATE)}
    var told by remember {mutableStateOf(met.getBoolean("player",false))}
    // Who has had it on knows of it.
    LaunchedEffect(p.enhancedAdhan) {if(p.enhancedAdhan && !told) {met.edit().putBoolean("player",true).apply();told=true}}
    if(told || p.enhancedAdhan || !p.adhanNotifications || x.onSave==null)return
    fun put() {met.edit().putBoolean("player",true).apply();told=true}
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=22) {
        Column(Modifier.padding(start=14.dp,end=6.dp,top=6.dp,bottom=12.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("speaker",c.mint,Modifier.size(20.dp))
                Text(stringResource(R.string.player_card_23),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=15.sp,lineHeight=21.sp,fontWeight=FontWeight.Bold)
                CloseMark {put()}
            }
            Text(stringResource(R.string.player_card_line_23),Modifier.padding(end=8.dp),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
            Pill(stringResource(R.string.player_card_on_23),{put();x.onSave.invoke(p.copy(enhancedAdhan=true))},Modifier.padding(top=2.dp),filled=true)
        }
    }
}

/** The phone is in another time zone than the chosen city, or back home. */
@Composable private fun TravelCard(kind: Travel,p: Preferences,x: HomeNow,onCity: ()->Unit) {
    val c=LocalPalette.current
    val home=p.homeCity
    val away=kind==Travel.AWAY
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=26) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("plane",c.stage(Stage.PRAYER),Modifier.size(22.dp))
                Text(if(away) stringResource(R.string.travel_title) else stringResource(R.string.travel_home_title,home?.name.orEmpty()),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                CloseMark {x.onSave?.invoke(p.copy(travelSeen=x.phoneZone,homeCity=if(away) p.homeCity else null))}
            }
            Text(if(away) stringResource(R.string.travel_text,p.city.shown(),x.phoneZone) else stringResource(R.string.travel_home_text),color=c.text,fontSize=14.sp,lineHeight=22.sp)
            if(away)Text(stringResource(R.string.travel_rukhsa),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            // A city already known in this zone (the second city, or one of the last four): one tap.
            val known=if(away) (listOfNotNull(p.secondCity)+p.recentCities).filter {it.zone==x.phoneZone && it!=p.city}.distinctBy {it.name}.take(2) else listOfNotNull(home)
            known.forEach {city->Action(city.shown(),Modifier.fillMaxWidth(),true) {x.onChooseCity(city)}}
            if(away)Action(stringResource(R.string.second_city_choose),Modifier.fillMaxWidth(),known.isEmpty(),onCity)
        }
    }
}
@Composable fun CloseMark(onClick: ()->Unit) {
    val c=LocalPalette.current;val label=stringResource(R.string.close)
    IconButton(onClick,Modifier.semantics {contentDescription=label}) {Glyph("close",c.secondary,Modifier.size(17.dp))}
}

// MARK: What Najwa gained lately

/** Met once: a small card on home for whoever has not found it, then only "What's new". */
enum class NewFeature(val key: String,val title: Int,val text: Int,val glyph: String,val color: Long,val door: Door) {
    LEARN("learn",R.string.tab_learn,R.string.new_learn_text,"learn",0xFFC8892F,Door.Page(Screen.LEARN)),
    QUIZ("quiz",R.string.tab_quiz,R.string.new_quiz_text,"trophy",0xFF126D53,Door.Page(Screen.QUIZ)),
    STUDIO("studio",R.string.studio_title,R.string.new_studio_text_23,"lockscreen",0xFF4F7FB8,Door.Page(Screen.STUDIO)),
    DHIKR("dhikr",R.string.dhikr_title,R.string.new_dhikr_text_23,"layers",0xFF7C6BD6,Door.Page(Screen.DHIKR_PLAN))
}
object Discover {
    private const val WEEK=7*86_400L
    private fun store(context: Context)=context.getSharedPreferences("discover",Context.MODE_PRIVATE)
    /** Its page was opened, from here or from anywhere. */
    fun meet(context: Context,f: NewFeature) {
        val met=store(context).getStringSet("met",emptySet()).orEmpty()
        if(f.key !in met)store(context).edit().putStringSet("met",met+f.key).apply()
    }
    fun close(context: Context)=store(context).edit().putBoolean("closed",true).apply()
    fun offered(context: Context,now: Instant) {if(store(context).getLong("since",0)==0L)store(context).edit().putLong("since",now.epochSecond).apply()}
    /** Someone new to Najwa has enough to meet on the first day. */
    fun later(context: Context,now: Instant=Instant.now()) {if(store(context).getLong("since",0)==0L)store(context).edit().putLong("since",now.epochSecond+86_400).apply()}
    /** What to offer: nothing once put away, or a week after it was first seen. */
    fun left(context: Context,p: Preferences,now: Instant): List<NewFeature> {
        val s=store(context);val since=s.getLong("since",0)
        if(s.getBoolean("closed",false) || p.simpleMode || since!=0L && now.epochSecond !in since..since+WEEK) return emptyList()
        val met=s.getStringSet("met",emptySet()).orEmpty()
        return NewFeature.entries.filter {it.key !in met && !(it==NewFeature.STUDIO && p.lockDesigns.isNotEmpty()) && !(it==NewFeature.DHIKR && p.dhikr!=DhikrPlan())}
    }
}
@Composable fun DiscoverCard(left: List<NewFeature>,onOpen: (Door)->Unit,onClose: ()->Unit) {
    if(left.isEmpty())return
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth().padding(top=14.dp),radius=26) {
        Column(Modifier.padding(start=16.dp,end=8.dp,top=6.dp,bottom=14.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Glyph("sparkle",c.amber,Modifier.size(19.dp))
                Text(stringResource(R.string.new_title),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                CloseMark(onClose)
            }
            val rows=LocalDensity.current.fontScale>1.4f
            val tile: @Composable (NewFeature,Modifier)->Unit={f,m->
                val hint=stringResource(f.text)
                val inside: @Composable ()->Unit={
                    ColorBadge(f.glyph,Color(f.color),42)
                    Text(stringResource(f.title),color=c.text,fontSize=13.sp,lineHeight=18.sp,fontWeight=FontWeight.Bold,textAlign=if(rows) TextAlign.Start else TextAlign.Center)
                }
                val touch=m.clip(RoundedCornerShape(18.dp)).clickable(role=Role.Button,onClickLabel=hint) {onOpen(f.door)}.padding(6.dp)
                if(rows)Row(touch.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {inside()}
                else Column(touch,horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(8.dp)) {inside()}
            }
            if(rows)Column {left.take(3).forEach {tile(it,Modifier)}}
            else Row(Modifier.fillMaxWidth().padding(end=8.dp),horizontalArrangement=Arrangement.spacedBy(6.dp)) {left.take(3).forEach {tile(it,Modifier.weight(1f))}}
        }
    }
}

// MARK: The card of the next prayer

/** What the running prayer is called: Friday's noon is Jumu'ah. */
@Composable fun nowTitle(f: WidgetPrayer,p: Preferences)=stringResource(if(p.isJumuah(PrayerEvent(f.prayer,f.moment))) R.string.stage_jumuah_23 else R.string.widget_prayer_now)

@Composable fun HeroCard(focus: WidgetPrayer?,p: Preferences,now: Instant,x: HomeNow,mosqueName: String?,problem: String?,capable: Boolean,onSilence: ()->Unit,onTimer: ()->Unit) {
    val c=LocalPalette.current
    val stage=focus?.stage(now) ?: Stage.ADHAN
    val ink=c.stage(stage)
    val shape=RoundedCornerShape(32.dp)
    val waiting=focus?.phase==CountdownPhase.IQAMA
    Box(Modifier.fillMaxWidth().shadow(if(c.dark) 0.dp else 12.dp,shape,ambientColor=c.accent.light.copy(alpha=.35f),spotColor=c.accent.light.copy(alpha=.35f)).clip(shape).heroSurface(c,stage)
        .border(1.dp,Brush.linearGradient(listOf(ink.copy(alpha=.50f),ink.copy(alpha=.10f),ink.copy(alpha=.28f))),shape)) {
        // As on the iPhone: three quarters as high as it is wide, the count its largest thing, and nothing loose between its lines.
        Column(Modifier.fillMaxWidth().padding(horizontal=20.dp).padding(top=16.dp,bottom=10.dp)) {
            if(focus!=null) {
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(7.dp).background(ink,CircleShape))
                    Text(when(focus.phase) {CountdownPhase.IQAMA->stringResource(R.string.label_iqama_23);CountdownPhase.PRAYER->nowTitle(focus,p);else->stringResource(R.string.en_home_next_prayer)},Modifier.snug(18.sp),color=ink,fontSize=13.sp,lineHeight=18.sp,style=tight())
                }
                FitText(localizedPrayerName(focus.prayer,focus.moment,p),Modifier.padding(top=2.dp).semantics {heading()}.snug(44.sp),color=c.cardText,size=34f,bold=true,style=tight().copy(lineHeight=43.sp))
                // While waiting for the iqama, the mosque it belongs to.
                Text((when(focus.phase) {
                    CountdownPhase.IQAMA->stringResource(R.string.label_iqama_23)+" "+localizedUiTime(focus.time,p)
                    CountdownPhase.PRAYER->stringResource(R.string.label_until_23,localizedUiTime(focus.time,p))
                    else->localizedUiTime(focus.time,p)
                })+" · "+(mosqueName?.takeIf {waiting} ?: p.city.shown()),Modifier.snug(19.sp),color=c.cardDetail,fontSize=13.sp,lineHeight=18.sp,style=tight().copy(fontFeatureSettings="tnum"))
                Spacer(Modifier.height(4.dp))
                Countdown(focus.time,now,ink,true)
                Text(stringResource(when(focus.phase) {CountdownPhase.IQAMA->R.string.system_to_iqama;CountdownPhase.PRAYER->R.string.widget_prayer_ends;else->R.string.system_to_adhan}),
                    Modifier.padding(top=2.dp).snug(17.sp),color=c.cardDetail,fontSize=12.sp,lineHeight=17.sp,style=tight())
                if(focus.start!=null)PassedBar(focus,now,ink)
            } else Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("sunset",ink,Modifier.size(22.dp));Text(problem.orEmpty(),color=c.cardText,fontSize=15.sp,lineHeight=24.sp)
            }
            Box(Modifier.padding(top=16.dp,bottom=6.dp).fillMaxWidth().height(1.dp).background(ink.copy(alpha=.16f)))
            val timer=p.timerAdhan || p.liveIqama
            val (quiet,on)=silenceLine(p,now,x,capable)
            val links: @Composable (Modifier)->Unit={m->
                HeroLink("timer",stringResource(R.string.timer_title)+if(timer) "" else " · "+stringResource(R.string.settings_off),timer,ink,m,onTimer)
                HeroLink("moon",quiet,on,ink,m,onSilence)
            }
            if(LocalDensity.current.fontScale>1.25f)Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {links(Modifier.fillMaxWidth())}
            else Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {links(Modifier.weight(1f))}
        }
    }
}
/** The next prayer in one line, for a home that keeps its first place to something else: its name, its hour, and what is left. */
@Composable fun HeroLine(focus: WidgetPrayer,p: Preferences,now: Instant,onTimer: ()->Unit) {
    val c=LocalPalette.current;val ink=c.stage(focus.stage(now));val shape=RoundedCornerShape(24.dp)
    Column(Modifier.fillMaxWidth().clip(shape).heroSurface(c,focus.stage(now)).border(1.dp,ink.copy(alpha=.28f),shape).clickable(role=Role.Button,onClick=onTimer).padding(horizontal=16.dp,vertical=12.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                FitText(localizedPrayerName(focus.prayer,focus.moment,p),Modifier.semantics {heading()},color=c.cardText,size=20f,bold=true,style=tight())
                Text(stringResource(when(focus.phase) {CountdownPhase.IQAMA->R.string.system_to_iqama;CountdownPhase.PRAYER->R.string.widget_prayer_ends;else->R.string.system_to_adhan})+" · "+localizedUiTime(focus.time,p),
                    color=c.cardDetail,fontSize=12.sp,lineHeight=18.sp,style=tight())
            }
            Countdown(focus.time,now,ink)
        }
        if(focus.start!=null)PassedBar(focus,now,ink)
    }
}
/** One line in a box of just this height, its words in the middle. The phone's own Arabic digits and letters widen a line past what it asks for; words that take a second line keep the room they need. */
internal fun Modifier.snug(line: androidx.compose.ui.unit.TextUnit)=layout {m,room->
    val placed=m.measure(room);val h=line.roundToPx();val one=placed.height<h*1.9f
    layout(placed.width,if(one) h else placed.height) {placed.place(0,if(one) (h-placed.height)/2 else 0)}
}
/** The Arabic face carries much air over and under its letters: a line that says its own height is given just that. */
@Composable internal fun tight()=LocalTextStyle.current.copy(platformStyle=androidx.compose.ui.text.PlatformTextStyle(includeFontPadding=false),
    lineHeightStyle=androidx.compose.ui.text.style.LineHeightStyle(androidx.compose.ui.text.style.LineHeightStyle.Alignment.Center,androidx.compose.ui.text.style.LineHeightStyle.Trim.None))
@Composable private fun PassedBar(focus: WidgetPrayer,now: Instant,ink: Color)=StageBar(eachSecond(now) {(focus.passed(it)*400).toInt()/400f},ink,Modifier.padding(top=10.dp),track=ink.copy(alpha=.22f),wave=true)
/** The silence in a word, as it honestly stands, and whether it is on. */
@Composable fun silenceLine(p: Preferences,now: Instant,x: HomeNow,capable: Boolean): Pair<String,Boolean> {
    val until=x.silence.until?.takeIf {it>now}
    return when {
        until!=null -> stringResource(R.string.silent_until_23,localizedUiTime(until,p)) to true
        p.autoSilent && p.silencePaused(now) -> stringResource(R.string.silence_paused_until_23,localizedUiDate(Instant.ofEpochSecond(p.silencePausedUntil).atZone(p.city.zoneId).toLocalDate())) to false
        p.autoSilent && x.silence.rests -> stringResource(R.string.excuse_day) to false
        p.autoSilent && capable -> stringResource(R.string.silence_auto_on_23) to true
        p.autoSilent -> stringResource(R.string.en_home_silent_needs_setup) to false
        else -> stringResource(R.string.en_home_silent_off) to false
    }
}
@Composable private fun HeroLink(glyph: String,text: String,on: Boolean,ink: Color,modifier: Modifier,onClick: ()->Unit) {
    val c=LocalPalette.current
    // The finger has its 48, the eye a slimmer pill inside them.
    Row(modifier.heightIn(min=48.dp).clip(CircleShape).clickable(role=Role.Button,onClick=onClick).padding(vertical=5.dp).clip(CircleShape).background(if(c.dark) Color.White.copy(alpha=.07f) else Color.White.copy(alpha=.55f)).border(1.dp,ink.copy(alpha=.14f),CircleShape)
        .heightIn(min=38.dp).padding(horizontal=12.dp,vertical=4.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp,Alignment.CenterHorizontally)) {
        Glyph(glyph,if(on) ink else c.cardDetail,Modifier.size(17.dp))
        FitText(text,Modifier.weight(1f,false),color=if(on) c.cardText else c.cardDetail,size=12.5f,bold=on,least=.8f,align=TextAlign.Center)
    }
}

// MARK: The day's times

/** Held, a prayer offers its own switches, without a trip to Settings. */
@Composable fun PrayerMenu(open: Boolean,e: PrayerEvent,p: Preferences,now: Instant,x: HomeNow,onHow: (()->Unit)?,onClose: ()->Unit) {
    val save=x.onSave ?: return
    val q=e.prayer
    val alert=p.adhanNotifications && q in p.adhanPrayers
    val quiet=p.autoSilent && q in p.enabled
    val rings=p.alarmAdhan && q in p.alarmPrayers
    var sounds by remember {mutableStateOf(false)}
    val wider=stringResource(R.string.row_alarm_all_23)
    val names=dailyPrayers.associateWith {localizedPrayerName(it)}
    val c=LocalPalette.current
    fun done(next: Preferences) {onClose();save(next)}
    val item: @Composable (Int,String,()->Unit)->Unit={text,glyph,go->
        DropdownMenuItem({Text(stringResource(text),color=c.text,fontSize=14.sp)},go,leadingIcon={Glyph(glyph,c.mint,Modifier.size(19.dp))})
    }
    DropdownMenu(open,{onClose()},containerColor=c.surface,shape=RoundedCornerShape(20.dp)) {
        if(onHow!=null)item(R.string.next_prayer_ways,"check") {onClose();onHow()}
        // With every alert off, turning this one on brings back this one alone.
        item(if(alert) R.string.row_adhan_stop_23 else R.string.row_adhan_start_23,if(alert) "belloff" else "bell") {
            done(if(alert) p.copy(adhanPrayers=p.adhanPrayers-q) else if(p.adhanNotifications) p.copy(adhanPrayers=p.adhanPrayers+q) else p.copy(adhanPrayers=setOf(q),adhanNotifications=true))
        }
        item(R.string.row_sound_23,"speaker") {onClose();sounds=true}
        item(if(rings) R.string.row_alarm_stop_23 else R.string.row_alarm_start_23,"alarm") {
            if(rings) (p.alarmPrayers-q).let {left->done(if(left.isEmpty()) p.copy(alarmAdhan=false,alarmIqama=false,alarmPrayers=setOf(Prayer.FAJR)) else p.copy(alarmPrayers=left))}
            else if(!x.alarmsAllowed) {onClose();x.onAlarmAccess()}
            else {
                val list=if(p.alarmAdhan || p.alarmIqama) p.alarmPrayers+q else setOf(q)
                // One list serves both alarms: the prayers that had only the iqama's now ring at the adhan too, and that is said.
                if(!p.alarmAdhan && p.alarmIqama && list.size>1)x.notice(wider.format(dailyPrayers.filter {it in list}.joinToString(" · ") {names.getValue(it)}))
                done(p.copy(alarmAdhan=true,alarmPrayers=list))
            }
        }
        if(!p.adhanMuted(now)) {
            item(R.string.adhan_mute_next_23,"belloff") {done(p.mutingNext(x.days.flatMap {it.events},now))}
            item(R.string.adhan_mute_day_23,"belloff") {done(p.copy(adhanMutedUntil=now.epochSecond+86_400))}
        }
        item(if(quiet) R.string.row_silence_stop_23 else R.string.row_silence_start_23,if(quiet) "close" else "moon") {
            when {
                quiet -> done(p.copy(enabled=p.enabled-q))
                !x.silenceReady -> {onClose();x.onDoor(Door.Page(Screen.SILENCE))}
                // The first prayer chosen here turns the silence on for it alone.
                else -> done(p.copy(autoSilent=true,enabled=if(p.autoSilent) p.enabled+q else setOf(q)))
            }
        }
    }
    if(sounds)PrayerSoundDialog(q,{sounds=false})
}

@OptIn(ExperimentalFoundationApi::class)
@Composable fun TimesCard(day: PrayerDay,p: Preferences,now: Instant,focus: WidgetPrayer?,x: HomeNow,statuses: Map<Prayer,PrayerStatus>,logged: Set<Prayer>,log: Boolean,onToggle: (Prayer)->Unit,onHow: (Prayer)->Unit) {
    val c=LocalPalette.current
    val large=p.largeDisplay || p.simpleMode
    val roomy=LocalDensity.current.fontScale>1.4f
    val ink=c.stage(focus?.stage(now) ?: Stage.ADHAN)
    Panel(Modifier.fillMaxWidth(),radius=26) {
        Column(Modifier.padding(vertical=5.dp)) {
            day.events.forEachIndexed {i,e->
                val q=e.prayer
                val running=focus!=null && focus.prayer==q && (if(focus.phase==CountdownPhase.ADHAN) Duration.between(focus.time,e.time).abs().seconds<60 else e.time<=now && Duration.between(focus.moment,e.time).abs().seconds<60)
                val passed=e.time<=now && !running
                val tone=if(running) ink else if(passed) c.secondary else c.text
                var menu by remember {mutableStateOf(false)}
                val options=stringResource(R.string.row_options,localizedPrayerName(q,e.time,p))
                Box {
                    Row(Modifier.fillMaxWidth().padding(horizontal=5.dp).clip(RoundedCornerShape(20.dp)).background(if(running) ink.copy(alpha=.10f) else Color.Transparent)
                        // Touching the line records the prayer once its time has come; holding it opens its choices.
                        .then(if(!q.isPrayer) Modifier else Modifier.combinedClickable(onClick={if(log && e.time<=now) onToggle(q) else menu=true},onLongClickLabel=options,onLongClick={menu=true}))
                        .padding(start=11.dp,end=if(log) 5.dp else 11.dp,top=8.dp,bottom=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        SoftBadge(prayerGlyph(q),if(running) ink else if(passed) c.secondary else c.mint)
                        val clock: @Composable ()->Unit={Text(localizedUiTime(e.time,p),color=tone,fontSize=if(large) 20.sp else 16.sp,fontWeight=FontWeight.Bold,maxLines=1,softWrap=false,style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))}
                        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                            Text(localizedPrayerName(q,e.time,p),color=tone,fontSize=if(large) 19.sp else 16.sp,fontWeight=if(running) FontWeight.Bold else FontWeight.Normal)
                            // At the largest sizes the time stands under the name, whole, instead of squeezing beside it.
                            if(roomy) {
                                clock()
                                if(running)Text(when(focus!!.phase) {CountdownPhase.IQAMA->stringResource(R.string.en_home_iqama_soon);CountdownPhase.PRAYER->nowTitle(focus,p);else->stringResource(R.string.en_home_next)},color=ink,fontSize=11.sp)
                            }
                            // Jumu'ah has no iqama of its own; a fixed clock time shows as it is.
                            if(p.showIqamaCountdown && q.isPrayer && !p.isJumuah(e))Text(stringResource(R.string.en_home_iqama_row,localizedUiTime(p.iqamaAt(e),p)),color=c.secondary,fontSize=12.sp)
                        }
                        // Its alert was turned off or muted: said beside its time.
                        val off=q.isPrayer && p.adhanNotifications && q !in p.adhanPrayers
                        val muted=q.isPrayer && !off && p.adhanNotifications && e.time>now && p.adhanMuted(e.time)
                        if(off || muted) {
                            val said=if(off) stringResource(R.string.row_adhan_off_23) else stringResource(R.string.adhan_muted_23,localizedUiTime(Instant.ofEpochSecond(p.adhanMutedUntil),p))
                            Glyph("belloff",c.secondary,Modifier.size(15.dp).semantics {contentDescription=said})
                        }
                        if(!roomy)Column(horizontalAlignment=Alignment.End,verticalArrangement=Arrangement.spacedBy(2.dp)) {
                            clock()
                            if(running)Text(when(focus!!.phase) {CountdownPhase.IQAMA->stringResource(R.string.en_home_iqama_soon);CountdownPhase.PRAYER->nowTitle(focus,p);else->stringResource(R.string.en_home_next)},color=ink,fontSize=11.sp)
                        }
                        if(log && q.isPrayer && e.time<=now)PrayedMark(q,q in logged,statuses[q],{onToggle(q)},localizedPrayerName(q,e.time,p)) {onHow(q)}
                        // The mark keeps its place before its time, so the hours stay in one column.
                        else if(log)Spacer(Modifier.size(44.dp))
                    }
                    PrayerMenu(menu,e,p,now,x,if(log && e.time<=now) {{onHow(q)}} else null) {menu=false}
                }
                if(i<day.events.lastIndex)Box(Modifier.padding(horizontal=16.dp)) {SettingsDivider()}
            }
        }
    }
}
fun prayerGlyph(p: Prayer)=when(p) {Prayer.FAJR->"dawn";Prayer.SUNRISE->"sunrise";Prayer.DHUHR->"sun";Prayer.ASR->"afternoon";Prayer.MAGHRIB->"sunset";Prayer.ISHA->"night"}

/** The round mark of a prayer: empty, or how it was prayed. A tap records it; holding offers how. */
@OptIn(ExperimentalFoundationApi::class)
@Composable fun PrayedMark(prayer: Prayer,done: Boolean,status: PrayerStatus?,onTap: ()->Unit,name: String=localizedPrayerName(prayer),onHold: ()->Unit) {
    val c=LocalPalette.current
    val label=stringResource(R.string.log_mark,name)
    val how=stringResource(R.string.log_how,name)
    val shown=status ?: if(done) PrayerStatus.ON_TIME else null
    val state=stringResource(statusText(shown))
    val fill=shown?.let {c.status(it)}
    Box(Modifier.size(44.dp).clip(CircleShape).combinedClickable(role=Role.Checkbox,onLongClickLabel=how,onLongClick=onHold,onClick=onTap)
        .semantics {contentDescription=label;stateDescription=state;selected=done},contentAlignment=Alignment.Center) {
        Box(Modifier.size(30.dp).background(if(fill==null || shown==PrayerStatus.MISSED) Color.Transparent else fill,CircleShape).border(1.8.dp,fill ?: c.border,CircleShape),contentAlignment=Alignment.Center) {
            if(shown!=null)Glyph(shown.glyph,if(shown==PrayerStatus.MISSED) fill!! else STATUS_INK,Modifier.size(16.dp))
        }
    }
}

/** The five quick tools under the countdown: whole rows in simple mode and with large text. */
@Composable fun ToolsGrid(simple: Boolean,onTool: (Screen)->Unit) {
    val c=LocalPalette.current
    val tools=listOf(Triple(Screen.QIBLA,stringResource(R.string.qibla_title),""),Triple(Screen.PRAYER_LOG,stringResource(R.string.log_title),"list"),
        Triple(Screen.TASBEEH,stringResource(R.string.tasbeeh_title),"tap"),Triple(Screen.TIMETABLE,stringResource(R.string.timetable_title),"timetable"),Triple(Screen.ZAKAT,stringResource(R.string.z22_title),"coins"))
    val sign: @Composable (Screen,String,Int)->Unit={screen,glyph,size->if(screen==Screen.QIBLA)QiblaGlyph(c.mint,Modifier.size(size.dp)) else Glyph(glyph,c.mint,Modifier.size(size.dp))}
    if(simple || LocalDensity.current.fontScale>1.4f)Column(verticalArrangement=Arrangement.spacedBy(10.dp)) {
        tools.forEach {(screen,title,glyph)->
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(22.dp)).clickable(role=Role.Button) {onTool(screen)}.padding(horizontal=14.dp,vertical=11.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(46.dp).background(c.mint.copy(alpha=.13f),RoundedCornerShape(16.dp)),contentAlignment=Alignment.Center) {sign(screen,glyph,24)}
                Text(title,Modifier.weight(1f),color=c.text,fontSize=19.sp,fontWeight=FontWeight.Bold)
                Glyph("chevron",c.secondary,Modifier.size(16.dp))
            }
        }
    } else Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(2.dp)) {
        tools.forEach {(screen,title,glyph)->
            Column(Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).clickable(role=Role.Button) {onTool(screen)}.padding(top=4.dp,bottom=6.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Box(Modifier.size(62.dp).background(c.surface,Petals).border(1.dp,c.border,Petals),contentAlignment=Alignment.Center) {sign(screen,glyph,23)}
                // One size for the five of them; a long name takes a second line rather than smaller letters.
                Text(title,color=c.text,fontSize=11.5.sp,lineHeight=15.sp,textAlign=TextAlign.Center,maxLines=2)
            }
        }
    }
}
