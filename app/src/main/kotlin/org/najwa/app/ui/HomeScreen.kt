package org.najwa.app.ui

import android.icu.text.MeasureFormat
import android.icu.util.Measure
import android.icu.util.MeasureUnit
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.*
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.elsewhere
import org.najwa.core.*
import java.time.Instant
import java.time.Duration
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role

@Composable fun HomeScreen(p: Preferences,now: Instant,day: PrayerDay,t: Timeline?,capable: Boolean,onCity: ()->Unit,onSilence: ()->Unit,activeUntil: Instant?=null,onQibla: ()->Unit={},
    tomorrow: PrayerDay?=null,logged: Set<Prayer> = emptySet(),onTogglePrayed: ((Prayer)->Unit)?=null,onTool: (Screen)->Unit={},mosqueName: String?=null,onAdhkar: (Int)->Unit={},onKahf: (Int)->Unit={},
    statuses: Map<Prayer,PrayerStatus> = emptyMap(),onStatus: ((Prayer,PrayerStatus?)->Unit)?=null,alertsOff: Boolean=false,onAllow: ()->Unit={},onLogged: ()->Unit={},onCustomize: (()->Unit)?=null,
    more: HomeNow=HomeNow(),ways: DhikrWays?=null) {
    val x=if(activeUntil!=null && more.silence.until==null) HomeNow(more.countdown,more.days,more.log,more.worshipDay,silence=more.silence.copy(until=activeUntil),onSave=more.onSave) else more
    val c=LocalPalette.current
    val context=LocalContext.current
    val roomy=LocalDensity.current.fontScale>1.4f
    val focus=x.countdown ?: t?.let {prayerCountdown(listOf(it.previous,it.next),now,p,includePrayer=true) {e->onTogglePrayed!=null && e.prayer in logged && e.time.atZone(p.city.zoneId).toLocalDate()==day.date}}
    var calendar by remember {mutableStateOf(false)}
    if(calendar)PrayerCalendarDialog(p,now) {calendar=false}
    HomeHeader(p,day.date,roomy,onCity,onCustomize)
    HomeNeeds(p,now,x,day,alertsOff,onAllow,onSilence,onCity)
    val simple=p.simpleMode
    // After midnight, while last night's Isha is still to come or lasting, its own day stays in view, to be recorded.
    val evening=x.worshipDay?.takeIf {it<day.date}
    val night=evening?.takeIf {focus?.prayer==Prayer.ISHA}?.let {d->x.days.firstOrNull {it.date==d}}
    val shownDay=night ?: day
    val nightStatus=if(night!=null) dailyPrayers.mapNotNull {q->x.log.status(night.date,q)?.let {q to it}}.toMap() else statuses
    val nightLogged=if(night!=null) x.log.days[night.date].orEmpty() else logged
    var marking by remember {mutableStateOf<Prayer?>(null)}
    fun record(q: Prayer,s: PrayerStatus?) {if(night!=null) x.onStatusOn(night.date,q,s) else onStatus?.invoke(q,s)}
    marking?.let {q->StatusDialog(q,nightStatus[q],{marking=null},shownDay.events.firstOrNull {it.prayer==q}?.let {localizedPrayerName(q,it.time,p)} ?: localizedPrayerName(q)) {marking=null;record(q,it)}}
    val minute=now.epochSecond/60
    val worship=remember(minute) {org.najwa.app.platform.WorshipSettingsStore.read(context)}
    val step=worship.enabled && worship.summary && !simple && HomeBlock.DAY !in p.homeHidden && onTogglePrayed!=null
    val next: @Composable ()->Unit={
        val problem=stringResource(org.najwa.app.platform.dayIssueResource(day.issue))
        // A day whose times cannot be worked out says so, however the card is wanted; the simple home is made of the whole card.
        when(if(simple || focus==null) HeroStyle.FULL else p.homeHero) {
            HeroStyle.FULL->HeroCard(focus,p,now,x,mosqueName,problem,capable,onSilence) {onTool(Screen.TIMER)}
            HeroStyle.SHORT->focus?.let {HeroLine(it,p,now) {onTool(Screen.TIMER)}}
            HeroStyle.HIDDEN->{}
        }
        // What fits this moment, where the eye already is.
        if(step && focus!=null)Box(Modifier.padding(top=12.dp)) {NextStepCard(onAdhkar,onTool,minute+x.log.hashCode()+logged.hashCode()) {onLogged()}}
        DiscoverCard(x.discover,x.onDoor,x.onDiscoverClosed)
    }
    val block: @Composable (HomeBlock)->Unit={part->when(part) {
        HomeBlock.TOOLS -> {Spacer(Modifier.height(8.dp));ToolsGrid(simple) {if(it==Screen.QIBLA)onQibla() else onTool(it)}}
        HomeBlock.MANASIK -> ManasikCard {onTool(Screen.MANASIK)}
        // The question of the day, and the lesson left open.
        HomeBlock.QUIZ -> x.quizDay?.let {QuizHomeCard(it,x.praying,x.onDoor)}
        HomeBlock.RAMADAN -> RamadanCard(p,now,day,tomorrow)
        HomeBlock.KAHF -> KahfCard(remember(minute) {org.najwa.app.platform.WorshipDay.today(context,now)},onKahf)
        // Worship companion: one optional card summarising today's confirmed records (off restores the 1.6 home).
        HomeBlock.DAY -> if(worship.enabled && worship.summary) {
            Spacer(Modifier.height(16.dp))
            DaySummaryCard(worship,(minute+logged.hashCode()).toInt(),onPrayers={onTool(Screen.PRAYER_LOG)},onQuran={onTool(Screen.QURAN)},onAdhkar=onAdhkar,onMushaf={onTool(Screen.MUSHAF)},onLogged=onLogged,
                stepShown=step && focus!=null,excused=p.prayerLog && x.worshipDay?.let(x.log::excusedNow)==true,onHasanat={onTool(Screen.HASANAT)},onMemo={x.onDoor(Door.Memo)})
        }
        HomeBlock.TIMES -> {
            Row(Modifier.fillMaxWidth().padding(top=12.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.en_home_today_times),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=19.sp,fontWeight=FontWeight.Bold)
                TextButton(onClick={calendar=true}) {Text(stringResource(R.string.en_home_upcoming_days),color=c.mint,fontSize=13.sp)}
            }
            // A day whose times cannot be worked out says why.
            if(shownDay.events.isEmpty())NeedCard("sunset",stringResource(org.najwa.app.platform.dayIssueResource(shownDay.issue)),c.amber)
            else TimesCard(shownDay,p,now,focus,x,nightStatus,nightLogged,onTogglePrayed!=null,onToggle={q->
                if(night!=null) x.onStatusOn(night.date,q,if(q in nightLogged) null else PrayerStatus.ON_TIME) else onTogglePrayed?.invoke(q)}) {marking=it}
            // Its time over but the night not: last night's Isha can still be recorded from here.
            if(night==null && evening!=null && p.prayerLog && x.log.status(evening,Prayer.ISHA)==null && !x.log.excusedNow(evening)) {
                Spacer(Modifier.height(10.dp))
                NeedCard("night",stringResource(R.string.home_last_isha_23),c.mint,action=stringResource(R.string.action_prayed),onAction={x.onStatusOn(evening,Prayer.ISHA,PrayerStatus.ON_TIME)})
            }
        }
        HomeBlock.EXTRAS -> if(p.showExtraTimes)extraTimes(day,tomorrow)?.let {extra->
            Panel(Modifier.fillMaxWidth().padding(top=12.dp),radius=26) {
                Column(Modifier.padding(horizontal=16.dp,vertical=8.dp)) {
                    listOf(Triple(R.string.extra_duha,extra.duha,"sun"),Triple(R.string.extra_midnight,extra.midnight,"night"),Triple(R.string.extra_last_third,extra.lastThird,"sparkle")).forEach {(label,time,glyph)->
                        Row(Modifier.fillMaxWidth().padding(vertical=9.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                            Glyph(glyph,c.mint,Modifier.size(19.dp))
                            Text(stringResource(label),Modifier.weight(1f),color=c.secondary,fontSize=14.sp)
                            Text(localizedUiTime(time,p),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold,style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))
                        }
                    }
                }
            }
        }
        HomeBlock.SECOND -> SecondCityCard(p,now)
        HomeBlock.DUA -> if(p.dailyDua)DuaOfDay(now.atZone(p.city.zoneId).toLocalDate(),ways)
        HomeBlock.RAWATIB -> if(p.prayerLog && x.worshipDay?.let(x.log::excusedNow)!=true)RawatibHomeCard(p,minute+logged.hashCode()) {onTool(Screen.RAWATIB)}
    }}
    // Simple mode keeps to the times and the tools; otherwise what the person chose to show.
    val shown=if(simple) listOf(HomeBlock.TIMES,HomeBlock.TOOLS) else p.homeBlocks.filter {it !in p.homeHidden}
    val side=setOf(HomeBlock.TIMES,HomeBlock.EXTRAS,HomeBlock.SECOND)
    if(!simple && LocalConfiguration.current.screenWidthDp>=900) {
        // The prayer and its times on one side, the rest of the day on the other.
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(20.dp)) {
            Column(Modifier.weight(1f)) {next();shown.filter {it in side}.forEach {block(it)}}
            Column(Modifier.weight(1f)) {shown.filter {it !in side}.forEach {block(it)}}
        }
    } else {
        next()
        shown.forEachIndexed {i,part->Part(i>0) {block(part)}}
    }
    // Simple mode hides the rest: it says so, with the way to it.
    if(simple)Text(stringResource(R.string.q19_home_simple_note),Modifier.padding(top=14.dp),color=c.secondary,fontSize=12.sp,lineHeight=19.sp)
    Text(listOfNotNull(p.city.shown(),localizedMethodName(p.method),mosqueName?.let {stringResource(R.string.home_mosque,it)}).joinToString(" · "),
        color=c.secondary,fontSize=12.sp,lineHeight=19.sp,textAlign=androidx.compose.ui.text.style.TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(top=18.dp,bottom=8.dp))
}

