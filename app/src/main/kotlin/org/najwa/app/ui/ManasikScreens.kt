package org.najwa.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.ManasikStore
import org.najwa.app.platform.WorshipDay
import org.najwa.core.Manasik
import org.najwa.core.Manasik.Rite
import org.najwa.core.Preferences

private fun titleOf(s: Manasik.Step)=when(s.rite) {
    Rite.IHRAM -> R.string.man_ihram
    Rite.ENTER -> R.string.man_enter
    // The first tawaf of one who stays in ihram is that of arrival.
    Rite.TAWAF -> if(s.part==Manasik.Part.ARRIVAL) R.string.man_qudum else R.string.man_tawaf
    Rite.MAQAM -> R.string.man_maqam
    Rite.SAI -> R.string.man_sai
    Rite.HAIR -> R.string.man_hair
    Rite.HAJJ_IHRAM -> R.string.man_hajjihram
    Rite.MINA -> R.string.man_mina
    Rite.ARAFAH -> R.string.man_arafah
    Rite.MUZDALIFAH -> R.string.man_muzdalifah
    Rite.AQABAH -> R.string.man_aqabah
    Rite.HADY -> R.string.man_hady
    Rite.IFADAH -> R.string.man_ifadah
    Rite.JAMARAT -> R.string.man_jamarat
    Rite.FAREWELL -> R.string.man_farewell
}
private fun helpOf(s: Manasik.Step)=when(s.rite) {
    Rite.IHRAM -> R.string.man_ihram_help
    Rite.ENTER -> R.string.man_enter_help
    Rite.TAWAF -> R.string.man_tawaf_help
    Rite.MAQAM -> R.string.man_maqam_help
    Rite.SAI -> if(s.part==Manasik.Part.ARRIVAL) R.string.man_sai_early else R.string.man_sai_help
    Rite.HAIR -> R.string.man_hair_help
    Rite.HAJJ_IHRAM -> R.string.man_hajjihram_help
    Rite.MINA -> R.string.man_mina_help
    Rite.ARAFAH -> R.string.man_arafah_help
    Rite.MUZDALIFAH -> R.string.man_muzdalifah_help
    Rite.AQABAH -> R.string.man_aqabah_help
    Rite.HADY -> R.string.man_hady_help
    Rite.IFADAH -> R.string.man_ifadah_help
    Rite.JAMARAT -> R.string.man_jamarat_help
    Rite.FAREWELL -> R.string.man_farewell_help
}
private fun partOf(p: Manasik.Part)=when(p) {
    Manasik.Part.UMRAH -> R.string.man_part_umrah
    Manasik.Part.ARRIVAL -> R.string.man_part_arrival
    Manasik.Part.DAY8 -> R.string.man_part_day8
    Manasik.Part.DAY9 -> R.string.man_part_day9
    Manasik.Part.DAY10 -> R.string.man_part_day10
    Manasik.Part.DAY11 -> R.string.man_part_day11
    Manasik.Part.DAY12 -> R.string.man_part_day12
    Manasik.Part.DAY13 -> R.string.man_part_day13
    Manasik.Part.FAREWELL -> R.string.man_part_farewell
}
private fun glyphOf(r: Rite)=when {
    r.isTawaf || r==Rite.SAI -> "restore"
    r.isStones -> "beads"
    r==Rite.ENTER || r==Rite.MAQAM -> "mosque"
    r==Rite.ARAFAH -> "sun"
    r==Rite.MUZDALIFAH -> "moon"
    r==Rite.MINA -> "home"
    else -> "star"
}

/** Said wherever the guide shows, until a qualified scholar has approved it. */
@Composable private fun ReviewNotice() {
    if(Manasik.APPROVED)return
    val a=accent("amber")
    Row(Modifier.fillMaxWidth().padding(bottom=14.dp).background(a.tint,RoundedCornerShape(18.dp)).padding(14.dp),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Glyph("shield",a.ink,Modifier.size(20.dp))
        Text(stringResource(R.string.man_review),Modifier.weight(1f),color=LocalPalette.current.text,fontSize=13.sp,lineHeight=20.sp)
    }
}

/**
 * Umrah or Hajj as one journey: where you are now, with its counter at hand, then every rite on a timeline grouped
 * by day. Made to be used walking, with one hand: large targets, the next thing always first.
 */
