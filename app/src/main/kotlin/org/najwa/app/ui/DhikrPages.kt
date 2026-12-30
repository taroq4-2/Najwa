package org.najwa.app.ui

import android.content.Context
import android.graphics.Bitmap
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*
import java.io.File
import java.time.Instant
import kotlin.math.max
import kotlin.random.Random

// The changing adhkar: the widget in sight, what it shows and how many a day. Everything else waits one touch away.

/** The choices, said as a person would. */
internal object DhikrSay {
    fun list(s: DhikrSource,plan: DhikrPlan): List<Dhikr> = when(s) {
        DhikrSource.QURAN->Adhkar.quranDuas;DhikrSource.SUNNAH->Adhkar.sunnahDuas;DhikrSource.SHORT->Adhkar.shortDhikr
        DhikrSource.OWN->plan.own.map {Dhikr(it,1,"")};DhikrSource.LOVED->plan.lovedAdhkar
    }
    fun title(s: DhikrSource)=when(s) {
        DhikrSource.QURAN->R.string.dhikr_source_quran_23;DhikrSource.SUNNAH->R.string.dhikr_source_sunnah_23;DhikrSource.SHORT->R.string.dhikr_source_short_23
        DhikrSource.OWN->R.string.dhikr_source_own_23;DhikrSource.LOVED->R.string.dhikr_source_loved_23
    }
    /** Loved and from a book at once, it is one dhikr. */
    fun chosen(plan: DhikrPlan)=DhikrSource.entries.filter {it in plan.sources}.flatMap {list(it,plan)}.distinctBy {it.text}
    fun empty(plan: DhikrPlan)=plan.picks.isEmpty() && chosen(plan).none {it.text !in plan.hidden}
    /** «٦٠ من ٦٢», or the number alone when none is left out. */
    fun share(c: Context,all: List<Dhikr>,plan: DhikrPlan): String {
        val on=all.count {it.text !in plan.hidden}
        return if(on==all.size) num(c,on) else c.say(R.string.day_of_five,num(c,on),num(c,all.size))
    }
    fun num(c: Context,n: Int)=Counts.format(c,n.toLong())
    fun count(c: Context,n: Int)=when(n) {1->c.say(R.string.dhikr_one_23);2->c.say(R.string.dhikr_two_23);else->c.say(R.string.dhikr_many_23,num(c,n))}
    fun days(c: Context,n: Int)=when(n) {1->c.say(R.string.dhikr_day_one_23);2->c.say(R.string.dhikr_day_two_23);else->c.say(R.string.count_days,num(c,n))}
    fun wait(c: Context,minutes: Int)=if(minutes<60) c.say(R.string.minutes_23,num(c,minutes)) else if(minutes==60) c.say(R.string.dhikr_hour_23) else c.say(R.string.dhikr_hours_23,num(c,minutes/60))
    /** The whole plan in one sentence. */
    fun plan(c: Context,plan: DhikrPlan): String {
        val all=DhikrDeck.pool(plan).size;val a=count(c,minOf(plan.perDay,all))
        if(plan.perDay>=all)return c.say(R.string.dhikr_say_all_23,count(c,all))
        return when(plan.cycle) {
            DhikrCycle.DAY->c.say(R.string.dhikr_say_day_23,a)
            DhikrCycle.WEEK->c.say(R.string.dhikr_say_week_23,a)
            DhikrCycle.MONTH,DhikrCycle.CUSTOM->c.say(R.string.dhikr_say_after_23,a,days(c,plan.length ?: 30))
            DhikrCycle.THROUGH->c.say(R.string.dhikr_say_through_23,a,days(c,(all+max(plan.perDay,1)-1)/max(plan.perDay,1)))
        }
    }
    fun ready(plan: DhikrPlan)=when(DhikrReady.current(plan)) {
        DhikrReady.MIXED->R.string.dhikr_ready_mixed_help_23;DhikrReady.TASBIH->R.string.dhikr_ready_tasbih_help_23;DhikrReady.QURAN->R.string.dhikr_ready_quran_help_23
        DhikrReady.SUNNAH->R.string.dhikr_ready_sunnah_help_23;DhikrReady.HOURS->R.string.dhikr_ready_hours_help_23;DhikrReady.LOVED->R.string.dhikr_ready_loved_help_23;null->R.string.dhikr_ready_custom_help_23
    }
    fun name(r: DhikrReady)=when(r) {
        DhikrReady.MIXED->R.string.dhikr_ready_mixed_23;DhikrReady.TASBIH->R.string.dhikr_ready_tasbih_23;DhikrReady.QURAN->R.string.dhikr_ready_quran_23
        DhikrReady.SUNNAH->R.string.dhikr_ready_sunnah_23;DhikrReady.HOURS->R.string.dhikr_ready_hours_23;DhikrReady.LOVED->R.string.dhikr_ready_loved_23
    }
    fun paper(p: DhikrPaper)=when(p) {DhikrPaper.GLASS->R.string.dhikr_paper_glass_23;DhikrPaper.DEEP->R.string.dhikr_paper_deep_23;DhikrPaper.PAPER->R.string.dhikr_paper_paper_23;DhikrPaper.DAWN->R.string.dhikr_paper_dawn_23}
}

/** What the day's choice hangs on. When any of it changes, the plan begins again from today. */
private fun turn(p: DhikrPlan)=listOf(p.perDay,p.cycle,p.customDays,p.sources)

/** Takes one of the person's own out, and what was remembered of it. */
private fun DhikrPlan.forget(words: String): DhikrPlan {
    val left=own-words
    return loving(words,false).copy(own=left,hidden=hidden-words,sources=if(left.isEmpty()) sources-DhikrSource.OWN else sources)
}
/** Keeps new words, or puts them in the place of the old; they join the widget at once. */
private fun DhikrPlan.keep(words: String,old: String?): DhikrPlan {
    val clean=words.trim();if(clean.isEmpty())return this
    val mine=if(old!=null && old in own) own.map {if(it==old) clean else it} else own+clean
    return copy(own=mine.distinct(),hidden=if(old!=null) hidden-old else hidden,loved=if(old!=null) loved.map {if(it==old) clean else it} else loved,sources=sources+DhikrSource.OWN)
}

private enum class DhikrPart {MAIN,CONTENTS,TIME,LOOK,LOVED,PICKED}

/**
 * [onOpen]: the page of one dhikr. [onAdhkar]: the adhkar pages, from which more can be added. [onWidgets]: how the glass of
 * the widgets looks. [onTop]: another part begins at its top.
 */
