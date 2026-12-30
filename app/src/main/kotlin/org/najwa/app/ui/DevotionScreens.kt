package org.najwa.app.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.key
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.semantics.heading
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.AdhkarProgressStore
import org.najwa.app.platform.Counts
import org.najwa.app.platform.WorshipRecorder
import org.najwa.app.platform.WorshipSettingsStore
import org.najwa.core.RoutineState
import org.najwa.core.occasion
import org.najwa.app.platform.QuranStore
import org.najwa.app.platform.TasbeehStore
import org.najwa.app.platform.TasbeehWidget
import org.najwa.app.platform.juzOfPage
import java.util.Locale
import kotlin.math.cos
import kotlin.math.sin

/** Set while the tasbeeh screen counts with the volume keys; MainActivity forwards the key presses here. */
object VolumeKeyCounter {@Volatile var onPress: (()->Unit)?=null}

/** Counts in the digits chosen in Appearance. */
private fun n(value: Int)=Counts.format(Counts.lastArabic,value.toLong())

@Composable internal fun OnResume(block: ()->Unit) {
    val lifecycle=LocalLifecycleOwner.current.lifecycle
    val latest by rememberUpdatedState(block)
    DisposableEffect(lifecycle) {
        val observer=LifecycleEventObserver {_,event->if(event==Lifecycle.Event.ON_RESUME)latest()}
        lifecycle.addObserver(observer)
        onDispose {lifecycle.removeObserver(observer)}
    }
}

/** A rounded choice chip. */
@Composable fun Pill(label: String,selected: Boolean,modifier: Modifier=Modifier,glyph: String?=null,onClick: ()->Unit) {
    val c=LocalPalette.current
    Surface(onClick=onClick,shape=CircleShape,color=if(selected)c.green else c.surface,border=BorderStroke(1.dp,if(selected)c.green else c.border),
        modifier=modifier.heightIn(min=44.dp).semantics {this.selected=selected}) {
        Row(Modifier.padding(horizontal=16.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp,Alignment.CenterHorizontally)) {
            if(glyph!=null)Glyph(glyph,if(selected)c.bg else c.mint,Modifier.size(16.dp))
            Text(uiText(label),color=if(selected)c.bg else c.text,fontSize=14.sp,fontWeight=if(selected)FontWeight.Bold else FontWeight.Normal)
        }
    }
}

/** A round icon button with its label underneath. */
@Composable private fun RoundAction(glyph: String,label: String,active: Boolean?=null,onClick: ()->Unit) {
    val c=LocalPalette.current
    Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp),
        modifier=Modifier.widthIn(min=72.dp,max=92.dp).clip(RoundedCornerShape(16.dp)).then(if(active==null) Modifier.clickable(role=Role.Button,onClick=onClick)
            else Modifier.toggleable(active,role=Role.Switch,onValueChange={onClick()})).padding(6.dp)) {
        Box(Modifier.size(52.dp).background(if(active==true)c.green else c.selected,CircleShape),contentAlignment=Alignment.Center) {
            Glyph(glyph,if(active==true)c.bg else c.mint,Modifier.size(22.dp))
        }
        Text(label,color=c.secondary,fontSize=12.sp,lineHeight=16.sp,textAlign=TextAlign.Center)
    }
}

/** A long count is not lost by a touch that chooses something else. */
private const val WORTH=33

// ───────────────────────────── Tasbeeh ─────────────────────────────

