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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.compose.ui.res.stringResource
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import java.time.Duration
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role

@Composable fun HomeScreen(p: Preferences,now: Instant,day: PrayerDay,t: Timeline?,capable: Boolean,onCity: ()->Unit,onSilence: ()->Unit,activeUntil: Instant?=null,onQibla: ()->Unit={},
    tomorrow: PrayerDay?=null,logged: Set<Prayer> = emptySet(),onTogglePrayed: ((Prayer)->Unit)?=null,onTool: (Screen)->Unit={},mosqueName: String?=null,onAdhkar: (Int)->Unit={},onKahf: (Int)->Unit={},
    statuses: Map<Prayer,PrayerStatus> = emptyMap(),onStatus: ((Prayer,PrayerStatus?)->Unit)?=null,alertsOff: Boolean=false,onAllow: ()->Unit={},onLogged: ()->Unit={},onCustomize: (()->Unit)?=null) {
    val c=LocalPalette.current
    val largeText=LocalDensity.current.fontScale>1.4f
    val focus=t?.let {prayerCountdown(listOf(it.previous,it.next),now,p)}
    val iqama=focus?.phase==CountdownPhase.IQAMA
    val accent=if(iqama)c.amber else c.mint
    val start=focus?.start
    // The bar fills up as the prayer approaches (elapsed share of the wait), from the reading side: right to left in Arabic.
    val elapsedProgress=if(focus!=null && start!=null && start<focus.time) {
        (1-Duration.between(now,focus.time).toMillis().toDouble()/Duration.between(start,focus.time).toMillis())
            .toFloat().coerceIn(0f,1f)
    } else null
    var calendar by remember {mutableStateOf(false)}
    if(calendar)PrayerCalendarDialog(p,now) {calendar=false}
    Spacer(Modifier.height(20.dp))
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        val markShape=RoundedCornerShape(15.dp)
        Box(Modifier.size(44.dp).background(c.selected,markShape).border(1.dp,c.border,markShape),
            contentAlignment=Alignment.Center) {Mark(Modifier.size(32.dp))}
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
            Text(stringResource(R.string.en_app_name),fontSize=26.sp,lineHeight=33.sp,fontWeight=FontWeight.Bold,color=c.text,
                modifier=Modifier.semantics {heading()})
            if(!largeText)Text(stringResource(if(org.najwa.app.platform.WorshipSettingsStore.read(androidx.compose.ui.platform.LocalContext.current).enabled) R.string.brand_line else R.string.en_home_tagline),fontSize=11.sp,lineHeight=17.sp,color=c.secondary)
        }
        // Arrange home, right from home.
        if(onCustomize!=null) {
            val label=stringResource(R.string.q19_home_customize)
            Surface(onClick=onCustomize,color=c.surface,shape=CircleShape,border=BorderStroke(1.dp,c.border),modifier=Modifier.size(48.dp).semantics {contentDescription=label}) {
                Box(contentAlignment=Alignment.Center) {Glyph("widget",c.mint,Modifier.size(19.dp))}
            }
        }
        Surface(onClick=onCity,color=c.surface,shape=RoundedCornerShape(24.dp),border=BorderStroke(1.dp,c.border)) {
            Row(Modifier.widthIn(max=if(largeText)110.dp else 160.dp).heightIn(min=48.dp).padding(horizontal=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                Glyph("pin",c.mint,Modifier.size(16.dp))
                Text(p.city.name,Modifier.weight(1f,false),maxLines=1,overflow=TextOverflow.Ellipsis,color=c.text,fontSize=13.sp)
                Glyph("down",modifier=Modifier.size(12.dp))
            }
        }
    }
    if(largeText)Column(Modifier.fillMaxWidth().padding(top=20.dp,bottom=13.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
        Text(localizedUiHijriDate(day.date,p.hijriOffset),color=c.mint,fontSize=12.sp,lineHeight=18.sp,fontWeight=FontWeight.Bold)
        Text(localizedUiDate(day.date),color=c.secondary,fontSize=11.sp,lineHeight=18.sp)
    } else Row(Modifier.fillMaxWidth().padding(top=20.dp,bottom=13.dp),horizontalArrangement=Arrangement.spacedBy(12.dp),verticalAlignment=Alignment.CenterVertically) {
        Text(localizedUiHijriDate(day.date,p.hijriOffset),Modifier.weight(1f),color=c.mint,fontSize=12.sp,lineHeight=18.sp,fontWeight=FontWeight.Bold)
        Text(localizedUiDate(day.date),color=c.secondary,fontSize=11.sp,lineHeight=18.sp)
    }
    // Alerts are wanted but the phone does not allow them: said where it matters, with the way to fix it.
    if(alertsOff)Surface(onClick=onAllow,color=accent("coral").tint,shape=RoundedCornerShape(18.dp),modifier=Modifier.fillMaxWidth().padding(bottom=12.dp)) {
        Row(Modifier.padding(horizontal=14.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Glyph("bell",accent("coral").ink,Modifier.size(20.dp))
            Text(stringResource(R.string.home_alerts_off),Modifier.weight(1f),color=c.text,fontSize=13.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.settings_fix),color=accent("coral").ink,fontSize=13.sp,fontWeight=FontWeight.Bold)
        }
    }
    val simple=p.simpleMode
    val large=p.largeDisplay || simple
    var marking by remember {mutableStateOf<Prayer?>(null)}
    marking?.let {prayer->StatusDialog(prayer,statuses[prayer],{marking=null}) {marking=null;onStatus?.invoke(prayer,it)}}
    val next: @Composable ()->Unit={
    val heroShape=RoundedCornerShape(28.dp)
    // The hero card follows the theme: deep green at night, a soft daylight card in light mode.
    val light=!c.dark
    val heroAccent=when {
        light && iqama -> Color(0xFF9A6418)
        light -> Color(0xFF0F7A55)
        iqama -> Color(0xFFF0C787)
        else -> Color(0xFFA5E8C4)
    }
    val heroStart=when {
        light && iqama -> Color(0xFFF8EBD3)
        light -> Color(0xFFDDF2E6)
        iqama -> Color(0xFF3A2E22)
        else -> Color(0xFF184B3C)
    }
    val heroText=if(light)Color(0xFF10302A) else Color(0xFFF6F4EC)
    val heroDetail=if(light)Color(0xFF3F6157) else Color(0xFFC4D9CE)
    val heroTrack=if(light)Color(0xFFC9E0D4) else Color(0xFF416157)
    val heroStops=if(light)listOf(heroStart,Color(0xFFEFF8F3),Color(0xFFFBFDFC)) else listOf(heroStart,Color(0xFF0E2D26),Color(0xFF081C19))
    val rtl=LocalLayoutDirection.current==LayoutDirection.Rtl
    Box(Modifier.fillMaxWidth().shadow(if(light)8.dp else 0.dp,heroShape).clip(heroShape)
        .background(Brush.linearGradient(heroStops))
        .border(1.dp,heroAccent.copy(alpha=.28f),heroShape)) {
        Canvas(Modifier.matchParentSize()) {
            val edge=if(rtl)size.width*.35f else size.width*.65f
            val center=Offset(edge,0f)
            val radius=maxOf(size.width*.65f,size.height*.72f)
            drawCircle(heroAccent.copy(alpha=.035f),radius+84.dp.toPx(),center)
            drawCircle(heroAccent.copy(alpha=.035f),radius+42.dp.toPx(),center)
            drawCircle(heroStart.copy(alpha=.24f),radius,center)
            drawCircle(heroAccent.copy(alpha=.11f),radius,center,
                style=androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx()))
            val glow=Offset(if(rtl)24.dp.toPx() else size.width-24.dp.toPx(),0f)
            drawCircle(Brush.radialGradient(listOf(heroAccent.copy(alpha=.18f),Color.Transparent),glow,64.dp.toPx()),
                64.dp.toPx(),glow)
        }
        Column(Modifier.fillMaxWidth().padding(horizontal=23.dp,vertical=20.dp)) {
            if(focus!=null) {
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(6.dp).background(heroAccent,RoundedCornerShape(50)))
                    Text(stringResource(if(iqama)R.string.en_home_until_iqama else R.string.en_home_next_prayer),
                        color=heroAccent,fontSize=12.sp,lineHeight=18.sp)
                }
                Text(localizedPrayerName(focus.prayer,if(iqama)focus.start ?: focus.time else focus.time,p),Modifier.padding(top=7.dp).semantics {heading()},
                    color=heroText,fontSize=34.sp,fontWeight=FontWeight.Bold,lineHeight=42.sp)
                // While waiting for the iqama, the mosque it belongs to.
                Text("${localizedUiTime(focus.time,p)} · ${mosqueName?.takeIf {iqama} ?: p.city.name}",color=heroDetail,
                    fontSize=12.sp,lineHeight=18.sp,maxLines=2,overflow=TextOverflow.Ellipsis,
                    style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))
                Spacer(Modifier.height(14.dp))
                CountdownDisplay(Duration.between(now,focus.time).seconds.coerceAtLeast(0),heroAccent,true)
                Spacer(Modifier.height(10.dp))
                Text(stringResource(if(iqama)R.string.system_to_iqama else R.string.system_to_adhan),
                    color=heroDetail,fontSize=11.sp,lineHeight=17.sp)
                if(elapsedProgress!=null) {
                    Canvas(Modifier.padding(top=10.dp).fillMaxWidth().height(3.dp)) {
                        val corner=CornerRadius(size.height/2f)
                        drawRoundRect(heroTrack,cornerRadius=corner)
                        val filled=size.width*elapsedProgress
                        if(filled>0f) {
                            val left=if(rtl)size.width-filled else 0f
                            // Brightest at the moving edge, which also carries a small dot.
                            val colors=if(rtl)listOf(heroAccent,heroAccent.copy(alpha=.6f))
                                else listOf(heroAccent.copy(alpha=.6f),heroAccent)
                            drawRoundRect(Brush.horizontalGradient(colors,left,left+filled),
                                Offset(left,0f),Size(filled,size.height),corner)
                            drawCircle(heroAccent,size.height*1.6f,Offset(if(rtl)left else filled,size.height/2))
                        }
                    }
                }
            } else {
                Text(stringResource(org.najwa.app.platform.dayIssueResource(day.issue)),color=heroAccent)
            }
            // Silence during prayer: its state in one line at the foot of the card (the settings page holds the rest).
            val active=activeUntil?.isAfter(now)==true
            val on=active || p.autoSilent && capable
            Box(Modifier.padding(top=16.dp).fillMaxWidth().height(1.dp).background(heroAccent.copy(alpha=.16f)))
            Row(Modifier.fillMaxWidth().padding(top=6.dp).clip(RoundedCornerShape(14.dp)).clickable(onClick=onSilence).padding(vertical=8.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("sound",if(on)heroAccent else heroDetail,Modifier.size(18.dp))
                Text(when {active->stringResource(R.string.en_home_ringer_return,localizedUiTime(activeUntil!!,p))
                        p.autoSilent && capable->stringResource(R.string.en_home_silent_ready)
                        p.autoSilent->stringResource(R.string.en_home_silent_needs_setup)
                        else->stringResource(R.string.en_home_silent_off)},
                    Modifier.weight(1f),color=if(on)heroText else heroDetail,fontSize=12.sp,fontWeight=if(on)FontWeight.Bold else FontWeight.Normal,maxLines=1,overflow=TextOverflow.Ellipsis)
                if(on)Box(Modifier.size(8.dp).background(heroAccent,RoundedCornerShape(50)))
                Glyph("chevron",heroDetail,Modifier.size(14.dp))
            }
        }
    }
    }
    // Then the parts of home, in the person's order; each part also keeps its own conditions.
    val context=LocalContext.current
    val minute=now.epochSecond/60
    val worship=remember(minute) {org.najwa.app.platform.WorshipSettingsStore.read(context)}
    val block: @Composable (HomeBlock)->Unit={part->when(part) {
        HomeBlock.TOOLS -> {Spacer(Modifier.height(14.dp));ToolsGrid(p) {if(it==Screen.QIBLA)onQibla() else onTool(it)}}
        HomeBlock.MANASIK -> if(Manasik.visible(p))ManasikCard {onTool(Screen.MANASIK)}
        HomeBlock.RAMADAN -> RamadanCard(p,now,day,tomorrow)
        HomeBlock.KAHF -> KahfCard(remember(minute) {org.najwa.app.platform.WorshipDay.today(context,now)},onKahf)
        // Worship companion: one optional card summarising today's confirmed records (off restores the 1.6 home).
        HomeBlock.DAY -> if(worship.enabled && worship.summary) {
            Spacer(Modifier.height(16.dp))
            DaySummaryCard(worship,(minute+logged.hashCode()).toInt(),onPrayers={onTool(Screen.PRAYER_LOG)},onQuran={onTool(Screen.QURAN)},onAdhkar=onAdhkar,onMushaf={onTool(Screen.MUSHAF)},onLogged=onLogged)
        }
        HomeBlock.TIMES -> {
    // Then the day's times, the tools, and the quieter extras.
    Row(Modifier.fillMaxWidth().padding(top=12.dp),verticalAlignment=Alignment.CenterVertically) {
        Text(stringResource(R.string.en_home_today_times),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
        TextButton(onClick={calendar=true}) {Text(stringResource(R.string.en_home_upcoming_days),fontSize=12.sp)}
    }
    Panel(Modifier.fillMaxWidth(),radius=21) {
        day.events.forEachIndexed {index,event->
            val highlighted=if(iqama)event.id==t?.previous?.id else event.id==t?.next?.id
            val passed=event.time<=now && !highlighted
            val color=if(highlighted)accent else if(passed)c.secondary else c.text
            Row(Modifier.fillMaxWidth().background(if(highlighted)accent.copy(alpha=.09f) else Color.Transparent)
                .padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,
                horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Box(Modifier.size(36.dp).background(if(highlighted)accent.copy(alpha=.14f) else c.bg,RoundedCornerShape(14.dp)),
                    contentAlignment=Alignment.Center) {
                    // A tick here would read as "prayed"; the prayed mark is the round button at the end of the row.
                    Glyph(when {event.prayer==Prayer.SUNRISE->"sunrise";highlighted->"dot";else->"clock"},color,Modifier.size(17.dp))
                }
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                    Text(localizedPrayerName(event.prayer,event.time,p),color=color,fontSize=if(large)19.sp else 15.sp,fontWeight=if(highlighted)FontWeight.Bold else FontWeight.Normal)
                    // Jumu'ah has no iqama of its own; a fixed clock time shows as it is.
                    if(p.showIqamaCountdown && event.prayer.isPrayer && !p.isJumuah(event))Text(stringResource(R.string.en_home_iqama_row,
                        localizedUiTime(p.iqamaAt(event),p)),color=c.secondary,fontSize=12.sp)
                }
                Column(horizontalAlignment=Alignment.End,verticalArrangement=Arrangement.spacedBy(2.dp)) {
                    Text(localizedUiTime(event.time,p),color=color,fontSize=if(large)20.sp else 16.sp,fontWeight=FontWeight.Bold,
                        style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))
                    if(highlighted)Text(if(iqama)stringResource(R.string.en_home_iqama_soon) else stringResource(R.string.en_home_next),
                        color=accent,fontSize=11.sp,fontWeight=FontWeight.Medium)
                }
                // Private prayer log: a tap marks a prayer whose time has come; holding offers how it was prayed.
                if(onTogglePrayed!=null && event.prayer.isPrayer && event.time<=now)
                    PrayedMark(event.prayer,event.prayer in logged,statuses[event.prayer],{onTogglePrayed(event.prayer)},if(onStatus!=null) {{marking=event.prayer}} else null)
                // The mark keeps its place before its time, so the hours stay in one column.
                else if(onTogglePrayed!=null)Spacer(Modifier.size(32.dp))
            }
            if(index<day.events.lastIndex)SettingsDivider()
        }
    }
        }
        HomeBlock.EXTRAS -> {
    if(p.showExtraTimes)extraTimes(day,tomorrow)?.let {extra->
        Panel(Modifier.fillMaxWidth().padding(top=10.dp),radius=21) {
            listOf(R.string.extra_duha to extra.duha,R.string.extra_midnight to extra.midnight,R.string.extra_last_third to extra.lastThird).forEachIndexed {i,(label,time)->
                if(i>0)SettingsDivider()
                Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=10.dp)) {
                    Text(stringResource(label),Modifier.weight(1f),color=c.secondary,fontSize=14.sp)
                    Text(localizedUiTime(time,p),color=c.text,fontSize=14.sp,style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))
                }
            }
        }
    }
        }
        HomeBlock.SECOND -> SecondCityCard(p,now)
        HomeBlock.DUA -> if(p.dailyDua)DuaOfDay(now.atZone(p.city.zoneId).toLocalDate())
        HomeBlock.RAWATIB -> if(p.prayerLog)RawatibHomeCard(p,minute+logged.hashCode()) {onTool(Screen.RAWATIB)}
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
        shown.forEach {block(it)}
    }
    // The way to arrange home, from home itself.
    if(onCustomize!=null)TextButton(onClick=onCustomize,modifier=Modifier.fillMaxWidth().padding(top=10.dp)) {
        Glyph("widget",c.mint,Modifier.size(17.dp));Spacer(Modifier.width(8.dp))
        Text(stringResource(R.string.q19_home_customize),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
    }
    Text(listOfNotNull("${p.city.name} · ${localizedMethodName(p.method)}",mosqueName?.let {stringResource(R.string.home_mosque,it)}).joinToString(" · "),
        color=c.secondary,fontSize=11.sp,modifier=Modifier.padding(top=12.dp,bottom=8.dp))
}