@Composable fun DhikrPlanScreen(p: Preferences,now: Instant,onSave: (Preferences)->Unit,onOpen: (Dhikr)->Unit,onAdhkar: ()->Unit,onWidgets: ()->Unit,onTop: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    // What is chosen shows at once, and is written when the finger rests.
    var plan by remember {mutableStateOf(p.dhikr)}
    var written by remember {mutableStateOf(p.dhikr)}
    LaunchedEffect(p.dhikr) {if(p.dhikr!=written) {written=p.dhikr;plan=p.dhikr}}
    val latest by rememberUpdatedState(p);val save by rememberUpdatedState(onSave)
    LaunchedEffect(plan) {delay(300);while(plan!=latest.dhikr) {written=plan;save(latest.copy(dhikr=plan));delay(400)}}
    DisposableEffect(Unit) {onDispose {if(plan!=latest.dhikr)save(latest.copy(dhikr=plan))}}
    fun change(next: DhikrPlan) {
        val at=now.atZone(p.city.zoneId).toLocalDate().toEpochDay().toInt()
        plan=if(turn(next)!=turn(plan)) next.copy(start=at) else next
    }
    var part by rememberSaveable {mutableStateOf(DhikrPart.MAIN)}
    var from by rememberSaveable {mutableStateOf(DhikrPart.MAIN)}
    fun go(to: DhikrPart) {from=part;part=to;onTop()}
    val back={if(part==DhikrPart.MAIN)onBack() else go(if(part==DhikrPart.LOVED || part==DhikrPart.PICKED) DhikrPart.CONTENTS else DhikrPart.MAIN)}
    BackHandler(part!=DhikrPart.MAIN) {back()}
    // «Another one», here only: the widget itself goes on as it was.
    var skip by rememberSaveable {mutableIntStateOf(0)}
    var picture by remember {mutableStateOf<Dhikr?>(null)}
    var writing by remember {mutableStateOf<String?>(null)}
    var list by rememberSaveable {mutableStateOf(false)}
    val mine=p.copy(dhikr=plan)
    when(part) {
        DhikrPart.MAIN -> FormPage(stringResource(R.string.dhikr_title),null,stringResource(R.string.settings_back),back) {
            val minute=now.epochSecond/60
            var shown by remember {mutableStateOf<Dhikr?>(null)}
            LaunchedEffect(plan,skip,minute) {shown=withContext(Dispatchers.Default) {stageDhikr(context,mine,now,skip)}}
            DhikrStage(mine,now,shown)
            Row(Modifier.padding(top=10.dp),horizontalArrangement=Arrangement.spacedBy(10.dp),verticalAlignment=Alignment.CenterVertically) {
                val d=shown;val on=d!=null && plan.loves(d)
                Button(onClick={skip++},Modifier.weight(1f).heightIn(min=52.dp),shape=CircleShape,colors=solidColors(),contentPadding=PaddingValues(horizontal=16.dp)) {
                    Glyph("repeat",Color.White,Modifier.size(20.dp));Spacer(Modifier.width(8.dp));FitText(stringResource(R.string.dhikr_next_23),color=Color.White,size=15f,bold=true)
                }
                RoundButton(stringResource(if(on)R.string.dhikr_unlove_23 else R.string.dhikr_love_23),{d?.let {change(plan.loving(it.text,!on))}}) {Heart(on)}
                RoundButton(stringResource(R.string.dhikr_picture_23),{picture=d}) {Glyph("share",LocalPalette.current.mint,Modifier.size(20.dp))}
            }
            TextButton(onClick={shown?.let(onOpen)},Modifier.fillMaxWidth().heightIn(min=48.dp)) {Glyph("tafsir",LocalPalette.current.mint,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.dhikr_open_this_23),color=LocalPalette.current.mint,fontSize=14.sp)}
            SectionLabel(stringResource(R.string.dhikr_ready_title_23))
            ReadyGrid(plan) {change(it.applied(plan))}
            Text(stringResource(DhikrSay.ready(plan)),color=LocalPalette.current.secondary,fontSize=13.sp,lineHeight=20.sp)
            FormGroup {
                SlideRow(stringResource(R.string.dhikr_per_day_title_23),plan.perDay,1..60,presets=listOf(3,5,10,20,40),label={DhikrSay.count(context,it)},short={DhikrSay.num(context,it)}) {change(plan.copy(perDay=it))}
                val all=remember(plan) {DhikrDeck.pool(plan).size}
                if(plan.perDay>all && !plan.momentAlone)Text(context.say(R.string.dhikr_say_all_23,DhikrSay.count(context,all)),color=LocalPalette.current.amber,fontSize=13.sp,modifier=Modifier.padding(bottom=12.dp))
            }
            FormGroup {
                val chosen=remember(plan) {DhikrSay.chosen(plan)}
                LinkRow(stringResource(R.string.dhikr_contents_title_23),DhikrSay.share(context,chosen,plan),glyph="list") {go(DhikrPart.CONTENTS)}
                RowLine()
                LinkRow(stringResource(R.string.dhikr_time_title_23),DhikrSay.wait(context,plan.minutes),glyph="timer") {go(DhikrPart.TIME)}
                RowLine()
                LinkRow(stringResource(R.string.dhikr_look_title_23),stringResource(DhikrSay.paper(plan.paper)),glyph="palette") {go(DhikrPart.LOOK)}
            }
            HowToAdd(R.string.dhikr_widget_name_23,DhikrWidget::class.java)
        }
        DhikrPart.CONTENTS -> FormPage(stringResource(R.string.dhikr_contents_title_23),null,stringResource(R.string.dhikr_title),back) {
            FormGroup(stringResource(R.string.dhikr_sources_title_23)) {
                // The person's own and the loved have their switch once there are any.
                DhikrSource.entries.filter {if(it==DhikrSource.OWN) plan.own.isNotEmpty() else if(it==DhikrSource.LOVED) plan.loved.isNotEmpty() else true}.forEach {s->
                    SwitchRow(stringResource(DhikrSay.title(s)),s in plan.sources,DhikrSay.share(context,DhikrSay.list(s,plan),plan),glyph=glyph(s)) {change(plan.copy(sources=if(it) plan.sources+s else plan.sources-s))}
                    RowLine()
                }
                LinkRow(stringResource(R.string.dhikr_list_title_23),DhikrSay.share(context,DhikrSay.chosen(plan),plan),glyph="search") {list=true}
                RowLine()
                LinkRow(stringResource(if(plan.picked.isEmpty())R.string.dhikr_picked_none_23 else R.string.dhikr_picked_title_23),if(plan.picked.isEmpty()) null else DhikrSay.num(context,plan.picked.size),glyph="beads") {go(DhikrPart.PICKED)}
            }
            if(DhikrSay.empty(plan))NoteRow(stringResource(R.string.dhikr_sources_none_23))
            FormGroup {
                SwitchRow(stringResource(R.string.dhikr_moment_23),plan.moment,stringResource(R.string.dhikr_moment_help_23),glyph="sunrise") {change(plan.copy(moment=it,around=plan.aroundPrayer))}
                AnimatedVisibility(plan.moment) {Column {RowLine();SwitchRow(stringResource(R.string.dhikr_moment_alone_23),plan.momentAlone,stringResource(R.string.dhikr_moment_alone_help_23)) {change(plan.copy(momentAlone=it))}}}
                RowLine()
                SwitchRow(stringResource(R.string.dhikr_around_23),plan.aroundPrayer,stringResource(R.string.dhikr_around_help_23),glyph="mosque") {change(plan.copy(around=it))}
            }
            FormGroup {LinkRow(stringResource(R.string.dhikr_source_loved_23),DhikrSay.num(context,plan.lovedAdhkar.size),glyph="heart") {go(DhikrPart.LOVED)}}
            val full=plan.own.size>=DhikrPlan.MAX_OWN
            FormGroup(stringResource(R.string.dhikr_source_own_23),if(full) numberText(R.string.dhikr_own_full_23,DhikrPlan.MAX_OWN) else stringResource(R.string.dhikr_own_note_23)) {
                plan.own.forEach {words->
                    Row(Modifier.fillMaxWidth().clickable(onClickLabel=stringResource(R.string.dhikr_own_edit_23)) {writing=words}.heightIn(min=52.dp).padding(vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                        Text(words,Modifier.weight(1f),color=LocalPalette.current.text,fontSize=15.sp,lineHeight=24.sp,style=LocalTextStyle.current.copy(textDirection=TextDirection.Content))
                        Glyph("pencil",LocalPalette.current.mint,Modifier.size(18.dp))
                    }
                    RowLine()
                }
                if(!full)LinkRow(stringResource(R.string.dhikr_own_add_23),glyph="plus") {writing=""}
            }
            var mixed by remember {mutableStateOf(false)}
            LaunchedEffect(mixed) {if(mixed) {delay(2500);mixed=false}}
            FormGroup(note=stringResource(R.string.dhikr_mix_help_23)) {
                LinkRow(stringResource(if(mixed)R.string.dhikr_mix_done_23 else R.string.dhikr_mix_23),glyph=if(mixed) "check" else "shuffle") {
                    plan=plan.copy(seed=Random.nextLong(1,0xFFFF_FFFFL),start=now.atZone(p.city.zoneId).toLocalDate().toEpochDay().toInt());mixed=true
                }
            }
        }
        DhikrPart.TIME -> FormPage(stringResource(R.string.dhikr_time_title_23),null,stringResource(R.string.dhikr_title),back) {
            FormGroup(stringResource(R.string.dhikr_every_title_23),stringResource(R.string.dhikr_every_note_23)) {
                Segments(DhikrPlan.MINUTE_CHOICES,plan.minutes,{DhikrSay.wait(context,it)},Modifier.padding(vertical=12.dp),if(LocalDensity.current.fontScale>1.3f) 3 else 4) {change(plan.copy(minutes=it))}
            }
            FormGroup(stringResource(R.string.dhikr_tap_title_23)) {
                listOf(DhikrTap.NEXT to R.string.dhikr_next_23,DhikrTap.COUNT to R.string.dhikr_tap_count_23,DhikrTap.OPEN to R.string.dhikr_tap_open_23).forEachIndexed {i,(t,label)->
                    if(i>0)RowLine();PickRow(stringResource(label),plan.tap==t) {change(plan.copy(tap=t))}
                }
                if(plan.tap==DhikrTap.COUNT) {
                    RowLine()
                    Text(stringResource(R.string.dhikr_target_title_23),color=LocalPalette.current.secondary,fontSize=13.sp,modifier=Modifier.padding(top=12.dp))
                    Segments(DhikrPlan.TARGET_CHOICES,plan.target,{DhikrSay.num(context,it)},Modifier.padding(vertical=10.dp)) {change(plan.copy(target=it))}
                }
            }
            when(plan.tap) {
                DhikrTap.COUNT -> {Help(stringResource(R.string.dhikr_count_note_23));if(p.hideDetails)NoteRow(stringResource(R.string.dhikr_count_hidden_23))}
                DhikrTap.NEXT -> Help(stringResource(R.string.dhikr_tap_note_23))
                else -> {}
            }
            FormGroup(stringResource(R.string.dhikr_cycle_title_23)) {
                listOf(DhikrCycle.THROUGH to R.string.dhikr_cycle_through_23,DhikrCycle.DAY to R.string.dhikr_cycle_day_23,DhikrCycle.WEEK to R.string.dhikr_cycle_week_23,DhikrCycle.MONTH to R.string.dhikr_cycle_month_23,DhikrCycle.CUSTOM to R.string.dhikr_cycle_custom_23)
                    .forEachIndexed {i,(c,label)->if(i>0)RowLine();PickRow(stringResource(label),plan.cycle==c) {change(plan.copy(cycle=c))}}
                if(plan.cycle==DhikrCycle.CUSTOM) {RowLine();SlideRow(stringResource(R.string.dhikr_custom_days_23),plan.customDays,2..365,presets=listOf(3,10,15,60,90),label={DhikrSay.days(context,it)},short={DhikrSay.num(context,it)}) {change(plan.copy(customDays=it))}}
            }
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(LocalPalette.current.selected).padding(16.dp),horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Mark(Modifier.size(18.dp));Text(remember(plan) {DhikrSay.plan(context,plan)},color=LocalPalette.current.text,fontSize=14.sp,lineHeight=22.sp)
            }
        }
        DhikrPart.LOOK -> FormPage(stringResource(R.string.dhikr_look_title_23),null,stringResource(R.string.dhikr_title),back) {
            // Every choice of the look under the widget itself, which stays in sight.
            Sticky({HomePiece(mine,now,skip,338f,158f)}) {
            FormGroup(stringResource(R.string.dhikr_paper_title_23)) {
                Papers(mine,Modifier.padding(vertical=14.dp)) {change(plan.copy(paper=it))}
                if(plan.paper==DhikrPaper.GLASS) {RowLine();LinkRow(stringResource(R.string.dhikr_glass_note_23),glyph="widget",onClick=onWidgets)}
            }
            FormGroup(stringResource(R.string.dhikr_color_title_23),stringResource(R.string.dhikr_lock_same_23)) {Accents(plan.accent,p.accent) {change(plan.copy(accent=it))}}
            FormGroup(stringResource(R.string.arabic_font_23)) {
                // «Classic» is offered only to whoever already has it.
                FontGrid(listOf(LockFont.NASKH,LockFont.GEEZA,LockFont.DAMASCUS,LockFont.NILE,LockFont.ROUNDED,LockFont.PLAIN)+(if(plan.font==LockFont.SERIF) listOf(LockFont.SERIF) else emptyList()),plan.font) {change(plan.copy(font=it))}
            }
            FormGroup {
                SlideRow(stringResource(R.string.mushaf_text_size),Math.round(plan.scale*100).toInt(),80..140,5,label={percentText(it)},onLive={change(plan.copy(scale=it/100.0))}) {change(plan.copy(scale=it/100.0))}
                RowLine()
                Text(stringResource(R.string.dhikr_align_title_23),color=LocalPalette.current.text,fontSize=15.sp,modifier=Modifier.padding(top=12.dp))
                Segments(listOf(LockAlign.CENTER,LockAlign.LEADING),plan.align,{stringResource(if(it==LockAlign.CENTER)R.string.dhikr_align_center_23 else R.string.dhikr_align_leading_23)},Modifier.padding(vertical=10.dp)) {change(plan.copy(align=it))}
                RowLine()
                SwitchRow(stringResource(R.string.adhkar_source_23),plan.showSource) {change(plan.copy(showSource=it))}
                RowLine()
                SwitchRow(stringResource(R.string.dhikr_show_mark_23),plan.showMark) {change(plan.copy(showMark=it))}
            }
            }
        }
        DhikrPart.LOVED -> FormPage(stringResource(R.string.dhikr_source_loved_23),null,stringResource(R.string.dhikr_contents_title_23),back) {
            val all=plan.lovedAdhkar
            if(all.isEmpty())EmptyNote("heart",stringResource(R.string.dhikr_loved_empty_23)) else {
                if(DhikrReady.current(plan)!=DhikrReady.LOVED)FormGroup {LinkRow(stringResource(R.string.dhikr_loved_only_23),glyph="heart") {change(DhikrReady.LOVED.applied(plan))}}
                FormGroup(note=stringResource(R.string.dhikr_loved_help_23)) {
                    all.forEachIndexed {i,d->
                        if(i>0)RowLine()
                        DhikrLine(d,plan.font,{onOpen(d)}) {
                            RoundButton(stringResource(R.string.dhikr_picture_23),{picture=d},plain=true) {Glyph("share",LocalPalette.current.mint,Modifier.size(18.dp))}
                            RoundButton(stringResource(R.string.dhikr_unlove_23),{change(plan.loving(d.text,false))},plain=true) {Heart(true)}
                        }
                    }
                }
            }
        }
        DhikrPart.PICKED -> FormPage(stringResource(R.string.dhikr_picked_title_23),null,stringResource(R.string.dhikr_contents_title_23),back) {
            val all=remember(plan.picked) {plan.picked.mapNotNull(AdhkarBook::entry)}
            if(all.isNotEmpty())FormGroup {
                all.forEachIndexed {i,d->
                    if(i>0)RowLine()
                    DhikrLine(d,plan.font,{onOpen(d)}) {RoundButton(stringResource(R.string.dhikr_take_out_23),{change(plan.takingOut(d.text))},plain=true) {Glyph("minus",LocalPalette.current.coral,Modifier.size(20.dp))}}
                }
            }
            FormGroup(note=stringResource(R.string.dhikr_picked_help_23)) {LinkRow(stringResource(R.string.dhikr_picked_open_23),glyph="beads",onClick=onAdhkar)}
        }
    }
    picture?.let {DhikrPictureSheet(mine,it) {picture=null}}
    writing?.let {old->DhikrEditor(mine,now,old.ifEmpty {null},{change(plan.keep(it,old.ifEmpty {null}));writing=null},{change(plan.forget(old));writing=null}) {writing=null}}
    if(list)DhikrListPage(plan,{change(it)},{picture=it}) {list=false}
}
private fun glyph(s: DhikrSource)=when(s) {DhikrSource.QURAN->"book";DhikrSource.SUNNAH->"book2";DhikrSource.SHORT->"sparkle";DhikrSource.OWN->"pencil";DhikrSource.LOVED->"heart"}