@Composable fun TasbeehScreen(onBack: ()->Unit,next: (@Composable ()->Unit)?=null) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var s by remember {mutableStateOf(TasbeehStore.read(context))}
    var today by remember {mutableIntStateOf(TasbeehStore.today(context))}
    var week by remember {mutableIntStateOf(TasbeehStore.week(context))}
    var message by remember {mutableStateOf<String?>(null)}
    var confirmReset by rememberSaveable {mutableStateOf(false)}
    val pulse=remember {Animatable(1f)}
    fun stats() {today=TasbeehStore.today(context);week=TasbeehStore.week(context)}
    // The prayer whose adhkar are still open: the sequence counted now is theirs too.
    var after by remember {mutableStateOf<org.najwa.core.Prayer?>(null)}
    var finished by remember {mutableStateOf(false)}
    var opened by remember {mutableIntStateOf(0)}
    LaunchedEffect(opened,finished) {
        after=kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {runCatching {
            org.najwa.app.platform.DaySnapshot.get(context).next.takeIf {it.kind==org.najwa.core.StepKind.AFTER_PRAYER_ADHKAR}?.prayer
        }.getOrNull()}
    }
    // The home-screen widget may have counted while the app was away.
    OnResume {s=TasbeehStore.read(context);stats();opened++}
    fun change(next: TasbeehStore.State) {s=next;TasbeehStore.write(context,next);TasbeehWidget.update(context)}
    /** Another phrase, target or mode starts its own count; the one already chosen is left as it is. */
    fun take(next: TasbeehStore.State) {s=next;finished=false;TasbeehStore.choose(context,next);TasbeehWidget.update(context)}
    var losing by remember {mutableStateOf<TasbeehStore.State?>(null)}
    fun choose(next: TasbeehStore.State) {if(next.count<s.count && s.count>WORTH)losing=next else take(next)}
    fun tap() {
        val (next,outcome)=TasbeehStore.tap(context,after=after)
        s=next;stats()
        // With no target the ring turns every 33: a firmer pulse there too.
        if(next.haptics)org.najwa.app.platform.CountTouch.felt(context,outcome!=TasbeehStore.Outcome.COUNTED || next.currentTarget==0 && next.count%33==0)
        finished=outcome==TasbeehStore.Outcome.SEQUENCE
        message=when(outcome) {
            TasbeehStore.Outcome.SEQUENCE->context.say(R.string.tasbeeh_sequence_done)
            TasbeehStore.Outcome.ROUND->if(next.sequenceMode) next.currentWords else context.say(R.string.tasbeeh_round_done,n(next.rounds))
            else->message
        }
        scope.launch {pulse.snapTo(1.08f);pulse.animateTo(1f,spring(dampingRatio=Spring.DampingRatioMediumBouncy,stiffness=Spring.StiffnessMedium))}
        TasbeehWidget.update(context);org.najwa.app.platform.DayWidget.update(context)
    }
    LaunchedEffect(message) {if(message!=null) {delay(2600);message=null}}
    // Volume keys count while this screen is open (when chosen).
    val counting by rememberUpdatedState(::tap)
    DisposableEffect(s.volumeKeys) {
        VolumeKeyCounter.onPress=if(s.volumeKeys) {{counting()}} else null
        onDispose {VolumeKeyCounter.onPress=null}
    }
    val view=LocalView.current
    DisposableEffect(s.keepAwake) {view.keepScreenOn=s.keepAwake;onDispose {view.keepScreenOn=false}}

    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.tasbeeh_title),stringResource(R.string.tasbeeh_intro))

    // Mode: the after-prayer sequence, or a fixed target.
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Pill(stringResource(R.string.tasbeeh_after_prayer),s.sequenceMode,glyph="mosque") {if(!s.sequenceMode)choose(s.copy(sequenceMode=true,step=0,count=0))}
        (listOf(33,99,100)+s.target).filter {it>0}.distinct().sorted().plus(0).forEach {t->
            Pill(if(t==0)stringResource(R.string.tasbeeh_open) else n(t),!s.sequenceMode && s.target==t) {if(s.sequenceMode || s.target!=t)choose(s.copy(sequenceMode=false,target=t,count=0))}
        }
    }
    Spacer(Modifier.height(10.dp))
    if(!s.sequenceMode) Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        // Words brought from a dhikr's own page stand first while they are counted.
        if(s.words.isNotEmpty())Pill(s.words,true) {}
        Adhkar.tasbeeh.forEachIndexed {i,phrase->Pill(phrase,s.words.isEmpty() && s.phrase==i) {if(s.phrase!=i || s.words.isNotEmpty())choose(s.copy(phrase=i,words="",count=0))}}
    }
    Spacer(Modifier.height(20.dp))

    val target=s.currentTarget
    val progress=if(target>0) s.count/target.toFloat() else (s.count%33)/33f
    val shown by animateFloatAsState(progress,tween(260),label="tasbeeh")
    val label=numberText(R.string.tasbeeh_tap,s.count)
    Box(Modifier.fillMaxWidth(),contentAlignment=Alignment.Center) {
        Box(Modifier.size(272.dp).scale(pulse.value).clip(CircleShape).clickable(role=Role.Button) {tap()}.semantics {contentDescription=label},
            contentAlignment=Alignment.Center) {
            Canvas(Modifier.fillMaxSize().padding(10.dp)) {
                val w=14.dp.toPx()
                val r=(size.minDimension-w)/2
                val tl=Offset(center.x-r,center.y-r)
                drawCircle(c.selected,r-w/2,center)
                drawArc(c.track,0f,360f,false,tl,Size(r*2,r*2),style=Stroke(w))
                drawArc(c.green,-90f,360f*shown,false,tl,Size(r*2,r*2),style=Stroke(w,cap=StrokeCap.Round))
                // A bead riding at the tip of the ring.
                val a=Math.toRadians(-90.0+360.0*shown)
                drawCircle(c.mint,w*0.75f,Offset(center.x+r*cos(a).toFloat(),center.y+r*sin(a).toFloat()))
            }
            // The ring keeps its size, so the letters inside it grow only as far as it can hold.
            val density=androidx.compose.ui.platform.LocalDensity.current
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(density.density,density.fontScale.coerceAtMost(1.3f))) {
                Column(horizontalAlignment=Alignment.CenterHorizontally) {
                    val long=s.currentWords.length>40
                    Text(s.currentWords,color=c.text,fontSize=(if(long) 14 else 19).sp,lineHeight=(if(long) 23 else 30).sp,textAlign=TextAlign.Center,modifier=Modifier.padding(horizontal=if(long) 48.dp else 36.dp))
                    FitText(n(s.count),Modifier.padding(horizontal=30.dp),c.mint,if(long) 48f else 68f,bold=true,align=TextAlign.Center)
                    Text(if(target>0)stringResource(R.string.tasbeeh_of,n(target)) else stringResource(R.string.tasbeeh_open),color=c.secondary,fontSize=14.sp)
                }
            }
        }
    }
    // The three steps of the after-prayer tasbeeh.
    if(s.sequenceMode) Row(Modifier.fillMaxWidth().padding(top=14.dp),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        TasbeehStore.sequence.forEachIndexed {i,(phrase,count)->
            val fill=when {i<s.step->1f;i==s.step->s.count/count.toFloat();else->0f}
            Column(Modifier.weight(1f),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Box(Modifier.fillMaxWidth().height(6.dp).clip(CircleShape).background(c.track)) {
                    Box(Modifier.fillMaxWidth(fill).fillMaxHeight().background(c.green,CircleShape))
                }
                FitText("${Adhkar.tasbeeh[phrase]} ${n(count)}",color=if(i==s.step)c.mint else c.secondary,size=12f,bold=i==s.step,align=TextAlign.Center)
            }
        }
    }
    Box(Modifier.fillMaxWidth().heightIn(min=34.dp).padding(top=10.dp),contentAlignment=Alignment.Center) {
        Box(Modifier.size(1.dp).semantics {contentDescription=message.orEmpty();liveRegion=androidx.compose.ui.semantics.LiveRegionMode.Polite})
        AnimatedVisibility(message!=null,enter=fadeIn(),exit=fadeOut()) {
            Text(message.orEmpty(),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        }
    }
    // The sequence is done: what comes next today, one tap away.
    if(finished)next?.let {Box(Modifier.padding(bottom=14.dp)) {it()}}
    Text(stringResource(R.string.tasbeeh_stats,n(today),n(week),n(s.total)),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth())
    Spacer(Modifier.height(16.dp))
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceEvenly) {
        RoundAction("undo",stringResource(R.string.tasbeeh_undo)) {s=TasbeehStore.undo(context);stats();TasbeehWidget.update(context);org.najwa.app.platform.DayWidget.update(context)}
        RoundAction("restore",stringResource(R.string.tasbeeh_reset)) {choose(s.copy(count=0,step=0))}
        RoundAction("vibrate",stringResource(R.string.tasbeeh_haptics),s.haptics) {change(s.copy(haptics=!s.haptics))}
        RoundAction("speaker",stringResource(R.string.tasbeeh_volume_short),s.volumeKeys) {change(s.copy(volumeKeys=!s.volumeKeys))}
    }
    Spacer(Modifier.height(18.dp))
    ExpandableSettings(stringResource(R.string.tasbeeh_options),stringResource(R.string.tasbeeh_options_summary)) {
        if(!s.sequenceMode && s.target>0)StepRow(stringResource(R.string.tasbeeh_target_23),s.target.coerceAtLeast(1),1..10_000,label={Counts.format(context,it.toLong())}) {choose(s.copy(sequenceMode=false,step=0,target=it,count=0))}
        PreferenceSwitch(stringResource(R.string.tasbeeh_volume_keys),stringResource(R.string.tasbeeh_volume_keys_help),s.volumeKeys) {change(s.copy(volumeKeys=it))}
        PreferenceSwitch(stringResource(R.string.tasbeeh_keep_awake),stringResource(R.string.tasbeeh_keep_awake_help),s.keepAwake) {change(s.copy(keepAwake=it))}
        PreferenceSwitch(stringResource(R.string.tasbeeh_haptics),stringResource(R.string.tasbeeh_haptics_help),s.haptics) {change(s.copy(haptics=it))}
        Text(stringResource(R.string.tasbeeh_widget_hint),color=c.secondary,fontSize=12.sp)
        TextButton(onClick={confirmReset=true}) {Text(stringResource(R.string.tasbeeh_reset_all),color=c.amber)}
    }
    losing?.let {next->AskDialog(stringResource(R.string.tasbeeh_title),numberText(R.string.tasbeeh_lose_23,s.count),stringResource(R.string.restart_confirm),{losing=null}) {take(next)}}
    if(confirmReset)AlertDialog(onDismissRequest={confirmReset=false},title={Text(stringResource(R.string.tasbeeh_reset_all))},
        text={Text(stringResource(R.string.tasbeeh_reset_all_confirm))},
        confirmButton={TextButton(onClick={confirmReset=false;take(s.copy(count=0,total=0,rounds=0,step=0))}) {Text(stringResource(R.string.tasbeeh_reset_all),color=c.amber)}},
        dismissButton={TextButton(onClick={confirmReset=false}) {Text(stringResource(R.string.action_cancel))}})
}