@Composable private fun HomeHeader(p: Preferences,date: java.time.LocalDate,roomy: Boolean,onCity: ()->Unit,onCustomize: (()->Unit)?) {
    val c=LocalPalette.current
    val companion=org.najwa.app.platform.WorshipSettingsStore.read(LocalContext.current).enabled
    Spacer(Modifier.height(8.dp))
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        val shape=RoundedCornerShape(16.dp)
        Box(Modifier.size(46.dp).background(c.selected,shape).border(1.dp,c.border,shape),contentAlignment=Alignment.Center) {Mark(Modifier.size(32.dp))}
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.en_app_name),fontSize=26.sp,lineHeight=33.sp,fontWeight=FontWeight.Bold,color=c.text,style=tight(),modifier=Modifier.semantics {heading()})
            Text(stringResource(if(companion) R.string.brand_line else R.string.en_home_tagline),fontSize=12.sp,lineHeight=17.sp,color=c.secondary,style=tight())
        }
        // Arrange home, right from home.
        if(onCustomize!=null) {
            val label=stringResource(R.string.q19_home_customize)
            Surface(onClick=onCustomize,color=c.surface,shape=CircleShape,border=BorderStroke(1.dp,c.border),modifier=Modifier.size(48.dp).semantics {contentDescription=label}) {
                Box(contentAlignment=Alignment.Center) {Glyph("layers",c.mint,Modifier.size(19.dp))}
            }
        }
    }
    val dates: @Composable (Modifier)->Unit={m->Column(m,verticalArrangement=Arrangement.spacedBy(1.dp)) {
        Text(localizedUiHijriDate(date,p.hijriOffset),color=c.mint,fontSize=13.sp,lineHeight=19.sp,fontWeight=FontWeight.Bold,style=tight())
        Text(localizedUiDate(date),color=c.secondary,fontSize=12.sp,lineHeight=17.sp,style=tight())
    }}
    val city: @Composable (Modifier)->Unit={m->
        Surface(onClick=onCity,color=c.surface,shape=CircleShape,border=BorderStroke(1.dp,c.border),modifier=m) {
            // The city is read at a glance: its whole name, up to a limit.
            Row(Modifier.heightIn(min=48.dp).padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
                Glyph("pin",c.mint,Modifier.size(17.dp))
                FitText(p.city.shown(),Modifier.weight(1f,false),size=14f)
                Glyph("down",c.secondary,Modifier.size(12.dp))
            }
        }
    }
    if(roomy)Column(Modifier.fillMaxWidth().padding(vertical=16.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {dates(Modifier);city(Modifier)}
    else Row(Modifier.fillMaxWidth().padding(vertical=10.dp),horizontalArrangement=Arrangement.spacedBy(10.dp),verticalAlignment=Alignment.CenterVertically) {dates(Modifier.weight(1f));city(Modifier.widthIn(max=210.dp))}
}

/** On Friday as the worship day counts it, Surah Al-Kahf: opens at the first page not read yet, and gives thanks once all twelve are read. */
@Composable private fun KahfCard(day: java.time.LocalDate,onKahf: (Int)->Unit) {
    if(day.dayOfWeek!=java.time.DayOfWeek.FRIDAY)return
    val c=LocalPalette.current
    val context=LocalContext.current
    val pages=org.najwa.app.platform.KAHF_PAGE..org.najwa.app.platform.KAHF_LAST_PAGE
    val done=remember(day) {org.najwa.app.platform.QuranStore.readToday(context).filter {it in pages}}
    val read=done.size==pages.count()
    val resume=pages.firstOrNull {it !in done} ?: pages.first
    Spacer(Modifier.height(12.dp))
    Surface(onClick={onKahf(resume)},color=c.surface,shape=RoundedCornerShape(20.dp),border=BorderStroke(1.dp,if(read)c.green else c.border)) {
        Row(Modifier.fillMaxWidth().padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(40.dp).background(c.selected,RoundedCornerShape(14.dp)),contentAlignment=Alignment.Center) {Glyph(if(read)"check" else "mushaf",c.mint,Modifier.size(20.dp))}
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.kahf_card_title),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                Text(if(read) stringResource(R.string.kahf_card_done) else if(done.isEmpty()) stringResource(R.string.kahf_card_text)
                    else stringResource(R.string.day_of_five,digits(done.size),digits(pages.count()))+" · "+stringResource(R.string.mushaf_resume,digits(resume)),color=c.secondary,fontSize=12.sp)
            }
            Glyph("chevron",modifier=Modifier.size(16.dp))
        }
    }
}

