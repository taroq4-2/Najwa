@file:OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)

package org.najwa.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.key.*
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.LocalDate

// The challenge: a question for each day, tests in four levels, what was missed gone over again, and every answer with its
// source. No hasanat are counted for it and nobody is ranked: knowledge is for acting on.

/** Where the challenge's pages lead. [run]: the questions just begun, or left on the way. */
class QuizWays(
    val run: (QuizRun.Kind)->Unit,val page: (Screen)->Unit,val topic: (QuizTopic)->Unit,val paper: (String)->Unit,
    val verse: (String)->Unit,val lesson: (String)->Unit,val mushaf: (ReaderTarget)->Unit,val hifz: ()->Unit,val back: ()->Unit,
) {
    fun end(e: QuizEnd) {QuizModel.end=e;page(Screen.QUIZ_END)}
    fun answers(r: QuizResult) {QuizModel.answersOf=r;page(Screen.QUIZ_ANSWERS)}
}
/** The title and the way back of one of the challenge's pages. */
@Composable private fun QuizHead(title: String,back: String,onBack: ()->Unit) {
    BackLink(back,onBack);Text(title,Modifier.padding(top=4.dp,bottom=14.dp).semantics {heading()},color=LocalPalette.current.text,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
}
@Composable private fun Motto(key: Int=R.string.quiz_motto) {Text(stringResource(key),Modifier.fillMaxWidth().padding(horizontal=12.dp),color=LocalPalette.current.secondary,fontSize=13.sp,lineHeight=21.sp,textAlign=TextAlign.Center)}
@Composable private fun SmallNote(glyph: String,text: String) {val c=LocalPalette.current;Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(8.dp)) {Glyph(glyph,c.amber,Modifier.padding(top=2.dp).size(17.dp));Text(text,color=c.amber,fontSize=13.sp,lineHeight=20.sp)}}
@Composable private fun Heading(text: String) {Text(text,Modifier.padding(top=8.dp).semantics {heading()},color=LocalPalette.current.text,fontSize=18.sp,fontWeight=FontWeight.Bold)}

/** What a card says of questions that wait. */
@Composable private fun waitingTitle(r: QuizRun): String {
    return when(r.kind) {
        QuizRun.Kind.CHILDREN->stringResource(R.string.quiz_kids_title)
        QuizRun.Kind.OWN->ownTitle(r.lesson)
        QuizRun.Kind.LESSON->r.lesson?.let {LearnModel.library?.lesson(it)?.title}?.let {arabicWords(it)} ?: stringResource(R.string.tab_learn)
        QuizRun.Kind.MUSHAF->mushafTitle(r.surah)
        QuizRun.Kind.REVIEW->stringResource(R.string.quiz_resume_review);QuizRun.Kind.PRACTICE->stringResource(R.string.quiz_practise_resume);QuizRun.Kind.FAMILY->stringResource(R.string.quiz_family_resume)
        else->stringResource(R.string.quiz_resume_title)
    }
}
@Composable private fun mushafTitle(surah: Int?): String {
    val name=surah?.let {n->rememberMushaf()?.surahs?.getOrNull(n-1)}?.let {surahName(it)}
    return if(name!=null) stringResource(R.string.h21_m_surah,name) else stringResource(if(surah==null) R.string.link_hifz_title else R.string.quiz_topic_quran)
}
@Composable internal fun surahName(s: Mushaf.Surah)=if(Counts.language(LocalContext.current)=="ar") s.name else s.latin

@Composable fun QuizScreen(day: LocalDate,p: Preferences,praying: PrayerNow?,ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current
    LaunchedEffect(Unit) {QuizModel.load(context);if(QuizModel.runs[QuizRun.Kind.LESSON]!=null)LearnModel.load(context)}
    var choosing by remember {mutableStateOf<QuizLevel?>(null)};var family by remember {mutableStateOf(false)};val scope=rememberCoroutineScope()
    val s=QuizModel.state;val streak=s.streak(day)
    BackLink(stringResource(R.string.tab_learn),ways.back)
    if(!QuizModel.known) {Box(Modifier.fillMaxWidth().height(300.dp),contentAlignment=Alignment.Center) {CircularProgressIndicator(color=c.mint)};return}
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        QuizHero(s,streak)
        if(praying!=null)QuizPrayerNote(praying,p)
        listOf(QuizRun.Kind.TEST,QuizRun.Kind.REVIEW,QuizRun.Kind.PRACTICE,QuizRun.Kind.FAMILY,QuizRun.Kind.MUSHAF,QuizRun.Kind.LESSON,QuizRun.Kind.CHILDREN,QuizRun.Kind.OWN).mapNotNull(QuizModel.runs::get).forEach {r->
            val what=when(r.kind) {QuizRun.Kind.TEST->stringResource(r.level.title)+" · ";QuizRun.Kind.PRACTICE->stringResource(r.question.topic.title)+" · ";else->""}
            QuizResumeCard(waitingTitle(r),what+stringResource(R.string.quiz_question_of,r.at+1,r.questions.size),r.answers.size,r.questions.size,if(r.kind==QuizRun.Kind.TEST) r.level.color() else c.mint) {ways.run(r.kind)}
        }
        QuizModel.question(day)?.let {q->val answered=s.daily[day]
            Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
                QuizDailyFace(q,streak,answered)
                if(answered==null)GatherButton(stringResource(R.string.quiz_daily_answer),false,praying==null) {if(QuizModel.openDaily(day))ways.run(QuizRun.Kind.DAILY)} else QuizToWird(ways.mushaf)
            }}
        }
        Heading(stringResource(R.string.quiz_levels_title))
        if(Counts.language(context)!="ar")Text(stringResource(R.string.quiz_arabic_note),color=c.secondary,fontSize=12.sp)
        val columns=if(largeType()) 1 else if(LocalConfiguration.current.screenWidthDp>=680) 4 else 2
        QuizLevel.entries.chunked(columns).forEach {row->Row(Modifier.height(IntrinsicSize.Max),horizontalArrangement=Arrangement.spacedBy(12.dp)) {row.forEach {l->QuizLevelCard(l,s.best(l),Modifier.weight(1f).fillMaxHeight()) {choosing=l}}}}
        QuizLinkCard("people",stringResource(R.string.quiz_family_title),stringResource(R.string.quiz_family_text)) {family=true}
        if(QuizModel.runs[QuizRun.Kind.CHILDREN]==null)QuizKidsCard {scope.launch {if(QuizModel.learn(context,null))ways.run(QuizRun.Kind.CHILDREN)}}
        QuizOwnCard {ways.page(Screen.KIDS)}
        if(s.missed.isNotEmpty() && QuizModel.runs[QuizRun.Kind.REVIEW]==null)QuizLinkCard("repeat",stringResource(R.string.quiz_review_title),stringResource(R.string.quiz_review_text,digits(s.missed.size)),c.amber,true) {if(QuizModel.review(context))ways.run(QuizRun.Kind.REVIEW)}
        QuizModel.bank?.goals?.takeIf {s.tally.isNotEmpty()}?.let {QuizMasteryCard(s,it,ways.topic)}
        if(s.results.isNotEmpty()) {
            Row(Modifier.padding(top=8.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.quiz_results_title),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
                TextButton({ways.page(Screen.QUIZ_HISTORY)},Modifier.heightIn(min=48.dp)) {Text(stringResource(R.string.quiz_results_all),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)}
            }
            Panel(Modifier.fillMaxWidth()) {s.results.takeLast(3).reversed().forEachIndexed {i,r->if(i>0)RowLine();QuizResultRow(r) {ways.end(QuizEnd.Test(r))}}}
            if(s.certificates.isNotEmpty())QuizLinkCard("medal",stringResource(R.string.quiz_shelf_title),stringResource(R.string.quiz_shelf_count,digits(s.certificates.size+s.completions.size)),c.amber) {ways.page(Screen.QUIZ_SHELF)}
        }
        Spacer(Modifier.height(2.dp));Motto();Motto(R.string.quiz_private)
    }
    choosing?.let {l->QuizStart(l,{choosing=null}) {choosing=null;ways.run(QuizRun.Kind.TEST)}}
    if(family)QuizFamilyStart({family=false}) {family=false;ways.run(QuizRun.Kind.FAMILY)}
}
/** A parent's own lessons, asked in the same way. */
@Composable internal fun QuizOwnCard(onOpen: ()->Unit)=QuizLinkCard("pencil",stringResource(R.string.kids_title_23),stringResource(R.string.kids_card_23),LocalPalette.current.amber,true,onClick=onOpen)
@Composable private fun ownTitle(id: String?): String {val context=LocalContext.current;return remember(id) {KidsStore.find(context,id)?.title}?.takeIf {it.isNotEmpty()} ?: stringResource(R.string.kids_title_23)}
/** Ten easy questions for a child, without time or grade. */
@Composable internal fun QuizKidsCard(onOpen: ()->Unit)=QuizLinkCard("star",stringResource(R.string.quiz_kids_title),stringResource(R.string.quiz_kids_text),LocalPalette.current.amber,true,!QuizModel.preparing,onOpen)
/** Under an answered question of the day: what is left of the portion, for who keeps one. */
@Composable private fun QuizToWird(onRead: (ReaderTarget)->Unit) {
    val context=LocalContext.current;val left=remember {wirdLeft(context)}
    if(left!=null)SoftLink(stringResource(R.string.link_wird_left,Counts.pages(context,left)),"mushaf") {onRead(ReaderTarget(QuranStore.lastViewed(context)))}
}