/** The round mark of a prayer: empty, or how it was prayed. */
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun PrayedMark(prayer: Prayer,done: Boolean,status: PrayerStatus?,onTap: ()->Unit,onHold: (()->Unit)?) {
    val c=LocalPalette.current
    val label=stringResource(R.string.log_mark,localizedPrayerName(prayer))
    val how=stringResource(R.string.log_how,localizedPrayerName(prayer))
    val (fill,glyph)=when {
        status==PrayerStatus.MISSED -> c.bg to "minus"
        !done -> c.bg to ""
        status==PrayerStatus.JAMAAH -> c.amber to "mosque"
        status==PrayerStatus.LATE -> accent("blue").ink to "check"
        else -> c.green to "check"
    }
    Box(Modifier.size(32.dp).clip(RoundedCornerShape(50)).background(fill).border(1.dp,if(done)fill else c.border,RoundedCornerShape(50))
        .combinedClickable(role=Role.Checkbox,onLongClickLabel=if(onHold!=null)how else null,onLongClick=onHold,onClick=onTap).semantics {contentDescription=label;selected=done},
        contentAlignment=Alignment.Center) {if(glyph.isNotEmpty())Glyph(glyph,if(glyph=="minus")accent("coral").ink else c.bg,Modifier.size(16.dp))}
}