// ───────────────────────────── Adhkar ─────────────────────────────

enum class AdhkarCategory(val key: String,val title: Int,val glyph: String,val tone: String,val items: ()->List<Dhikr>) {
    MORNING("morning",R.string.adhkar_morning,"sun","amber",{Adhkar.morning}),
    EVENING("evening",R.string.adhkar_evening,"moon","blue",{Adhkar.evening}),
    AFTER_PRAYER("after",R.string.adhkar_after_prayer,"beads","teal",{Adhkar.afterPrayer}),
    SLEEP("sleep",R.string.adhkar_sleep,"bed","violet",{Adhkar.sleep}),
    WAKING("waking",R.string.adhkar_waking,"sunrise","coral",{Adhkar.waking}),
    MOSQUE("mosque",R.string.adhkar_mosque,"mosque","mint",{Adhkar.mosque}),
    ADHAN("adhan",R.string.q19_adhan,"bell","teal",{Adhkar.adhan}),
    RUQYAH("ruqyah",R.string.q19_ruqyah,"shield","pink",{Adhkar.ruqyah}),
}

/**
 * The adhkar tab (a root of the bottom bar). Each dhikr is a card of its own, turned like pages: its text in a
 * classical naskh (Quranic passages in the Complex's font), and under it one large counter. Tapping the card or the
 * counter counts; a finished dhikr turns to the next by itself. A list view keeps the whole category on one page.
 * [ask] changes each time a category is asked for by name; opened from the bar, the adhkar of the moment come first.
 */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable fun AdhkarScreen(initialTab: Int,ask: Int?=null,ways: DhikrWays,at: Int?=null,onSettings: ()->Unit={},onLibrary: (()->Unit)?=null,next: (@Composable ((Int)->Unit)->Unit)?=null) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    val worship=remember {WorshipSettingsStore.read(context)}
    val companion=worship.enabled
    var look by remember {mutableStateOf(org.najwa.app.platform.AdhkarLook.read(context))}
    fun change(l: org.najwa.app.platform.AdhkarLook) {look=l;org.najwa.app.platform.AdhkarLook.write(context,l)}
    val listView=look.list
    var tab by rememberSaveable {mutableIntStateOf(initialTab.coerceIn(0,AdhkarCategory.entries.lastIndex))}
    var answered by rememberSaveable {mutableIntStateOf(-1)}
    var moment by rememberSaveable {mutableStateOf("")}
    // Left open since yesterday or since the last adhan: on coming back, the adhkar of this hour.
    var wake by remember {mutableIntStateOf(0)}
    LaunchedEffect(ask,wake) {
        if(ask==null)return@LaunchedEffect
        val now=kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {runCatching {org.najwa.app.platform.DaySnapshot.get(context).adhkarNow.name}.getOrDefault("")}
        if(ask!=answered && ask>0)tab=initialTab.coerceIn(0,AdhkarCategory.entries.lastIndex)
        else if(now.isNotEmpty() && now!=moment)tab=if(now==org.najwa.core.StepKind.EVENING_ADHKAR.name) 1 else 0
        answered=ask;moment=now
    }
    val category=AdhkarCategory.entries[tab]
    val items=category.items()
    // Another sitting: a new set began, or the counts changed elsewhere.
    var sitting by remember {mutableIntStateOf(0)}
    var remaining by remember(tab,sitting) {begin(context,category);mutableStateOf(AdhkarProgressStore.remaining(context,category.key,items.size) ?: items.map {it.count})}
    var streak by remember(tab) {mutableIntStateOf(AdhkarProgressStore.streak(context,category.key))}
    // Taps that Undo can take back, newest last (this sitting only; every count is already saved).
    val history=remember(tab,sitting) {mutableStateListOf<Pair<Int,Int>>()}
    // Focus (from the companion settings): no numbers or statistics around the dhikr.
    val focus=companion && worship.focus
    var confirmRestart by remember {mutableStateOf(false)}
    LaunchedEffect(tab) {while(true) {delay(20_000);if(remaining.all {it==0} && startsAgain(context,category))sitting++}}
    OnResume {wake++;look=org.najwa.app.platform.AdhkarLook.read(context);if((AdhkarProgressStore.remaining(context,category.key,items.size) ?: items.map {it.count})!=remaining || startsAgain(context,category))sitting++}
    var statusTick by remember {mutableIntStateOf(0)}
    // Dhikr texts use the calm reading colours (paper or night), like the mushaf.
    val appDark=LocalPalette.current.dark
    var mode by remember(appDark) {mutableStateOf(ReadingPrefs.resolve(context,appDark))}
    var styleTick by remember {mutableIntStateOf(0)}
    val r=key(styleTick) {adhkarColors(look.colors,mode)}
    val view=LocalView.current
    DisposableEffect(look.awake) {view.keepScreenOn=look.awake;onDispose {view.keepScreenOn=false}}
    val a=accent("teal");val still=rememberStill()
    val pager=key(tab,sitting) {rememberPagerState((at?.takeIf {tab==initialTab && it in items.indices} ?: remaining.indexOfFirst {it>0}).coerceAtLeast(0)) {items.size}}
    // In the list, the dhikr that was asked for, or the first one not yet said, comes into sight.
    // The next dhikr that slides in by itself is said to who cannot see it move.
    var heard by remember(tab,sitting) {mutableStateOf("")}
    val place=numberText(R.string.path_description,pager.settledPage+1,items.size)
    var before by remember(tab,sitting) {mutableIntStateOf(pager.settledPage)}
    LaunchedEffect(pager.settledPage) {if(!listView && pager.settledPage!=before) {before=pager.settledPage;heard=place}}
    Box(Modifier.size(1.dp).semantics {contentDescription=heard;liveRegion=androidx.compose.ui.semantics.LiveRegionMode.Polite})
    val spots=remember(tab) {List(items.size) {androidx.compose.foundation.relocation.BringIntoViewRequester()}}
    LaunchedEffect(tab,listView,ask) {
        if(!listView)return@LaunchedEffect
        val i=at?.takeIf {tab==initialTab && it in items.indices} ?: remaining.indexOfFirst {it>0}
        if(i>0) {delay(180);spots.getOrNull(i)?.bringIntoView()}
    }
    fun save(next: List<Int>) {
        val before=remaining
        remaining=next
        AdhkarProgressStore.saveRemaining(context,category.key,next)
        streak=AdhkarProgressStore.streak(context,category.key)
        // Worship records follow only changes in which items are complete (a completion, or an undo that reopens one).
        if(companion && before.map {it==0}!=next.map {it==0})WorshipRecorder.onAdhkar(context,category.key,items,next)
        statusTick++
    }
    fun tap(i: Int,all: Boolean=false) {
        val left=remaining.getOrElse(i) {0}
        if(left<=0)return
        val by=if(all) left else 1
        if(look.haptics)org.najwa.app.platform.CountTouch.felt(context,left==by)
        history.add(i to by)
        val next=remaining.toMutableList().also {it[i]=left-by}
        save(next)
        // Finished: after a breath, the next open dhikr slides in.
        if(left==by && look.autoNext) {
            val open=(i+1 until items.size).firstOrNull {next[it]>0} ?: if(listView) null else (0 until i).firstOrNull {next[it]>0}
            if(open!=null)scope.launch {if(listView) {delay(260);spots.getOrNull(open)?.bringIntoView()} else {delay(520);if(still)pager.scrollToPage(open) else pager.animateScrollToPage(open)}}
        }
    }
    fun undo() {
        val (i,by)=history.removeLastOrNull() ?: return
        if(remaining[i]<items[i].count)save(remaining.toMutableList().also {it[i]=(it[i]+by).coerceAtMost(items[i].count)})
        if(!listView)scope.launch {pager.animateScrollToPage(i)}
    }

    /** A new set: what was completed stays recorded; the next full reading is a record of its own. */
    fun restart() {
        AdhkarProgressStore.restart(context,category.key,items.map {it.count})
        org.najwa.app.platform.DayWidget.update(context)
        sitting++;statusTick++
    }

    // Title, with the switch between cards and the list.
    Spacer(Modifier.height(if(listView) 22.dp else 14.dp))
    Row(verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.adhkar_title),color=c.text,fontSize=28.sp,fontWeight=FontWeight.Bold,modifier=Modifier.semantics {heading()})
            // Beside a card stands the counter itself, and it says the same.
            if(listView)Text(stringResource(R.string.adhkar_intro),color=c.secondary,fontSize=13.sp)
        }
        Row(Modifier.clip(CircleShape).background(c.surface).border(1.dp,c.border,CircleShape).padding(3.dp)) {
            listOf(false to stringResource(R.string.adhkar_view_cards),true to stringResource(R.string.adhkar_view_list)).forEach {(list,label)->
                val on=listView==list
                Text(label,Modifier.clip(CircleShape).background(if(on)c.selected else Color.Transparent)
                    .selectable(on,role=Role.Tab) {change(look.copy(list=list))}.heightIn(min=44.dp).wrapContentHeight()
                    .padding(horizontal=12.dp,vertical=7.dp),color=if(on)c.mint else c.secondary,fontSize=12.sp,fontWeight=if(on)FontWeight.Bold else FontWeight.Normal)
            }
        }
    }
    Spacer(Modifier.height(if(listView) 16.dp else 12.dp))
    // The categories as one scrolling row of pills; a tick marks a category finished today.
    val statuses=remember(statusTick) {AdhkarCategory.entries.associateWith {cat->
        val list=cat.items()
        AdhkarProgressStore.remaining(context,cat.key,list.size)?.let {st->RoutineState(st.count {it==0},list.size)}
    }}
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        AdhkarCategory.entries.forEach {cat->
            val selected=cat==category
            // The chosen one is always in sight.
            val spot=remember {androidx.compose.foundation.relocation.BringIntoViewRequester()}
            if(selected)LaunchedEffect(Unit) {spot.bringIntoView()}
            val complete=statuses[cat]?.complete==true
            Row(Modifier.bringIntoViewRequester(spot).clip(CircleShape).background(if(selected)c.mint else c.surface).border(1.dp,if(selected)c.mint else c.border,CircleShape)
                .selectable(selected,role=Role.Tab) {tab=cat.ordinal}.heightIn(min=44.dp).padding(horizontal=14.dp,vertical=9.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
                Glyph(if(complete)"check" else cat.glyph,if(selected)c.bg else c.mint,Modifier.size(17.dp))
                Text(stringResource(cat.title),color=if(selected)c.bg else c.text,fontSize=13.sp,fontWeight=if(selected)FontWeight.Bold else FontWeight.Normal,maxLines=1)
            }
        }
        // All the rest, by its occasion.
        if(onLibrary!=null)Row(Modifier.clip(CircleShape).background(c.surface).border(1.dp,c.border,CircleShape).clickable(role=Role.Button,onClick=onLibrary).heightIn(min=44.dp).padding(horizontal=14.dp,vertical=9.dp),
            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {Glyph("search",c.mint,Modifier.size(17.dp));Text(stringResource(R.string.lib_title_23),color=c.text,fontSize=13.sp,maxLines=1)}
    }
    Spacer(Modifier.height(16.dp))
    // How ruqyah is read, said once above it.
    if(category==AdhkarCategory.RUQYAH)Row(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(18.dp)).background(accent("pink").tint).padding(14.dp),
        horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Glyph("shield",accent("pink").ink,Modifier.size(20.dp))
        Text(stringResource(R.string.q19_ruqyah_intro),Modifier.weight(1f),color=c.text,fontSize=13.sp,lineHeight=20.sp)
    }
    val done=remaining.count {it==0}
    // Where you stand: one segment per dhikr (finished, current, ahead).
    if(!focus) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Row(Modifier.weight(1f),horizontalArrangement=Arrangement.spacedBy(3.dp)) {
                items.indices.forEach {i->
                    val color by androidx.compose.animation.animateColorAsState(when {
                        remaining[i]==0 -> a.ink
                        !listView && i==pager.currentPage -> a.ink.copy(alpha=.45f)
                        else -> c.track
                    },tween(250),label="segment")
                    Box(Modifier.weight(1f).height(5.dp).clip(CircleShape).background(color))
                }
            }
            Text(stringResource(R.string.day_of_five,n(done),n(items.size)),color=c.secondary,fontSize=12.sp)
            if(streak>0)Text(stringResource(R.string.streak_days,n(streak)),color=a.ink,fontSize=11.sp,fontWeight=FontWeight.Bold,
                modifier=Modifier.background(a.tint,CircleShape).padding(horizontal=9.dp,vertical=3.dp))
        }
        Spacer(Modifier.height(14.dp))
    }
    if(done==items.size) {
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=22,selected=true) {
            Row(Modifier.padding(18.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(48.dp).background(c.green,CircleShape),contentAlignment=Alignment.Center) {Glyph(if(companion)"shield" else "check",c.bg,Modifier.size(24.dp))}
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.adhkar_done_title,stringResource(category.title)),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    Text(stringResource(if(companion && (category==AdhkarCategory.MORNING || category==AdhkarCategory.EVENING))R.string.routine_done_blessing else R.string.adhkar_done_text),
                        color=c.secondary,fontSize=13.sp)
                }
            }
        }
    }
    if(done==items.size)next?.let {show->Box(Modifier.padding(bottom=14.dp)) {show {tab=it}}}
    if(!listView) {
        // The card takes what is left between the page's head and the counter, so that the words and their count are seen together.
        val view=androidx.compose.ui.platform.LocalView.current;val density=androidx.compose.ui.platform.LocalDensity.current
        val under=WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()+DOCK_ROOM+COUNTER+28.dp
        var top by remember(done==items.size) {mutableFloatStateOf(cardTop)}
        val room=if(top>0f && view.rootView.height>0) with(density) {(view.rootView.height-top).toDp()}-under else androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp.dp*.42f
        val height=room.coerceIn(250.dp,560.dp)
        HorizontalPager(pager,Modifier.fillMaxWidth().onGloballyPositioned {val y=it.positionInWindow().y;if(y>top) {top=y;if(done<items.size)cardTop=y}}.height(height),pageSpacing=12.dp,key={"$tab-$it"}) {i->
            DhikrCard(items[i],remaining.getOrElse(i) {0},i,items.size,r,a,look,focus,ways,{tap(i,true)}) {tap(i)}
        }
        Spacer(Modifier.height(14.dp))
        // One large counter for the dhikr in view, between previous and next.
        val i=pager.currentPage.coerceIn(0,items.lastIndex)
        Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.SpaceEvenly) {
            RoundIcon("back",stringResource(R.string.adhkar_previous),i>0) {scope.launch {pager.animateScrollToPage(i-1)}}
            DhikrCounter(remaining.getOrElse(i) {0},items[i].count,a,focus) {tap(i)}
            RoundIcon("chevron",stringResource(R.string.adhkar_next),i<items.lastIndex) {scope.launch {pager.animateScrollToPage(i+1)}}
        }
    } else items.forEachIndexed {i,dhikr->
        val left=remaining.getOrElse(i) {0}
        var open by remember(tab,left==0) {mutableStateOf(false)}
        if(left==0 && !open) {
            // Completed: folded to one quiet line, so the next dhikr rises under your finger. A touch unfolds it.
            Row(Modifier.fillMaxWidth().padding(bottom=8.dp).bringIntoViewRequester(spots[i]).clip(RoundedCornerShape(16.dp)).background(c.surface).clickable(onClickLabel=stringResource(R.string.dhikr_open_this_23)) {open=true}
                .semantics(mergeDescendants=true) {stateDescription=context.say(R.string.day_routine_done)}.heightIn(min=48.dp).padding(horizontal=14.dp,vertical=8.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("check",a.ink,Modifier.size(18.dp))
                Text(guideText(dhikr)?.let {stringResource(R.string.guide_label_23)} ?: DhikrTell.name(dhikr),Modifier.weight(1f),color=c.secondary,fontSize=13.sp)
            }
        } else Surface(shape=RoundedCornerShape(22.dp),color=r.page,border=BorderStroke(1.dp,if(left==0)a.ink.copy(alpha=.5f) else r.frame),
            modifier=Modifier.fillMaxWidth().padding(bottom=12.dp).bringIntoViewRequester(spots[i]).then(if(still) Modifier else Modifier.animateContentSize())) {
            Column(Modifier.combinedClickable(role=Role.Button,onLongClickLabel=if(left>1) stringResource(R.string.adhkar_mark_done_23) else null,onLongClick=if(left>1) {{tap(i,true)}} else null) {if(left==0)open=false else tap(i)}
                .padding(horizontal=20.dp,vertical=18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                DhikrSaying(dhikr,look,20f,r,TextAlign.Start)
                Row(verticalAlignment=Alignment.CenterVertically) {
                    DhikrOrigin(dhikr,look,r,Modifier.weight(1f))
                    DhikrMore(dhikr,ways,left) {tap(i,true)}
                    if(left==0)Glyph("check",a.ink) else CountRing(dhikr.count-left,dhikr.count,a)
                }
            }
        }
    }
    // Tools: undo, text size, reading colours and starting over.
    Spacer(Modifier.height(18.dp))
    val bare=PaddingValues(0.dp)
    @OptIn(ExperimentalLayoutApi::class)
    FlowRow(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(20.dp)).padding(horizontal=6.dp,vertical=4.dp),
        horizontalArrangement=Arrangement.SpaceEvenly) {
        val undoLabel=stringResource(R.string.undo)
        TextButton(onClick={undo()},Modifier.size(48.dp).semantics {contentDescription=undoLabel},enabled=history.isNotEmpty(),contentPadding=bare) {Glyph("undo",if(history.isNotEmpty())c.mint else c.track,Modifier.size(20.dp))}
        listOf(-.1f to R.string.adhkar_smaller,.1f to R.string.adhkar_larger).forEach {(by,label)->
            val said=stringResource(label);val to=(Math.round((look.scale+by)*20)/20f).coerceIn(org.najwa.app.platform.AdhkarLook.SCALE)
            TextButton(onClick={change(look.copy(scale=to))},Modifier.size(48.dp),enabled=to!=look.scale,contentPadding=PaddingValues(0.dp)) {Text(if(by<0)"أ−" else "أ+",fontSize=if(by<0)15.sp else 19.sp,modifier=Modifier.semantics {contentDescription=said})}
        }
        if(look.colors)ReadingModeButton(mode) {mode=it;styleTick++}
        val shareLabel=stringResource(R.string.adhkar_share)
        TextButton(onClick={
            val d=items[(if(listView) remaining.indexOfFirst {it>0}.coerceAtLeast(0) else pager.currentPage).coerceIn(0,items.lastIndex)]
            shareDhikr(context,d,guideText(d)?.let {context.say(it)} ?: d.text)
        },Modifier.size(48.dp).semantics {contentDescription=shareLabel},contentPadding=bare) {Glyph("share",c.mint,Modifier.size(18.dp))}
        val restartLabel=stringResource(R.string.adhkar_restart)
        TextButton(onClick={
            // Starting over loses today's progress in this category, so ask first when there is any.
            if(remaining.indices.any {remaining[it]<items[it].count})confirmRestart=true else restart()
        },Modifier.size(48.dp).semantics {contentDescription=restartLabel},contentPadding=bare) {Glyph("restore",c.mint,Modifier.size(18.dp))}
        val settingsLabel=stringResource(R.string.adhkar_settings_23)
        TextButton(onClick=onSettings,Modifier.size(48.dp).semantics {contentDescription=settingsLabel},contentPadding=bare) {Glyph("sliders",c.mint,Modifier.size(18.dp))}
    }
    if(onLibrary!=null)FormGroup {LinkRow(stringResource(R.string.lib_title_23),help=stringResource(R.string.lib_open_line_23,Counts.format(context,remember {org.najwa.app.platform.DhikrLibrary.count(context)}.toLong())),glyph="layers",onClick=onLibrary)}
    Text(stringResource(R.string.adhkar_source_note),color=c.secondary,fontSize=11.sp,modifier=Modifier.padding(top=12.dp))
    if(confirmRestart)AlertDialog(onDismissRequest={confirmRestart=false},title={Text(stringResource(R.string.adhkar_restart))},
        text={Text(stringResource(R.string.restart_confirm_text))},
        confirmButton={TextButton(onClick={
            confirmRestart=false
            restart()
        }) {Text(stringResource(R.string.restart_confirm))}},
        dismissButton={TextButton(onClick={confirmRestart=false}) {Text(stringResource(R.string.action_cancel))}})
}