@Composable fun ManasikScreen(p: Preferences,onRite: (String)->Unit,onRules: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val haptics=LocalHapticFeedback.current
    var s by remember {mutableStateOf(ManasikStore.read(context))}
    fun keep(next: org.najwa.core.ManasikState) {ManasikStore.write(context,next);s=next}
    var confirm by remember {mutableStateOf(false)}
    val today=remember {WorshipDay.today(context)}
    val steps=Manasik.steps(s)
    val eighth=remember(s.hajj) {if(s.hajj) Manasik.eighth(today,p) else null}
    BackLink(stringResource(R.string.en_tab_home),onBack)
    PageHeading(stringResource(R.string.man_title),stringResource(R.string.man_card))
    // Umrah or Hajj: one segmented choice.
    Row(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(20.dp)).background(c.surface).padding(4.dp),horizontalArrangement=Arrangement.spacedBy(4.dp)) {
        listOf(false to R.string.man_umrah,true to R.string.man_hajj).forEach {(hajj,label)->
            val on=s.hajj==hajj
            Box(Modifier.weight(1f).heightIn(min=46.dp).clip(RoundedCornerShape(16.dp)).background(if(on) c.green else androidx.compose.ui.graphics.Color.Transparent)
                .clickable(role=Role.Tab) {keep(s.copy(hajj=hajj))}.semantics {selected=on},contentAlignment=Alignment.Center) {
                Text(stringResource(label),color=if(on) c.bg else c.text,fontSize=15.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Medium)
            }
        }
    }
    ReviewNotice()
    if(s.hajj)SettingsCard(stringResource(R.string.man_kind)) {
        val names=mapOf(Manasik.Kind.TAMATTU to R.string.man_tamattu,Manasik.Kind.IFRAD to R.string.man_ifrad,Manasik.Kind.QIRAN to R.string.man_qiran)
        Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {names.forEach {(k,n)->OptionButton(stringResource(n),s.kind==k,Modifier.weight(1f)) {keep(s.copy(kind=k))}}}
        Text(stringResource(when(s.kind) {Manasik.Kind.TAMATTU -> R.string.man_tamattu_help;Manasik.Kind.IFRAD -> R.string.man_ifrad_help;Manasik.Kind.QIRAN -> R.string.man_qiran_help}),color=c.secondary,fontSize=13.sp)
        PreferenceSwitch(stringResource(R.string.man_late),stringResource(R.string.man_dates),s.late) {keep(s.copy(late=it))}
    }
    NowCard(s,steps,onRite,{keep(s.untap(it))}) {step->
        val n=s.count(step)
        keep(s.tap(step))
        haptics.performHapticFeedback(if(n+1==step.rite.count || step.rite==Rite.JAMARAT && (n+1)%7==0) HapticFeedbackType.LongPress else HapticFeedbackType.TextHandleMove)
    }
    // Every rite on one line, from the first to the last; a touch on the circle marks it, on the name opens it.
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
        Column(Modifier.padding(vertical=10.dp)) {
            val next=s.next
            Manasik.Part.entries.filter {part->steps.any {it.part==part}}.forEach {part->
                val date=part.hijriDay?.let {d->eighth?.plusDays(d-8L)}
                Row(Modifier.fillMaxWidth().padding(start=18.dp,end=18.dp,top=10.dp,bottom=2.dp),verticalAlignment=Alignment.CenterVertically) {
                    Text(stringResource(partOf(part)),Modifier.weight(1f).semantics {heading()},color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
                    if(date!=null)Text(if(date==today) stringResource(R.string.man_today) else shortDay(date,"EEEEdMMMM"),color=if(date==today) c.amber else c.secondary,fontSize=12.sp)
                }
                val inPart=steps.filter {it.part==part}
                inPart.forEachIndexed {i,step->
                    TimelineRow(step,s,step==next,first=i==0,last=i==inPart.lastIndex,onToggle={keep(s.with(step,it))}) {onRite(step.id)}
                }
            }
        }
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=20) {Column(Modifier.padding(horizontal=16.dp,vertical=4.dp)) {
        LinkRow("shield",stringResource(R.string.man_rules),onClick=onRules)
    }}
    if(s.started)Action(stringResource(R.string.man_restart),Modifier.fillMaxWidth()) {confirm=true}
    Text(stringResource(R.string.man_sources),color=c.secondary,fontSize=12.sp,lineHeight=19.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(top=12.dp))
    if(confirm)AlertDialog(onDismissRequest={confirm=false},title={Text(stringResource(R.string.man_restart))},text={Text(stringResource(R.string.man_restart_text))},
        confirmButton={TextButton(onClick={confirm=false;keep(s.restarted())}) {Text(stringResource(R.string.man_restart))}},
        dismissButton={TextButton(onClick={confirm=false}) {Text(stringResource(R.string.action_cancel))}})
}