@Composable private fun Help(text: String)=Text(text,color=LocalPalette.current.secondary,fontSize=13.sp,lineHeight=20.sp,modifier=Modifier.padding(horizontal=6.dp))

/** One of several, with a tick beside the chosen one. */
@Composable fun PickRow(title: String,on: Boolean,help: String?=null,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clickable(role=Role.RadioButton,onClick=onClick).semantics(mergeDescendants=true) {selected=on}.heightIn(min=52.dp).padding(vertical=10.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {Text(title,color=c.text,fontSize=15.sp,fontWeight=if(on) FontWeight.Bold else null);if(help!=null)Text(help,color=c.secondary,fontSize=12.sp,lineHeight=18.sp)}
        if(on)Glyph("check",c.mint,Modifier.size(20.dp))
    }
}
@Composable fun RoundButton(label: String,onClick: ()->Unit,plain: Boolean=false,content: @Composable ()->Unit) {
    val c=LocalPalette.current
    Box(Modifier.size(if(plain) 48.dp else 52.dp).clip(CircleShape).then(if(plain) Modifier else Modifier.background(c.selected)).clickable(role=Role.Button,onClickLabel=label,onClick=onClick).semantics {contentDescription=label},contentAlignment=Alignment.Center) {content()}
}
/** The heart: full when the dhikr is among the loved. */
@Composable fun Heart(on: Boolean,color: Color=LocalPalette.current.mint,modifier: Modifier=Modifier) {
    if(!on)return Glyph("heart",color,modifier.size(22.dp))
    Canvas(modifier.size(22.dp)) {
        val u=size.width/24
        drawPath(Path().apply {
            moveTo(12*u,20*u);cubicTo(7*u,16.5f*u,3.5f*u,13*u,3.5f*u,9*u);cubicTo(3.5f*u,6.3f*u,5.5f*u,4.5f*u,8*u,4.5f*u);cubicTo(9.7f*u,4.5f*u,11.2f*u,5.4f*u,12*u,7*u)
            cubicTo(12.8f*u,5.4f*u,14.3f*u,4.5f*u,16*u,4.5f*u);cubicTo(18.5f*u,4.5f*u,20.5f*u,6.3f*u,20.5f*u,9*u);cubicTo(20.5f*u,13*u,17*u,16.5f*u,12*u,20*u);close()
        },color)
    }
}
@Composable fun EmptyNote(glyph: String,text: String) {
    Column(Modifier.fillMaxWidth().padding(vertical=36.dp,horizontal=24.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(14.dp)) {
        SoftBadge(glyph,size=58);Text(text,color=LocalPalette.current.secondary,fontSize=14.sp,lineHeight=22.sp,textAlign=TextAlign.Center)
    }
}
/** A dhikr in a list, with its source under it and what can be done with it beside it. */
@Composable internal fun DhikrLine(d: Dhikr,font: LockFont,onClick: (()->Unit)?=null,end: @Composable RowScope.()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().then(if(onClick!=null) Modifier.clickable(onClick=onClick) else Modifier).padding(vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(4.dp)) {
            DhikrWords(d.text,font,17f,Modifier.fillMaxWidth(),spacing=.6f)
            if(d.source.isNotEmpty())Text(Counts.digits(LocalContext.current,d.source),color=c.secondary,fontSize=12.sp,modifier=Modifier.fillMaxWidth(),style=LocalTextStyle.current.copy(textDirection=TextDirection.Content))
        }
        end()
    }
}