private fun startsAgain(context: android.content.Context,category: AdhkarCategory)=AdhkarProgressStore.beginsAgain(context,org.najwa.core.DhikrCategory.entries[category.ordinal])
private fun begin(context: android.content.Context,category: AdhkarCategory) {
    if(startsAgain(context,category))AdhkarProgressStore.restart(context,category.key,category.items().map {it.count})
}

/** The dhikr in its own letters; a guidance («say as the muezzin says») in the reader's language, and named as one. */
@Composable private fun DhikrSaying(d: Dhikr,look: org.najwa.app.platform.AdhkarLook,size: Float,r: ReadingColors,align: TextAlign) {
    val guide=guideText(d)
    if(guide!=null)Column(Modifier.fillMaxWidth(),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {Glyph("info",r.muted,Modifier.size(16.dp));Text(stringResource(R.string.guide_label_23),color=r.muted,fontSize=12.sp,fontWeight=FontWeight.Bold)}
        Text(stringResource(guide),color=r.ink,fontSize=(size*.8f*look.scale).sp,lineHeight=(size*1.4f*look.scale).sp)
    } else DhikrWords(d.text,look.font,size*look.scale,Modifier.fillMaxWidth(),look.spacing,r.ink,align)
}
/** When it is said, in the reader's language, and the books it is from. Hiding the sources never hides how it is said. */
@Composable private fun DhikrOrigin(d: Dhikr,look: org.najwa.app.platform.AdhkarLook,r: ReadingColors,modifier: Modifier=Modifier) {
    val arabic=androidx.compose.ui.platform.LocalConfiguration.current.locales[0].language=="ar"
    Column(modifier,verticalArrangement=Arrangement.spacedBy(3.dp)) {
        if(!arabic)occasionText(d)?.let {Text(stringResource(it),color=r.ink,fontSize=12.sp,lineHeight=18.sp,fontWeight=FontWeight.Bold)}
        (if(look.source) d.source else d.occasion.takeIf {arabic || occasionText(d)==null})?.let {Text(Counts.digits(LocalContext.current,it),color=r.muted,fontSize=12.sp,lineHeight=18.sp)}
    }
}