/** Five quick tools in one row under the countdown: a round badge and a short name each. */
@Composable private fun ToolsGrid(p: Preferences,onTool: (Screen)->Unit) {
    val c=LocalPalette.current
    val tools=listOf(
        Triple(Screen.QIBLA,stringResource(R.string.qibla_title),""),
        Triple(Screen.PRAYER_LOG,stringResource(R.string.log_title),"check"),
        Triple(Screen.TASBEEH,stringResource(R.string.tasbeeh_title),"beads"),
        Triple(Screen.TIMETABLE,stringResource(R.string.timetable_title),"calendar"),
        Triple(Screen.ZAKAT,stringResource(R.string.z22_title),"coins"))
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        tools.forEach {(screen,title,glyph)->
            Column(Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).clickable(role=Role.Button) {onTool(screen)}.padding(vertical=6.dp),
                horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(7.dp)) {
                Box(Modifier.size(54.dp).background(c.surface,RoundedCornerShape(19.dp)).border(1.dp,c.border,RoundedCornerShape(19.dp)),
                    contentAlignment=Alignment.Center) {
                    if(screen==Screen.QIBLA)QiblaGlyph(c.mint,Modifier.size(22.dp)) else Glyph(glyph,c.mint,Modifier.size(22.dp))
                }
                Text(title,color=c.text,fontSize=12.sp,lineHeight=16.sp,maxLines=2,textAlign=androidx.compose.ui.text.style.TextAlign.Center,overflow=TextOverflow.Ellipsis)
            }
        }
    }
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
    val seconds=Duration.between(now,target).seconds.coerceAtLeast(0)
    Spacer(Modifier.height(12.dp))
    Panel(Modifier.fillMaxWidth(),radius=22,selected=true) {
        Row(Modifier.fillMaxWidth().padding(16.dp),verticalAlignment=Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.ramadan_kareem),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(label,localizedUiTime(target,p)),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
            }
            Text(countdown(seconds),color=c.mint,fontSize=24.sp,fontWeight=FontWeight.Bold,style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))
        }
    }
}

