package org.najwa.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.prayerDispatcher
import org.najwa.core.*

/** Titles of each confirmed sunnah, shared with its notification. */
/** On Friday the two after the noon prayer are those after Jumu'ah. */
fun ratibaTitle(r: Ratiba,jumuah: Boolean)=if(jumuah && r==Ratiba.DHUHR_AFTER) R.string.r20_jumuah_after_23 else ratibaTitle(r)
fun ratibaTitle(r: Ratiba)=when(r) {
    Ratiba.FAJR_BEFORE->R.string.r20_fajr_before
    Ratiba.DHUHR_BEFORE->R.string.r20_dhuhr_before
    Ratiba.DHUHR_AFTER->R.string.r20_dhuhr_after
    Ratiba.MAGHRIB_AFTER->R.string.r20_maghrib_after
    Ratiba.ISHA_AFTER->R.string.r20_isha_after
}
/** One line of virtue for each, from the hadith given on the page. */
fun ratibaVirtue(r: Ratiba)=when(r) {
    Ratiba.FAJR_BEFORE->R.string.r20_virtue_fajr
    else->R.string.r20_virtue_house
}

/**
 * The twelve rak'at of the confirmed sunnah prayers: today's five, each marked on its own; the house in Paradise
 * promised for the twelve; what they add to the day's counter (al-Fatihah in each rak'ah, the approved rule);
 * reminders; and the hadith they rest on.
 */
