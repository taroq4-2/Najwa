package org.najwa.app.ui

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*

// The challenge's own pieces: each level is one more orbit around Najwa's mark, in one of the identity's four colours, and what
// is right or wrong is always said by a sign and by words, never by colour alone.

internal val QuizLevel.title get()=when(this) {QuizLevel.EASY->R.string.quiz_level_1;QuizLevel.MEDIUM->R.string.quiz_level_2;QuizLevel.ADVANCED->R.string.quiz_level_3;QuizLevel.EXPERT->R.string.quiz_level_4}
internal val QuizLevel.help get()=when(this) {QuizLevel.EASY->R.string.quiz_level_1_help;QuizLevel.MEDIUM->R.string.quiz_level_2_help;QuizLevel.ADVANCED->R.string.quiz_level_3_help;QuizLevel.EXPERT->R.string.quiz_level_4_help}
/** On the app's own pages. */
@Composable internal fun QuizLevel.color()=LocalPalette.current.stage(stage)
internal fun QuizLevel.upTo()=QuizLevel.entries.filter {it<=this}
internal val QuizTopic.title get()=when(this) {
    QuizTopic.QURAN->R.string.quiz_topic_quran;QuizTopic.AQEEDAH->R.string.quiz_topic_aqeedah;QuizTopic.PROPHETS->R.string.quiz_topic_prophets;QuizTopic.HADITH->R.string.quiz_topic_hadith;QuizTopic.FIQH->R.string.quiz_topic_fiqh
    QuizTopic.SEASONS->R.string.quiz_topic_seasons;QuizTopic.SEERAH->R.string.quiz_topic_seerah;QuizTopic.SAHABA->R.string.quiz_topic_sahaba;QuizTopic.ADAB->R.string.quiz_topic_adab
}
internal val QuizTopic.glyph get()=when(this) {QuizTopic.QURAN->"mushaf";QuizTopic.AQEEDAH->"heart";QuizTopic.PROPHETS->"sparkle";QuizTopic.HADITH->"quote";QuizTopic.FIQH->"list";QuizTopic.SEASONS->"moon";QuizTopic.SEERAH->"map";QuizTopic.SAHABA->"people";QuizTopic.ADAB->"leaf"}
internal val QuizGrade.title get()=when(this) {QuizGrade.EXCELLENT->R.string.quiz_grade_excellent;QuizGrade.VERY_GOOD->R.string.quiz_grade_veryGood;QuizGrade.GOOD->R.string.quiz_grade_good;QuizGrade.PASS->R.string.quiz_grade_pass;QuizGrade.TRY_AGAIN->R.string.quiz_grade_tryAgain}
/** A kind and truthful word for each result. */
internal val QuizGrade.words get()=when(this) {QuizGrade.EXCELLENT->R.string.quiz_say_excellent;QuizGrade.VERY_GOOD->R.string.quiz_say_veryGood;QuizGrade.GOOD->R.string.quiz_say_good;QuizGrade.PASS->R.string.quiz_say_pass;QuizGrade.TRY_AGAIN->R.string.quiz_say_tryAgain}
/** Never the colour of a fault: a first try is a calm sky. */
internal val QuizGrade.stage get()=when(this) {QuizGrade.EXCELLENT->Stage.IQAMA;QuizGrade.VERY_GOOD,QuizGrade.GOOD->Stage.ADHAN;else->Stage.PRAYER}