/** During Ramadan: time left to iftar (by day) or to the end of suhoor (by night). */
@Composable private fun RamadanCard(p: Preferences,now: Instant,day: PrayerDay,tomorrow: PrayerDay?) {
    if(!p.ramadanMode || !day.complete)return
    val c=LocalPalette.current
    fun at(d: PrayerDay?,prayer: Prayer)=d?.events?.firstOrNull {it.prayer==prayer}?.time
    val fajr=at(day,Prayer.FAJR) ?: return
    val maghrib=at(day,Prayer.MAGHRIB) ?: return
    val (label,target)=when {
        isRamadan(day.date,p) && now>=fajr && now<maghrib -> R.string.ramadan_iftar to maghrib
        now<fajr && isRamadan(day.date,p) -> R.string.ramadan_suhoor to fajr
        now>=maghrib && tomorrow!=null && isRamadan(tomorrow.date,p) -> R.string.ramadan_suhoor to (at(tomorrow,Prayer.FAJR) ?: return)
        else -> return
    }
    Spacer(Modifier.height(12.dp))
    Panel(Modifier.fillMaxWidth(),radius=22,selected=true) {
        Row(Modifier.fillMaxWidth().padding(16.dp),verticalAlignment=Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.ramadan_kareem),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(label,localizedUiTime(target,p)),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                // The night now running, or the one of this evening.
                val night=if(now<fajr) day.date else day.date.plusDays(1)
                if(isRamadan(night,p) && (hijriDay(night,p) ?: 0)>=21)Text(stringResource(R.string.last_ten_line_23),color=c.goldInk,fontSize=12.sp,fontWeight=FontWeight.Bold)
            }
            RamadanCount(target,now)
        }
    }
}