@Composable fun RawatibScreen(runtime: NajwaRuntime,p: Preferences,onSave: (Preferences)->Unit,onReminders: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val scope=rememberCoroutineScope()
    val zone=p.city.zoneId
    val today=org.najwa.app.platform.WorshipDay.today(LocalContext.current)
    var log by remember {mutableStateOf(runtime.log())}
    var now by remember {mutableStateOf(runtime.now())}
    OnResume {log=runtime.log();now=runtime.now()}
    LaunchedEffect(Unit) {while(true) {kotlinx.coroutines.delay(20_000);now=runtime.now()}}
    val day=remember(p,today) {runCatching {PrayerCalculator().calculate(today,p)}.getOrNull()}
    val done=log.rawatib[today].orEmpty().ifEmpty {if(SunnahPrayer.RAWATIB in log.sunnah[today].orEmpty()) Ratiba.entries.toSet() else emptySet()}
    val rakahs=done.sumOf {it.rakahs}
    val gold=accent("amber")
    val teal=accent("teal")
    fun mark(r: Ratiba,on: Boolean) {scope.launch {withContext(prayerDispatcher) {runtime.setRatiba(today,r,on)};log=runtime.log()}}

    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.r20_title),stringResource(R.string.r20_intro))

    // The day at a glance: a ring of twelve rak'at that closes into a house.
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=26) {
        Row(Modifier.padding(18.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(18.dp)) {
            RakahRing(rakahs,gold,Modifier.size(112.dp))
            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Text(if(rakahs>=Ratiba.DAY_RAKAHS) stringResource(R.string.r20_house_today) else numberText(R.string.r20_left_today,Ratiba.DAY_RAKAHS-rakahs,Ratiba.DAY_RAKAHS),
                    color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,lineHeight=24.sp)
                Text(stringResource(R.string.r20_house_hadith),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                // The counter: al-Fatihah in every rak'ah, ten for each letter (approved rule "prayer.fatihah").
                val per=QuranLetters.FATIHAH.toLong()*10
                if(p.prayerLog)Text(numberText(R.string.r20_counter,Counts.hasanat(context,rakahs*per),Counts.hasanat(context,Ratiba.DAY_RAKAHS*per)),
                    color=gold.ink,fontSize=12.sp,fontWeight=FontWeight.Bold,lineHeight=18.sp)
            }
        }
        Row(Modifier.fillMaxWidth().padding(start=18.dp,end=18.dp,bottom=16.dp),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Stat(stringResource(R.string.r20_streak),digits(log.rawatibStreak(today,p.jumuah)),Modifier.weight(1f))
            Stat(stringResource(R.string.r20_month),digits(log.rawatibDays(today,30)),Modifier.weight(1f))
            Stat(stringResource(R.string.r20_houses),digits(log.rawatibDays(today,365)),Modifier.weight(1f))
        }
    }

    // Today's five, in the order of the day, each with when it is prayed.
    SectionTitle(stringResource(R.string.r20_today))
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(vertical=6.dp)) {
            Ratiba.entries.forEachIndexed {i,r->
                val on=r in done
                val event=day?.events?.firstOrNull {it.prayer==r.prayer}
                val window=when {
                    // Jumu'ah has no iqama of its own to stand beside.
                    event==null || p.isJumuah(event) -> ""
                    r.before -> stringResource(R.string.r20_window_before,localizedUiTime(event.time,p),localizedUiTime(p.iqamaAt(event),p))
                    else -> stringResource(R.string.r20_window_after,localizedUiTime(p.iqamaAt(event),p))
                }
                val title=stringResource(ratibaTitle(r,event!=null && p.isJumuah(event)))
                // Before its adhan a sunnah cannot have been prayed; a mark made can always be taken back.
                val early=!on && event!=null && event.time>now
                Row(Modifier.fillMaxWidth().alpha(if(early) .55f else 1f).clickable(enabled=!early,role=Role.Checkbox) {mark(r,!on)}.semantics {selected=on;contentDescription=title}
                    .padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.size(44.dp).clip(RoundedCornerShape(14.dp)).background(if(on) teal.ink else teal.tint),contentAlignment=Alignment.Center) {
                        if(on) Glyph("check",c.bg,Modifier.size(20.dp))
                        else Text(digits(r.rakahs),color=teal.ink,fontSize=17.sp,fontWeight=FontWeight.Bold)
                    }
                    Column(Modifier.weight(1f)) {
                        Text(title,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                        Text(Counts.digits(context,listOf(stringResource(if(r.rakahs==4) R.string.r20_four else R.string.r20_two),window).filter {it.isNotEmpty()}.joinToString(" · ")),
                            color=c.secondary,fontSize=12.sp)
                    }
                    Text(stringResource(if(on) R.string.r20_prayed else R.string.r20_mark),color=if(on) teal.ink else c.secondary,fontSize=12.sp,fontWeight=FontWeight.Bold)
                }
                if(i<Ratiba.entries.lastIndex) HorizontalDivider(Modifier.padding(horizontal=16.dp),color=c.border.copy(alpha=.5f))
            }
        }
    }

    // The last seven days, one column of twelve each.
    SectionTitle(stringResource(R.string.r20_week))
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Row(Modifier.fillMaxWidth().padding(16.dp),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
            (6 downTo 0).forEach {back->
                val d=today.minusDays(back.toLong())
                val n=log.rawatib[d].orEmpty().sumOf {it.rakahs}.let {if(it==0 && SunnahPrayer.RAWATIB in log.sunnah[d].orEmpty()) 12 else it}
                Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                    Box(Modifier.fillMaxWidth().height(64.dp).clip(RoundedCornerShape(10.dp)).background(c.track),contentAlignment=Alignment.BottomCenter) {
                        Box(Modifier.fillMaxWidth().fillMaxHeight(n/12f).background(if(n>=12) gold.ink else teal.ink.copy(alpha=.75f)))
                    }
                    Text(d.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT,androidx.compose.ui.platform.LocalConfiguration.current.locales[0]),
                        color=if(back==0) c.text else c.secondary,fontSize=10.sp,maxLines=1)
                }
            }
        }
    }

    // Reminders: before Fajr and Dhuhr just after the adhan, the others after the iqama.
    SettingsCard(stringResource(R.string.r20_reminders),stringResource(R.string.r20_reminders_help)) {
        LinkRow(stringResource(R.string.r20_reminders_switch),stringResource(if(p.rawatibReminder) R.string.settings_on else R.string.settings_off),glyph="bell",onClick=onReminders)
    }
    Spacer(Modifier.height(14.dp))

    // The evidence, in full, with references.
    SectionTitle(stringResource(R.string.r20_virtues))
    listOf(R.string.r20_h1 to R.string.r20_h1_src,R.string.r20_h2 to R.string.r20_h2_src,R.string.r20_h3 to R.string.r20_h3_src,R.string.r20_h4 to R.string.r20_h4_src).forEach {(text,src)->
        Panel(Modifier.fillMaxWidth().padding(bottom=10.dp),radius=20) {
            Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Text(stringResource(text),color=c.text,fontSize=15.sp,lineHeight=25.sp)
                Text(stringResource(src),color=gold.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
            }
        }
    }
    Text(stringResource(R.string.r20_note),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=10.dp))
}