/** A second city (family abroad, Makkah…): its local time and next prayer. */
@Composable private fun SecondCityCard(p: Preferences,now: Instant) {
    val city=p.secondCity ?: return
    val c=LocalPalette.current
    val other=remember(city,p.method,p.hanafi,p.highLatitude,now.epochSecond/60) {p.copy(city=city,offsets=emptyMap(),activeMosque=null)}
    val next=remember(other,now.epochSecond/60) {timeline(PrayerCalculator().around(now,other).flatMap {it.events},now)?.next}
    // Same localized clock as the rest of the app ("2:10 ص", not "AM 2:10"), in the other city's zone.
    val clock=localizedUiTime(now.truncatedTo(java.time.temporal.ChronoUnit.MINUTES),other)
    Spacer(Modifier.height(12.dp))
    Panel(Modifier.fillMaxWidth(),radius=20) {
        Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(city.name,color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)
                next?.let {Text(stringResource(R.string.second_city_next,localizedPrayerName(it.prayer,it.time,other),localizedUiTime(it.time,other)),color=c.secondary,fontSize=12.sp)}
            }
            Text(clock,color=c.mint,fontSize=18.sp,fontWeight=FontWeight.Bold)
        }
    }
}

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
        format.formatMeasures(*measures.toTypedArray())
    }
    val spoken=stringResource(R.string.en_home_countdown_spoken,remaining)
    val timerDigits=LocalTextStyle.current.copy(fontFeatureSettings="tnum",letterSpacing=0.sp)
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        if(hero) {
            val digits=fields.joinToString(":") {it.toString().padStart(2,'0')}
            val fontScale=LocalDensity.current.fontScale
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val size=minOf(46f,maxWidth.value/(digits.length*.62f)/fontScale).sp
                Text(digits,Modifier.fillMaxWidth().clearAndSetSemantics {contentDescription=spoken},
                    color=color,fontFamily=FontFamily.SansSerif,fontWeight=FontWeight.Bold,fontSize=size,
                    lineHeight=size*1.16f,textAlign=androidx.compose.ui.text.style.TextAlign.Center,
                    style=timerDigits,maxLines=1,softWrap=false)
            }
        } else Row(Modifier.fillMaxWidth().clearAndSetSemantics {contentDescription=spoken},
            horizontalArrangement=Arrangement.spacedBy(8.dp),
            verticalAlignment=Alignment.CenterVertically) {
            fields.forEachIndexed {i,value->
                Column(Modifier.weight(1f).background(c.bg.copy(alpha=.5f),RoundedCornerShape(16.dp)).padding(vertical=10.dp),
                    horizontalAlignment=Alignment.CenterHorizontally) {
                    Text(value.toString().padStart(2,'0'),color=color,fontWeight=FontWeight.Bold,
                        fontSize=if(big)25.sp else 32.sp,lineHeight=38.sp,style=timerDigits,maxLines=1)
                    Text(labels[i],color=c.secondary,fontSize=11.sp)
                }
            }
        }
    }
}