/** The answer's words: the mushaf's script for scripture, the page's own otherwise. */
@Composable internal fun Answer(text: String,scripture: Boolean,modifier: Modifier=Modifier,color: Color=LocalPalette.current.text,size: Float=16f,bold: Boolean=true) {
    if(scripture)Scripture(text,size*1.32f,modifier,color,TextAlign.Start) else Ar(text,modifier,color,size,1.5f,bold)
}
/** A way on, softly tinted. */
@Composable internal fun SoftLink(text: String,glyph: String,modifier: Modifier=Modifier,color: Color=LocalPalette.current.mint,onClick: ()->Unit) {
    Row(modifier.fillMaxWidth().clip(RoundedCornerShape(15.dp)).background(color.copy(alpha=.11f)).clickable(role=Role.Button,onClick=onClick).heightIn(min=48.dp).padding(horizontal=12.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.Center) {
        Glyph(glyph,color,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(text,color=color,fontSize=14.5.sp,lineHeight=21.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
    }
}
/** A card that leads on: its sign, its name and one line. */
@Composable internal fun QuizLinkCard(glyph: String,title: String,detail: String,color: Color=LocalPalette.current.mint,tinted: Boolean=false,enabled: Boolean=true,onClick: ()->Unit) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth()) {Row(Modifier.fillMaxWidth().then(if(tinted) Modifier.background(color.copy(alpha=.09f)) else Modifier).clickable(enabled,role=Role.Button,onClick=onClick).padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
        SoftBadge(glyph,color,42)
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {Text(title,color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold);Text(detail,color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}
        Glyph("chevron",c.secondary,Modifier.size(15.dp))
    }}
}
/** The main button, turning while the questions are gathered; a quiet one while it is time to pray. */
@Composable internal fun GatherButton(text: String,working: Boolean,inviting: Boolean=true,modifier: Modifier=Modifier,onClick: ()->Unit) {
    val c=LocalPalette.current;val shown=if(working) stringResource(R.string.quiz_preparing) else text
    val inside: @Composable RowScope.()->Unit={
        if(working) {CircularProgressIndicator(Modifier.size(20.dp),color=if(inviting) Color.White else c.mint,strokeWidth=2.dp);Spacer(Modifier.width(10.dp))}
        Text(shown,color=if(inviting) Color.White else c.mint,fontSize=16.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
    }
    if(inviting)Button({if(!working)onClick()},modifier.fillMaxWidth().heightIn(min=54.dp),shape=RoundedCornerShape(20.dp),colors=solidColors(),content=inside)
    else OutlinedButton({if(!working)onClick()},modifier.fillMaxWidth().heightIn(min=54.dp),shape=RoundedCornerShape(20.dp),border=androidx.compose.foundation.BorderStroke(1.dp,c.border),colors=ButtonDefaults.outlinedButtonColors(containerColor=c.surface),content=inside)
}

// ── The challenge's page ──

/** The head: the prayer for more knowledge, in the mushaf's own words, and the orbits passed so far. */
@Composable internal fun QuizHero(s: QuizState,streak: Int) {
    val c=LocalPalette.current;val accent=c.stage(Stage.ADHAN);val lit=QuizLevel.entries.filter {(s.best(it) ?: 0)>=60}.toSet();val mushaf=rememberMushaf()
    Column(Modifier.fillMaxWidth().sky(Stage.ADHAN,32).padding(horizontal=20.dp,vertical=18.dp)) {
        BesideOrAbove(content={m->Column(m,verticalArrangement=Arrangement.spacedBy(5.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {Box(Modifier.size(7.dp).background(accent,CircleShape));Text(stringResource(R.string.quiz_title),color=accent,fontSize=13.sp,fontWeight=FontWeight.Bold)}
            Text(stringResource(R.string.quiz_headline),Modifier.semantics {heading()},color=c.cardText,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.quiz_tagline),color=c.cardDetail,fontSize=13.sp,lineHeight=20.sp)
        }}) {QuizOrbits(Modifier.size(132.dp),lit=lit,glides=true)}
        // «وقل رب زدني علمًا», read from the mushaf itself, never typed.
        mushaf?.verseAt("20:114")?.let {i->Column(Modifier.fillMaxWidth().padding(top=6.dp).semantics(mergeDescendants=true) {},horizontalAlignment=Alignment.CenterHorizontally) {
            Scripture(mushaf.verses[i].text.split(' ').takeLast(4).joinToString(" "),25f,Modifier.fillMaxWidth(),c.cardText);Text(cited(mushaf,20,114),color=c.cardDetail,fontSize=12.sp)
        }}
        Box(Modifier.fillMaxWidth().padding(vertical=13.dp).height(1.dp).background(accent.copy(alpha=.16f)))
        if(s.results.isEmpty() && s.tally.isEmpty())Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {Glyph("ringed",accent,Modifier.size(18.dp));Text(stringResource(R.string.quiz_orbit_hint),color=c.cardText,fontSize=13.sp,lineHeight=20.sp)}
        else {
            val facts=listOfNotNull(R.string.quiz_stat_tests to digits(s.results.size),R.string.quiz_stat_right to digits(s.tally.values.sumOf {it.first}),R.string.quiz_stat_orbits to stringResource(R.string.day_of_five,digits(lit.size),digits(4)),
                if(streak>1) R.string.quiz_stat_streak to digits(streak) else null)
            if(largeType())Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {facts.forEach {(name,value)->Row(Modifier.fillMaxWidth().semantics(mergeDescendants=true) {}) {Text(stringResource(name),Modifier.weight(1f),color=c.cardDetail,fontSize=12.sp);Text(value,color=c.cardText,fontSize=16.sp,fontWeight=FontWeight.Bold)}}}
            else Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {facts.forEach {(name,value)->Column(Modifier.weight(1f).semantics(mergeDescendants=true) {}) {FitText(value,color=c.cardText,size=19f,bold=true);Text(stringResource(name),color=c.cardDetail,fontSize=11.sp,lineHeight=16.sp)}}}
        }
    }
}
/** Days in a row, said in full by TalkBack. */
@Composable internal fun QuizStreak(days: Int) {
    val ink=accent("coral").ink;val said=stringResource(R.string.streak_days,digits(days))
    Row(Modifier.background(ink.copy(alpha=.11f),CircleShape).padding(horizontal=10.dp,vertical=6.dp).clearAndSetSemantics {contentDescription=said},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(4.dp)) {
        Glyph("flame",ink,Modifier.size(14.dp));Text(digits(days),color=ink,fontSize=13.sp,fontWeight=FontWeight.Bold)
    }
}
/** The question of the day: waiting, or answered with what is right and its source. */
@Composable internal fun QuizDailyFace(q: QuizQuestion,streak: Int,/** Whether it was answered rightly; null while it waits. */ answered: Boolean?) {
    val c=LocalPalette.current
    Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(11.dp)) {
            SoftBadge("sunrise",c.amber,40)
            Column(Modifier.weight(1f)) {Text(stringResource(R.string.quiz_daily_title),Modifier.semantics {heading()},color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold);Text(stringResource(if(answered==null) R.string.quiz_daily_text else R.string.quiz_daily_tomorrow),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)}
            if(streak>1)QuizStreak(streak)
        }
        RightToLeft {Ar(q.text,Modifier.fillMaxWidth(),size=18f,line=1.6f,bold=true)}
        q.quote?.let {VersePage(it,size=21f)}
        if(answered!=null) {
            val ink=if(answered) c.mint else c.amber
            Row(Modifier.fillMaxWidth().background(ink.copy(alpha=.10f),RoundedCornerShape(18.dp)).semantics(mergeDescendants=true) {}.padding(13.dp),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph(if(answered) "seal" else "bulb",ink,Modifier.size(22.dp))
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                    Text(stringResource(if(answered) R.string.quiz_daily_right else R.string.quiz_daily_wrong),color=ink,fontSize=14.sp,fontWeight=FontWeight.Bold)
                    Answer(q.options[q.answer],q.scripture);Ar(q.source,color=c.secondary,size=12.5f)
                }
            }
        }
    }
}
/** The same question in the small card of the home page; [waits] while it is time to pray: it asks nothing. */
@Composable internal fun QuizDailyLine(q: QuizQuestion,streak: Int,answered: Boolean?,waits: Boolean) {
    val c=LocalPalette.current
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
        SoftBadge(when(answered) {null->"sunrise";true->"seal";else->"bulb"},if(answered==true) c.mint else c.amber,42)
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
            if(answered==null) {Text(stringResource(R.string.quiz_daily_title),color=c.amber,fontSize=12.sp,fontWeight=FontWeight.Bold);if(waits)Text(stringResource(R.string.quiz_prayer_home),color=c.text,fontSize=14.5.sp,lineHeight=22.sp,fontWeight=FontWeight.Bold) else Ar(q.text,size=14.5f,bold=true)}
            else {Text(stringResource(if(answered) R.string.quiz_daily_right else R.string.quiz_daily_wrong),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold);Text(stringResource(R.string.quiz_daily_tomorrow),color=c.secondary,fontSize=12.sp)}
        }
        if(streak>1)QuizStreak(streak)
        Glyph("chevron",c.secondary,Modifier.size(15.dp))
    }
}
/** Questions left on the way: how far they went, and the way back to them. */
@Composable internal fun QuizResumeCard(title: String,detail: String,done: Int,total: Int,color: Color,onClick: ()->Unit) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth()) {Row(Modifier.fillMaxWidth().background(c.mint.copy(alpha=.06f)).clickable(role=Role.Button,onClick=onClick).padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
        Ring(done/maxOf(total,1).toFloat(),color,Modifier.size(44.dp).clearAndSetSemantics {},4.dp) {Glyph("play",color,Modifier.size(16.dp))}
        Column(Modifier.weight(1f)) {Text(title,color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold);Text(detail,color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}
        if(!largeType())Box(Modifier.background(c.solid,CircleShape).heightIn(min=38.dp).padding(horizontal=15.dp),contentAlignment=Alignment.Center) {Text(stringResource(R.string.quiz_resume),color=Color.White,fontSize=14.sp,fontWeight=FontWeight.Bold)}
    }}
}
/** One of the four levels: its own orbits and colour, and the best of what was reached in it. */
@Composable internal fun QuizLevelCard(level: QuizLevel,best: Int?,modifier: Modifier,onClick: ()->Unit) {
    val c=LocalPalette.current;val accent=c.stage(level.stage);val passed=(best ?: 0)>=60
    Column(modifier.sky(level.stage,28).clickable(role=Role.Button,onClick=onClick).heightIn(min=206.dp).padding(16.dp)) {
        Row(Modifier.fillMaxWidth()) {QuizOrbits(Modifier.size(70.dp),level.upTo(),if(passed) level.upTo().toSet() else emptySet(),accent);Spacer(Modifier.weight(1f));if(passed)Glyph("seal",accent,Modifier.size(22.dp))}
        Text(stringResource(level.title),Modifier.padding(top=8.dp),color=c.cardText,fontSize=19.sp,fontWeight=FontWeight.Bold)
        Text(stringResource(level.help),Modifier.padding(top=2.dp),color=c.cardDetail,fontSize=12.sp,lineHeight=18.sp)
        Spacer(Modifier.weight(1f).heightIn(min=10.dp))
        if(best!=null) {
            StageBar(best/100f,accent,track=accent.copy(alpha=.2f),dot=false)
            Row(Modifier.padding(top=7.dp),horizontalArrangement=Arrangement.spacedBy(5.dp)) {Text(percentText(best),color=accent,fontSize=13.sp,fontWeight=FontWeight.Bold);Text(stringResource(QuizGrade.of(best).title),color=c.cardDetail,fontSize=12.sp)}
        } else Text(stringResource(R.string.quiz_not_tried),color=accent,fontSize=13.sp,fontWeight=FontWeight.Bold)
    }
}
/** The prayer's time has come: said at the top of the challenge, and over a question on the way. */
@Composable internal fun QuizPrayerNote(prayer: PrayerNow,p: Preferences,/** Over a question: its place is kept, and this puts it off. */ later: (()->Unit)?=null) {
    val c=LocalPalette.current;val name=localizedPrayerName(prayer.event.prayer,prayer.event.time,p)
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.background(c.mint.copy(alpha=.08f)).padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Row(Modifier.semantics(mergeDescendants=true) {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
            SoftBadge("mosque",size=42)
            Column(Modifier.weight(1f)) {Text(stringResource(R.string.quiz_prayer_title,name),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold);Text(stringResource(if(later==null) R.string.quiz_prayer_text else R.string.quiz_prayer_clock),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}
        }
        if(later!=null)SoftLink(stringResource(R.string.quiz_prayer_later),"clock",onClick=later)
    }}
}