// ── The widget as it stands

private fun density(context: Context)=context.resources.displayMetrics.density.coerceAtMost(3f)
/** Whether the preview is as by day: the widgets' own theme, else the app's. */
@Composable private fun previewDay(p: Preferences)=when(p.widgetTheme) {WidgetTheme.LIGHT->true;WidgetTheme.DARK->false;else->!LocalPalette.current.dark}
/** One dhikr for both places, whole in each: the one that the buttons under them mean. */
private fun stageDhikr(context: Context,p: Preferences,now: Instant,skip: Int): Dhikr=
    DhikrDeck.at(now,p.dhikr,p.city.zoneId,DhikrNow.skip(context,p,now)+skip,DhikrNow.moment(context,p,now)) {DhikrArt.fitsSmall(context,p.dhikr,it) && DhikrArt.fits(context,p.dhikr,it,320f,150f,false)}
/** An example of the ring while the widget counts; nothing is counted here. */
private fun example(p: Preferences,d: Dhikr): DhikrSaid? {
    if(DhikrNow.tap(p)!=DhikrTap.COUNT)return null
    val target=if(Adhkar.shortDhikr.any {it.text==d.text} || d.text in p.dhikr.own) p.dhikr.target else d.count
    return DhikrSaid(target/3,target)
}
/** The widget as it stands on the Home Screen. Given [words], these are shown instead of the plan's. */
@Composable internal fun HomePiece(p: Preferences,now: Instant,skip: Int,w: Float,h: Float,modifier: Modifier=Modifier,words: Dhikr?=null) {
    val context=LocalContext.current;val day=previewDay(p);var spoken by remember {mutableStateOf("")}
    val minute=now.epochSecond/60
    DrawnImage(w,h,stringResource(R.string.dhikr_preview_home_23)+": "+spoken,modifier.widthIn(max=420.dp).shadow(8.dp,RoundedCornerShape(24.dp)).background(LocalPalette.current.surface).fillMaxWidth(),p.dhikr,p.accent,p.widgetOpacity,day,skip,minute,words) {
        val d=words ?: DhikrNow.shown(context,p,p.dhikr,now,w,h,skip)
        spoken=DhikrArt.spoken(context,d,p.dhikr)
        DhikrArt.widget(DhikrArt.Look(context,p.dhikr,p,day),d,w,h,example(p,d),density=density(context))
    }
}
/** The two places side by side: under the clock, and on the Home Screen. */
@Composable private fun DhikrStage(p: Preferences,now: Instant,d: Dhikr?) {
    val context=LocalContext.current;val c=LocalPalette.current;val day=previewDay(p);val s=(p.dhikr.accent ?: p.accent).shades;val minute=now.epochSecond/60
    val spoken=if(d==null) "" else DhikrArt.spoken(context,d,p.dhikr)
    Row(Modifier.widthIn(max=520.dp).fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        listOf(true,false).forEach {lock->
            val name=stringResource(if(lock)R.string.dhikr_preview_lock_23 else R.string.dhikr_preview_home_23)
            Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(8.dp)) {
                Box(Modifier.fillMaxWidth().aspectRatio(176f/206).clip(RoundedCornerShape(28.dp))
                    .background(if(lock) Brush.verticalGradient(listOf(s.nightStart,s.nightMid,s.nightEnd)) else Brush.linearGradient(listOf(s.dayStart,s.dark,s.fill)))
                    .border(1.dp,Color.White.copy(alpha=.25f),RoundedCornerShape(28.dp))) {
                    if(d!=null)DrawnImage(176f,206f,"$name: $spoken",Modifier.fillMaxSize(),p.dhikr,p.accent,p.widgetOpacity,day,d,minute) {if(lock) lockScene(context,p,d,now,day) else homeScene(context,p,d,day)}
                }
                FitText(name,color=c.secondary,size=12f)
            }
        }
    }
}
private fun scene(context: Context,draw: android.graphics.Canvas.()->Unit): Bitmap {
    val k=density(context);val b=Bitmap.createBitmap((176*k).toInt(),(206*k).toInt(),Bitmap.Config.ARGB_8888)
    android.graphics.Canvas(b).apply {scale(k,k);draw()};return b
}
private fun lockScene(context: Context,p: Preferences,d: Dhikr,now: Instant,day: Boolean)=scene(context) {
    val text=android.text.TextPaint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {color=android.graphics.Color.WHITE;textAlign=android.graphics.Paint.Align.CENTER;typeface=DhikrFonts.face(context,LockFont.ROUNDED,true)}
    val at=now.atZone(p.city.zoneId)
    text.textSize=11.5f;text.alpha=216
    drawText(Counts.digits(context,at.format(java.time.format.DateTimeFormatter.ofPattern("EEEE d MMMM",context.prayerLocaleNow()))),88f,31f,text)
    // 12-hour clocks on the Lock Screen carry no «am» or «pm».
    text.alpha=255;text.textSize=46f
    drawText(context.prayerTime(now,p).filter {it.isDigit() || it==':'},88f,80f,text)
    // Android shows the widget itself on the lock screen, where the phone allows it: the same card, in its wide shape.
    val look=DhikrArt.Look(context,p.dhikr,p,day);val w=if(DhikrArt.fits(context,p.dhikr,d,250f,112f,false)) 250f else 320f;val h=if(w==250f) 112f else 150f;val k=160f/w
    save();translate(8f,206f-h*k-12f);scale(k,k)
    DhikrArt.paper(this,look,w,h,24f);DhikrArt.face(this,look,d,w,h,example(p,d),true);restore()
}
private fun homeScene(context: Context,p: Preferences,d: Dhikr,day: Boolean)=scene(context) {
    save();translate(16f,12f);clipRect(0f,0f,144f,144f);scale(144f/158,144f/158)
    val look=DhikrArt.Look(context,p.dhikr,p,day)
    DhikrArt.paper(this,look,158f,158f,24f);DhikrArt.face(this,look,d,158f,158f,example(p,d),true);restore()
    // The person's own apps, in outline.
    val paint=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {color=0x57FFFFFF}
    repeat(4) {drawRoundRect(16.5f+it*38.5f,168f,44f+it*38.5f,195.5f,8f,8f,paint)}
}
private fun Context.prayerLocaleNow()=resources.configuration.locales[0]