/** One short dua a day (Quranic or prophetic); tap to share it. */
@Composable private fun DuaOfDay(date: java.time.LocalDate) {
    val c=LocalPalette.current
    val context=androidx.compose.ui.platform.LocalContext.current
    val dua=Adhkar.duaOfDay(date)
    val title=stringResource(R.string.dua_title)
    val a=accent("amber")
    Spacer(Modifier.height(14.dp))
    Surface(onClick={
            val text="${dua.text}\n(${dua.source})"
            runCatching {context.startActivity(android.content.Intent.createChooser(android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain")
                .putExtra(android.content.Intent.EXTRA_TEXT,text),title))}
        },shape=RoundedCornerShape(22.dp),color=c.surface,border=BorderStroke(1.dp,c.border),modifier=Modifier.fillMaxWidth()) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Glyph("sparkle",a.ink,Modifier.size(18.dp))
                Text(title,Modifier.weight(1f),color=a.ink,fontSize=13.sp,fontWeight=FontWeight.Bold)
                Glyph("share",c.secondary,Modifier.size(16.dp))
            }
            Text(dua.text,color=c.text,fontSize=18.sp,lineHeight=32.sp,
                style=LocalTextStyle.current.copy(textDirection=androidx.compose.ui.text.style.TextDirection.Rtl))
            Text(dua.source,color=c.secondary,fontSize=12.sp)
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
}
private fun homeGlyph(b: HomeBlock)=when(b) {
    HomeBlock.TOOLS -> "widget";HomeBlock.MANASIK -> "restore";HomeBlock.RAMADAN -> "moon";HomeBlock.KAHF -> "mushaf";HomeBlock.DAY -> "check"
    HomeBlock.TIMES -> "clock";HomeBlock.EXTRAS -> "sparkle";HomeBlock.SECOND -> "globe";HomeBlock.DUA -> "star";HomeBlock.RAWATIB -> "home"
}