@Composable private fun RamadanCount(target: Instant,now: Instant)=Text(Counts.digits(Counts.lastArabic,countdown(eachSecond(now) {Duration.between(it,target).seconds.coerceAtLeast(0)})),
    color=LocalPalette.current.mint,fontSize=24.sp,fontWeight=FontWeight.Bold,style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))

/** A second city (family abroad, Makkah…): its local time and next prayer. */
@Composable private fun SecondCityCard(p: Preferences,now: Instant) {
    val city=p.secondCity ?: return
    val c=LocalPalette.current
    val other=remember(city,p.method,p.city.countryCode,p.hanafi,p.highLatitude,p.polarEstimate,now.epochSecond/60) {p.elsewhere(city)}
    val next=remember(other,now.epochSecond/60) {timeline(PrayerCalculator().around(now,other).flatMap {it.events},now)?.next}
    // Same localized clock as the rest of the app ("2:10 ص", not "AM 2:10"), in the other city's zone.
    val clock=localizedUiTime(now.truncatedTo(java.time.temporal.ChronoUnit.MINUTES),other)
    Spacer(Modifier.height(12.dp))
    Panel(Modifier.fillMaxWidth(),radius=20) {
        Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(city.shown(),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                next?.let {Text(stringResource(R.string.second_city_next,localizedPrayerName(it.prayer,it.time,other),localizedUiTime(it.time,other)),color=c.secondary,fontSize=12.sp)}
            }
            Text(clock,color=c.mint,fontSize=18.sp,fontWeight=FontWeight.Bold)
        }
    }
}