/** [head] stays under the top of the screen while [content] passes beneath it, and leaves with the end of it. */
@Composable fun Sticky(head: @Composable ()->Unit,content: @Composable ColumnScope.()->Unit) {
    var y by remember {mutableFloatStateOf(Float.MAX_VALUE)};var whole by remember {mutableIntStateOf(0)};var own by remember {mutableIntStateOf(0)}
    val top=WindowInsets.safeDrawing.getTop(LocalDensity.current).toFloat()+with(LocalDensity.current) {8.dp.toPx()}
    Column(Modifier.fillMaxWidth().onGloballyPositioned {y=it.positionInWindow().y;whole=it.size.height},verticalArrangement=Arrangement.spacedBy(14.dp)) {
        Box(Modifier.fillMaxWidth().zIndex(2f).onGloballyPositioned {own=it.size.height}.graphicsLayer {translationY=(top-y).coerceIn(0f,(whole-own).coerceAtLeast(0).toFloat())},contentAlignment=Alignment.Center) {head()}
        content()
    }
}

// ── Choices

@Composable private fun ReadyGrid(plan: DhikrPlan,onPick: (DhikrReady)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val current=DhikrReady.current(plan)
    val counts=remember(plan) {DhikrReady.entries.associateWith {it.count(plan)}}
    val large=LocalDensity.current.fontScale>1.45f
    Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {DhikrReady.entries.chunked(if(large) 1 else 2).forEach {pair->
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            pair.forEach {r->
                val on=r==current;val n=counts.getValue(r);val none=r==DhikrReady.LOVED && n==0
                Row(Modifier.weight(1f).fillMaxHeight().heightIn(min=62.dp).clip(RoundedCornerShape(18.dp)).background(if(on)c.selected else c.surface).border(if(on)2.dp else 1.dp,if(on)c.mint else c.border,RoundedCornerShape(18.dp))
                    .clickable(enabled=!none,role=Role.RadioButton) {onPick(r)}.semantics(mergeDescendants=true) {selected=on}.alpha(if(none).6f else 1f).padding(horizontal=12.dp,vertical=10.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Glyph(when(r) {DhikrReady.MIXED->"layers";DhikrReady.TASBIH->"sparkle";DhikrReady.QURAN->"book";DhikrReady.SUNNAH->"book2";DhikrReady.HOURS->"sunrise";DhikrReady.LOVED->"heart"},c.mint,Modifier.size(22.dp))
                    Column {
                        Text(stringResource(DhikrSay.name(r)),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold,lineHeight=20.sp)
                        Text(if(none) stringResource(R.string.dhikr_loved_none_23) else if(r==DhikrReady.HOURS) stringResource(R.string.dhikr_ready_hours_what_23) else DhikrSay.count(context,n),color=c.secondary,fontSize=12.sp,lineHeight=17.sp)
                    }
                }
            }
            if(pair.size==1 && !large)Spacer(Modifier.weight(1f))
        }
    }}
}
@Composable private fun Papers(p: Preferences,modifier: Modifier=Modifier,onPick: (DhikrPaper)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val day=previewDay(p)
    Row(modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        DhikrPaper.entries.forEach {paper->
            val on=p.dhikr.paper==paper
            Column(Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).clickable(role=Role.RadioButton) {onPick(paper)}.semantics(mergeDescendants=true) {selected=on},horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Box(Modifier.border(if(on)2.5.dp else 1.dp,if(on)c.mint else c.border,RoundedCornerShape(18.dp)).padding(if(on)4.dp else 1.dp).clip(RoundedCornerShape(14.dp))) {
                    val plan=p.dhikr.copy(paper=paper)
                    DrawnImage(72f,72f,null,Modifier.fillMaxWidth(),plan.accent,p.accent,plan.font,day,paper) {
                        val k=density(context);val b=Bitmap.createBitmap((72*k).toInt(),(72*k).toInt(),Bitmap.Config.ARGB_8888)
                        android.graphics.Canvas(b).apply {
                            scale(k,k);val look=DhikrArt.Look(context,plan,p.copy(widgetOpacity=100),day);DhikrArt.paper(this,look,72f,72f,0f)
                            val t=DhikrType(context,plan.font,SAMPLE);t.draw(this,t.forced(60f,40f,8f,14f),6f,16f,60f,40f,true,look.ink.text)
                        }
                        b
                    }
                }
                FitText(stringResource(DhikrSay.paper(paper)),color=if(on)c.text else c.secondary,size=12f,bold=on)
            }
        }
    }
}
private const val SAMPLE="سُبْحَانَ اللَّهِ"
private const val SAMPLE_PRAISE="الْحَمْدُ لِلَّهِ"