/**
 * The rite to do now. One with rounds or pebbles counts right here, with a large target, so the guide is useful
 * in the crowd without opening another page; the rest opens its page.
 */
@Composable private fun NowCard(s: org.najwa.core.ManasikState,steps: List<Manasik.Step>,onRite: (String)->Unit,onUndo: (Manasik.Step)->Unit,onTap: (Manasik.Step)->Unit) {
    val c=LocalPalette.current
    val next=s.next
    val doneCount=steps.count {it.id in s.done}
    val shape=RoundedCornerShape(28.dp)
    val hero=androidx.compose.ui.graphics.Brush.verticalGradient(if(c.dark) listOf(androidx.compose.ui.graphics.Color(0xFF2E2717),androidx.compose.ui.graphics.Color(0xFF14211D))
        else listOf(androidx.compose.ui.graphics.Color(0xFFF7EBD2),androidx.compose.ui.graphics.Color(0xFFFBF8F0)))
    Column(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(shape).background(hero).border(1.dp,c.amber.copy(alpha=.35f),shape).padding(18.dp),
        verticalArrangement=Arrangement.spacedBy(14.dp)) {
        // The journey in steps: one segment a rite.
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(stringResource(R.string.q19_man_progress,digits(doneCount),digits(steps.size)),Modifier.weight(1f),color=c.amber,fontSize=12.sp,fontWeight=FontWeight.Bold)
            if(next==null)Glyph("check",c.green,Modifier.size(18.dp))
        }
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(3.dp)) {
            steps.forEach {st->Box(Modifier.weight(1f).height(5.dp).clip(CircleShape).background(when {
                st.id in s.done -> c.green
                st==next -> c.amber
                else -> c.track
            }))}
        }
        if(next==null) {
            Text(stringResource(R.string.man_complete),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold)
            return@Column
        }
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
            IconBadge(glyphOf(next.rite),accent("amber"),48)
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.man_next),color=c.secondary,fontSize=12.sp)
                Text(stringResource(titleOf(next)),color=c.text,fontSize=21.sp,fontWeight=FontWeight.Bold)
            }
        }
        val total=next.rite.count
        if(total>0) {
            val n=s.count(next);val jamarat=next.rite==Rite.JAMARAT
            val shown=if(jamarat && n>0) (n-1)%7+1 else n
            val of=stringResource(if(next.rite.isStones) R.string.man_of_pebbles else R.string.man_of_rounds,digits(7))
            val title=stringResource(titleOf(next));val said=digits(shown)+" "+of
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(16.dp)) {
                Box(Modifier.clip(CircleShape).background(c.surface).clickable(role=Role.Button) {onTap(next)}
                    .semantics {contentDescription=title;stateDescription=said}.padding(6.dp)) {
                    RingOf(shown/7f,c.green,118.dp,10.dp) {
                        Text(digits(shown),color=c.text,fontSize=36.sp,fontWeight=FontWeight.Bold,lineHeight=40.sp)
                        Text(of,color=c.secondary,fontSize=10.sp,lineHeight=12.sp,maxLines=1,modifier=Modifier.widthIn(max=70.dp))
                    }
                }
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                    Text(place(next,n),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold,modifier=Modifier.semantics {liveRegion=LiveRegionMode.Polite})
                    Text(stringResource(R.string.q19_man_tap_ring),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                    // A touch too many in the crowd is taken back here.
                    if(n>0)TextButton(onClick={onUndo(next)},contentPadding=PaddingValues(horizontal=0.dp)) {
                        Glyph("undo",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(stringResource(R.string.undo),color=c.mint,fontSize=14.sp)
                    }
                }
            }
        }
        Button(onClick={onRite(next.id)},modifier=Modifier.fillMaxWidth().heightIn(min=50.dp),shape=RoundedCornerShape(18.dp),
            colors=ButtonDefaults.buttonColors(containerColor=c.green,contentColor=c.bg)) {
            Text(stringResource(R.string.q19_man_open_rite),fontSize=15.sp,fontWeight=FontWeight.Bold)
        }
    }
}