/** The time left until [until], second by second, drawn again by itself alone. */
@Composable fun Countdown(until: Instant,now: Instant,color: Color,hero: Boolean=false)=CountdownDisplay(eachSecond(now) {Duration.between(it,until).seconds.coerceAtLeast(0)},color,hero)
@Composable fun CountdownDisplay(seconds: Long,color: Color,hero: Boolean=false) {
    val c=LocalPalette.current
    val fields=listOf(seconds/3600,(seconds%3600)/60,seconds%60)
    val labels=listOf(stringResource(R.string.en_home_hours),stringResource(R.string.en_home_minutes),stringResource(R.string.en_home_seconds))
    val big=LocalDensity.current.fontScale>1.25f
    val locale=LocalConfiguration.current.locales[0]
    val format=remember(locale) {MeasureFormat.getInstance(locale,MeasureFormat.FormatWidth.WIDE)}
    val remaining=remember(seconds,format) {
        val units=listOf(MeasureUnit.HOUR,MeasureUnit.MINUTE,MeasureUnit.SECOND)
        val measures=fields.mapIndexedNotNull {index,value->
            if(value>0 || seconds==0L && index==2)Measure(value,units[index]) else null
        }
        Counts.digits(Counts.lastArabic,format.formatMeasures(*measures.toTypedArray()))
    }
    val spoken=stringResource(R.string.en_home_countdown_spoken,remaining)
    val timerDigits=LocalTextStyle.current.copy(fontFeatureSettings="tnum",letterSpacing=0.sp)
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        if(hero) {
            val digits=Counts.digits(Counts.lastArabic,fields.joinToString(":") {it.toString().padStart(2,'0')})
            val fontScale=LocalDensity.current.fontScale
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val size=minOf(56f,maxWidth.value/(digits.length*.62f)/fontScale).sp
                Text(digits,Modifier.fillMaxWidth().clearAndSetSemantics {contentDescription=spoken}.snug(size*1.14f),
                    color=color,fontFamily=FontFamily.SansSerif,fontWeight=FontWeight.Bold,fontSize=size,
                    lineHeight=size*1.1f,textAlign=androidx.compose.ui.text.style.TextAlign.Center,
                    style=tight().copy(fontFeatureSettings="tnum",letterSpacing=0.sp),maxLines=1,softWrap=false)
            }
        } else Row(Modifier.fillMaxWidth().clearAndSetSemantics {contentDescription=spoken},
            horizontalArrangement=Arrangement.spacedBy(8.dp),
            verticalAlignment=Alignment.CenterVertically) {
            fields.forEachIndexed {i,value->
                Column(Modifier.weight(1f).background(c.bg.copy(alpha=.5f),RoundedCornerShape(16.dp)).padding(vertical=10.dp),
                    horizontalAlignment=Alignment.CenterHorizontally) {
                    Text(Counts.digits(Counts.lastArabic,value.toString().padStart(2,'0')),color=color,fontWeight=FontWeight.Bold,
                        fontSize=if(big)25.sp else 32.sp,lineHeight=38.sp,style=timerDigits,maxLines=1)
                    Text(labels[i],color=c.secondary,fontSize=11.sp)
                }
            }
        }
    }
}