/** Najwa's own colour, which follows it wherever it changes, or one for the adhkar alone. */
@Composable private fun Accents(value: Accent?,own: Accent,onPick: (Accent?)->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().padding(vertical=12.dp),horizontalArrangement=Arrangement.spacedBy(4.dp)) {
        (listOf<Accent?>(null)+Accent.entries).forEach {a->
            val on=a==value;val s=(a ?: own).shades
            val name=stringResource(when(a) {null->R.string.system_brand;Accent.JADE->R.string.accent_jade;Accent.SKY->R.string.accent_sky;Accent.GOLD->R.string.accent_gold;Accent.VIOLET->R.string.accent_violet;Accent.ROSE->R.string.accent_rose})
            Column(Modifier.weight(1f).clip(RoundedCornerShape(14.dp)).clickable(role=Role.RadioButton) {onPick(a)}.semantics(mergeDescendants=true) {selected=on}.padding(vertical=6.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Box(Modifier.size(44.dp).border(2.5.dp,if(on)c.mint else Color.Transparent,CircleShape).padding(5.dp).clip(CircleShape).background(Brush.linearGradient(listOf(s.dark,s.fill,s.nightStart))),contentAlignment=Alignment.Center) {
                    if(a==null)androidx.compose.foundation.Image(androidx.compose.ui.res.painterResource(R.drawable.ic_najwa_mark),null,Modifier.size(18.dp),colorFilter=androidx.compose.ui.graphics.ColorFilter.tint(Color.White))
                }
                FitText(name,color=if(on)c.text else c.secondary,size=11f,bold=on)
            }
        }
    }
}
/** The faces, each written in itself. */
@Composable internal fun FontGrid(faces: List<LockFont>,value: LockFont,onPick: (LockFont)->Unit) {
    val c=LocalPalette.current
    Column(Modifier.padding(vertical=12.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        faces.chunked(if(LocalDensity.current.fontScale>1.45f) 2 else 3).forEach {row->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                row.forEach {f->
                    val on=f==value
                    Column(Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(16.dp)).background(if(on)c.selected else c.track.copy(alpha=.35f)).border(if(on)2.dp else 0.dp,if(on)c.mint else Color.Transparent,RoundedCornerShape(16.dp))
                        .clickable(role=Role.RadioButton) {onPick(f)}.semantics(mergeDescendants=true) {selected=on}.padding(vertical=8.dp,horizontal=4.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                        Box(Modifier.height(46.dp),contentAlignment=Alignment.Center) {DhikrWords(SAMPLE_PRAISE,f,19f,spacing=0f,align=TextAlign.Center)}
                        FitText(fontName(f),color=if(on)c.text else c.secondary,size=12f,bold=on)
                    }
                }
                repeat((if(LocalDensity.current.fontScale>1.45f) 2 else 3)-row.size) {Spacer(Modifier.weight(1f))}
            }
        }
    }
}