/** One rite on the journey's line: its circle (done, now or ahead), name and count. */
@Composable private fun TimelineRow(step: Manasik.Step,s: org.najwa.core.ManasikState,now: Boolean,first: Boolean,last: Boolean,onToggle: (Boolean)->Unit,onOpen: ()->Unit) {
    val c=LocalPalette.current
    val done=step.id in s.done;val n=s.count(step)
    val title=stringResource(titleOf(step));val finish=stringResource(R.string.man_finish)
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(horizontal=12.dp),verticalAlignment=Alignment.CenterVertically) {
        Box(Modifier.width(48.dp).fillMaxHeight(),contentAlignment=Alignment.Center) {
            // The line that joins the rites of one day.
            Column(Modifier.fillMaxHeight().width(2.dp)) {
                Box(Modifier.weight(1f).fillMaxWidth().background(if(first) androidx.compose.ui.graphics.Color.Transparent else c.border))
                Box(Modifier.weight(1f).fillMaxWidth().background(if(last) androidx.compose.ui.graphics.Color.Transparent else c.border))
            }
            Box(Modifier.size(48.dp).clip(CircleShape).toggleable(done,role=Role.Checkbox) {onToggle(it)}.semantics {contentDescription="$title, $finish"},contentAlignment=Alignment.Center) {
                Box(Modifier.size(if(now) 30.dp else 26.dp).background(when {done -> c.green;now -> c.amber;else -> c.surface},CircleShape)
                    .border(if(done || now) 0.dp else 2.dp,c.border,CircleShape),contentAlignment=Alignment.Center) {
                    if(done)Glyph("check",c.bg,Modifier.size(15.dp)) else if(now)Glyph(glyphOf(step.rite),c.bg,Modifier.size(15.dp))
                }
            }
        }
        Row(Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button,onClick=onOpen).heightIn(min=52.dp).padding(horizontal=6.dp),
            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(title,Modifier.weight(1f),color=if(done) c.secondary else c.text,fontSize=15.sp,fontWeight=if(now) FontWeight.Bold else FontWeight.Normal)
            if(n>0 && !done)Text(digits(n)+" / "+digits(step.rite.count),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
            Glyph("chevron",c.secondary,Modifier.size(14.dp))
        }
    }
}