// ── Before a test ──

@Composable private fun QuizStart(level: QuizLevel,onClose: ()->Unit,onBegun: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();var nothing by remember {mutableStateOf(false)}
    val s=QuizModel.state;val slow=remember {unhurried(context)};val held=remember {AyahMarks.memo(context).isNotEmpty()}
    OverPage(stringResource(R.string.tab_quiz),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=18.dp).padding(bottom=16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            // The level, with its orbits beside its name: the choices start high on the page.
            Row(Modifier.fillMaxWidth().padding(horizontal=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                QuizOrbits(Modifier.size(84.dp),level.upTo(),level.upTo().toSet(),level.color(),true)
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                    Text(stringResource(level.title),Modifier.semantics {heading()},color=c.text,fontSize=26.sp,fontWeight=FontWeight.Bold);Text(stringResource(level.help),color=c.secondary,fontSize=14.sp,lineHeight=21.sp)
                }
            }
            QuizPills("question",stringResource(R.string.quiz_count_title),QuizState.COUNTS,s.count,{stringResource(if(it==10) R.string.quiz_count_10 else R.string.quiz_count_20,digits(it))}) {n->QuizModel.change(context) {it.copy(count=n)}}
            // Nobody who listens or moves by switches is hurried.
            QuizPills("timer",stringResource(R.string.quiz_time_title),QuizState.SECONDS,s.seconds,{if(it==0) stringResource(R.string.quiz_time_none) else stringResource(R.string.quiz_time_s,digits(it))},note=if(slow) stringResource(R.string.quiz_time_voiceover_23) else null) {n->QuizModel.change(context) {it.copy(seconds=n)}}
            QuizTopics(s.topics,note=if(held) stringResource(R.string.link_hifz_first) else null) {t->nothing=false;QuizModel.change(context) {it.copy(topics=t)}}
            QuizModel.available(level,true)?.takeIf {it<s.count}?.let {SmallNote("info",stringResource(R.string.quiz_available,digits(it)))}
            if(QuizModel.runs[QuizRun.Kind.TEST]!=null)SmallNote("shuffle",stringResource(R.string.quiz_replaces))
            if(nothing)SmallNote("question",stringResource(R.string.quiz_none))
        }
        Box(Modifier.padding(horizontal=18.dp).padding(top=8.dp,bottom=overBottom()-10.dp)) {GatherButton(stringResource(R.string.quiz_start),QuizModel.preparing) {scope.launch {if(QuizModel.begin(context,level))onBegun() else nothing=true}}}
    }
}
/** The name written, or the person's place among them. */
@Composable internal fun playerName(names: List<String>,i: Int)=names.getOrNull(i)?.trim()?.takeIf {it.isNotEmpty()} ?: stringResource(R.string.quiz_family_player,digits(i+1))
@Composable private fun playerColor(i: Int)=QuizLevel.entries[i%4].color()
/** Two to four people on one phone, in turns, each with as many questions of the same level. */
@Composable private fun QuizFamilyStart(onClose: ()->Unit,onBegun: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();val before=remember {QuizModel.state.family}
    var people by remember {mutableIntStateOf(before.names.size)};val names=remember {mutableStateListOf<String>().apply {addAll((before.names+listOf("","","","")).take(4))}};var level by remember {mutableStateOf(before.level)};var each by remember {mutableIntStateOf(before.each)};var nothing by remember {mutableStateOf(false)}
    OverPage(stringResource(R.string.quiz_family_title),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=18.dp).padding(bottom=16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            // An orbit for each person.
            Row(Modifier.fillMaxWidth().padding(horizontal=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {QuizOrbits(Modifier.size(84.dp),QuizLevel.entries.take(people),QuizLevel.entries.take(people).toSet(),glides=true);Text(stringResource(R.string.quiz_family_fair),Modifier.weight(1f),color=c.secondary,fontSize=13.5.sp,lineHeight=21.sp)}
            QuizPills("people",stringResource(R.string.quiz_family_who),QuizFamily.PEOPLE.toList(),people,{digits(it)}) {people=it;nothing=false}
            QuizBlock("person",stringResource(R.string.quiz_family_names)) {
                (0 until people).chunked(if(largeType()) 1 else 2).forEach {row->Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {row.forEach {i->val dot=playerColor(i)
                    OutlinedTextField(names[i],{names[i]=if(it.codePointCount(0,it.length)<=24) it else it.substring(0,it.offsetByCodePoints(0,24))},Modifier.weight(1f),singleLine=true,shape=RoundedCornerShape(15.dp),label={Text(stringResource(R.string.quiz_family_player,digits(i+1)),fontSize=12.sp)},
                        leadingIcon={Box(Modifier.size(10.dp).background(dot,CircleShape))},keyboardOptions=KeyboardOptions(imeAction=if(i+1<people) ImeAction.Next else ImeAction.Done))
                };if(row.size==1 && !largeType())Spacer(Modifier.weight(1f))}}
            }
            QuizPills("target",stringResource(R.string.quiz_fact_level),QuizLevel.entries,level,{stringResource(it.title)},most=2) {level=it;nothing=false}
            QuizPills("question",stringResource(R.string.quiz_family_each),QuizFamily.LENGTHS.toList(),each,{digits(it)}) {each=it;nothing=false}
            if(QuizModel.runs[QuizRun.Kind.FAMILY]!=null)SmallNote("shuffle",stringResource(R.string.quiz_replaces))
            if(nothing)SmallNote("question",stringResource(R.string.quiz_none))
        }
        Box(Modifier.padding(horizontal=18.dp).padding(top=8.dp,bottom=overBottom()-10.dp)) {GatherButton(stringResource(R.string.quiz_family_start),QuizModel.preparing) {scope.launch {if(QuizModel.play(context,QuizFamily(names.take(people).map {it.trim()},level,each)))onBegun() else nothing=true}}}
    }
}

// ── One question at a time ──

/** Fills the page by itself: the way on stays under the finger, and no time runs while anything lies over it. */
@Composable fun QuizRunScreen(kind: QuizRun.Kind,p: Preferences,praying: PrayerNow?,/** Something lies over the page. */ covered: Boolean,ways: QuizWays,onLeave: ()->Unit,/** The page that comes after the last question. */ onDone: (Screen)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val haptics=LocalHapticFeedback.current;val still=rememberStill()
    LaunchedEffect(Unit) {QuizModel.load(context)}
    // The last question stays drawn while the page turns to the result.
    var last by remember {mutableStateOf(QuizModel.runs[kind])};val now=QuizModel.runs[kind];SideEffect {if(now!=null)last=now}
    LaunchedEffect(QuizModel.known) {if(QuizModel.known && QuizModel.runs[kind]==null && last==null)onLeave()}
    val run=now ?: last ?: return
    var asking by remember {mutableStateOf(false)};var shown by remember {mutableStateOf(true)};val slow=remember {unhurried(context)}
    val resumed=LocalLifecycleOwner.current.lifecycle
    // Time runs only for a question that is really in front of the person, and never for who listens to it.
    fun clock() {if(shown && !asking && !covered && praying==null && resumed.currentState.isAtLeast(Lifecycle.State.RESUMED))QuizModel.resume(context,kind,!slow) else QuizModel.pause(context,kind)}
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {clock()}
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) {QuizModel.pause(context,kind)}
    LaunchedEffect(asking,covered,praying?.event,run.at) {clock()}
    DisposableEffect(kind) {onDispose {shown=false;QuizModel.pause(context,kind)}}
    fun choose(i: Int?) {
        val r=QuizModel.runs[kind]?.takeIf {it.answer==null} ?: return
        QuizModel.answer(context,kind,i)
        // Found: a glad touch. Missed: a light one, never a buzz of fault.
        haptics.performHapticFeedback(if(i==r.question.answer) HapticFeedbackType.LongPress else HapticFeedbackType.TextHandleMove)
    }
    val deadline=QuizModel.deadline
    LaunchedEffect(deadline) {if(deadline!=null) {delay((deadline-android.os.SystemClock.elapsedRealtime()).coerceAtLeast(0));if(QuizModel.deadline==deadline)choose(null)}}
    fun advance() {haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove);QuizModel.next(context,kind)?.let(onDone)}
    val daily=kind==QuizRun.Kind.DAILY
    fun leave() {if(daily) {QuizModel.end(context,kind);onLeave()} else asking=true}
    BackHandler(!covered) {leave()}
    val title=when(kind) {QuizRun.Kind.TEST->stringResource(run.level.title);QuizRun.Kind.REVIEW->stringResource(R.string.quiz_review_title);QuizRun.Kind.DAILY->stringResource(R.string.quiz_daily_title);QuizRun.Kind.PRACTICE->stringResource(run.question.topic.title);QuizRun.Kind.FAMILY->stringResource(R.string.quiz_family_title);else->waitingTitle(run)}
    val keys=remember {FocusRequester()};LaunchedEffect(Unit) {runCatching {keys.requestFocus()}}
    Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing).focusRequester(keys).focusable().onKeyEvent {e->
        // On a tablet with a keyboard: 1 to 4 to answer, Enter to go on.
        if(e.type!=KeyEventType.KeyUp || covered || asking)false
        else when(e.key) {Key.One->{choose(0);true};Key.Two->{choose(1);true};Key.Three->{choose(2);true};Key.Four->{choose(3);true};Key.Enter->if(QuizModel.runs[kind]?.answer!=null) {advance();true} else false;else->false}
    },horizontalAlignment=Alignment.CenterHorizontally) {
        Row(Modifier.widthIn(max=720.dp).fillMaxWidth().padding(horizontal=8.dp,vertical=4.dp),verticalAlignment=Alignment.CenterVertically) {
            RoundButton(stringResource(if(daily) R.string.common_close else R.string.quiz_leave),::leave,plain=true) {Glyph("close",c.mint)}
            Text(title,Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=18.sp,lineHeight=26.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            Box(Modifier.size(48.dp),contentAlignment=Alignment.Center) {if(deadline!=null)QuizTimer(deadline,run.seconds)}
        }
        run.players?.let {QuizFamilyStrip(run,it)} ?: if(!daily)Column(Modifier.widthIn(max=720.dp).fillMaxWidth().padding(horizontal=20.dp).padding(bottom=6.dp),verticalArrangement=Arrangement.spacedBy(7.dp)) {
            Row(Modifier.fillMaxWidth().clearAndSetSemantics {},verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.quiz_question_of,run.at+1,run.questions.size),Modifier.weight(1f),color=c.text,fontSize=13.sp,fontWeight=FontWeight.Bold)
                Glyph("check",c.mint,Modifier.size(15.dp));Spacer(Modifier.width(4.dp));Text(digits(run.answers.count {it.right}),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
            }
            QuizSteps(run.questions.indices.map {run.answers.getOrNull(it)?.right},run.at)
        } else Unit
        val rtl=LocalLayoutDirection.current==LayoutDirection.Rtl
        AnimatedContent(run.at,Modifier.weight(1f).fillMaxWidth(),transitionSpec={
            if(still) fadeIn(tween(150)) togetherWith fadeOut(tween(150)) else (slideInHorizontally(tween(320)) {if(rtl) -it else it}+fadeIn(tween(320))) togetherWith (slideOutHorizontally(tween(320)) {if(rtl) it else -it}+fadeOut(tween(220)))
        },label="question") {at->if(at in run.questions.indices) {
            val q=run.questions[at];val a=run.answers.getOrNull(at);val below=remember {BringIntoViewRequester()};val scroll=rememberScrollState()
            // The verdict and its source come into sight.
            LaunchedEffect(a!=null) {if(a!=null) {delay(if(still) 60 else 260);below.bringIntoView()}}
            // Missed before, and here again after a while.
            val back=remember(at) {(kind==QuizRun.Kind.TEST || kind==QuizRun.Kind.PRACTICE) && QuizModel.state.missed.any {it.id==q.id}}
            Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(horizontal=18.dp).padding(top=6.dp,bottom=22.dp),horizontalAlignment=Alignment.CenterHorizontally) {Column(Modifier.widthIn(max=720.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                if(praying!=null)QuizPrayerNote(praying,p) {if(daily)QuizModel.end(context,kind);onLeave()}
                QuizQuestionCard(q,back)
                q.options.forEachIndexed {i,text->QuizOption(i,text,q.scripture,leftward(q),if(a==null) OptionSays.WAITING else if(i==q.answer) (if(a.right) OptionSays.RIGHT_CHOSEN else OptionSays.RIGHT) else if(i==a.chosen) OptionSays.WRONG else OptionSays.OTHER) {choose(i)}}
                if(a!=null)Panel(Modifier.fillMaxWidth()) {Column(Modifier.background((if(a.right) c.mint else c.amber).copy(alpha=.07f)).padding(14.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
                    QuizVerdict(a,at,back,Modifier.bringIntoViewRequester(below).semantics {liveRegion=LiveRegionMode.Polite});QuizSource(q,ways)
                }}
            }}
        }}
        AnimatedVisibility(run.answer!=null,Modifier.widthIn(max=720.dp).fillMaxWidth()) {
            val names=run.players
            // The way on: in a family, it names the one the phone goes to.
            val onward=if(names!=null && !run.isLast) stringResource(R.string.quiz_family_turn,playerName(names,(run.at+1)%names.size)) else stringResource(if(daily) R.string.mushaf_done else if(run.isLast) R.string.quiz_see_result else R.string.quiz_next)
            Box(Modifier.padding(horizontal=18.dp,vertical=6.dp)) {MainButton(onward,onClick=::advance)}
        }
    }
    if(asking) {
        val stop=kind==QuizRun.Kind.PRACTICE || kind==QuizRun.Kind.FAMILY
        AlertDialog({asking=false},title={Text(stringResource(if(stop) R.string.quiz_stop_title else R.string.quiz_leave_title))},text={Text(stringResource(R.string.quiz_leave_text))},
            confirmButton={Column(Modifier.fillMaxWidth(),horizontalAlignment=Alignment.End) {
                TextButton({asking=false;onLeave()}) {Text(stringResource(R.string.quiz_leave_later),color=c.mint,fontWeight=FontWeight.Bold)}
                TextButton({asking=false;QuizModel.end(context,kind);onLeave()}) {Text(stringResource(if(stop) R.string.quiz_stop_end else R.string.quiz_leave_end),color=accent("coral").ink)}
                TextButton({asking=false}) {Text(stringResource(R.string.quiz_leave_stay),color=c.text)}
            }})
    }
}
/** Above the question: whose turn it is, and each person's own way so far. */
@Composable private fun QuizFamilyStrip(run: QuizRun,names: List<String>) {
    val c=LocalPalette.current;val n=names.size;val now=run.at%n;val rounds=run.questions.size/n;val shares=QuizFamily.shares(run.answers,n)
    Column(Modifier.widthIn(max=720.dp).fillMaxWidth().padding(horizontal=20.dp).padding(bottom=6.dp),verticalArrangement=Arrangement.spacedBy(9.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.quiz_family_turn,playerName(names,now)),Modifier.weight(1f).semantics {heading();liveRegion=LiveRegionMode.Polite},color=playerColor(now),fontSize=17.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.quiz_family_round,digits(run.at/n+1),digits(rounds)),color=c.secondary,fontSize=13.sp,fontWeight=FontWeight.Bold)
        }
        if(!largeType())Row(horizontalArrangement=Arrangement.spacedBy(6.dp)) {repeat(n) {i->
            val on=i==now;val color=playerColor(i);val shape=RoundedCornerShape(13.dp);val name=playerName(names,i);val state=stringResource(R.string.quiz_right_count,shares[i].count {it.right},shares[i].size)
            Column(Modifier.weight(1f).background(if(on) color.copy(alpha=.12f) else c.surface.copy(alpha=.7f),shape).border(if(on) 1.5.dp else 1.dp,if(on) color.copy(alpha=.8f) else c.border,shape).padding(horizontal=10.dp,vertical=8.dp).clearAndSetSemantics {contentDescription=name;stateDescription=state},verticalArrangement=Arrangement.spacedBy(6.dp)) {
                FitText(name,color=if(on) c.text else c.secondary,size=12f,bold=on)
                Row(horizontalArrangement=Arrangement.spacedBy(if(rounds>5) 2.dp else 3.dp)) {repeat(rounds) {r->val a=shares[i].getOrNull(r)
                    // What was missed is only quieter: nobody is marked in red before the others.
                    Box(Modifier.weight(1f).height(4.dp).background(if(a?.right==true) color else if(a!=null) c.secondary.copy(alpha=.45f) else color.copy(alpha=if(on && r==run.at/n) .42f else .16f),CircleShape))
                }}
            }
        }}
    }
}