/** One dhikr as a page: its place and repetitions, the text centred, a small ornament, and its source. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable private fun DhikrCard(d: Dhikr,left: Int,index: Int,total: Int,r: ReadingColors,a: Tone,look: org.najwa.app.platform.AdhkarLook,focus: Boolean,ways: DhikrWays,onAll: ()->Unit,onTap: ()->Unit) {
    val finished=left==0
    val shape=RoundedCornerShape(28.dp)
    Surface(shape=shape,color=r.page,border=BorderStroke(1.dp,if(finished)a.ink.copy(alpha=.5f) else r.frame),modifier=Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().combinedClickable(role=Role.Button,onLongClickLabel=if(left>1) stringResource(R.string.adhkar_mark_done_23) else null,onLongClick=if(left>1) onAll else null,onClick=onTap).padding(start=20.dp,end=20.dp,top=16.dp,bottom=10.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                if(!focus)Text(stringResource(R.string.day_of_five,n(index+1),n(total)),color=r.muted,fontSize=12.sp)
                Spacer(Modifier.weight(1f))
                if(finished)Row(Modifier.background(a.tint,CircleShape).padding(horizontal=10.dp,vertical=4.dp),verticalAlignment=Alignment.CenterVertically,
                    horizontalArrangement=Arrangement.spacedBy(5.dp)) {Glyph("check",a.ink,Modifier.size(14.dp));Text(stringResource(R.string.day_routine_done),color=a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)}
                else if(d.count>1)Text(stringResource(R.string.adhkar_times,n(d.count)),color=r.accentInk,fontSize=12.sp,fontWeight=FontWeight.Bold,
                    modifier=Modifier.border(1.dp,r.frame,CircleShape).padding(horizontal=10.dp,vertical=4.dp))
            }
            // Short texts sit in the middle of the card; long ones scroll inside it.
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                val min=maxHeight
                // Words that go on past the edge fade instead of being cut, and the last line rises clear of it.
                val scroll=rememberScrollState();val fade=18.dp
                Column(Modifier.fillMaxSize().graphicsLayer {compositingStrategy=androidx.compose.ui.graphics.CompositingStrategy.Offscreen}.drawWithContent {
                    drawContent()
                    val h=fade.toPx();val black=androidx.compose.ui.graphics.Color.Black
                    if(scroll.value>0)drawRect(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(Color.Transparent,black),0f,h),size=Size(size.width,h),blendMode=androidx.compose.ui.graphics.BlendMode.DstIn)
                    if(scroll.value<scroll.maxValue)drawRect(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(black,Color.Transparent),size.height-h,size.height),Offset(0f,size.height-h),Size(size.width,h),blendMode=androidx.compose.ui.graphics.BlendMode.DstIn)
                }.verticalScroll(scroll)) {
                    Column(Modifier.fillMaxWidth().heightIn(min=min).padding(vertical=14.dp).graphicsLayer {alpha=if(finished).55f else 1f},verticalArrangement=Arrangement.Center) {DhikrSaying(d,look,23f,r,TextAlign.Center)}
                }
            }
            Row(Modifier.fillMaxWidth().padding(vertical=6.dp),verticalAlignment=Alignment.CenterVertically) {
                Box(Modifier.weight(1f).height(1.dp).background(r.frame))
                Box(Modifier.padding(horizontal=10.dp).size(7.dp).graphicsLayer {rotationZ=45f}.background(r.marker))
                Box(Modifier.weight(1f).height(1.dp).background(r.frame))
            }
            Row(verticalAlignment=Alignment.CenterVertically) {DhikrOrigin(d,look,r,Modifier.weight(1f));DhikrMore(d,ways,left,onAll)}
        }
    }
}

/** The large counter: a ring that fills with each repetition, what is left in the middle, a gentle press. */
private val COUNTER=112.dp
/** The bar at the foot of the page, and the air above it. */
private val DOCK_ROOM=82.dp
/** Where the card began when it was last seen: the page opens at its right height at once. */
private var cardTop=0f