@Composable private fun Stat(label: String,value: String,modifier: Modifier) {
    val c=LocalPalette.current
    Column(modifier.clip(RoundedCornerShape(16.dp)).background(c.selected).padding(vertical=10.dp),horizontalAlignment=Alignment.CenterHorizontally) {
        Text(value,color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
        Text(label,color=c.secondary,fontSize=11.sp,textAlign=TextAlign.Center,maxLines=2)
    }
}

/** Twelve arcs, one per rak'ah, lit as they are prayed; full, a small house appears in the middle. */
@Composable private fun RakahRing(rakahs: Int,a: Tone,modifier: Modifier) {
    val c=LocalPalette.current
    val lit by animateFloatAsState(rakahs.toFloat(),tween(if(reducedMotion()) 0 else 400),label="rakahs")
    val description=numberText(R.string.r20_ring,rakahs,Ratiba.DAY_RAKAHS)
    Box(modifier.semantics {contentDescription=description},contentAlignment=Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke=(size.width/12f).coerceIn(4.dp.toPx(),9.dp.toPx())
            val inset=stroke/2
            val gap=6f
            val sweep=360f/Ratiba.DAY_RAKAHS
            for(i in 0 until Ratiba.DAY_RAKAHS) {
                val glow=(lit-i).coerceIn(0f,1f)
                drawArc(if(glow>0f) a.ink.copy(alpha=.35f+.65f*glow) else c.track,-90f+i*sweep+gap/2,sweep-gap,false,
                    Offset(inset,inset),Size(size.width-stroke,size.height-stroke),style=Stroke(stroke,cap=StrokeCap.Round))
            }
        }
        if(rakahs>=Ratiba.DAY_RAKAHS) Box(Modifier.fillMaxSize(.42f).background(a.tint,CircleShape).border(1.dp,a.ink,CircleShape),contentAlignment=Alignment.Center) {
            Glyph("home",a.ink,Modifier.size(24.dp))
        } else BoxWithConstraints(contentAlignment=Alignment.Center) {
            val small=maxWidth<80.dp;val maxWidth=maxWidth
            Column(horizontalAlignment=Alignment.CenterHorizontally) {
                Text(digits(rakahs),color=c.text,fontSize=if(small) 15.sp else 26.sp,fontWeight=FontWeight.Bold)
                if(!small) FitText(numberText(R.string.r20_of,Ratiba.DAY_RAKAHS),Modifier.widthIn(max=maxWidth*.66f),color=c.secondary,size=11f,align=TextAlign.Center)
            }
        }
    }
}


/** On home and in the prayer log: today's rak'at of the confirmed sunnah, opening their page. */
@Composable fun RawatibHomeCard(p: Preferences,refresh: Long,onOpen: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val runtime=(context.applicationContext as org.najwa.app.NajwaApplication).runtime
    val today=org.najwa.app.platform.WorshipDay.today(context)
    val log=remember(refresh) {runtime.log()}
    val rakahs=log.rawatibRakahs(today).let {if(it==0 && SunnahPrayer.RAWATIB in log.sunnah[today].orEmpty()) Ratiba.DAY_RAKAHS else it}
    val gold=accent("amber")
    Spacer(Modifier.height(14.dp))
    Panel(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).padding(14.dp),verticalAlignment=Alignment.CenterVertically,
            horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            RakahRing(rakahs,gold,Modifier.size(52.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.r20_title),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                Text(if(rakahs>=Ratiba.DAY_RAKAHS) stringResource(R.string.r20_house_today) else numberText(R.string.r20_left_today,Ratiba.DAY_RAKAHS-rakahs,Ratiba.DAY_RAKAHS),
                    color=c.secondary,fontSize=12.sp)
            }
            Glyph("chevron",c.secondary,Modifier.size(16.dp))
        }
    }
}