// ── The end ──

@Composable fun QuizEndScreen(ways: QuizWays,praying: PrayerNow?) {
    val e=QuizModel.end;val context=LocalContext.current;LaunchedEffect(e==null) {if(e==null)ways.back() else QuizModel.load(context)}
    when(e) {null->{};is QuizEnd.Test->QuizResultPage(e.result,false,praying,ways);is QuizEnd.Review->QuizResultPage(e.result,true,praying,ways);is QuizEnd.Family->QuizFamilyEnd(e,ways);is QuizEnd.OfMushaf->QuizMushafDone(e,ways);is QuizEnd.Learnt->QuizLearnt(e,ways);is QuizEnd.Own->QuizOwnEnd(e,ways)}
}
@Composable private fun QuizResultPage(given: QuizResult,practice: Boolean,praying: PrayerNow?,ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope()
    // As kept, with the name written since; and the certificate for all four levels, when this test was the last one it waited for.
    val r=QuizModel.state.results.firstOrNull {it.id==given.id} ?: given;val whole=QuizModel.state.completions.lastOrNull {x->x.steps.maxByOrNull {it.date}?.result==given.id}
    QuizHead(stringResource(if(practice) R.string.quiz_review_title else R.string.quiz_result_title),stringResource(R.string.tab_quiz),ways.back)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        QuizScore(r,practice)
        if(!practice && whole!=null)QuizLinkCard("seal",stringResource(R.string.quiz_all_title),stringResource(R.string.quiz_all_ready),c.amber,true) {ways.paper(whole.id)}
        if(!practice && r.passed)QuizCertificateCard(QuizPaper.Test(r))
        QuizLinkCard("book2",stringResource(R.string.quiz_answers),stringResource(R.string.quiz_right_count,r.right,r.total)) {ways.answers(r)}
        QuizMissedVerses(r,ways)
        if(!practice)GatherButton(stringResource(R.string.quiz_again),QuizModel.preparing,praying==null) {scope.launch {if(QuizModel.begin(context,r.level))ways.run(QuizRun.Kind.TEST)}}
        if(QuizModel.state.missed.isNotEmpty())SoftLink(stringResource(R.string.quiz_review_title),"repeat") {if(QuizModel.review(context))ways.run(QuizRun.Kind.REVIEW)}
        // Not passed yet: the way on comes first, then a record of having taken part.
        if(!practice && !r.passed) {Text(stringResource(R.string.quiz_pass_note,percentText(60)),Modifier.fillMaxWidth(),color=c.secondary,fontSize=13.sp,lineHeight=20.sp,textAlign=TextAlign.Center);QuizCertificateCard(QuizPaper.Test(r))}
        Motto()
    }
}
/** Every question of a test with what was chosen, what is right, and its source. */
@Composable fun QuizAnswersScreen(ways: QuizWays) {
    val c=LocalPalette.current;val r=QuizModel.answersOf;LaunchedEffect(r==null) {if(r==null)ways.back()};if(r==null)return
    var missed by rememberSaveable(r.id) {mutableStateOf(false)}
    QuizHead(stringResource(R.string.quiz_answers),stringResource(R.string.tab_quiz),ways.back)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        if(r.right in 1 until r.total)SwitchRow(stringResource(R.string.quiz_answers_missed),missed) {missed=it}
        r.answers.forEachIndexed {i,a->if(!missed || !a.right)key(a.question.id) {QuizAnswerCard(i,a,ways)}}
    }
    Spacer(Modifier.height(4.dp))
}
/** The verses behind the questions missed, each opening with its tafsir over the page. */
@Composable private fun QuizMissedVerses(r: QuizResult,ways: QuizWays) {
    val c=LocalPalette.current;val d=rememberMushaf() ?: return;var all by remember(r.id) {mutableStateOf(false)}
    val list=remember(r.id,d) {r.answers.filter {!it.right && it.question.restsOnVerse}.mapNotNull {it.question.verse?.let(d::verseAt)}.distinct()}
    if(list.isEmpty())return
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
        Row(Modifier.padding(bottom=4.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
            SoftBadge("mushaf",c.amber,42);Column(Modifier.weight(1f)) {Text(stringResource(R.string.link_verses_title),Modifier.semantics {heading()},color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold);Text(stringResource(R.string.link_verses_text),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}
        }
        (if(all) list else list.take(3)).forEachIndexed {i,at->val v=d.verses[at]
            if(i>0)RowLine()
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button) {ways.verse("${v.sura}:${v.aya}")}.padding(vertical=6.dp)) {
                RightToLeft {Scripture(v.text.split(' ').let {w->if(w.size>18) w.take(18).joinToString(" ") else v.text},20f,Modifier.fillMaxWidth(),align=TextAlign.Start)}
                Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
                    Text(surahName(d.surahs[v.sura-1])+" · "+digits(v.aya),Modifier.weight(1f),color=c.secondary,fontSize=12.sp);Text(stringResource(R.string.link_read_verse),color=c.mint,fontSize=12.5.sp,fontWeight=FontWeight.Bold);Spacer(Modifier.width(5.dp));Glyph("chevron",c.mint,Modifier.size(12.dp))
                }
            }
        }
        if(!all && list.size>3)TextButton({all=true},Modifier.fillMaxWidth().heightIn(min=48.dp)) {Text(stringResource(R.string.link_show_rest,digits(list.size-3)),color=c.mint,fontWeight=FontWeight.Bold)}
    }}
}
/** The end of a family's challenge: what they reached together first, then each one's own harvest, in the order they played. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun QuizFamilyEnd(e: QuizEnd.Family,ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();var nothing by remember {mutableStateOf(false)}
    val n=e.players.size.coerceAtLeast(1);val r=e.result;val shares=QuizFamily.shares(r.answers,n);val leaders=QuizFamily.leaders(r.answers,n);val even=r.right>0 && shares.map {s->s.count {it.right}}.toSet().size==1;val accent=c.stage(Stage.ADHAN)
    QuizHead(stringResource(R.string.quiz_family_title),stringResource(R.string.tab_quiz),ways.back)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        Column(Modifier.fillMaxWidth().sky(Stage.ADHAN,34).padding(horizontal=18.dp,vertical=18.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
            QuizOrbits(Modifier.size(150.dp),QuizLevel.entries.take(n),QuizLevel.entries.take(n).toSet(),glides=true)
            Text(stringResource(R.string.quiz_family_end_title),Modifier.semantics {heading()},color=accent,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            Text(stringResource(R.string.quiz_family_end_text,digits(r.right),digits(r.total)),color=c.cardText,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            Text(stringResource(if(even) R.string.quiz_family_even else R.string.quiz_family_gain),color=c.cardDetail,fontSize=14.5.sp,lineHeight=22.sp,textAlign=TextAlign.Center)
        }
        Panel(Modifier.fillMaxWidth()) {repeat(n) {i->
            if(i>0)RowLine()
            val right=shares[i].filter {it.right};val topics=QuizTopic.entries.filter {t->right.any {it.question.topic==t}}.map {stringResource(it.title)};val color=playerColor(i)
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants=true) {}.padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
                // Whoever found none has no number put beside their name.
                Ring(right.size/maxOf(shares[i].size,1).toFloat(),color,Modifier.size(48.dp),4.dp) {if(right.isEmpty())Glyph("leaf",color,Modifier.size(18.dp)) else Text(digits(right.size),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)}
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                    Text(playerName(e.players,i),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    Text(if(topics.isEmpty()) stringResource(R.string.quiz_family_took) else stringResource(R.string.quiz_family_harvest,topics.joinToString(if(Counts.language(context) in setOf("ar","ur")) "، " else ", ")),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)
                    if(i in leaders)Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(4.dp)) {Glyph("medal",c.amber,Modifier.size(14.dp));Text(stringResource(R.string.quiz_family_most),color=c.amber,fontSize=12.5.sp,fontWeight=FontWeight.Bold)}
                }
            }
        }}
        // The same people, with other questions.
        GatherButton(stringResource(R.string.quiz_family_again),QuizModel.preparing) {scope.launch {if(QuizModel.play(context,QuizFamily(e.players,r.level,maxOf(r.total/n,1))))ways.run(QuizRun.Kind.FAMILY) else nothing=true}}
        SoftLink(stringResource(R.string.quiz_answers),"book2") {ways.answers(r)}
        if(nothing)SmallNote("question",stringResource(R.string.quiz_none))
        Motto(R.string.quiz_family_note)
    }
}
/** After questions about a surah or one's memorisation: no grade, the verses to go back to, and the way back to the mushaf. */
@Composable private fun QuizMushafDone(e: QuizEnd.OfMushaf,ways: QuizWays) {
    val context=LocalContext.current;val scope=rememberCoroutineScope();val d=rememberMushaf();val r=e.result;val title=mushafTitle(e.surah);val s=e.surah?.let {d?.surahs?.getOrNull(it-1)}
    // The page to recite again: that of the first verse missed.
    val weak=if(e.surah!=null || d==null) null else r.answers.firstOrNull {!it.right}?.question?.verse?.let(d::verseAt)?.let(d::pageOf)
    QuizHead(title,stringResource(R.string.tab_quiz),ways.back)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        QuizDoneCard(r,title);QuizMissedVerses(r,ways)
        MainButton(if(s!=null) stringResource(R.string.link_read_surah,surahName(s)) else if(weak!=null) stringResource(R.string.link_hifz_review,digits(weak)) else stringResource(R.string.memo_title_23),"mushaf") {
            // To the verse one came from, the surah's beginning, or the page to recite.
            if(s!=null && d!=null) {val v=QuizModel.from?.takeIf {d.verses.getOrNull(it)?.sura==s.number} ?: s.start;ways.mushaf(ReaderTarget(d.pageOf(v),v))}
            else if(weak!=null)ways.mushaf(ReaderTarget(weak,memorise=true)) else ways.hifz()
        }
        SoftLink(stringResource(R.string.link_more),"repeat") {scope.launch {if(QuizModel.ask(context,e.surah,QuizModel.from))ways.run(QuizRun.Kind.MUSHAF)}}
        SoftLink(stringResource(R.string.quiz_answers),"book2") {ways.answers(r)}
    }
}
/** After questions about a lesson, or a child's ten: no grade, what is worth reading again, and the way on. */
@Composable private fun QuizOwnEnd(e: QuizEnd.Own,ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();val r=e.result
    QuizHead(ownTitle(e.lesson),stringResource(R.string.kids_title_23),ways.back)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        QuizKidsDone(r)
        GatherButton(stringResource(R.string.kids_again_23),false) {scope.launch {if(QuizModel.own(context,e.lesson))ways.run(QuizRun.Kind.OWN)}}
        SoftLink(stringResource(R.string.quiz_answers),"book2") {ways.answers(r)}
    }
}
/** The child's stars, and a kind word. */
@Composable private fun QuizKidsDone(r: QuizResult) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.fillMaxWidth().background(c.amber.copy(alpha=.08f)).padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(12.dp)) {
        val stars=starsOf(r);QuizStars(stars)
        Text(stringResource(when(stars) {3->R.string.quiz_kids_end_3;2->R.string.quiz_kids_end_2;else->R.string.quiz_kids_end_1}),Modifier.semantics {heading()},color=c.text,fontSize=22.sp,lineHeight=32.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        Text(stringResource(R.string.quiz_right_count,r.right,r.total),color=c.secondary,fontSize=15.sp)
    }}
}
@Composable private fun QuizLearnt(e: QuizEnd.Learnt,ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();val r=e.result;val id=e.lesson
    LaunchedEffect(Unit) {if(id!=null)LearnModel.load(context)}
    val library=LearnModel.library
    QuizHead(stringResource(if(id==null) R.string.quiz_kids_title else R.string.tab_learn),stringResource(R.string.tab_quiz),ways.back)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        if(id!=null)QuizDoneCard(r,library?.lesson(id)?.title?.let {arabicWords(it)} ?: stringResource(R.string.tab_learn))
        else QuizKidsDone(r)
        QuizMissedVerses(r,ways)
        if(id!=null) {
            MainButton(stringResource(R.string.learn_back_lesson),"learn") {ways.lesson(id)}
            val next=library?.after(id)
            if((QuizModel.bank?.about(id)?.size ?: 0)>r.total)SoftLink(stringResource(R.string.link_more),"repeat") {scope.launch {if(QuizModel.learn(context,id))ways.run(QuizRun.Kind.LESSON)}}
            else if(next!=null)SoftLink(stringResource(R.string.learn_after)+": "+arabicWords(next.title),"next") {ways.lesson(next.id)}
        } else GatherButton(stringResource(R.string.quiz_kids_again),QuizModel.preparing) {scope.launch {if(QuizModel.learn(context,null))ways.run(QuizRun.Kind.CHILDREN)}}
        SoftLink(stringResource(R.string.quiz_answers),"book2") {ways.answers(r)}
    }
}

