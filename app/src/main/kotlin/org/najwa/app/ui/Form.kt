package org.najwa.app.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import org.najwa.app.R
import org.najwa.core.Prayer
import org.najwa.core.dailyPrayers
import kotlin.math.roundToInt

// The rows every settings page is made of: one look, one height for the finger, and one voice for the screen reader.

/** A group of rows: what they are about above them, and what is worth knowing below. */
@Composable fun FormGroup(title: String?=null,note: String?=null,content: @Composable ColumnScope.()->Unit) = Part {
    val c=LocalPalette.current
    Column(Modifier.fillMaxWidth().padding(bottom=20.dp)) {
        if(title!=null)Text(title,Modifier.padding(start=6.dp,bottom=8.dp).semantics {heading()},color=c.secondary,fontSize=13.sp,fontWeight=FontWeight.Bold)
        Panel(Modifier.fillMaxWidth(),radius=26) {Column(Modifier.padding(horizontal=16.dp,vertical=8.dp),content=content)}
        if(note!=null)Text(note,Modifier.padding(start=6.dp,end=6.dp,top=8.dp),color=c.secondary,fontSize=12.sp,lineHeight=19.sp)
    }
}
@Composable fun RowLine()=HorizontalDivider(color=LocalPalette.current.border.copy(alpha=.55f))