/** How a widget reaches the screen: at one touch where the launcher can be asked, else in three steps. */
@Composable fun HowToAdd(name: Int,widget: Class<*>) {
    val context=LocalContext.current;val manager=remember {android.appwidget.AppWidgetManager.getInstance(context)}
    val can=remember {runCatching {manager.isRequestPinAppWidgetSupported}.getOrDefault(false)}
    FormGroup(stringResource(R.string.widgets_add_23)) {
        if(can) {LinkRow(stringResource(R.string.widget_add),stringResource(name),glyph="plus") {runCatching {manager.requestPinAppWidget(android.content.ComponentName(context,widget),null,null)}};RowLine()}
        listOf(stringResource(R.string.widget_add_step1),stringResource(R.string.widget_add_step2,stringResource(name)),stringResource(R.string.widget_add_step3)).forEachIndexed {i,s->
            Row(Modifier.padding(vertical=8.dp),horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Text(Counts.format(context,i+1L),color=LocalPalette.current.mint,fontSize=15.sp,fontWeight=FontWeight.Bold);Text(s,color=LocalPalette.current.text,fontSize=14.sp,lineHeight=21.sp)
            }
        }
    }
}

// ── Pages over the page

/** Every dhikr of the chosen sources, each with its switch. */
@Composable private fun DhikrListPage(plan: DhikrPlan,onChange: (DhikrPlan)->Unit,onPicture: (Dhikr)->Unit,onClose: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    var query by rememberSaveable {mutableStateOf("")}
    val key=plainKey(query)
    val groups=remember(plan.sources,plan.own,plan.loved,key) {DhikrSource.entries.filter {it in plan.sources}.map {s->s to DhikrSay.list(s,plan).filter {key.isEmpty() || key in plainKey(it.text+" "+it.source)}}.filter {it.second.isNotEmpty()}}
    OverPage(stringResource(R.string.dhikr_list_title_23),onClose) {
        OutlinedTextField(query,{query=it.take(60)},Modifier.fillMaxWidth().padding(horizontal=18.dp,vertical=6.dp),singleLine=true,shape=RoundedCornerShape(18.dp),placeholder={Text(stringResource(R.string.dhikr_list_search_23),color=c.secondary)},
            leadingIcon={Glyph("search",c.mint,Modifier.size(20.dp))},trailingIcon=if(query.isEmpty()) null else {{RoundButton(stringResource(R.string.log_clear),{query=""},plain=true) {Glyph("close",c.secondary,Modifier.size(18.dp))}}})
        LazyColumn(Modifier.fillMaxSize(),contentPadding=PaddingValues(start=18.dp,end=18.dp,bottom=overBottom())) {
            if(key.isEmpty())item {
                Text(stringResource(R.string.dhikr_list_help_23),color=c.secondary,fontSize=13.sp,modifier=Modifier.padding(vertical=8.dp))
                if(plan.hidden.isNotEmpty())TextButton(onClick={onChange(plan.copy(hidden=emptySet()))}) {Glyph("eye",c.mint,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.dhikr_list_all_23),color=c.mint)}
            }
            groups.forEach {(s,items)->group(context,s,items,plan,onChange,onPicture)}
            if(groups.isEmpty())item {EmptyNote("search",stringResource(if(key.isEmpty())R.string.dhikr_sources_none_23 else R.string.mushaf_search_none))}
        }
    }
}
/** Words without their marks, and with one form of each letter, for searching. */
internal fun plainKey(s: String)=java.text.Normalizer.normalize(s,java.text.Normalizer.Form.NFKD).filter {Character.getType(it)!=Character.NON_SPACING_MARK.toInt() && it!='ـ'}
    .replace('ى','ي').replace('ة','ه').replace("[أإآٱ]".toRegex(),"ا").map {if(it.isDigit()) Character.getNumericValue(it).digitToChar() else it}.joinToString("").lowercase().trim().replace("\\s+".toRegex()," ")