@Composable private fun DhikrCounter(left: Int,total: Int,a: Tone,focus: Boolean,onTap: ()->Unit) {
    val c=LocalPalette.current
    val scope=rememberCoroutineScope()
    val press=remember {Animatable(1f)}
    val shown by animateFloatAsState(if(total<=0) 0f else (total-left)/total.toFloat(),tween(240),label="counter")
    val label=stringResource(R.string.adhkar_count_label,n(left))
    Box(Modifier.size(COUNTER).graphicsLayer {scaleX=press.value;scaleY=press.value}.clip(CircleShape)
        .background(androidx.compose.ui.graphics.Brush.radialGradient(listOf(a.tint,c.surface)))
        .clickable(role=Role.Button,onClickLabel=label) {onTap();scope.launch {press.snapTo(.93f);press.animateTo(1f,spring(dampingRatio=.45f,stiffness=600f))}}
        .semantics {contentDescription=label;liveRegion=androidx.compose.ui.semantics.LiveRegionMode.Polite},contentAlignment=Alignment.Center) {
        Canvas(Modifier.fillMaxSize().padding(6.dp)) {
            val w=6.dp.toPx();val rad=size.minDimension/2-w/2
            drawCircle(c.track,rad,style=Stroke(w))
            drawArc(a.ink,-90f,360f*shown,false,Offset(center.x-rad,center.y-rad),Size(rad*2,rad*2),style=Stroke(w,cap=StrokeCap.Round))
        }
        if(left==0)Glyph("check",a.ink,Modifier.size(38.dp))
        // Inside the ring at every size of type: the words narrow before they touch it.
        else Column(Modifier.padding(horizontal=22.dp).padding(bottom=8.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            Text(n(left),color=a.ink,fontSize=34.sp,fontWeight=FontWeight.Bold,lineHeight=38.sp)
            FitText(if(left==total || focus)stringResource(R.string.adhkar_tap_count) else Counts.digits(Counts.lastArabic,stringResource(R.string.path_of,total)),color=c.secondary,size=11f)
        }
    }
}

/** A quiet round button for previous / next. */
@Composable private fun RoundIcon(glyph: String,label: String,enabled: Boolean,onClick: ()->Unit) {
    val c=LocalPalette.current
    Box(Modifier.size(52.dp).clip(CircleShape).background(c.surface).border(1.dp,c.border,CircleShape)
        .clickable(enabled=enabled,role=Role.Button,onClickLabel=label,onClick=onClick).semantics {contentDescription=label},
        contentAlignment=Alignment.Center) {Glyph(glyph,if(enabled)c.mint else c.track,Modifier.size(20.dp))}
}

/** A small ring that fills with each repetition and shows how many are left. */
@Composable private fun CountRing(done: Int,total: Int,a: Tone) {
    val c=LocalPalette.current
    val shown by animateFloatAsState(done/total.toFloat(),tween(220),label="ring")
    Box(Modifier.size(50.dp),contentAlignment=Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val w=4.dp.toPx();val r=size.minDimension/2-w/2
            drawCircle(a.tint,r)
            drawCircle(c.track,r,style=Stroke(w))
            drawArc(a.ink,-90f,360f*shown,false,Offset(center.x-r,center.y-r),Size(r*2,r*2),style=Stroke(w,cap=StrokeCap.Round))
        }
        Text(n(total-done),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
    }
}