// ── Choices before a test ──

/** One thing to choose before the test, on a card of its own: what it is about, and then the choices. */
@Composable internal fun QuizBlock(glyph: String,title: String,color: Color=LocalPalette.current.mint,end: (@Composable ()->Unit)?=null,content: @Composable ColumnScope.()->Unit) {
    Panel(Modifier.fillMaxWidth(),radius=24) {
        Column(Modifier.padding(horizontal=16.dp).padding(top=14.dp,bottom=12.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                SoftBadge(glyph,color,34)
                Text(title,Modifier.weight(1f).semantics {heading()},color=LocalPalette.current.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                end?.invoke()
            }
            content()
        }
    }
}
/** Equal choices side by side, or one above the other in the largest sizes. */
@Composable internal fun <T> QuizPills(glyph: String,title: String,values: List<T>,choice: T,label: @Composable (T)->String,most: Int=4,color: Color=LocalPalette.current.mint,note: String?=null,onChange: (T)->Unit) {
    QuizBlock(glyph,title,color) {
        Segments(values,choice,label,most=if(largeType()) 1 else most,onChange=onChange)
        if(note!=null)Text(note,color=LocalPalette.current.secondary,fontSize=12.5.sp,lineHeight=19.sp)
    }
}
/** The subjects. All of them at first; the first touch keeps that one alone, the next ones add or take away. */
@Composable internal fun QuizTopics(topics: Set<QuizTopic>,color: Color=LocalPalette.current.mint,note: String?=null,onChange: (Set<QuizTopic>)->Unit) {
    val c=LocalPalette.current;val every=QuizTopic.entries.toSet();val all=topics==every
    QuizBlock("layers",stringResource(R.string.quiz_topics_title),color) {
        QuizTopicTile("check",stringResource(R.string.quiz_topics_all),all,color,Modifier.fillMaxWidth(),wide=true) {onChange(every)}
        QuizTopic.entries.chunked(if(largeType()) 1 else 3).forEach {row->
            Row(Modifier.height(IntrinsicSize.Min),horizontalArrangement=Arrangement.spacedBy(8.dp)) {row.forEach {t->
                QuizTopicTile(t.glyph,stringResource(t.title),t in topics && !all,color,Modifier.weight(1f).fillMaxHeight(),wide=largeType()) {
                    onChange(if(all) setOf(t) else if(topics==setOf(t)) every else if(t in topics) topics-t else topics+t)
                }
            }}
        }
        if(note!=null)Text(note,color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)
    }
}
/** A subject: its sign over its name, and a tick on the ones that are in. */
@Composable private fun QuizTopicTile(glyph: String,title: String,on: Boolean,color: Color,modifier: Modifier,wide: Boolean,onClick: ()->Unit) {
    val c=LocalPalette.current;val shape=RoundedCornerShape(16.dp);val ink=if(on) color else c.secondary
    val look=modifier.clip(shape).background(if(on) color.copy(alpha=if(c.dark).2f else .12f) else c.selected.copy(alpha=if(c.dark).4f else .42f))
        .border(if(on) 1.5.dp else 1.dp,if(on) color else c.border.copy(alpha=.5f),shape).toggleable(on,role=Role.Checkbox) {onClick()}
    if(wide)Row(look.heightIn(min=50.dp).padding(horizontal=14.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Text(title,Modifier.weight(1f),color=c.text,fontSize=14.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Medium)
        if(on)Glyph("check",color,Modifier.size(18.dp)) else if(glyph!="check")Glyph(glyph,ink,Modifier.size(18.dp))
    } else Box(look.heightIn(min=78.dp),contentAlignment=Alignment.Center) {
        Column(Modifier.padding(horizontal=6.dp,vertical=12.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Glyph(glyph,ink,Modifier.size(22.dp))
            FitText(title,color=c.text,size=13f,bold=on,align=TextAlign.Center)
        }
        if(on)Glyph("check",color,Modifier.align(Alignment.TopEnd).padding(7.dp).size(13.dp))
    }
}

// ── A question ──

/** Where one is in the test: a mark for each question, right ones full, missed ones hollow. */
@Composable internal fun QuizSteps(marks: List<Boolean?>,at: Int) {
    val c=LocalPalette.current;val coral=accent("coral").ink
    val said=stringResource(R.string.quiz_question_of,at+1,marks.size);val state=stringResource(R.string.quiz_right_count,marks.count {it==true},marks.count {it!=null})
    Row(Modifier.fillMaxWidth().clearAndSetSemantics {contentDescription=said;stateDescription=state},horizontalArrangement=Arrangement.spacedBy(if(marks.size>12) 3.dp else 5.dp)) {
        marks.forEachIndexed {i,m->Box(Modifier.weight(1f).height(6.dp).then(when(m) {true->Modifier.background(c.mint,CircleShape);false->Modifier.border(1.5.dp,coral,CircleShape);null->Modifier.background(if(i==at) c.mint.copy(alpha=.42f) else c.track,CircleShape)}))}
    }
}
/** The seconds left for a question: a ring that empties, and the number itself. */
@Composable internal fun QuizTimer(deadline: Long,total: Int) {
    var left by remember(deadline) {mutableIntStateOf(secondsTo(deadline))}
    LaunchedEffect(deadline) {while(left>0) {kotlinx.coroutines.delay(((deadline-android.os.SystemClock.elapsedRealtime())%1000).coerceAtLeast(40));left=secondsTo(deadline)}}
    val ink=if(left<=5) accent("coral").ink else LocalPalette.current.mint;val said=stringResource(R.string.quiz_time_left,stringResource(R.string.seconds_23,left))
    Ring(left/maxOf(total,1).toFloat(),ink,Modifier.size(40.dp).clearAndSetSemantics {contentDescription=said},3.5.dp) {Text(digits(left),color=ink,fontSize=14.sp,fontWeight=FontWeight.Bold)}
}
private fun secondsTo(at: Long)=(((at-android.os.SystemClock.elapsedRealtime())+999)/1000).toInt().coerceAtLeast(0)

/** The question on its level's sky. */
@Composable internal fun QuizQuestionCard(q: QuizQuestion,/** Missed before, and asked again. */ back: Boolean) {
    val c=LocalPalette.current;val accent=c.stage(q.level.stage)
    val tag: @Composable (String,String?)->Unit={text,glyph->Row(Modifier.background(accent.copy(alpha=.12f),CircleShape).padding(horizontal=11.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        glyph?.let {Glyph(it,accent,Modifier.size(14.dp))};Text(text,color=accent,fontSize=13.sp,fontWeight=FontWeight.Bold)
    }}
    Column(Modifier.fillMaxWidth().sky(q.level.stage).padding(20.dp).semantics(mergeDescendants=true) {},verticalArrangement=Arrangement.spacedBy(16.dp)) {
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {if(q.own) tag(stringResource(R.string.kids_title_23),"star") else tag(stringResource(q.topic.title),q.topic.glyph);if(q.own) {} else if(back)tag(stringResource(R.string.quiz_back),"repeat") else tag(stringResource(q.level.title),null)}
        Side(q) {Ar(q.text,Modifier.fillMaxWidth().semantics {heading()},c.cardText,21f,1.6f,bold=true)}
        q.quote?.let {VersePage(it,size=25f)}
    }
}
/** Najwa's questions are Arabic; a parent writes theirs in any language. */
internal fun leftward(q: QuizQuestion)=q.own && !org.najwa.app.platform.DhikrType.isRtl(q.text)
@Composable private fun Side(q: QuizQuestion,content: @Composable ()->Unit)=Side(leftward(q),content)
@Composable private fun Side(left: Boolean,content: @Composable ()->Unit) {if(left) androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides androidx.compose.ui.unit.LayoutDirection.Ltr,content=content) else RightToLeft {content()}}
internal enum class OptionSays(val words: Int?) {WAITING(null),RIGHT(R.string.quiz_option_right),RIGHT_CHOSEN(R.string.quiz_option_yours_right),WRONG(R.string.quiz_option_yours),OTHER(null)}
/** The questions are Arabic, and so are the letters of their answers. */
private val optionLetters=listOf("أ","ب","ج","د")
/** One answer: a large card that tells, once chosen, what it was by sign, words and colour together. */
@Composable internal fun QuizOption(index: Int,text: String,scripture: Boolean,/** Written from the left. */ left: Boolean,says: OptionSays,onChoose: ()->Unit) {
    val c=LocalPalette.current;val done=says==OptionSays.RIGHT || says==OptionSays.RIGHT_CHOSEN;val wrong=says==OptionSays.WRONG;val aside=says==OptionSays.OTHER;val coral=accent("coral").ink
    val ink=if(wrong) coral else if(aside) c.secondary else c.mint;val shape=RoundedCornerShape(22.dp);val state=says.words?.let {stringResource(it)}.orEmpty()
    // Once answered, the ones that no longer matter draw in, and the answer stays in sight above its source.
    Side(left) {Row(Modifier.fillMaxWidth().alpha(if(aside) .62f else 1f).clip(shape).background(c.surface).background(if(done) c.mint.copy(alpha=.13f) else if(wrong) coral.copy(alpha=.10f) else Color.Transparent)
        .border(if(done || wrong) 1.8.dp else 1.dp,if(done) c.mint else if(wrong) coral else c.border,shape).clickable(says==OptionSays.WAITING,role=Role.Button,onClick=onChoose).semantics {stateDescription=state}
        .heightIn(min=if(aside) 44.dp else 62.dp).padding(horizontal=15.dp,vertical=if(aside) 5.dp else if(scripture) 8.dp else 13.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
        val still=rememberStill();val ripple=remember {Animatable(1f)}
        // One ripple of light, as an orbit opening, around the answer that was found.
        LaunchedEffect(says) {if(says==OptionSays.RIGHT_CHOSEN && !still) {ripple.snapTo(0f);ripple.animateTo(1f,tween(900))}}
        Box(Modifier.size(if(aside) 26.dp else 34.dp).drawBehind {if(ripple.value<1f)drawCircle(ink.copy(alpha=.55f*(1-ripple.value)),size.minDimension/2*(.9f+1.4f*ripple.value),style=Stroke(2.dp.toPx()))}
            .background(if(done || wrong) ink else ink.copy(alpha=.12f),CircleShape),contentAlignment=Alignment.Center) {
            if(done || wrong)Glyph(if(done) "check" else "close",c.bg,Modifier.size(18.dp)) else Text(if(left) "ABCD"[index%4].toString() else optionLetters[index%4],color=ink,fontSize=if(aside) 13.sp else 16.sp,fontWeight=FontWeight.Bold)
        }
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {Answer(text,scripture,size=16.5f,bold=done);says.words?.let {Text(stringResource(it),Modifier.clearAndSetSemantics {},color=ink,fontSize=12.sp,fontWeight=FontWeight.Bold)}}
    }}
}
/** What the answer was, in kind words; one thing, for TalkBack to land on. */
@Composable internal fun QuizVerdict(a: QuizAnswer,turn: Int,back: Boolean,modifier: Modifier=Modifier) {
    val c=LocalPalette.current;val q=a.question;val ink=if(a.right) c.mint else c.amber
    val words=if(a.right) (if(back) R.string.quiz_back_right else listOf(R.string.quiz_right_1,R.string.quiz_right_2,R.string.quiz_right_3)[turn%3]) else if(a.chosen==null) R.string.quiz_timeup else R.string.quiz_wrong
    Row(modifier.fillMaxWidth().semantics(mergeDescendants=true) {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(11.dp)) {
        Glyph(if(a.right) "seal" else if(a.chosen==null) "hourglass" else "bulb",ink,Modifier.size(28.dp))
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
            Text(stringResource(words),color=ink,fontSize=17.sp,lineHeight=25.sp,fontWeight=FontWeight.Bold)
            if(!a.right) {Text(stringResource(R.string.quiz_option_right),color=c.secondary,fontSize=12.sp);Answer(q.options[q.answer],q.scripture)}
        }
    }
}
/** The source, and the line that teaches why; then the ways on from it. */
@Composable internal fun QuizSource(q: QuizQuestion,ways: QuizWays) {
    val c=LocalPalette.current;val context=androidx.compose.ui.platform.LocalContext.current;val shape=RoundedCornerShape(20.dp)
    if(q.own && q.note.isEmpty() && q.source.isEmpty())return
    Column(Modifier.fillMaxWidth().background(c.surface.copy(alpha=.75f),shape).border(1.dp,c.border.copy(alpha=.7f),shape).padding(15.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        if(q.note.isNotEmpty()) {Side(q) {Ar(q.note,Modifier.fillMaxWidth(),size=15f,line=1.7f)};if(q.source.isNotEmpty())Box(Modifier.fillMaxWidth().height(1.dp).background(c.border.copy(alpha=.7f)))}
        if(q.source.isNotEmpty())Row(Modifier.semantics(mergeDescendants=true) {},horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Glyph("book2",c.amber,Modifier.padding(top=2.dp).size(16.dp))
            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                Text(stringResource(R.string.quiz_source),color=c.amber,fontSize=12.sp,fontWeight=FontWeight.Bold);Ar(q.source,size=14.5f)
                // The very words that settle it.
                q.proof?.let {RightToLeft {Ar("«$it»",Modifier.fillMaxWidth().padding(top=3.dp),c.secondary,14.5f,1.65f)}}
            }
        }
        // Here with its tafsir, without leaving the question; the mushaf opens from there.
        q.verse?.let {v->SoftLink(stringResource(R.string.link_read_verse),"mushaf") {ways.verse(v)}}
        q.page?.let {url->SoftLink(stringResource(R.string.quiz_open_page),"web") {openWeb(context,url)}}
        // Already asked about that very lesson: the way back is at the end.
        q.lesson?.takeIf {QuizModel.runs[QuizRun.Kind.LESSON]?.lesson!=it}?.let {id->SoftLink(stringResource(R.string.learn_lesson_open),"learn") {ways.lesson(id)}}
        if(!q.own)ReportButton(ReportItem.of(context,q))
    }
}

// ── The result ──

internal fun clockText(seconds: Int)=if(seconds>=3600) "%d:%02d:%02d".format(java.util.Locale.ROOT,seconds/3600,seconds/60%60,seconds%60) else "%d:%02d".format(java.util.Locale.ROOT,seconds/60,seconds%60)
/** The result: a great ring among the orbits, the grade and a kind word. */
@Composable internal fun QuizScore(r: QuizResult,/** Missed questions gone over again: no grade, and no level. */ practice: Boolean) {
    val c=LocalPalette.current;val stage=if(practice) Stage.ADHAN else r.grade.stage;val accent=c.stage(stage);val still=rememberStill()
    var here by remember(r.id) {mutableStateOf(still)};LaunchedEffect(r.id) {here=true}
    val value by animateFloatAsState(if(here) r.percent.toFloat() else 0f,tween(if(still) 0 else 1300),label="score")
    Column(Modifier.fillMaxWidth().sky(stage,34).padding(horizontal=18.dp).padding(top=26.dp,bottom=18.dp),horizontalAlignment=Alignment.CenterHorizontally) {
        Box(Modifier.size(176.dp).clearAndSetSemantics {}.drawBehind {
            // Behind the ring, and fading outwards.
            val d=size.minDimension;val center=Offset(size.width/2,size.height/2)
            repeat(3) {i->val r=d*(.60f+.10f*i);drawCircle(accent.copy(alpha=.20f-.06f*i),r,center,style=Stroke(1.dp.toPx()))
                val a=Math.toRadians((listOf(52f,300f,78f)[i]-(100-value)*.9-90));drawCircle(accent.copy(alpha=.7f-.18f*i),(4.5f-i*.5f).dp.toPx(),Offset(center.x+r*Math.cos(a).toFloat(),center.y+r*Math.sin(a).toFloat()))}
        },contentAlignment=Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {val w=size.minDimension*.075f;val box=androidx.compose.ui.geometry.Size(size.width-w,size.height-w)
                drawArc(accent.copy(alpha=.18f),0f,360f,false,Offset(w/2,w/2),box,style=Stroke(w));drawArc(accent,-90f,360f*value/100f,false,Offset(w/2,w/2),box,style=Stroke(w,cap=androidx.compose.ui.graphics.StrokeCap.Round))}
            Text(percentText(Math.round(value)),color=c.cardText,fontSize=42.sp,fontWeight=FontWeight.Bold)
        }
        val said=percentText(r.percent)
        Text(stringResource(if(practice) R.string.quiz_practice_title else r.grade.title),Modifier.padding(top=22.dp).semantics {heading();stateDescription=said},color=accent,fontSize=30.sp,lineHeight=42.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        Text(stringResource(if(practice) (if(r.right==r.total) R.string.quiz_practice_all else R.string.quiz_practice_left) else r.grade.words),Modifier.padding(top=6.dp),color=c.cardText,fontSize=15.sp,lineHeight=24.sp,textAlign=TextAlign.Center)
        val facts=listOfNotNull(Triple("check",stringResource(R.string.day_of_five,digits(r.right),digits(r.total)),R.string.quiz_fact_right),Triple("clock",Counts.digits(androidx.compose.ui.platform.LocalContext.current,clockText(r.seconds)),R.string.quiz_fact_time),if(practice) null else Triple("ringed",stringResource(r.level.title),R.string.quiz_fact_level))
        val fact: @Composable (Triple<String,String,Int>,Modifier)->Unit={f,m->Column(m.semantics(mergeDescendants=true) {},horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(3.dp)) {
            Glyph(f.first,accent,Modifier.size(16.dp));Text(f.second,color=c.cardText,fontSize=15.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center);Text(stringResource(f.third),color=c.cardDetail,fontSize=11.5.sp,textAlign=TextAlign.Center)
        }}
        val box=Modifier.fillMaxWidth().padding(top=18.dp).background(accent.copy(alpha=.09f),RoundedCornerShape(20.dp)).padding(vertical=12.dp,horizontal=6.dp)
        if(largeType())Column(box,verticalArrangement=Arrangement.spacedBy(14.dp)) {facts.forEach {fact(it,Modifier.fillMaxWidth())}} else Row(box) {facts.forEach {fact(it,Modifier.weight(1f))}}
    }
}
/** How many were right, without a grade. */
@Composable internal fun QuizDoneCard(r: QuizResult,title: String) {
    val c=LocalPalette.current;val said=stringResource(R.string.quiz_right_count,r.right,r.total)
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.fillMaxWidth().background(c.mint.copy(alpha=.06f)).padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Ring(r.right/maxOf(r.total,1).toFloat(),c.green,Modifier.size(116.dp).clearAndSetSemantics {contentDescription=said},9.dp) {Text(stringResource(R.string.day_of_five,digits(r.right),digits(r.total)),color=c.text,fontSize=19.sp,fontWeight=FontWeight.Bold)}
        Text(title,Modifier.semantics {heading()},color=c.text,fontSize=21.sp,lineHeight=30.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        Text(stringResource(if(r.right==r.total) R.string.quiz_practice_all else R.string.quiz_practice_left),color=c.secondary,fontSize=15.sp,lineHeight=23.sp,textAlign=TextAlign.Center)
    }}
}
/** A finished test in one line. */
@Composable internal fun QuizResultRow(r: QuizResult,onOpen: ()->Unit) {
    val c=LocalPalette.current;val cert=stringResource(R.string.quiz_cert_title)
    Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).heightIn(min=60.dp).padding(horizontal=14.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
        Ring(r.percent/100f,r.level.color(),Modifier.size(50.dp),4.5.dp) {FitText(percentText(r.percent),Modifier.padding(horizontal=8.dp),size=13f,bold=true,align=TextAlign.Center)}
        Column(Modifier.weight(1f)) {Text(stringResource(r.level.title)+" · "+stringResource(r.grade.title),color=c.text,fontSize=14.5.sp,lineHeight=22.sp,fontWeight=FontWeight.Bold);Text(resultDay(r.date),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)}
        if(r.passed)Box(Modifier.semantics {contentDescription=cert}) {Glyph("medal",c.amber,Modifier.size(20.dp))}
        Glyph("chevron",c.secondary,Modifier.size(14.dp))
    }
}
@Composable internal fun resultDay(at: Long): String {
    val context=androidx.compose.ui.platform.LocalContext.current
    return dayText(context,remember(at) {java.time.Instant.ofEpochMilli(at).atZone(java.time.ZoneId.systemDefault()).toLocalDate()},"EEEEdMMMMyyyy")
}
/** A question gone over after the test: what was chosen, what is right, and its source. */
@Composable internal fun QuizAnswerCard(index: Int,a: QuizAnswer,ways: QuizWays) {
    val c=LocalPalette.current;val q=a.question;val coral=accent("coral").ink;val ink=if(a.right) c.mint else if(a.chosen==null) c.amber else coral
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants=true) {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Glyph(if(a.right) "check" else if(a.chosen==null) "hourglass" else "close",ink,Modifier.size(20.dp))
            Text(stringResource(R.string.quiz_question_n,digits(index+1))+" · "+stringResource(if(a.right) R.string.quiz_option_yours_right else if(a.chosen==null) R.string.quiz_unanswered else R.string.quiz_answer_missed),Modifier.weight(1f),color=ink,fontSize=13.sp,lineHeight=19.sp,fontWeight=FontWeight.Bold)
            if(!q.own)Text(stringResource(q.topic.title),color=c.secondary,fontSize=12.sp)
        }
        Side(q) {Ar(q.text,Modifier.fillMaxWidth(),size=17f,line=1.6f,bold=true)}
        q.quote?.let {VersePage(it,size=21f)}
        val line: @Composable (String,Int,String,Color)->Unit={glyph,name,text,color->Row(Modifier.fillMaxWidth().semantics(mergeDescendants=true) {},horizontalArrangement=Arrangement.spacedBy(9.dp)) {
            Glyph(glyph,color,Modifier.padding(top=3.dp).size(15.dp));Column(Modifier.weight(1f)) {Text(stringResource(name),color=color,fontSize=12.sp);Answer(text,q.scripture,bold=false)}
        }}
        a.chosen?.takeIf {!a.right}?.let(q.options::getOrNull)?.let {line("close",R.string.quiz_option_yours,it,coral)}
        line("check",R.string.quiz_option_right,q.options[q.answer],c.mint)
        QuizSource(q,ways)
    }}
}
/** Three stars: one is lit for every beginning, all of them when nearly all was right. */
@Composable internal fun QuizStars(lit: Int) {
    val c=LocalPalette.current;val still=rememberStill();var shown by remember {mutableIntStateOf(if(still) lit else 0)};val said=stringResource(R.string.quiz_kids_stars,digits(lit))
    LaunchedEffect(lit) {if(!still) {kotlinx.coroutines.delay(250);repeat(lit) {shown=it+1;kotlinx.coroutines.delay(280)}}}
    Row(Modifier.clearAndSetSemantics {contentDescription=said},verticalAlignment=Alignment.Bottom,horizontalArrangement=Arrangement.spacedBy(10.dp)) {repeat(3) {i->
        val on=i<shown;val scale by animateFloatAsState(if(on || still) 1f else .8f,spring(dampingRatio=.45f),label="star")
        Canvas(Modifier.padding(bottom=if(i==1) 12.dp else 0.dp).size(if(i==1) 58.dp else 44.dp).graphicsLayer {scaleX=scale;scaleY=scale}) {
            val r=size.minDimension/2;val path=androidx.compose.ui.graphics.Path();val center=Offset(size.width/2,size.height/2)
            repeat(10) {k->val a=Math.toRadians(k*36.0-90);val d=if(k%2==0) r*.95f else r*.42f;val x=center.x+d*Math.cos(a).toFloat();val y=center.y+d*Math.sin(a).toFloat();if(k==0)path.moveTo(x,y) else path.lineTo(x,y)};path.close()
            if(on)drawPath(path,androidx.compose.ui.graphics.Brush.verticalGradient(listOf(Madar.gold,c.amber))) else drawPath(path,c.border,style=Stroke(2.dp.toPx(),join=androidx.compose.ui.graphics.StrokeJoin.Round))
        }
    }}
}
internal fun starsOf(r: QuizResult)=if(r.percent>=90) 3 else if(r.percent>=60) 2 else 1
/** Four short bars, one for each level in its own colour, in the order of the levels. */
@Composable internal fun QuizLevelBars(known: List<Int>,goals: List<Int>) {
    Row(horizontalArrangement=Arrangement.spacedBy(4.dp)) {QuizLevel.entries.forEach {l->val n=known.getOrElse(l.ordinal) {0};val color=l.color();StageBar(n/maxOf(goals.getOrElse(l.ordinal) {0},1).toFloat(),if(n==0) Color.Transparent else color,Modifier.weight(1f),color.copy(alpha=.17f),5.dp,false)}}
}
