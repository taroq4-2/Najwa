package org.najwa.app.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.Instant
import java.time.LocalDate
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.DayWidget
import org.najwa.app.platform.FastStore
import org.najwa.app.platform.QadaPlan
import org.najwa.app.platform.WeeklySummary
import org.najwa.app.platform.WorshipDay
import org.najwa.app.platform.WorshipSettingsStore
import org.najwa.app.platform.say
import org.najwa.app.prayerDispatcher
import org.najwa.core.*

/** Days back the log can be opened on. */
internal const val LOG_DAYS=399L

/** Prayers of [day] whose time has ended with nothing marked: the one whose time is still running is left alone. */
internal fun unmarkedPrayers(log: PrayerLog,day: LocalDate,today: LocalDate,times: PrayerDay,running: Prayer?,now: Instant): List<Prayer> {
    // The day an excuse ended is asked about again.
    if(if(day==today) log.excusedNow(day) else log.isExcused(day))return emptyList()
    return dailyPrayers.sortedBy {it.ordinal}.filter {p->
        log.status(day,p)==null && times.events.firstOrNull {it.prayer==p}?.time?.let {it<=now}==true && !(day==today && running==p)
    }
}

/**
 * The private prayer log: any day of the past year, how each prayer was prayed, the sunnah prayers, fasts, an excuse,
 * seven weeks at a glance, each prayer over a month, and the prayers to make up. Nothing leaves the phone.
 */