// ── What is known, and how it went ──

/** The subjects on the challenge's page: each with its four levels, opening its own page. */
@Composable private fun QuizMasteryCard(s: QuizState,goals: Map<QuizTopic,List<Int>>,onOpen: (QuizTopic)->Unit) {
    val c=LocalPalette.current;val all=remember(s.memory,goals) {s.mastery(goals)}
    Heading(stringResource(R.string.quiz_strengths_title));Text(stringResource(R.string.quiz_strengths_hint),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)
    Panel(Modifier.fillMaxWidth()) {QuizTopic.entries.forEachIndexed {i,t->
        val known=all[t].orEmpty();val goal=goals[t].orEmpty();val asked=(s.tally[t]?.second ?: 0)>0;if(i>0)RowLine()
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onOpen(t)}.heightIn(min=60.dp).padding(horizontal=14.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            SoftBadge(t.glyph,if(asked) c.mint else c.secondary,36)
            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically) {Text(stringResource(t.title),Modifier.weight(1f),color=c.text,fontSize=14.5.sp,fontWeight=FontWeight.Bold);Text(if(asked) stringResource(R.string.day_of_five,digits(known.sum()),digits(goal.sum())) else stringResource(R.string.quiz_topic_waiting),color=c.secondary,fontSize=12.sp)}
                QuizLevelBars(known,goal)
            }
            Glyph("chevron",c.secondary,Modifier.size(14.dp))
        }
    }}
}
/** One subject: how far each level is known, and practice in it without time or grade. */
@Composable fun QuizTopicScreen(topic: QuizTopic,ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();LaunchedEffect(Unit) {QuizModel.load(context)}
    val goals=QuizModel.bank?.goals.orEmpty();val goal=goals[topic].orEmpty();val known=remember(QuizModel.state.memory,goals) {QuizModel.state.mastery(goals)[topic].orEmpty()}
    var nothing by remember {mutableStateOf(false)};var chosen by remember {mutableStateOf<QuizLevel?>(null)};val done=QuizModel.practised?.takeIf {it.answers.firstOrNull()?.question?.topic==topic}
    fun practise(l: QuizLevel) {nothing=false;chosen=l;scope.launch {if(QuizModel.practise(context,topic,l)) {QuizModel.practised=null;ways.run(QuizRun.Kind.PRACTICE)} else nothing=true}}
    BackLink(stringResource(R.string.tab_quiz)) {QuizModel.practised=null;ways.back()}
    if(goal.isEmpty())return
    val next=nextLevel(known,goal);val accent=c.stage(Stage.ADHAN);val tally=QuizModel.state.tally[topic] ?: (0 to 0)
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        if(done!=null)Panel(Modifier.fillMaxWidth()) {Column(Modifier.background(c.mint.copy(alpha=.07f)).padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Row(Modifier.semantics(mergeDescendants=true) {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {SoftBadge("seal",size=42);Column(Modifier.weight(1f)) {Text(stringResource(R.string.quiz_practised),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold);Text(stringResource(R.string.quiz_right_count,done.right,done.total),color=c.secondary,fontSize=14.sp)}}
            SoftLink(stringResource(R.string.quiz_answers),"book2") {ways.answers(done)}
        }}
        Column(Modifier.fillMaxWidth().sky(Stage.ADHAN,32).padding(horizontal=20.dp,vertical=18.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            BesideOrAbove(content={m->Column(m,verticalArrangement=Arrangement.spacedBy(5.dp)) {
                Glyph(topic.glyph,accent,Modifier.size(24.dp));Text(stringResource(topic.title),Modifier.semantics {heading()},color=c.cardText,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
                Text(if(known.all {it==0}) stringResource(R.string.quiz_mastery_new) else stringResource(R.string.quiz_known_of,digits(known.sum()),digits(goal.sum())),color=c.cardText,fontSize=14.sp,lineHeight=21.sp)
                if(tally.second>0)Text(stringResource(R.string.quiz_right_count,tally.first,tally.second),color=c.cardDetail,fontSize=12.5.sp)
            }}) {QuizOrbits(Modifier.size(122.dp),lit=QuizLevel.entries.filter {wellKnown(known[it.ordinal],goal[it.ordinal])}.toSet(),glides=true)}
            GatherButton(stringResource(R.string.quiz_practise),QuizModel.preparing && chosen==next) {practise(next)}
            Text(stringResource(R.string.quiz_practise_text,stringResource(next.title)),Modifier.fillMaxWidth(),color=c.cardDetail,fontSize=12.5.sp,lineHeight=19.sp,textAlign=TextAlign.Center)
            if(nothing)SmallNote("question",stringResource(R.string.quiz_none))
        }
        Heading(stringResource(R.string.quiz_levels_title))
        QuizLevel.entries.filter {goal[it.ordinal]>0}.forEach {l->val n=known[l.ordinal];val g=goal[l.ordinal];val color=l.color()
            Panel(Modifier.fillMaxWidth()) {Row(Modifier.fillMaxWidth().clickable(!QuizModel.preparing,role=Role.Button) {practise(l)}.padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
                if(!largeType())QuizOrbits(Modifier.size(56.dp),l.upTo(),if(wellKnown(n,g)) l.upTo().toSet() else emptySet(),color)
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment=Alignment.CenterVertically) {Text(stringResource(l.title),Modifier.weight(1f),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold);Text(stringResource(if(n==0) R.string.quiz_mastery_new else if(wellKnown(n,g)) R.string.quiz_mastery_good else if(n*5>=g*2) R.string.quiz_mastery_half else R.string.quiz_mastery_some),color=if(n==0) c.secondary else color,fontSize=12.sp,fontWeight=FontWeight.Bold)}
                    StageBar(n/g.toFloat(),if(n==0) Color.Transparent else color,track=color.copy(alpha=.17f),height=5.dp,dot=false)
                    Text(if(n==0) stringResource(R.string.quiz_practise_level) else stringResource(R.string.quiz_known_of,digits(n),digits(g)),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                }
                Box(Modifier.size(38.dp).background(color.copy(alpha=.12f),CircleShape),contentAlignment=Alignment.Center) {if(QuizModel.preparing && chosen==l)CircularProgressIndicator(Modifier.size(18.dp),color=color,strokeWidth=2.dp) else Glyph("play",color,Modifier.size(16.dp))}
            }}
        }
        Motto(R.string.quiz_mastery_how)
    }
}
@Composable fun QuizHistoryScreen(ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val s=QuizModel.state;var ask by remember {mutableStateOf(false)};LaunchedEffect(Unit) {QuizModel.load(context)}
    QuizHead(stringResource(R.string.quiz_results_title),stringResource(R.string.tab_quiz),ways.back)
    if(s.results.isEmpty())return EmptyNote("chart",stringResource(R.string.quiz_private))
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        QuizProgressCard(s.results)
        Panel(Modifier.fillMaxWidth()) {s.results.reversed().forEachIndexed {i,r->if(i>0)RowLine();QuizResultRow(r) {ways.end(QuizEnd.Test(r))}}}
        Motto(R.string.quiz_private)
        TextButton({ask=true},Modifier.fillMaxWidth().heightIn(min=48.dp)) {Text(stringResource(R.string.quiz_erase),color=accent("coral").ink,fontSize=14.sp,fontWeight=FontWeight.Bold)}
    }
    if(ask)AskDialog(stringResource(R.string.quiz_erase),stringResource(R.string.quiz_erase_text),stringResource(R.string.quiz_erase),{ask=false}) {QuizModel.restore(context,QuizState());ways.back()}
}

/** Today's question on the home page: waiting, or answered, and the days in a row. Then the lesson left open. */
@Composable internal fun QuizHomeCard(day: LocalDate,praying: Boolean,onDoor: (Door)->Unit) {
    val context=LocalContext.current;LaunchedEffect(Unit) {QuizModel.load(context)}
    QuizModel.question(day)?.takeIf {QuizModel.known}?.let {q->val answered=QuizModel.state.daily[day]
        Panel(Modifier.fillMaxWidth().padding(top=12.dp)) {Box(Modifier.fillMaxWidth().clickable(role=Role.Button) {onDoor(if(answered==null) Door.DailyQuestion else Door.Page(Screen.QUIZ))}.padding(14.dp)) {QuizDailyLine(q,QuizModel.state.streak(day),answered,praying)}}
    }
    LearnHomeLine {onDoor(Door.Lesson(it))}
}
/** The challenge's week in one line, beside the week's worship and never counted with it; null when nothing was done. */
// ── From anywhere to the challenge ──

/** The way to the challenge from the mushaf, the hifz, the day's portion and the prayer log. */
internal class QuizDoor(/** Of a surah (and the verse one came from), or with null of the pages being memorised. */ val about: (Int?,Int?)->Unit={_,_->},val daily: ()->Unit={},val open: ()->Unit={},val day: LocalDate=LocalDate.MIN)
internal val LocalQuizDoor=androidx.compose.runtime.staticCompositionLocalOf {QuizDoor()}
/** Weighed once, when a page that may offer it is opened: which surahs have enough to ask about. */
@Composable internal fun QuizWeigh(key: Any?=null) {val context=LocalContext.current;LaunchedEffect(key) {QuizModel.weigh(context)}}
/** One line in the look of the rows around it. */
@Composable private fun QuizLinkLine(text: String,glyph: String,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button,onClick=onClick).heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Glyph(glyph,c.mint,Modifier.size(17.dp));Text(text,Modifier.weight(1f),color=c.mint,fontSize=13.sp,lineHeight=19.sp,fontWeight=FontWeight.Bold);Glyph("chevron",c.mint,Modifier.size(14.dp))
    }
}
/** Under a finished portion: today's question, only while it waits. */
@Composable internal fun QuizAfterWird() {
    val context=LocalContext.current;val door=LocalQuizDoor.current;LaunchedEffect(Unit) {QuizModel.load(context);QuizModel.know(context)}
    if(QuizModel.dailyWaits(door.day))QuizLinkLine(stringResource(R.string.link_wird_done),"sunrise",door.daily)
}
/** Among the pages being memorised: asked which verse comes next in them. */
@Composable internal fun QuizHifzCard(pages: Set<Int>) {
    QuizWeigh(pages);val door=LocalQuizDoor.current;val c=LocalPalette.current
    if(!QuizModel.hifz || pages.isEmpty())return
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(22.dp)).clickable(role=Role.Button) {door.about(null,null)}) {
        Row(Modifier.padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            SoftBadge("trophy",accent("violet").ink,36)
            Column(Modifier.weight(1f)) {Text(stringResource(R.string.link_hifz_title),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold);Text(stringResource(R.string.link_hifz_text),color=c.secondary,fontSize=12.5.sp,lineHeight=18.sp)}
            Glyph("chevron",c.secondary,Modifier.size(15.dp))
        }
    }
}