/** One rite: how it is done, what is said, and its counter. */
@Composable fun RiteScreen(id: String,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val step=Manasik.Step.of(id) ?: return
    val haptics=LocalHapticFeedback.current
    var s by remember {mutableStateOf(ManasikStore.read(context))}
    fun keep(next: org.najwa.core.ManasikState) {ManasikStore.write(context,next);s=next}
    val done=step.id in s.done;val total=step.rite.count
    // Walking with the phone in hand: the screen stays on while there is something to count.
    val view=LocalView.current
    DisposableEffect(step) {view.keepScreenOn=total>0;onDispose {view.keepScreenOn=false}}
    BackLink(stringResource(R.string.man_title),onBack)
    Text(stringResource(titleOf(step)),color=c.text,fontSize=26.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(vertical=12.dp))
    if(total>0) {
        val n=s.count(step);val jamarat=step.rite==Rite.JAMARAT
        val shown=if(jamarat && n>0) (n-1)%7+1 else n
        val of=stringResource(if(step.rite.isStones) R.string.man_of_pebbles else R.string.man_of_rounds,digits(7))
        val title=stringResource(titleOf(step));val said=digits(shown)+" "+of
        Column(Modifier.fillMaxWidth().padding(bottom=16.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Box(Modifier.clip(CircleShape).background(c.surface).clickable(enabled=n<total,role=Role.Button) {
                keep(s.tap(step))
                haptics.performHapticFeedback(if(n+1==total || jamarat && (n+1)%7==0) HapticFeedbackType.LongPress else HapticFeedbackType.TextHandleMove)
            }.semantics {contentDescription=title;stateDescription=said}.padding(12.dp)) {
                RingOf(shown/7f,c.green,240.dp,16.dp) {
                    Text(digits(shown),color=c.text,fontSize=76.sp,fontWeight=FontWeight.Bold)
                    Text(of,color=c.secondary,fontSize=15.sp)
                }
            }
            Text(place(step,n),color=c.mint,fontSize=16.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center,modifier=Modifier.semantics {liveRegion=LiveRegionMode.Polite})
            if(n>0)TextButton(onClick={keep(s.untap(step))}) {Glyph("undo",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(stringResource(R.string.undo),color=c.mint)}
        }
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=22) {Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Text(stringResource(helpOf(step)),color=c.text,fontSize=16.sp,lineHeight=27.sp)
        if(step.rite.isTawaf || step.rite==Rite.SAI)Text(stringResource(R.string.man_no_set_dua),color=c.secondary,fontSize=13.sp)
    }}
    Manasik.words(step,s).forEach {d->
        Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=22) {Column(Modifier.fillMaxWidth().padding(18.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Text(d.text,color=c.text,fontSize=23.sp,lineHeight=42.sp,fontFamily=FontFamily.Serif,textAlign=TextAlign.Center,style=LocalTextStyle.current.copy(textDirection=TextDirection.Rtl))
            // Where a supplication is said.
            val note=when {
                d==Manasik.corners -> R.string.man_at_corners
                d==Manasik.takbir -> R.string.man_at_stone
                step.rite==Rite.SAI -> if(d.count>1) R.string.man_at_hills else R.string.man_at_safa
                step.rite.isStones -> R.string.man_each_pebble
                else -> null
            }
            if(note!=null)Text(stringResource(note),color=c.mint,fontSize=13.sp,textAlign=TextAlign.Center)
            Text((if(d.count>1) "× "+digits(d.count)+" · " else "")+d.source,color=c.secondary,fontSize=12.sp)
        }}
    }
    Action(stringResource(if(done) R.string.man_reopen else R.string.man_finish),Modifier.fillMaxWidth(),primary=!done) {keep(s.with(step,!done));if(!done)onBack()}
    Spacer(Modifier.height(14.dp))
    ReviewNotice()
}

/** What comes now, after [n] rounds or pebbles. */
@Composable private fun place(step: Manasik.Step,n: Int): String = when {
    n>=step.rite.count -> stringResource(R.string.man_count_done)
    // Odd rounds go from Safa to Marwah, even ones come back.
    step.rite==Rite.SAI -> stringResource(if(n%2==0) R.string.man_to_marwah else R.string.man_to_safa)
    step.rite==Rite.JAMARAT -> {
        val jamrah=stringResource(listOf(R.string.man_jamrah1,R.string.man_jamrah2,R.string.man_jamrah3)[n/7])
        if(n==7 || n==14) stringResource(R.string.man_stand,jamrah) else jamrah
    }
    n==0 -> stringResource(R.string.man_tap)
    else -> stringResource(R.string.man_go_on,digits(n+1))
}

/** What one in ihram keeps away from. */
@Composable fun IhramRulesScreen(onBack: ()->Unit) {
    val c=LocalPalette.current
    BackLink(stringResource(R.string.man_title),onBack)
    Text(stringResource(R.string.man_rules),color=c.text,fontSize=26.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(vertical=12.dp))
    ReviewNotice()
    listOf(R.string.man_rules_all to R.string.man_rules_all_text,R.string.man_rules_men to R.string.man_rules_men_text,
        R.string.man_rules_women to R.string.man_rules_women_text,R.string.man_rules_allowed to R.string.man_rules_allowed_text).forEach {(title,text)->
        SettingsCard(stringResource(title)) {Text(stringResource(text),color=c.text,fontSize=15.sp,lineHeight=25.sp)}
    }
    Text(stringResource(R.string.man_ask),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
    Text(stringResource(R.string.man_sources),color=c.secondary,fontSize=12.sp,lineHeight=19.sp,modifier=Modifier.padding(top=10.dp))
}

/** Home's way into the journey, and back to where it stopped. */
@Composable fun ManasikCard(onOpen: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val s=remember {ManasikStore.read(context)}
    val steps=Manasik.steps(s);val n=steps.count {it.id in s.done}
    Panel(Modifier.fillMaxWidth().padding(top=12.dp),radius=22) {
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
            IconBadge("restore",accent("amber"),42)
            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                Text(stringResource(R.string.man_title),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                val next=s.next
                Text(if(!s.started) stringResource(R.string.man_card) else if(next!=null) stringResource(R.string.man_next_is,stringResource(titleOf(next))) else stringResource(R.string.man_complete),color=c.secondary,fontSize=12.sp)
                if(s.started)ProgressLine(n/steps.size.coerceAtLeast(1).toFloat(),c.green,height=5.dp)
            }
            Glyph("chevron",c.secondary,Modifier.size(16.dp))
        }
    }
}