@OptIn(ExperimentalFoundationApi::class,ExperimentalLayoutApi::class)
@Composable fun PrayerLogScreen(runtime: NajwaRuntime,p: Preferences,now: Instant,onSave: (Preferences)->Unit,onAdhkar: ()->Unit,onRawatib: ()->Unit,onReminders: ()->Unit,onBack: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var log by remember {mutableStateOf(runtime.log())}
    // The worship day, from Fajr to Fajr, like the home card and the widgets.
    val today=WorshipDay.today(context)
    var back by rememberSaveable {mutableLongStateOf(0L)}
    val day=today.minusDays(back)
    val calculator=remember {PrayerCalculator()}
    val times=remember(day,p) {calculator.calculate(day,p)}
    val order=remember {dailyPrayers.sortedBy {it.ordinal}}
    val top=remember {BringIntoViewRequester()}
    // Worship companion: after marking a prayer today, offer its adhkar (nothing is marked automatically).
    val companion=remember {WorshipSettingsStore.read(context).enabled}
    var justPrayed by remember {mutableStateOf<Prayer?>(null)}
    var askRest by remember {mutableStateOf(false)}
    var made by remember {mutableIntStateOf(QadaPlan.doneToday(context,today))}
    // Prayers to make up come right under the five when there are any; decided on opening, so nothing jumps under the finger.
    val qadaFirst=rememberSaveable {log.qada>0 || made>0}
    fun change(block: ()->Unit) {scope.launch {withContext(prayerDispatcher) {block()};log=runtime.log();made=QadaPlan.doneToday(context,today)}}
    @Composable fun nameOn(prayer: Prayer)=localizedPrayerName(prayer,day.atTime(12,0).atZone(p.city.zoneId).toInstant(),p)
    val excused=if(back==0L) log.excusedNow(day) else log.isExcused(day)

    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.log_title),stringResource(R.string.log_intro_23))

    // The day: today, or any earlier one.
    Row(Modifier.fillMaxWidth().padding(bottom=12.dp).bringIntoViewRequester(top),verticalAlignment=Alignment.CenterVertically) {
        val earlier=dayText(context,day.minusDays(1),"EEEEdMMMM");val later=dayText(context,day.plusDays(1),"EEEEdMMMM")
        StepButton("back",earlier,enabled=back<LOG_DAYS) {back++}
        Column(Modifier.weight(1f).clip(RoundedCornerShape(16.dp)).clickable(enabled=back>0,role=Role.Button) {back=0}.padding(vertical=6.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            Text(if(back==0L) stringResource(R.string.log_today) else dayText(context,day,"EEEEdMMMM"),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            Text(if(excused) stringResource(R.string.excuse_day) else stringResource(R.string.day_of_five,digits(log.days[day]?.size ?: 0),digits(5)),color=c.secondary,fontSize=13.sp)
            // Away from today, its title leads back to it.
            if(back>0)Text(stringResource(R.string.log_today),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold)
        }
        StepButton("chevron",later,enabled=back>0) {back--}
    }

    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(horizontal=16.dp,vertical=14.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            order.forEachIndexed {i,prayer->
                if(i>0)HorizontalDivider(color=c.border)
                val at=times.events.firstOrNull {it.prayer==prayer}?.time
                val future=at!=null && at>now
                val status=log.status(day,prayer);val name=nameOn(prayer)
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Text(name,Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    at?.let {Text(localizedUiTime(it,p),color=c.secondary,fontSize=14.sp)}
                }
                StatusChips(name,status,enabled=!future) {s->
                    justPrayed=if(s?.prayed==true && back==0L) prayer else null
                    change {runtime.setStatus(day,prayer,s)}
                }
                // A prayer marked missed can join those to make up, once.
                if(status==PrayerStatus.MISSED && !log.isOwed(day,prayer))TextButton(onClick={change {runtime.oweMissed(day,prayer,today)}},contentPadding=PaddingValues(horizontal=8.dp)) {
                    Glyph("plus",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(stringResource(R.string.log_missed_add_qada),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
                }
            }
            // Several left unmarked: one touch says they were prayed.
            val open=unmarkedPrayers(log,day,today,times,WorshipDay.currentPrayer(context,now),now)
            if(open.size>1)OutlinedButton(onClick={askRest=true},modifier=Modifier.fillMaxWidth().heightIn(min=48.dp)) {
                Glyph("check",c.mint,Modifier.size(17.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.log_rest_23),color=c.mint,fontWeight=FontWeight.Bold)
            }
            if(askRest)AskDialog(stringResource(R.string.log_rest_23),open.map {nameOn(it)}.joinToString(" · "),stringResource(R.string.log_status_on_time),{askRest=false},calm=true) {
                change {open.forEach {runtime.setStatus(day,it,PrayerStatus.ON_TIME)}}}
        }
    }
    justPrayed?.takeIf {companion && log.prayed(today,it)}?.let {prayer->
        Surface(onClick=onAdhkar,shape=RoundedCornerShape(18.dp),color=accent("teal").tint,modifier=Modifier.fillMaxWidth().padding(bottom=14.dp)) {
            Row(Modifier.padding(horizontal=16.dp,vertical=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("beads",accent("teal").ink,Modifier.size(20.dp))
                Text(stringResource(R.string.after_prayer_link,localizedPrayerName(prayer)),Modifier.weight(1f),color=c.text,fontSize=14.sp)
                Glyph("chevron",c.secondary,Modifier.size(16.dp))
            }
        }
    }
    if(qadaFirst)Part(true) {QadaCard(runtime,log,made,today,::change)}

    // Sunnah prayers of the day: only those whose time has come can have been prayed.
    Part(true) {Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.log_sunnah_title_23),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
            fun at(q: Prayer)=times.events.firstOrNull {it.prayer==q}?.time
            val due=Ratiba.entries.filter {r->at(r.prayer)?.let {it<=now}!=false}
            SunnahPrayer.entries.chunked(2).forEach {row->Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {row.forEach {s->
                // The rawatib show done once those whose time has come are done, not after a single one.
                val on=if(s==SunnahPrayer.RAWATIB) SunnahPrayer.RAWATIB in log.sunnah[day].orEmpty() || due.isNotEmpty() && log.rawatib[day].orEmpty().containsAll(due) else s in log.sunnah[day].orEmpty()
                // Witr after Isha is called, Duha once the sun is up, the night prayer from sunset.
                val opens=when(s) {SunnahPrayer.RAWATIB->null;SunnahPrayer.WITR->at(Prayer.ISHA);SunnahPrayer.DUHA->at(Prayer.SUNRISE)?.plusSeconds(900);SunnahPrayer.QIYAM->at(Prayer.MAGHRIB)}
                val early=!on && (opens!=null && opens>now || s==SunnahPrayer.RAWATIB && due.isEmpty())
                Row(Modifier.weight(1f).alpha(if(early) .5f else 1f).clip(RoundedCornerShape(16.dp)).background(if(on) c.selected else c.track.copy(alpha=.45f))
                    .toggleable(on,enabled=!early,role=Role.Checkbox) {v->change {
                        if(s!=SunnahPrayer.RAWATIB || !v)runtime.setSunnah(day,s,v) else due.forEach {runtime.setRatiba(day,it,true)}
                    }}.heightIn(min=52.dp).padding(horizontal=12.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(9.dp)) {
                    Box(Modifier.size(20.dp).border(1.6.dp,if(on) c.mint else c.secondary,CircleShape),contentAlignment=Alignment.Center) {if(on)Glyph("check",c.mint,Modifier.size(12.dp))}
                    Text(stringResource(sunnahText(s)),color=c.text,fontSize=14.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Normal)
                }
            }}}
            // The twelve rak'at one by one, their reminders and their virtue.
            if(!excused)Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable(role=Role.Button,onClick=onRawatib).heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("home",c.mint,Modifier.size(18.dp))
                Text(stringResource(R.string.r20_left_today,(Ratiba.DAY_RAKAHS-log.rawatibRakahs(day)).coerceAtLeast(0),Ratiba.DAY_RAKAHS),Modifier.weight(1f),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
                Glyph("chevron",c.secondary,Modifier.size(15.dp))
            }
        }
    }}
    Part(true) {FastCard(p,day,today,now,back==0L,onSave)}

    // A lawful excuse: today from its start to its end, an earlier day by itself. Only counted, never judged.
    FormGroup {
        val live=back==0L
        SwitchRow(stringResource(if(live) R.string.excuse_title else R.string.excuse_that_day),if(live) log.excusedNow(today) else log.isExcused(day),
            stringResource(if(live) R.string.excuse_help else R.string.excuse_that_day_help)) {on->change {if(live) runtime.setExcuse(on,today) else runtime.setExcusedDay(day,on,today)}}
        log.excusedSince?.takeIf {live}?.let {Text(stringResource(R.string.excuse_since,dayText(context,it,"EEEEdMMMM")),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(bottom=12.dp))}
    }

    // The prayer that needs care, the Fajr run, and each prayer over a month.
    val best=log.bestStreak()
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            val fajr=log.prayerStreak(Prayer.FAJR,today)
            log.weakest(today)?.let {w->Insight("heart",stringResource(R.string.log_insight_weakest,localizedPrayerName(w),log.recentDays(w,today,14)))}
            if(fajr>1)Insight("sunrise",stringResource(R.string.log_insight_fajr,fajr))
            Text(stringResource(R.string.log_by_prayer),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
            order.forEach {q->
                val n=log.recentDays(q,today,30)
                Row(Modifier.semantics(mergeDescendants=true) {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Text(localizedPrayerName(q),Modifier.widthIn(min=64.dp,max=110.dp),color=c.text,fontSize=13.sp)
                    Box(Modifier.weight(1f).height(8.dp).clip(CircleShape).background(c.track)) {Box(Modifier.fillMaxWidth(n/30f).fillMaxHeight().background(c.green,CircleShape))}
                    Text(digits(n)+"/"+digits(30),color=c.secondary,fontSize=12.sp)
                }
            }
            // Milestones of consecutive complete days.
            val gold=accent("amber");val spoken=stringResource(R.string.log_best,best)
            Text(stringResource(R.string.log_milestones),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
            Row(Modifier.fillMaxWidth().clearAndSetSemantics {contentDescription=spoken},horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                listOf(7,30,40,100).forEach {goal->
                    val reached=best>=goal
                    Column(Modifier.weight(1f).clip(RoundedCornerShape(16.dp)).background(if(reached) gold.tint else c.track.copy(alpha=.4f)).padding(vertical=10.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                        Glyph("medal",if(reached) gold.ink else c.secondary,Modifier.size(18.dp))
                        Text(digits(goal),color=if(reached) gold.ink else c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                        Text(stringResource(R.string.log_days),color=c.secondary,fontSize=11.sp)
                    }
                }
            }
        }
    }
    FlowRow(Modifier.fillMaxWidth().padding(bottom=14.dp),horizontalArrangement=Arrangement.spacedBy(10.dp),verticalArrangement=Arrangement.spacedBy(10.dp),maxItemsInEachRow=if(LocalDensity.current.fontScale>1.3f) 2 else 4) {
        val each=Modifier.weight(1f).fillMaxRowHeight()
        LogStat("flame",accent("coral").ink,digits(log.streak(today)),stringResource(R.string.log_streak),each)
        LogStat("trophy",accent("amber").ink,digits(best),stringResource(R.string.log_best_23),each)
        LogStat("calendar",c.mint,digits(log.total(today,7))+"/"+digits(log.expected(today,7)),stringResource(R.string.log_last_days),each)
        LogStat("people",accent("amber").ink,digits(log.jamaah(today,30)),stringResource(R.string.log_jamaah_month),each)
    }
    Part(true) {LogMap(log,today,day) {n->back=n;scope.launch {top.bringIntoView()}}}
    if(!qadaFirst)QadaCard(runtime,log,made,today,::change)

    // The week in one line, to keep or to send.
    if(back==0L) {
        val w=remember(log) {WeeklySummary.build(context)}
        val week=stringResource(R.string.weekly_text,digits(w.prayers),digits(w.possible),Counts.pages(context,w.pages),digits(w.adhkarDays),digits(w.khatmaPercent))
        val send=stringResource(R.string.share_text)
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
            Row(Modifier.padding(start=18.dp,end=8.dp,top=14.dp,bottom=14.dp),verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.weekly_title),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    Text(week,color=c.secondary,fontSize=13.sp)
                    LocalQuizDoor.current.let {d->QuizWeekLine(d.day,p,d.open)}
                }
                val asked=quizWeekText(context,QuizModel.state,LocalQuizDoor.current.day,p)
                IconButton(onClick={shareText(context,listOfNotNull(week,asked).joinToString("\n"))},Modifier.semantics {contentDescription=send}) {Glyph("share",c.mint,Modifier.size(20.dp))}
            }
        }
    }
    FormGroup(stringResource(R.string.log_options),stringResource(R.string.log_widget_hint)) {
        LinkRow(stringResource(R.string.log_check_setting),stringResource(if(p.logCheckIn) R.string.settings_on else R.string.settings_off),stringResource(R.string.log_check_setting_help),glyph="bell",onClick=onReminders)
    }
    Text(stringResource(R.string.log_privacy_23),color=c.secondary,fontSize=12.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth())
}

/** A round button that says what it leads to. */
@Composable private fun StepButton(glyph: String,label: String,enabled: Boolean=true,onClick: ()->Unit) {
    val c=LocalPalette.current
    Box(Modifier.size(48.dp).clip(CircleShape).background(if(enabled) c.selected else c.track.copy(alpha=.4f)).clickable(enabled=enabled,role=Role.Button,onClick=onClick).semantics {contentDescription=label},contentAlignment=Alignment.Center) {
        Glyph(glyph,if(enabled) c.mint else c.secondary,Modifier.size(18.dp))}
}
/** How a prayer was prayed, in one touch; the chosen one touched again clears it. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun StatusChips(name: String,status: PrayerStatus?,enabled: Boolean,onPick: (PrayerStatus?)->Unit) {
    val c=LocalPalette.current
    FlowRow(Modifier.fillMaxWidth().alpha(if(enabled) 1f else .45f),horizontalArrangement=Arrangement.spacedBy(6.dp),verticalArrangement=Arrangement.spacedBy(6.dp),
        maxItemsInEachRow=if(LocalDensity.current.fontScale>1.3f) 2 else 4) {
        PrayerStatus.entries.forEach {s->
            val on=status==s;val color=c.status(s);val label=stringResource(statusText(s))
            Row(Modifier.weight(1f).clip(RoundedCornerShape(50)).background(if(on) color else c.track.copy(alpha=.5f)).selectable(on,enabled=enabled,role=Role.RadioButton) {onPick(if(on) null else s)}
                .heightIn(min=48.dp).padding(horizontal=6.dp).semantics {contentDescription="$name · $label"},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(4.dp,Alignment.CenterHorizontally)) {
                if(on)Glyph(s.glyph,STATUS_INK,Modifier.size(13.dp))
                FitText(label,color=if(on) STATUS_INK else c.text,size=12.5f,bold=on,align=TextAlign.Center)
            }
        }
    }
}
@Composable private fun Insight(glyph: String,text: String) {
    val c=LocalPalette.current
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {Glyph(glyph,accent("amber").ink,Modifier.size(18.dp));Text(text,color=c.text,fontSize=14.sp)}
}
@Composable private fun LogStat(glyph: String,color: Color,value: String,label: String,modifier: Modifier) {
    val c=LocalPalette.current
    Panel(modifier,radius=20) {
        Column(Modifier.fillMaxWidth().heightIn(min=96.dp).padding(horizontal=6.dp,vertical=12.dp).semantics(mergeDescendants=true) {},horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(4.dp)) {
            Glyph(glyph,color,Modifier.size(18.dp))
            FitText(value,color=c.text,size=19f,bold=true,align=TextAlign.Center)
            Text(label,color=c.secondary,fontSize=11.sp,lineHeight=14.sp,textAlign=TextAlign.Center)
        }
    }
}

/** Fasting: this day, the coming one with its suhoor, and the days owed. */
@Composable private fun FastCard(p: Preferences,day: LocalDate,today: LocalDate,now: Instant,live: Boolean,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    val ask=rememberNotificationAsk()
    var fasted by remember(day) {mutableStateOf(FastStore.fasted(context,day))}
    var owed by remember {mutableIntStateOf(FastStore.owed(context))}
    val month=remember(day,fasted) {
        val m=hijriMonth(day,p);val year=hijriDate(day,p)?.get(java.time.temporal.ChronoField.YEAR)
        FastStore.days(context).count {hijriMonth(it,p)==m && hijriDate(it,p)?.get(java.time.temporal.ChronoField.YEAR)==year}
    }
    FormGroup {
        SwitchRow(stringResource(R.string.fast_log_23),fasted,stringResource(R.string.fast_log_count,digits(month))) {FastStore.set(context,day,it);fasted=it}
        // A fast intended for the coming day: suhoor is called for it alone. After midnight that day is today.
        if(live) {
            val next=today.plusDays(1);val tonight=today<now.atZone(p.city.zoneId).toLocalDate()
            RowLine()
            SwitchRow(stringResource(if(tonight) R.string.fast_plan_today_23 else R.string.fast_plan_tomorrow_23),p.fastPlanned==next,stringResource(R.string.fast_plan_help_23,digits(p.suhoorMinutes))) {onSave(p.copy(fastPlanned=if(it) next else null));if(it)ask()}
        }
        RowLine()
        StepRow(stringResource(R.string.fast_owed_23),owed,0..2_000,label={digits(it)}) {FastStore.setOwed(context,it);owed=FastStore.owed(context)}
    }
}

/** Prayers to make up: the number owed, one made up in a touch, and the daily share. */
@Composable private fun QadaCard(runtime: NajwaRuntime,log: PrayerLog,made: Int,today: LocalDate,change: (()->Unit)->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    var ask by remember {mutableStateOf(false)}
    var share by remember {mutableIntStateOf(QadaPlan.perDay(context))}
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.log_qada_title),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.log_qada_help),color=c.secondary,fontSize=12.sp)
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                StepButton("minus",stringResource(R.string.log_qada_made_up_23),enabled=log.qada>0) {change {runtime.setQada(runtime.log().qada-1)}}
                // Months of them are typed, not tapped one by one.
                val label=stringResource(R.string.qada_set_title_23)
                Box(Modifier.weight(1f).clip(RoundedCornerShape(16.dp)).clickable(role=Role.Button,onClickLabel=label) {ask=true}.heightIn(min=56.dp),contentAlignment=Alignment.Center) {
                    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Text(Counts.format(context,log.qada.toLong()),color=c.mint,fontSize=30.sp,fontWeight=FontWeight.Bold);Glyph("pencil",c.secondary,Modifier.size(15.dp))
                    }
                }
                StepButton("plus",stringResource(R.string.log_qada_add_23)) {change {runtime.setQada(runtime.log().qada+1)}}
            }
            if(log.qada>0 || made>0) {
                Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(onClick={change {runtime.setQada(runtime.log().qada-1)}},enabled=log.qada>0,modifier=Modifier.weight(1f).heightIn(min=48.dp)) {
                        Glyph("check",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.qada_made_23),color=c.mint,fontWeight=FontWeight.Bold)}
                    if(made>0)OutlinedButton(onClick={change {runtime.undoQada(today)}},modifier=Modifier.heightIn(min=48.dp)) {Text(stringResource(R.string.undo),color=c.text)}
                }
                if(made>0)Text(stringResource(R.string.qada_made_today_23,digits(made)),color=c.secondary,fontSize=12.sp)
            }
            HorizontalDivider(color=c.border)
            // The daily share, where the prayers are made up.
            val left=remember(log.qada,share,made) {QadaPlan.leftToday(context,log.qada)}
            StepRow(stringResource(R.string.qada_plan_title),share,0..20,help=if(share==0) stringResource(R.string.settings_off) else stringResource(R.string.next_left,digits(left)),label={digits(it)}) {
                QadaPlan.setPerDay(context,it);share=QadaPlan.perDay(context);DayWidget.update(context)}
        }
    }
    if(ask) {
        var text by rememberSaveable {mutableStateOf(if(log.qada>0) log.qada.toString() else "")}
        val n=text.toIntOrNull()?.takeIf {it in 0..100_000}
        fun set(each: Int) {ask=false;n?.let {change {runtime.correctQada(it*each)}}}
        AlertDialog(onDismissRequest={ask=false},title={Text(stringResource(R.string.qada_set_title_23))},text={
            Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {
                Text(stringResource(R.string.qada_set_help_23))
                OutlinedTextField(text,{text=plainDigits(it).filter(Char::isDigit).take(6)},singleLine=true,isError=text.isNotEmpty() && n==null,keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Number),
                    label={Text(stringResource(R.string.log_qada_title))},modifier=Modifier.fillMaxWidth())
                // The same number read as prayers, or as whole days of five.
                OutlinedButton({set(1)},Modifier.fillMaxWidth().heightIn(min=48.dp),enabled=n!=null) {Text(stringResource(R.string.qada_set_prayers_23))}
                OutlinedButton({set(5)},Modifier.fillMaxWidth().heightIn(min=48.dp),enabled=n!=null) {Text(stringResource(R.string.qada_set_days_23))}
            }
        },confirmButton={},dismissButton={TextButton({ask=false}) {Text(stringResource(R.string.action_cancel))}})
    }
}