/** One short dua a day (Quranic or prophetic): shared, put in the changing adhkar, or on the lock screen. */
@Composable private fun DuaOfDay(date: java.time.LocalDate,ways: DhikrWays?) {
    val c=LocalPalette.current
    val context=androidx.compose.ui.platform.LocalContext.current
    val dua=Adhkar.duaOfDay(date)
    val title=stringResource(R.string.dua_title)
    val a=accent("amber")
    Spacer(Modifier.height(14.dp))
    val share={
            val text="${dua.text}\n(${dua.source})"
            runCatching {context.startActivity(android.content.Intent.createChooser(android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain")
                .putExtra(android.content.Intent.EXTRA_TEXT,text),title))}
        }
    Surface(shape=RoundedCornerShape(26.dp),color=c.surface,border=BorderStroke(1.dp,c.border),modifier=Modifier.fillMaxWidth()) {
        // Its two buttons bring the finger's own room with them: no more is added round that line.
        Column(Modifier.padding(start=18.dp,end=8.dp,top=6.dp,bottom=16.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Glyph("sparkle",a.ink,Modifier.size(18.dp))
                Text(title,Modifier.weight(1f),color=a.ink,fontSize=13.sp,fontWeight=FontWeight.Bold)
                ways?.let {DhikrMore(dua,it)}
                RoundButton(stringResource(R.string.share_text),{share()},plain=true) {Glyph("share",c.secondary,Modifier.size(18.dp))}
            }
            DhikrWords(dua.text,remember {org.najwa.app.platform.AdhkarLook.read(context).font},19f,Modifier.fillMaxWidth().padding(end=10.dp))
            Text(dua.source,Modifier.padding(end=10.dp),color=c.secondary,fontSize=12.sp)
        }
    }
}