private fun LazyListScope.group(context: Context,s: DhikrSource,list: List<Dhikr>,plan: DhikrPlan,onChange: (DhikrPlan)->Unit,onPicture: (Dhikr)->Unit) {
    item(s.name) {
        val c=LocalPalette.current
        Row(Modifier.fillMaxWidth().padding(top=16.dp,bottom=6.dp)) {Text(stringResource(DhikrSay.title(s)),Modifier.weight(1f).semantics {heading()},color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold);Text(DhikrSay.share(context,DhikrSay.list(s,plan),plan),color=c.secondary,fontSize=13.sp)}
    }
    items(list,{s.name+it.text}) {d->
        val c=LocalPalette.current;val on=d.text !in plan.hidden;var menu by remember {mutableStateOf(false)};val loved=plan.loves(d)
        Column {
            Row(Modifier.fillMaxWidth().clickable(role=Role.Switch) {onChange(plan.copy(hidden=if(on) plan.hidden+d.text else plan.hidden-d.text))}.padding(vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                Column(Modifier.weight(1f).alpha(if(on)1f else .5f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                    DhikrWords(d.text,plan.font,16f,Modifier.fillMaxWidth(),spacing=.5f)
                    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {if(loved)Heart(true,modifier=Modifier.size(14.dp));if(d.source.isNotEmpty())Text(Counts.digits(context,d.source),color=c.secondary,fontSize=12.sp)}
                }
                Box {
                    RoundButton(stringResource(R.string.studio_more_23),{menu=true},plain=true) {Glyph("more",c.secondary,Modifier.size(20.dp))}
                    DropdownMenu(menu,{menu=false}) {
                        DropdownMenuItem({Text(stringResource(if(loved)R.string.dhikr_unlove_23 else R.string.dhikr_love_23))},{menu=false;onChange(plan.loving(d.text,!loved))},leadingIcon={Heart(loved)})
                        DropdownMenuItem({Text(stringResource(R.string.dhikr_picture_23))},{menu=false;onPicture(d)},leadingIcon={Glyph("image",c.mint)})
                    }
                }
                Switch(on,null,colors=SwitchDefaults.colors(checkedTrackColor=c.green))
            }
            HorizontalDivider(color=c.border.copy(alpha=.5f))
        }
    }
}

/** Writes a dhikr or a dua, and shows it as the widget will. */
@Composable private fun DhikrEditor(p: Preferences,now: Instant,old: String?,onKeep: (String)->Unit,onDelete: ()->Unit,onClose: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    var words by rememberSaveable {mutableStateOf(old.orEmpty())};var leaving by remember {mutableStateOf(false)}
    val clean=words.trim();val count=words.codePointCount(0,words.length);val most=300
    fun close() {if(clean!=old.orEmpty())leaving=true else onClose()}
    OverPage(stringResource(if(old==null)R.string.dhikr_own_add_23 else R.string.dhikr_own_edit_23),::close) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start=18.dp,end=18.dp,top=18.dp,bottom=overBottom()),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            OutlinedTextField(words,{words=if(it.codePointCount(0,it.length)<=most) it else it.substring(0,it.offsetByCodePoints(0,most))},Modifier.fillMaxWidth(),minLines=4,maxLines=10,shape=RoundedCornerShape(18.dp),
                placeholder={Text(stringResource(R.string.dhikr_own_hint_23),color=c.secondary)},textStyle=LocalTextStyle.current.copy(fontSize=18.sp,lineHeight=32.sp,textDirection=TextDirection.Content))
            Text(numberText(R.string.day_of_five,count,most),color=if(count>=most)c.amber else c.secondary,fontSize=13.sp)
            Help(stringResource(R.string.dhikr_own_note_23))
            if(clean.isNotEmpty()) {
                HomePiece(p,now,0,338f,158f,words=Dhikr(clean,1,""))
                if(!remember(clean,p.dhikr) {DhikrArt.fitsSmall(context,p.dhikr,Dhikr(clean,1,""))})Help(stringResource(R.string.dhikr_own_long_23))
            }
            MainButton(stringResource(R.string.action_save_23),glyph="check",enabled=clean.isNotEmpty()) {onKeep(clean)}
            if(old!=null)TextButton(onClick=onDelete,Modifier.fillMaxWidth()) {Text(stringResource(R.string.mosque_delete),color=c.coral)}
        }
    }
    if(leaving)AskDialog(stringResource(R.string.unsaved_title),stringResource(R.string.unsaved_text),stringResource(R.string.unsaved_leave),{leaving=false}) {leaving=false;onClose()}
}

/** The picture, its paper and its shape, and one button that sends it. */
@Composable fun DhikrPictureSheet(p: Preferences,d: Dhikr,onClose: ()->Unit) {
    val context=LocalContext.current;val scope=rememberCoroutineScope()
    // The paper of the widget to begin with; what is chosen here is for the picture alone.
    var mine by remember {mutableStateOf(p)}
    var wanted by rememberSaveable {mutableStateOf(DhikrFrame.SQUARE)}
    val square=remember(d,mine.dhikr) {DhikrArt.pictureFits(context,mine.dhikr,d,DhikrFrame.SQUARE)}
    // A long dua is sent tall.
    val frame=if(square) wanted else DhikrFrame.TALL
    var busy by remember {mutableStateOf(false)}
    OverPage(stringResource(R.string.dhikr_picture_23),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(18.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(18.dp)) {
            DrawnImage(frame.width,frame.height,DhikrArt.spoken(context,d,mine.dhikr),Modifier.widthIn(max=if(frame==DhikrFrame.SQUARE) 360.dp else 230.dp).fillMaxWidth().shadow(10.dp,RoundedCornerShape(26.dp)),mine.dhikr,mine.accent,frame) {DhikrArt.picture(context,mine,d,frame,density(context).coerceAtMost(2.5f))}
            if(square)Segments(DhikrFrame.entries.toList(),wanted,{stringResource(if(it==DhikrFrame.SQUARE)R.string.dhikr_frame_square_23 else R.string.dhikr_frame_tall_23)}) {wanted=it}
            Papers(mine) {mine=mine.copy(dhikr=mine.dhikr.copy(paper=it))}
        }
        Box(Modifier.padding(start=18.dp,end=18.dp,top=10.dp,bottom=overBottom())) {
            MainButton(stringResource(R.string.dhikr_picture_send_23),glyph="share",enabled=!busy) {
                busy=true
                scope.launch {
                    val file=withContext(Dispatchers.IO) {runCatching {
                        File(File(context.cacheDir,"shared").apply {mkdirs()},"najwa-dhikr.png").also {f->DhikrArt.picture(context,mine,d,frame).let {b->f.outputStream().use {b.compress(Bitmap.CompressFormat.PNG,100,it)};b.recycle()}}
                    }.getOrNull()}
                    busy=false;if(file!=null)shareImage(context,file,listOf(d.text,Counts.digits(context,d.source)).filter {it.isNotEmpty()}.joinToString("\n\n"))
                }
            }
        }
    }
}