/**
 * Arrange home: every part with a switch and two arrows to move it. Parts with a setting of their own (the day
 * card, the extra times, the dua) follow that setting, so the same switch shows in both places. Saved at once.
 */
@Composable fun HomeCustomizeDialog(p: Preferences,onSave: (Preferences)->Unit,onDismiss: ()->Unit) {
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
    androidx.compose.ui.window.Dialog(onDismissRequest=onDismiss) {
        Surface(shape=RoundedCornerShape(28.dp),color=c.bg,modifier=Modifier.fillMaxWidth().heightIn(max=640.dp)) {
            Column(Modifier.padding(vertical=18.dp)) {
                Text(stringResource(R.string.q19_home_customize),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(horizontal=20.dp).semantics {heading()})
                Text(stringResource(R.string.q19_home_customize_help),color=c.secondary,fontSize=12.sp,lineHeight=18.sp,modifier=Modifier.padding(horizontal=20.dp,vertical=6.dp))
                if(p.simpleMode)Text(stringResource(R.string.q19_home_simple_note),color=c.amber,fontSize=12.sp,lineHeight=18.sp,modifier=Modifier.padding(horizontal=20.dp,vertical=4.dp))
                val order=p.homeBlocks
                Column(Modifier.weight(1f,false).verticalScroll(rememberScrollState()).padding(horizontal=12.dp)) {
                    order.forEachIndexed {i,b->
                        val on=shown(b);val name=stringResource(homeLabel(b))
                        Row(Modifier.fillMaxWidth().padding(vertical=3.dp).clip(RoundedCornerShape(16.dp)).background(c.surface).padding(start=12.dp,end=4.dp).heightIn(min=56.dp),
                            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                            Glyph(homeGlyph(b),if(on) c.mint else c.secondary,Modifier.size(19.dp))
                            Text(name,Modifier.weight(1f),color=if(on) c.text else c.secondary,fontSize=15.sp)
                            val up=stringResource(R.string.q19_move_up,name);val down=stringResource(R.string.q19_move_down,name)
                            IconButton(onClick={move(b,-1)},enabled=i>0,modifier=Modifier.semantics {contentDescription=up}) {Glyph("up",if(i>0) c.mint else c.border,Modifier.size(18.dp))}
                            IconButton(onClick={move(b,1)},enabled=i<order.lastIndex,modifier=Modifier.semantics {contentDescription=down}) {Glyph("down",if(i<order.lastIndex) c.mint else c.border,Modifier.size(18.dp))}
                            Switch(on,{show(b,it)},colors=silenceSwitchColors())
                        }
                    }
                }
                Row(Modifier.fillMaxWidth().padding(horizontal=12.dp,vertical=6.dp)) {
                    TextButton(onClick={onSave(p.copy(homeOrder=HomeBlock.entries,homeHidden=emptySet(),dailyDua=true))
                        worship=worship.copy(enabled=true,summary=true);org.najwa.app.platform.WorshipSettingsStore.write(context,worship)}) {
                        Text(stringResource(R.string.q19_home_reset),color=c.amber)
                    }
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick=onDismiss) {Text(stringResource(R.string.mushaf_done),color=c.mint,fontWeight=FontWeight.Bold)}
                }
            }
        }
    }
}