@Composable private fun RowScope.RowText(title: String,help: String?,enabled: Boolean=true) {
    val c=LocalPalette.current
    Column(Modifier.weight(1f).padding(vertical=8.dp),verticalArrangement=Arrangement.spacedBy(2.dp)) {
        Text(title,color=if(enabled)c.text else c.secondary,fontSize=15.sp,fontWeight=FontWeight.Medium)
        if(!help.isNullOrEmpty())Text(help,color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
    }
}
@Composable fun SwitchRow(title: String,checked: Boolean,help: String?=null,glyph: String?=null,enabled: Boolean=true,onChange: (Boolean)->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).toggleable(checked,enabled=enabled,role=Role.Switch,onValueChange=onChange).heightIn(min=52.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        glyph?.let {Glyph(it,c.mint,Modifier.size(20.dp))}
        RowText(title,help,enabled)
        Switch(checked,null,enabled=enabled,colors=silenceSwitchColors(),modifier=Modifier.clearAndSetSemantics {})
    }
}
/** A row that leads somewhere or shows a value; [warn] when what it says needs attention. */
@Composable fun LinkRow(title: String,value: String?=null,help: String?=null,glyph: String?=null,warn: Boolean=false,onClick: (()->Unit)?=null) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).then(if(onClick!=null)Modifier.clickable(role=Role.Button,onClick=onClick) else Modifier.semantics(mergeDescendants=true) {}).heightIn(min=52.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        glyph?.let {Glyph(it,if(warn)c.amber else c.mint,Modifier.size(20.dp))}
        RowText(title,help)
        if(!value.isNullOrEmpty())Text(value,Modifier.widthIn(max=(androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp*.36f).coerceAtMost(260f).dp),color=if(warn)c.amber else c.mint,fontSize=14.sp,fontWeight=FontWeight.Medium,textAlign=TextAlign.End)
        if(onClick!=null)Glyph("chevron",c.secondary,Modifier.size(15.dp))
    }
}
/** One number, less and more. */
@Composable fun StepRow(title: String,value: Int,range: IntRange,step: Int=1,help: String?=null,enabled: Boolean=true,label: @Composable (Int)->String={minutesText(it)},onChange: (Int)->Unit) {
    val c=LocalPalette.current
    // Held down, the number runs, faster the longer it is held; it is kept when the finger leaves it.
    var live by remember(value) {mutableIntStateOf(value)}
    val shown=label(live)
    val less=stringResource(R.string.step_less,title);val more=stringResource(R.string.step_more,title)
    // The next round number, so that 27 steps to 30 and not to 32.
    fun next(up: Boolean,from: Int=value,by: Int=step)=(if(up) (from/by+1)*by else ((from-1)/by)*by).coerceIn(range)
    fun run(up: Boolean,times: Int) {live=next(up,live,if(times<12) step else if(times<32) step*10 else step*100)}
    Row(Modifier.fillMaxWidth().heightIn(min=56.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        RowText(title,help,enabled)
        StepButton("minus",less,enabled && value>range.first,{run(false,it)},{if(live!=value)onChange(live)}) {onChange(next(false))}
        Text(shown,Modifier.widthIn(min=64.dp).semantics {liveRegion=LiveRegionMode.Polite},color=if(enabled)c.mint else c.secondary,fontSize=14.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        StepButton("plus",more,enabled && value<range.last,{run(true,it)},{if(live!=value)onChange(live)}) {onChange(next(true))}
    }
}
@Composable private fun StepButton(glyph: String,label: String,enabled: Boolean,onRun: (Int)->Unit,onStop: ()->Unit,onClick: ()->Unit) {
    val c=LocalPalette.current
    val touch=remember {androidx.compose.foundation.interaction.MutableInteractionSource()}
    val held by touch.collectIsPressedAsState()
    val run by rememberUpdatedState(onRun);val stop by rememberUpdatedState(onStop)
    var ran by remember {mutableStateOf(false)}
    LaunchedEffect(held) {
        if(held) {ran=false;kotlinx.coroutines.delay(450);ran=true;var n=0;while(true) {run(n++);kotlinx.coroutines.delay(90)}}
        else if(ran)stop()
    }
    Surface(onClick={if(!ran)onClick()},interactionSource=touch,enabled=enabled,shape=CircleShape,color=c.selected.copy(alpha=if(enabled)1f else .4f),modifier=Modifier.size(48.dp).padding(3.dp).semantics {contentDescription=label;role=Role.Button}) {
        Box(contentAlignment=Alignment.Center) {Glyph(glyph,if(enabled)c.mint else c.secondary.copy(alpha=.5f),Modifier.size(18.dp))}
    }
}
/** A slider that says its number, moves at once, and is saved when the finger leaves it. */
@Composable fun SlideRow(title: String,value: Int,range: IntRange,step: Int=1,presets: List<Int> = emptyList(),help: String?=null,label: @Composable (Int)->String={minutesText(it)},short: @Composable (Int)->String=label,onLive: (Int)->Unit={},onChange: (Int)->Unit) {
    val c=LocalPalette.current
    var live by remember(value) {mutableIntStateOf(value)}
    // Where the finger found it. [value] itself may follow the finger, for a page that shows the change as it is made.
    var found by remember {mutableStateOf<Int?>(null)}
    val shown=label(live)
    Column(Modifier.fillMaxWidth().padding(vertical=8.dp),verticalArrangement=Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(title,Modifier.weight(1f),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Medium)
            Text(shown,color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold)
        }
        if(help!=null)Text(help,color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
        Slider(live.toFloat(),{if(found==null)found=value;live=((it/step).roundToInt()*step).coerceIn(range);onLive(live)},valueRange=range.first.toFloat()..range.last.toFloat(),onValueChangeFinished={if(live!=found)onChange(live);found=null},
            colors=SliderDefaults.colors(thumbColor=c.green,activeTrackColor=c.green,inactiveTrackColor=c.track),modifier=Modifier.fillMaxWidth().semantics {contentDescription=title;stateDescription=shown})
        if(presets.isNotEmpty())Segments(presets,live,{short(it)}) {live=it;onLive(it);onChange(it)}
    }
}
/**
 * One of a few, all in sight: one tray, and the chosen one filled in it. They share the width, and go on to another line of the
 * same tray when the words are long.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable fun <T> Segments(options: List<T>,value: T?,label: @Composable (T)->String,modifier: Modifier=Modifier,most: Int=Int.MAX_VALUE,onChange: (T)->Unit) {
    val c=LocalPalette.current;val tray=RoundedCornerShape(28.dp)
    FlowRow(modifier.fillMaxWidth().padding(vertical=6.dp).clip(tray).background(c.selected.copy(alpha=if(c.dark).55f else .62f)).border(1.dp,c.border.copy(alpha=.6f),tray).padding(4.dp).selectableGroup(),
        horizontalArrangement=Arrangement.spacedBy(4.dp),verticalArrangement=Arrangement.spacedBy(4.dp),maxItemsInEachRow=most) {
        options.forEach {o->
            val on=o==value;val fill by animateColorAsState(if(on)c.accent.light else c.accent.light.copy(alpha=0f),label="segment");val touch=remember {androidx.compose.foundation.interaction.MutableInteractionSource()}
            // The chosen one rounds itself out among its neighbours; a pressed one draws its corners in.
            Box(Modifier.weight(1f).heightIn(min=48.dp).morph(touch,if(on)24.dp else 14.dp,8.dp).drawBehind {drawRect(fill)}.selectable(on,touch,androidx.compose.foundation.LocalIndication.current,role=Role.RadioButton) {onChange(o)},contentAlignment=Alignment.Center) {
                FitText(label(o),Modifier.padding(horizontal=6.dp,vertical=8.dp),color=if(on)Color.White else c.text,size=14f,bold=on,align=TextAlign.Center)
            }
        }
    }
}
/** One that may be taken with others: tinted and edged when it is in, so that five of them together stay quiet. */
@Composable fun Chip(text: String,on: Boolean,modifier: Modifier=Modifier,radio: Boolean=false,onClick: ()->Unit) {
    val c=LocalPalette.current;val shape=RoundedCornerShape(14.dp)
    Box(modifier.heightIn(min=48.dp).clip(shape).background(if(on)c.mint.copy(alpha=if(c.dark).2f else .12f) else c.selected.copy(alpha=if(c.dark).4f else .42f))
        .border(if(on)1.5.dp else 1.dp,if(on)c.mint else c.border.copy(alpha=.6f),shape)
        .then(if(radio)Modifier.selectable(on,role=Role.RadioButton,onClick=onClick) else Modifier.toggleable(on,role=Role.Checkbox) {onClick()}),contentAlignment=Alignment.Center) {
        FitText(text,Modifier.padding(horizontal=6.dp,vertical=10.dp),color=if(on)c.mint else c.text,size=13.5f,bold=on,align=TextAlign.Center)
    }
}
/** The five prayers, any of them. */
@OptIn(ExperimentalLayoutApi::class)
@Composable fun PrayerChips(selected: Set<Prayer>,onChange: (Set<Prayer>)->Unit) {
    val large=LocalDensity.current.fontScale>1.3f
    FlowRow(Modifier.fillMaxWidth().padding(vertical=6.dp),horizontalArrangement=Arrangement.spacedBy(6.dp),verticalArrangement=Arrangement.spacedBy(6.dp),maxItemsInEachRow=if(large)2 else 5) {
        dailyPrayers.forEach {prayer->Chip(localizedPrayerName(prayer),prayer in selected,Modifier.weight(1f)) {onChange(if(prayer in selected)selected-prayer else selected+prayer)}}
    }
}
/** One of several, chosen from a list. */
@Composable fun <T> MenuRow(title: String,options: List<T>,value: T,label: @Composable (T)->String,help: String?=null,glyph: String?=null,onChange: (T)->Unit) {
    val c=LocalPalette.current
    var open by remember {mutableStateOf(false)}
    LinkRow(title,label(value),help,glyph) {open=true}
    if(open)OptionsDialog(title,options,value,label,{open=false},onChange)
}
/** The list one of several is chosen from: it rises from the foot of the page, under the thumb. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun <T> OptionsDialog(title: String,options: List<T>,value: T,label: @Composable (T)->String,onDismiss: ()->Unit,onChange: (T)->Unit) {
    val c=LocalPalette.current;val sheet=rememberModalBottomSheetState(skipPartiallyExpanded=true);val scope=rememberCoroutineScope()
    ModalBottomSheet(onDismissRequest=onDismiss,sheetState=sheet,containerColor=c.bg,contentColor=c.text,shape=RoundedCornerShape(topStart=32.dp,topEnd=32.dp),dragHandle={BottomSheetDefaults.DragHandle(color=c.secondary.copy(alpha=.5f))}) {
        Text(title,Modifier.padding(start=24.dp,end=24.dp,bottom=12.dp).semantics {heading()},color=c.text,fontSize=22.sp,lineHeight=31.sp,fontWeight=FontWeight.Bold)
        // A long list leaves some of the page in sight above it.
        Column(Modifier.heightIn(max=(androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp*.7f).dp).selectableGroup().verticalScroll(rememberScrollState()).padding(start=16.dp,end=16.dp,bottom=20.dp)) {
            options.forEachIndexed {i,o->ListRow(i,options.size,chosen=o==value,minHeight=56.dp,onClick={scope.launch {sheet.hide()}.invokeOnCompletion {onDismiss();onChange(o)}}) {
                Text(label(o),Modifier.weight(1f),color=if(o==value)c.mint else c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=if(o==value)FontWeight.Bold else FontWeight.Normal)
                if(o==value)Glyph("check",c.mint,Modifier.size(20.dp))
            }}
        }
    }
}
/** Something the phone does not allow yet, and the button that puts it right. */
@Composable fun NoteRow(text: String,action: String?=null,good: Boolean=false,glyph: String=if(good)"check" else "warning",onAction: ()->Unit={}) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().padding(vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Glyph(glyph,if(good)c.mint else c.amber,Modifier.size(20.dp))
        Text(text,Modifier.weight(1f).semantics {liveRegion=LiveRegionMode.Polite},color=c.text,fontSize=13.sp,lineHeight=20.sp)
        if(action!=null)Pill(action,onAction)
    }
}
@Composable fun MainButton(text: String,glyph: String?=null,enabled: Boolean=true,onClick: ()->Unit) {
    val touch=remember {androidx.compose.foundation.interaction.MutableInteractionSource()}
    Button(onClick,Modifier.fillMaxWidth().padding(vertical=4.dp).heightIn(min=56.dp).morph(touch,28.dp,14.dp),enabled=enabled,shape=RectangleShape,colors=solidColors(),interactionSource=touch) {
        glyph?.let {Glyph(it,LocalContentColor.current,Modifier.size(20.dp));Spacer(Modifier.width(10.dp))}
        Text(text,fontSize=16.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
    }
}
/** A page's name, and one quiet line under it. */
@Composable fun FormPage(title: String,intro: String?,back: String,onBack: ()->Unit,content: @Composable ColumnScope.()->Unit) {
    val c=LocalPalette.current
    BackLink(back,onBack)
    Text(title,Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=27.sp,fontWeight=FontWeight.Bold,lineHeight=36.sp)
    if(!intro.isNullOrEmpty())Text(intro,Modifier.padding(top=4.dp),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
    Spacer(Modifier.height(18.dp))
    Column(Modifier.fillMaxWidth(),content=content)
}
@Composable fun minutesText(n: Int)=numberText(R.string.minutes_23,n)
/** «٪٩٥» in the digits chosen in Appearance. */
@Composable fun percentText(n: Int)=org.najwa.app.platform.Counts.digits(androidx.compose.ui.platform.LocalContext.current,"$n%")

/** One day out of [range], from a calendar. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable fun DayPicker(day: java.time.LocalDate,range: ClosedRange<java.time.LocalDate>,onDismiss: ()->Unit,onPick: (java.time.LocalDate)->Unit) {
    fun millis(d: java.time.LocalDate)=d.toEpochDay()*86_400_000L
    val state=androidx.compose.material3.rememberDatePickerState(initialSelectedDateMillis=millis(day.coerceIn(range)),yearRange=range.start.year..range.endInclusive.year,
        selectableDates=object: androidx.compose.material3.SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long)=utcTimeMillis in millis(range.start)..millis(range.endInclusive)
            override fun isSelectableYear(year: Int)=year in range.start.year..range.endInclusive.year
        })
    androidx.compose.material3.DatePickerDialog(onDismissRequest=onDismiss,
        confirmButton={androidx.compose.material3.TextButton(enabled=state.selectedDateMillis!=null,onClick={state.selectedDateMillis?.let {onPick(java.time.LocalDate.ofEpochDay(it/86_400_000L))}}) {Text(stringResource(R.string.action_save))}},
        dismissButton={androidx.compose.material3.TextButton(onClick=onDismiss) {Text(stringResource(R.string.action_cancel))}}) {androidx.compose.material3.DatePicker(state)}
}