/** A part of home as the customiser names and draws it. */
private fun homeLabel(b: HomeBlock)=when(b) {
    HomeBlock.TOOLS -> R.string.q19_home_tools
    HomeBlock.MANASIK -> R.string.man_title
    HomeBlock.RAMADAN -> R.string.q19_home_ramadan
    HomeBlock.KAHF -> R.string.q19_home_kahf
    HomeBlock.DAY -> R.string.q19_home_day
    HomeBlock.TIMES -> R.string.en_home_today_times
    HomeBlock.EXTRAS -> R.string.q19_home_extras
    HomeBlock.SECOND -> R.string.q19_home_second
    HomeBlock.DUA -> R.string.dua_title
    HomeBlock.RAWATIB -> R.string.r20_title
    HomeBlock.QUIZ -> R.string.quiz_title
}
private fun homeGlyph(b: HomeBlock)=when(b) {
    HomeBlock.TOOLS -> "widget";HomeBlock.MANASIK -> "mosque";HomeBlock.RAMADAN -> "moon";HomeBlock.KAHF -> "mushaf";HomeBlock.DAY -> "check"
    HomeBlock.TIMES -> "clock";HomeBlock.EXTRAS -> "sparkle";HomeBlock.SECOND -> "globe";HomeBlock.DUA -> "star";HomeBlock.RAWATIB -> "home";HomeBlock.QUIZ -> "trophy"
}

/**
 * Arrange home: every part with a switch and two arrows to move it. Parts with a setting of their own (the day
 * card, the extra times, the dua) follow that setting, so the same switch shows in both places. Saved at once.
 */