/** Seven weeks, one square a day; a touch opens that day above. */
@Composable private fun LogMap(log: PrayerLog,today: LocalDate,selected: LocalDate,onDay: (Long)->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val away=accent("violet");val excuse=stringResource(R.string.excuse_day)
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.log_map_title_23),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
            (48L downTo 0L).chunked(7).forEach {week->Row(horizontalArrangement=Arrangement.spacedBy(6.dp)) {week.forEach {i->
                val d=today.minusDays(i);val n=log.days[d]?.size ?: 0;val off=n<5 && log.isExcused(d)
                // Put into words only for whoever listens to the page.
                fun spoken()=dayText(context,d,"EEEEdMMMM")+" · "+if(off) excuse else context.say(R.string.day_of_five,n,5)
                Box(Modifier.weight(1f).height(40.dp).clip(RoundedCornerShape(10.dp)).background(when {off->away.tint;n==0->c.track.copy(alpha=.5f);n==5->c.green;else->c.green.copy(alpha=.12f+n*.09f)})
                    .then(if(d==selected) Modifier.border(2.dp,c.mint,RoundedCornerShape(10.dp)) else Modifier)
                    .selectable(d==selected,role=Role.Button) {onDay(i)}.clearAndSetSemantics {contentDescription=spoken();role=Role.Button;this.selected=d==selected;onClick {onDay(i);true}},contentAlignment=Alignment.Center) {
                    if(n==5)Glyph("check",c.bg,Modifier.size(15.dp)) else Text(digits(d.dayOfMonth),color=c.text,fontSize=12.sp,fontWeight=if(i==0L) FontWeight.Bold else FontWeight.Normal)
                }
            }}}
            if(log.excusedSince!=null || log.excused.isNotEmpty())Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(14.dp).clip(RoundedCornerShape(4.dp)).background(away.tint));Text(excuse,color=c.secondary,fontSize=12.sp)}
            Text(stringResource(R.string.log_map_help),color=c.secondary,fontSize=12.sp)
        }
    }
}