internal fun quizWeekText(context: android.content.Context,s: QuizState,day: LocalDate,p: Preferences): String? {
    val w=QuizWeek.build(s,day,p.city.zoneId);if(w.isEmpty)return null
    val n={v: Int->Counts.format(context,v.toLong())}
    return context.say(R.string.tab_quiz)+": "+listOfNotNull(if(w.answered>0) context.say(R.string.quiz_week_daily,n(w.answered),n(7)) else null,if(w.right>0) context.say(R.string.quiz_week_right,n(w.right)) else null,
        if(w.tests>0) context.say(R.string.quiz_week_tests,n(w.tests)) else null,w.best?.let {context.say(R.string.quiz_week_best,Counts.digits(context,"$it%"))}).joinToString(" · ")
}
@Composable internal fun QuizWeekLine(day: LocalDate,p: Preferences,onOpen: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;LaunchedEffect(Unit) {QuizModel.know(context)}
    val text=quizWeekText(context,QuizModel.state,day,p) ?: return
    Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).heightIn(min=48.dp).padding(vertical=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {Glyph("trophy",c.amber,Modifier.size(18.dp));Text(text,Modifier.weight(1f),color=c.secondary,fontSize=13.5.sp,lineHeight=20.sp)}
}
/** Pages left of a portion that is really kept; null when it is done, was never begun, or on a day of excuse. */
internal fun wirdLeft(context: android.content.Context): Int? {
    val s=QuranStore.read(context);val today=WorshipDay.today(context)
    if(s.goal<=0 || QuranStore.pagesOver(context,7,today)==0)return null
    val p=PreferencesStore(context).read();if(p.prayerLog && PrayerLogStore(context).read().excusedNow(today))return null
    return (s.goal-QuranStore.readToday(context).size).takeIf {it>0}
}