/** What the home shows and in what order: the same rows in the home's own sheet and in the settings. */
@Composable fun HomeLayoutRows(p: Preferences,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var worship by remember {mutableStateOf(org.najwa.app.platform.WorshipSettingsStore.read(context))}
    fun shown(b: HomeBlock)=when(b) {
        HomeBlock.DAY -> worship.enabled && worship.summary && b !in p.homeHidden
        HomeBlock.EXTRAS -> p.showExtraTimes && b !in p.homeHidden
        HomeBlock.DUA -> p.dailyDua && b !in p.homeHidden
        else -> b !in p.homeHidden
    }
    fun show(b: HomeBlock,on: Boolean) {
        if(b==HomeBlock.DAY && on && !(worship.enabled && worship.summary)) {
            worship=worship.copy(enabled=true,summary=true);org.najwa.app.platform.WorshipSettingsStore.write(context,worship)
        }
        var next=p.copy(homeHidden=if(on) p.homeHidden-b else p.homeHidden+b)
        if(on && b==HomeBlock.EXTRAS)next=next.copy(showExtraTimes=true)
        if(on && b==HomeBlock.DUA)next=next.copy(dailyDua=true)
        onSave(next)
    }
    fun move(b: HomeBlock,by: Int) {
        val order=p.homeBlocks.toMutableList();val i=order.indexOf(b);val j=i+by
        if(j !in order.indices)return
        order.removeAt(i);order.add(j,b);onSave(p.copy(homeOrder=order))
    }
    if(p.simpleMode)NoteRow(stringResource(R.string.q19_home_simple_note))
    else Column(Modifier.fillMaxWidth().padding(bottom=6.dp).clip(RoundedCornerShape(16.dp)).background(c.surface).padding(horizontal=12.dp,vertical=12.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Glyph("mosque",c.mint,Modifier.size(19.dp));Text(stringResource(R.string.hero_style_23),color=c.text,fontSize=15.sp)
        }
        Segments(HeroStyle.entries,p.homeHero,{stringResource(when(it) {HeroStyle.FULL->R.string.hero_full_23;HeroStyle.SHORT->R.string.hero_short_23;HeroStyle.HIDDEN->R.string.hero_hidden_23})}) {onSave(p.copy(homeHero=it))}
        if(p.homeHero==HeroStyle.HIDDEN)Text(stringResource(R.string.hero_hidden_note_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
    }
    val order=p.homeBlocks
    order.forEachIndexed {i,b->
        val on=shown(b);val name=stringResource(homeLabel(b))
        // Turned on, yet nothing to show until something else is set: said here, instead of an empty place on the home.
        val waits=if(!on)null else when {
            b==HomeBlock.SECOND && p.secondCity==null->R.string.home_wait_second_23
            b==HomeBlock.RAMADAN && !p.ramadanMode->R.string.home_wait_ramadan_23
            b==HomeBlock.RAWATIB && !p.prayerLog->R.string.home_wait_log_23
            b==HomeBlock.DAY->R.string.home_day_with_now_23
            else->null
        }
        Row(Modifier.fillMaxWidth().padding(vertical=3.dp).clip(RoundedCornerShape(16.dp)).background(c.surface).padding(start=12.dp,end=4.dp).heightIn(min=56.dp),
            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
            Glyph(homeGlyph(b),if(on) c.mint else c.secondary,Modifier.size(19.dp))
            Column(Modifier.weight(1f).padding(vertical=6.dp)) {
                Text(name,color=if(on) c.text else c.secondary,fontSize=15.sp)
                waits?.let {Text(stringResource(it),color=if(it==R.string.home_day_with_now_23) c.secondary else c.amber,fontSize=12.sp,lineHeight=17.sp)}
            }
            val up=stringResource(R.string.q19_move_up,name);val down=stringResource(R.string.q19_move_down,name)
            IconButton(onClick={move(b,-1)},enabled=i>0,modifier=Modifier.semantics {contentDescription=up}) {Glyph("up",if(i>0) c.mint else c.border,Modifier.size(18.dp))}
            IconButton(onClick={move(b,1)},enabled=i<order.lastIndex,modifier=Modifier.semantics {contentDescription=down}) {Glyph("down",if(i<order.lastIndex) c.mint else c.border,Modifier.size(18.dp))}
            Switch(on,{show(b,it)},colors=silenceSwitchColors(),modifier=Modifier.semantics {contentDescription=name})
        }
    }
    TextButton(onClick={
        onSave(p.copy(homeOrder=freshHomeOrder,homeHidden=emptySet(),homeHero=HeroStyle.FULL,dailyDua=true))
        worship=worship.copy(enabled=true,summary=true);org.najwa.app.platform.WorshipSettingsStore.write(context,worship)
    }) {Text(stringResource(R.string.q19_home_reset),color=c.amber)}
}
@Composable fun HomeLayoutScreen(p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    FormPage(stringResource(R.string.home_layout_23),stringResource(R.string.q19_home_customize_help),stringResource(R.string.settings_back),onBack) {HomeLayoutRows(p,onSave)}
}
@Composable fun HomeCustomizeDialog(p: Preferences,onSave: (Preferences)->Unit,onDismiss: ()->Unit) {
    val c=LocalPalette.current
    androidx.compose.ui.window.Dialog(onDismissRequest=onDismiss) {
        Surface(shape=RoundedCornerShape(28.dp),color=c.bg,modifier=Modifier.fillMaxWidth().heightIn(max=640.dp)) {
            Column(Modifier.padding(vertical=18.dp)) {
                Text(stringResource(R.string.q19_home_customize),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(horizontal=20.dp).semantics {heading()})
                Text(stringResource(R.string.q19_home_customize_help),color=c.secondary,fontSize=12.sp,lineHeight=18.sp,modifier=Modifier.padding(horizontal=20.dp,vertical=6.dp))
                Column(Modifier.weight(1f,false).verticalScroll(rememberScrollState()).padding(horizontal=12.dp)) {HomeLayoutRows(p,onSave)}
                TextButton(onClick=onDismiss,modifier=Modifier.align(Alignment.End).padding(horizontal=12.dp)) {Text(stringResource(R.string.mushaf_done),color=c.mint,fontWeight=FontWeight.Bold)}
            }
        }
    }
}
