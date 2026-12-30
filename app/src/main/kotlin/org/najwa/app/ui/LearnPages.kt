package org.najwa.app.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.LocalDate

// «بصيرة»: doors, branches and short lessons. A light that grows with each lesson read; nobody is ranked and no reward is counted for it.

/** Where the pages of the lessons lead. */
class LearnWays(val door: (String)->Unit,val lesson: (String)->Unit,val saved: ()->Unit,val quiz: ()->Unit,/** Questions about a lesson; null for a child's ten. */ val ask: (String?)->Unit,val mushaf: (ReaderTarget)->Unit,/** The lessons a parent makes. */ val own: ()->Unit,val back: ()->Unit)

/** The doors' signs, as the lessons' file names them for both platforms. */
internal fun doorGlyph(symbol: String)=when(symbol) {
    "sparkles"->"sparkle";"signpost.right"->"signpost";"sun.max"->"sun";"heart.text.square"->"heart";"books.vertical"->"layers";"book.closed"->"mushaf";"bookmark"->"bookmark";"quote.bubble"->"quote";"lightbulb"->"bulb";"map"->"map"
    "heart"->"heart";"person.3"->"people";"drop"->"drop";"building.columns"->"mosque";"moon.stars"->"moon";"figure.walk"->"walk";"bag"->"bag";"hands.sparkles"->"hands";"heart.circle"->"target";"circle.dotted"->"beads"
    "figure.and.child.holdinghands"->"child";"house.fill"->"home";"person.2"->"people";"person.2.wave.2"->"people";"camera.macro"->"flower";"sunrise"->"sunrise";"hourglass"->"hourglass";"tree"->"tree";"flame"->"flame"
    else->"book"
}
@Composable internal fun minutesOf(l: Lesson)=stringResource(R.string.minutes_23,l.minutes)
@Composable private fun LearnWait() {Box(Modifier.fillMaxWidth().heightIn(min=260.dp),contentAlignment=Alignment.Center) {CircularProgressIndicator(color=LocalPalette.current.mint)}}

@OptIn(ExperimentalLayoutApi::class)
@Composable fun LearnScreen(today: LocalDate,ways: LearnWays) {
    val c=LocalPalette.current;val context=LocalContext.current
    var query by rememberSaveable {mutableStateOf("")};var about by remember {mutableStateOf(false)}
    LaunchedEffect(Unit) {LearnModel.load(context);QuizModel.load(context)}
    Column(verticalArrangement=Arrangement.spacedBy(16.dp)) {
        Spacer(Modifier.height(2.dp))
        LearnSearch(query) {query=it}
        val library=LearnModel.library;val s=LearnModel.state
        if(library==null)LearnWait()
        else if(query.isNotBlank()) {
            val found=remember(library,query) {library.search(query)}
            if(found.isEmpty())EmptyNote("search",stringResource(R.string.learn_none)+"\n"+stringResource(R.string.learn_none_help)) else Panel(Modifier.fillMaxWidth()) {LearnRows(found,library,true,ways)}
        } else Arriving {
            LearnHero(library,s,today)
            LearnChallengeCard(today,ways.quiz)
            val next=library.next(s)
            if(next!=null)LearnFollowing(next,library,s,ways)
            else Panel(Modifier.fillMaxWidth()) {Row(Modifier.padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Glyph("seal",c.amber,Modifier.size(26.dp));Text(stringResource(R.string.learn_all_done),color=c.text,fontSize=14.sp,lineHeight=22.sp,fontWeight=FontWeight.Bold)
            }}
            Panel(Modifier.fillMaxWidth()) {Box(Modifier.padding(horizontal=14.dp,vertical=6.dp)) {
                SwitchRow(stringResource(R.string.learn_kids),s.kids,stringResource(R.string.learn_kids_help),"child") {on->LearnModel.change(context) {it.copy(kids=on)}}
            }}
            if(s.kids) {QuizKidsCard {ways.ask(null)};QuizOwnCard(ways.own)}
            val columns=if(largeType()) 1 else if(androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp>=680) 3 else 2
            LearnShelf.of(library.doors).forEach {shelf->Part(true) {
                Text(stringResource(shelfTitle(shelf.id)),Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
                Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {shelf.doors.chunked(columns).forEach {row->
                    Row(Modifier.height(IntrinsicSize.Max),horizontalArrangement=Arrangement.spacedBy(12.dp)) {row.forEachIndexed {i,d->
                        // The last of a shelf takes the room that is left in its row.
                        val room=if(i==row.lastIndex) columns-row.size+1 else 1
                        val (done,total)=library.progress(d,s)
                        LearnDoorCard(d,done,total,Modifier.weight(room.toFloat()).fillMaxHeight()) {ways.door(d.id)}
                    }}
                }}
            }}
            val kept=s.saved.count {library.lesson(it)!=null}
            if(kept>0)Panel(Modifier.fillMaxWidth()) {Box(Modifier.padding(horizontal=14.dp,vertical=4.dp)) {LinkRow(stringResource(R.string.learn_saved),digits(kept),glyph="bookmark",onClick=ways.saved)}}
            Column(Modifier.fillMaxWidth(),horizontalAlignment=Alignment.CenterHorizontally) {
                if(Counts.language(context)!="ar")Text(stringResource(R.string.learn_arabic_note),color=c.secondary,fontSize=12.sp)
                TextButton({about=true},Modifier.heightIn(min=48.dp)) {Glyph("shield",c.mint,Modifier.size(17.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.learn_about),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)}
            }
        }
    }
    if(about)LearnAbout {about=false}
}
private fun shelfTitle(id: String)=when(id) {"faith"->R.string.learn_shelf_faith;"word"->R.string.learn_shelf_word;"prophet"->R.string.learn_shelf_prophet;"worship"->R.string.learn_shelf_worship;"heart"->R.string.learn_shelf_heart;"people"->R.string.learn_shelf_people;else->R.string.learn_shelf_after}

@Composable private fun LearnSearch(query: String,onChange: (String)->Unit) {
    val c=LocalPalette.current;val clear=stringResource(R.string.common_close)
    OutlinedTextField(query,{onChange(it.take(80))},singleLine=true,modifier=Modifier.fillMaxWidth(),shape=RoundedCornerShape(18.dp),
        placeholder={Text(stringResource(R.string.learn_search),fontSize=14.sp,color=c.secondary)},leadingIcon={Glyph("search",c.secondary,Modifier.size(18.dp))},
        trailingIcon=if(query.isEmpty()) null else {{Box(Modifier.size(48.dp).clip(CircleShape).clickable {onChange("")}.semantics {contentDescription=clear},contentAlignment=Alignment.Center) {Glyph("close",c.secondary,Modifier.size(16.dp))}}},
        colors=OutlinedTextFieldDefaults.colors(focusedBorderColor=c.mint,unfocusedBorderColor=c.border,focusedTextColor=c.text,unfocusedTextColor=c.text,cursorColor=c.mint,focusedContainerColor=c.surface,unfocusedContainerColor=c.surface))
}

/** Words beside a drawing, or above it in the largest sizes. */
@Composable internal fun BesideOrAbove(gap: Int=10,content: @Composable (Modifier)->Unit,art: @Composable ()->Unit) {
    if(largeType())Column(verticalArrangement=Arrangement.spacedBy(gap.dp)) {content(Modifier.fillMaxWidth());art()}
    else Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(gap.dp)) {content(Modifier.weight(1f));art()}
}
@Composable private fun LearnHero(library: LearnLibrary,s: LearnState,today: LocalDate) {
    val c=LocalPalette.current;val accent=c.stage(Stage.IQAMA);val done=library.order.count {it in s.done}
    Column(Modifier.fillMaxWidth().sky(Stage.IQAMA,32).padding(horizontal=20.dp,vertical=18.dp)) {
        BesideOrAbove(content={m->Column(m,verticalArrangement=Arrangement.spacedBy(5.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
                Box(Modifier.size(7.dp).background(accent,CircleShape));Text(stringResource(R.string.learn_kicker),color=accent,fontSize=13.sp,fontWeight=FontWeight.Bold)
            }
            Text(stringResource(R.string.learn_headline),Modifier.semantics {heading()},color=c.cardText,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.learn_tagline),color=c.cardDetail,fontSize=13.sp,lineHeight=20.sp)
        }}) {LearnSky(library.doors.map {d->library.progress(d,s).let {(n,t)->n/maxOf(t,1).toFloat()}},Modifier.size(136.dp))}
        // The section's name, from the mushaf itself: «قل هذه سبيلي أدعو إلى الله على بصيرة».
        val mushaf=rememberMushaf()
        mushaf?.words?.passage("12:108","1-8")?.let {words->Column(Modifier.fillMaxWidth().padding(top=8.dp).semantics(mergeDescendants=true) {},horizontalAlignment=Alignment.CenterHorizontally) {
            Scripture(words,21f,Modifier.fillMaxWidth(),c.cardText);Text(cited(mushaf,12,108),color=c.cardDetail,fontSize=12.sp)
        }}
        Box(Modifier.fillMaxWidth().padding(vertical=13.dp).height(1.dp).background(accent.copy(alpha=.18f)))
        Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(if(done==0) stringResource(R.string.learn_begin_hint) else stringResource(R.string.learn_read_of,done,library.order.size),Modifier.weight(1f),color=c.cardText,fontSize=13.sp,lineHeight=19.sp)
            s.today(today).takeIf {it>0}?.let {n->Glyph("sparkle",accent,Modifier.size(14.dp));Text(stringResource(R.string.learn_today,digits(n)),color=accent,fontSize=12.sp)}
        }
        if(done>0)ProgressLine(done/maxOf(library.order.size,1).toFloat(),accent,Modifier.padding(top=8.dp),6.dp)
    }
}

/** The door to the challenge, with its own cup: today's question while it waits, else what was reached. */
@Composable internal fun LearnChallengeCard(today: LocalDate,onOpen: ()->Unit) {
    val c=LocalPalette.current;val streak=QuizModel.state.streak(today);val gold=Color(0xFFF0C787)
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(Brush.linearGradient(listOf(c.accent.light,c.accent.nightStart))).drawBehind {
        val x=if(layoutDirection==androidx.compose.ui.unit.LayoutDirection.Rtl) size.width-28.dp.toPx() else 28.dp.toPx()
        listOf(75f,115f).forEach {r->drawCircle(Color.White.copy(alpha=.09f),r.dp.toPx(),Offset(x,size.height/2),style=androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx()))}
    }.border(1.dp,Color.White.copy(alpha=.12f),RoundedCornerShape(26.dp)).clickable(role=Role.Button,onClick=onOpen).padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(15.dp)) {
        Box(Modifier.size(58.dp).background(Brush.verticalGradient(listOf(Color(0xFFF4DE9E),Color(0xFFC79A43))),RoundedCornerShape(17.dp)).border(1.dp,Color.White.copy(alpha=.45f),RoundedCornerShape(17.dp)),contentAlignment=Alignment.Center) {Glyph("trophy",c.accent.nightStart,Modifier.size(30.dp))}
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
            Text(stringResource(R.string.tab_quiz),color=Color.White,fontSize=19.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(if(QuizModel.dailyWaits(today)) R.string.learn_quiz_waits else R.string.learn_quiz_line),color=Color.White.copy(alpha=.86f),fontSize=13.sp,lineHeight=19.sp)
        }
        if(streak>1) {
            val said=stringResource(R.string.streak_days,digits(streak))
            Row(Modifier.clearAndSetSemantics {contentDescription=said},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(3.dp)) {Glyph("flame",gold,Modifier.size(17.dp));Text(digits(streak),color=gold,fontSize=15.sp,fontWeight=FontWeight.Bold)}
        }
        Glyph("chevron",Color.White.copy(alpha=.8f),Modifier.size(16.dp))
    }
}
@Composable private fun LearnFollowing(l: Lesson,library: LearnLibrary,s: LearnState,ways: LearnWays) {
    val c=LocalPalette.current;val begun=s.last==l.id
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Row(Modifier.semantics(mergeDescendants=true) {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
            SoftBadge(doorGlyph(library.door(l.id)?.symbol.orEmpty()),size=46)
            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                Text(stringResource(if(begun) R.string.learn_continue else if(s.done.isEmpty()) R.string.learn_first else R.string.learn_next),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold)
                Text(arabicWords(l.title),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold)
                Text(place(l,library),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            }
            Text(minutesOf(l),color=c.secondary,fontSize=12.sp)
        }
        MainButton(stringResource(if(begun) R.string.learn_go_on else R.string.learn_open)) {ways.lesson(l.id)}
    }}
}
@Composable private fun place(l: Lesson,library: LearnLibrary)=arabicWords(listOfNotNull(library.door(l.id)?.title,library.branch(l.id)?.title).joinToString(" · "))

@Composable private fun LearnDoorCard(d: LearnDoor,done: Int,total: Int,modifier: Modifier,onOpen: ()->Unit) {
    val c=LocalPalette.current;val whole=done==total;val ink=if(whole) c.amber else c.mint;val shape=RoundedCornerShape(24.dp)
    Column(modifier.clip(shape).background(c.surface).then(if(whole) Modifier.background(Madar.gold.copy(alpha=.10f)) else Modifier).border(1.dp,if(whole) c.amber.copy(alpha=.5f) else c.border,shape).clickable(role=Role.Button,onClick=onOpen).padding(15.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth()) {SoftBadge(doorGlyph(d.symbol),ink,44);Spacer(Modifier.weight(1f));if(whole)Glyph("seal",c.amber,Modifier.size(22.dp))}
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
            Text(arabicWords(d.title),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold)
            Text(arabicWords(d.line),color=c.secondary,fontSize=12.sp,lineHeight=19.sp)
        }
        Text(if(done==0) stringResource(R.string.learn_lessons,digits(total)) else stringResource(R.string.day_of_five,digits(done),digits(total)),color=c.secondary,fontSize=11.5.sp)
        ProgressLine(done/maxOf(total,1).toFloat(),ink,height=6.dp)
    }
}

/** Lessons, one under another, joined by a thread as they are walked through. */
@Composable private fun LearnRows(lessons: List<Lesson>,library: LearnLibrary,showDoor: Boolean,ways: LearnWays) {
    val c=LocalPalette.current;val s=LearnModel.state;val read=stringResource(R.string.learn_done_label);val kept=stringResource(R.string.learn_saved)
    Column(Modifier.padding(vertical=6.dp)) {lessons.forEachIndexed {i,l->
        val done=l.id in s.done
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {ways.lesson(l.id)}.semantics {if(done)stateDescription=read}.height(IntrinsicSize.Min).heightIn(min=56.dp).padding(horizontal=16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
            Box(Modifier.width(24.dp).fillMaxHeight().drawBehind {
                if(!showDoor) {
                    val x=size.width/2;val m=size.height/2;val r=11.dp.toPx();val w=1.5.dp.toPx()
                    if(i>0)drawLine(c.border,Offset(x,0f),Offset(x,m-r),w);if(i<lessons.lastIndex)drawLine(c.border,Offset(x,m+r),Offset(x,size.height),w)
                }
            },contentAlignment=Alignment.Center) {
                if(done)Box(Modifier.size(22.dp).background(c.mint,CircleShape),contentAlignment=Alignment.Center) {Glyph("check",c.bg,Modifier.size(14.dp))}
                else Box(Modifier.size(20.dp).border(1.6.dp,c.secondary.copy(alpha=.6f),CircleShape))
            }
            Column(Modifier.weight(1f).padding(vertical=9.dp),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                Text(arabicWords(l.title),color=c.text,fontSize=15.5.sp,lineHeight=23.sp,fontWeight=FontWeight.Medium)
                Text(if(showDoor) place(l,library) else minutesOf(l),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            }
            if(l.id in s.saved)Box(Modifier.semantics {contentDescription=kept}) {Glyph("bookmark",c.amber,Modifier.size(16.dp))}
            Glyph("chevron",c.secondary,Modifier.size(14.dp))
        }
    }}
}

/** A door: its branches, and the lessons inside each. */
@Composable fun LearnDoorScreen(id: String,ways: LearnWays) {
    val c=LocalPalette.current;val context=LocalContext.current
    LaunchedEffect(Unit) {LearnModel.load(context)}
    BackLink(stringResource(R.string.tab_learn),ways.back)
    val library=LearnModel.library ?: return LearnWait()
    val d=library.doors.firstOrNull {it.id==id} ?: return EmptyNote("search",stringResource(R.string.learn_none))
    val s=LearnModel.state;val (done,total)=library.progress(d,s);val accent=c.stage(Stage.IQAMA)
    var open by rememberSaveable(id) {mutableStateOf((d.branches.firstOrNull {b->b.lessons.any {it.id !in s.done}} ?: d.branches.first()).id)}
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        Column(Modifier.fillMaxWidth().sky(Stage.IQAMA,28).padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(60.dp).background(accent.copy(alpha=.14f),CircleShape).border(1.dp,accent.copy(alpha=.3f),CircleShape),contentAlignment=Alignment.Center) {Glyph(doorGlyph(d.symbol),accent,Modifier.size(28.dp))}
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                    Text(arabicWords(d.title),Modifier.semantics {heading()},color=c.cardText,fontSize=22.sp,lineHeight=32.sp,fontWeight=FontWeight.Bold)
                    Text(arabicWords(d.line),color=c.cardDetail,fontSize=14.sp,lineHeight=21.sp)
                }
            }
            ProgressLine(done/maxOf(total,1).toFloat(),accent,height=6.dp)
            Text(stringResource(R.string.learn_read_of,done,total),color=c.cardDetail,fontSize=12.sp)
        }
        d.branches.forEachIndexed {i,b->
            val n=b.lessons.count {it.id in s.done};val shown=open==b.id;val hint=stringResource(if(shown) R.string.learn_fold else R.string.learn_unfold);val state=stringResource(R.string.learn_read_of,n,b.lessons.size)
            Panel(Modifier.fillMaxWidth()) {
                Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClickLabel=hint) {open=if(shown) "" else b.id}.semantics {stateDescription=state}.padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
                    Ring(n/maxOf(b.lessons.size,1).toFloat(),if(n==b.lessons.size) c.amber else c.mint,Modifier.size(40.dp).clearAndSetSemantics {},3.dp) {Text(digits(i+1),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)}
                    Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                        Text(arabicWords(b.title),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold);Text(arabicWords(b.line),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                    }
                    Glyph(if(shown) "up" else "down",c.secondary,Modifier.size(18.dp))
                }
                AnimatedVisibility(shown) {Column {Box(Modifier.padding(horizontal=16.dp).fillMaxWidth().height(1.dp).background(c.border));LearnRows(b.lessons,library,false,ways)}}
            }
        }
    }
}
@Composable fun LearnSavedScreen(ways: LearnWays) {
    val context=LocalContext.current;LaunchedEffect(Unit) {LearnModel.load(context)}
    BackLink(stringResource(R.string.tab_learn),ways.back)
    Text(stringResource(R.string.learn_saved),Modifier.padding(top=6.dp,bottom=14.dp).semantics {heading()},color=LocalPalette.current.text,fontSize=26.sp,fontWeight=FontWeight.Bold)
    val library=LearnModel.library ?: return LearnWait();val list=LearnModel.state.saved.reversed().mapNotNull(library::lesson)
    if(list.isEmpty())EmptyNote("bookmark",stringResource(R.string.learn_saved_none)) else Panel(Modifier.fillMaxWidth()) {LearnRows(list,library,true,ways)}
}
/** Where the lessons come from, said plainly. */
@Composable private fun LearnAbout(onClose: ()->Unit) {
    val c=LocalPalette.current
    OverPage(stringResource(R.string.learn_about),onClose) {Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp).padding(top=8.dp,bottom=overBottom()),verticalArrangement=Arrangement.spacedBy(18.dp)) {
        listOf("mushaf" to R.string.learn_about_quran,"quote" to R.string.learn_about_hadith,"layers" to R.string.learn_about_books,"flag" to R.string.learn_about_honest,"question" to R.string.learn_about_ask).forEach {(glyph,text)->
            Row(horizontalArrangement=Arrangement.spacedBy(14.dp)) {SoftBadge(glyph);Text(stringResource(text),Modifier.weight(1f),color=c.text,fontSize=15.sp,lineHeight=25.sp)}
        }
    }}
}

// ── A lesson: a child's words first, then the explanation, and under every statement where it comes from. ──

/** How a source is named under the words that rest on it. */
private class Citation(val ref: String,val title: String,val detail: String?=null,/** "sura:aya", to open in the mushaf. */ val verse: String?=null,val page: String?=null,val glyph: String,/** Where in the book. */ val place: String?=null)
@Composable private fun citation(ref: String,l: Lesson,library: LearnLibrary,d: Mushaf.Data?): Citation? = when(val r=LearnRef.of(ref)) {
    is LearnRef.Verse -> d?.takeIf {r.to<=it.surahs[r.sura-1].verses}?.let {Citation(ref,cited(it,r.sura,r.from,r.to),verse="${r.sura}:${r.from}",glyph="mushaf")}
    is LearnRef.Hadith -> {
        // The two Sahihs need no grade beside them.
        val grade=library.grades[ref]?.let {g->when(g) {"صحيح"->stringResource(R.string.learn_grade_sahih);"حسن"->stringResource(R.string.learn_grade_hasan);"حسن صحيح"->stringResource(R.string.learn_grade_hasan_sahih);else->g}}
        val book=when(r.book) {"bukhari"->R.string.hadith_book_bukhari;"muslim"->R.string.hadith_book_muslim;"abudawud"->R.string.hadith_book_abudawud;"tirmidhi"->R.string.hadith_book_tirmidhi;"nasai"->R.string.hadith_book_nasai;else->R.string.hadith_book_ibnmajah}
        Citation(ref,stringResource(book)+" "+plainNumber(r.number),grade?.let {stringResource(R.string.learn_grade,it)},glyph="quote")
    }
    is LearnRef.Source -> l.books.getOrNull(r.index)?.let {b->Citation(ref,arabicWords(b.book),arabicWords(b.author+"، "+b.place),page=b.page,glyph="book2",place=arabicWords(b.place))}
    null -> null
}
/** A number that names a place, without marks between its thousands. */
@Composable private fun plainNumber(n: Int): String {val context=LocalContext.current;return Counts.digits(context,n.toString())}
/** What each says under one paragraph: a book cited more than once there says where, and is not named again right after itself. */
private fun chips(all: List<Citation>): List<String> = all.mapIndexed {i,c->
    if(c.place==null || all.count {it.title==c.title}<2) c.title else if(i>0 && all[i-1].title==c.title) c.place else c.title+"، "+c.place
}

@OptIn(ExperimentalLayoutApi::class)
@Composable fun LessonScreen(id: String,today: LocalDate,/** Opened from its own door, and so back to it. */ fromDoor: Boolean,ways: LearnWays) {
    val c=LocalPalette.current;val context=LocalContext.current;val haptics=LocalHapticFeedback.current
    LaunchedEffect(id) {LearnModel.load(context);if(LearnModel.library?.lesson(id)!=null)LearnModel.change(context) {if(it.last==id) it else it.copy(last=id)};QuizModel.load(context)}
    val library=LearnModel.library;val s=LearnModel.state;val l=library?.lesson(id);val door=library?.door(id)
    if(library==null || l==null) {
        BackLink(stringResource(R.string.tab_learn),ways.back)
        if(library==null)LearnWait() else EmptyNote("search",stringResource(R.string.learn_none))
        return
    }
    val d=rememberMushaf();val done=id in s.done;val kept=id in s.saved
    var more by rememberSaveable(id) {mutableStateOf(false)};var justDone by remember(id) {mutableStateOf(false)};var verse by remember {mutableStateOf<String?>(null)}
    val open={cite: Citation->if(cite.verse!=null)verse=cite.verse else cite.page?.let {openWeb(context,it)};Unit}
    Column(verticalArrangement=Arrangement.spacedBy(16.dp)) {
        Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {BackLink(if(fromDoor && door!=null) arabicWords(door.title) else stringResource(R.string.setup_back),ways.back)}
            RoundButton(stringResource(if(kept) R.string.learn_unsave else R.string.learn_save),{LearnModel.change(context) {it.toggleSaved(id)}},plain=true) {
                if(kept)Box(Modifier.size(38.dp).background(c.amber.copy(alpha=.18f),CircleShape),contentAlignment=Alignment.Center) {Glyph("bookmark",c.amber)} else Glyph("bookmark",c.mint)
            }
            RoundButton(stringResource(R.string.learn_share),{shareText(context,sharedLesson(context,l,library,d))},plain=true) {Glyph("share",c.mint)}
        }
        RightToLeft {Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
            FlowRow(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(14.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                Ar(library.branch(id)?.title.orEmpty(),color=c.amber,size=13f,bold=true)
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(5.dp)) {Glyph("clock",c.secondary,Modifier.size(14.dp));Text(minutesOf(l),color=c.secondary,fontSize=12.5.sp)}
                if(done)Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(5.dp)) {Glyph("check",c.mint,Modifier.size(14.dp));Text(stringResource(R.string.learn_done_label),color=c.mint,fontSize=12.5.sp,fontWeight=FontWeight.Bold)}
            }
            Ar(l.title,Modifier.fillMaxWidth().semantics {heading()},size=29f,line=1.45f,bold=true)
        }}
        LessonKid(l.kid,s.kids)
        val first=l.body.indexOfFirst {it.verse!=null || it.hadith!=null}
        // A verse or a hadith a child can hear, then the thing to do; the rest is one touch away.
        if(s.kids && !more) {
            if(first>=0)LessonBlock(l,first,library,d,open)
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(c.mint.copy(alpha=.10f)).clickable(role=Role.Button) {more=true}.heightIn(min=50.dp).padding(horizontal=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.Center) {
                Glyph("words",c.mint,Modifier.size(17.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.learn_more),color=c.mint,fontSize=14.5.sp,fontWeight=FontWeight.Bold)
            }
        } else l.body.indices.forEach {LessonBlock(l,it,library,d,open)}
        if(l.act.isNotEmpty())RightToLeft {Row(Modifier.fillMaxWidth().background(c.mint.copy(alpha=.09f),RoundedCornerShape(22.dp)).semantics(mergeDescendants=true) {}.padding(15.dp),horizontalArrangement=Arrangement.spacedBy(13.dp)) {
            SoftBadge("leaf");Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {Text(stringResource(R.string.learn_act),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold);Ar(l.act,size=15.5f,line=1.65f)}
        }}
        LessonSources(l,library,d,open)
        if(!done)MainButton(stringResource(R.string.learn_finish),"check") {justDone=true;haptics.performHapticFeedback(HapticFeedbackType.LongPress);LearnModel.finish(context,id,today)}
        else {
            if(justDone)Text(stringResource(R.string.learn_done_kind),Modifier.fillMaxWidth().semantics {liveRegion=LiveRegionMode.Polite},color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            library.after(id)?.let {n->Panel(Modifier.fillMaxWidth()) {Row(Modifier.fillMaxWidth().background(c.mint.copy(alpha=.06f)).clickable(role=Role.Button) {ways.lesson(n.id)}.padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {Text(stringResource(R.string.learn_after),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold);Text(arabicWords(n.title),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold)}
                Glyph("chevron",c.mint,Modifier.size(16.dp))
            }}}
        }
        val questions=QuizModel.bank?.about(id)?.size ?: 0
        if(questions>0)Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(c.amber.copy(alpha=.13f)).clickable(role=Role.Button) {ways.ask(id)}.heightIn(min=50.dp).padding(horizontal=12.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.Center) {
            Glyph("trophy",c.amber,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.learn_ask,digits(minOf(questions,10))),color=c.amber,fontSize=14.5.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        }
        ReportButton(ReportItem.of(context,l,door?.title.orEmpty()))
    }
    VerseOver(verse,{verse=null},ways.mushaf)
}
/** Plain words with their sources, to send to someone. */
private fun sharedLesson(context: android.content.Context,l: Lesson,library: LearnLibrary,d: Mushaf.Data?): String {
    val b=l.body.firstOrNull {it.verse!=null || it.hadith!=null}
    val proof=when {
        b?.verse!=null -> d?.words?.passage(b.verse!!,b.words)?.let {t->val r=LearnRef.of(b.verse!!) as LearnRef.Verse;"﴿$t﴾ [${d.surahs[r.sura-1].name}: ${QuranText.ayaNumber(r.from)}${if(r.to>r.from) "–"+QuranText.ayaNumber(r.to) else ""}]"}
        b?.hadith!=null -> (LearnRef.of(b.hadith!!) as LearnRef.Hadith).let {r->"«${b.quote}» "+context.say(when(r.book) {"bukhari"->R.string.hadith_book_bukhari;"muslim"->R.string.hadith_book_muslim;"abudawud"->R.string.hadith_book_abudawud;"tirmidhi"->R.string.hadith_book_tirmidhi;"nasai"->R.string.hadith_book_nasai;else->R.string.hadith_book_ibnmajah})+" "+Counts.digits(context,r.number.toString())}
        else -> null
    }
    return listOfNotNull(l.title,l.kid.takeIf {it.isNotEmpty()},proof,context.say(R.string.learn_shared)).joinToString("\n\n")
}

@Composable private fun LessonKid(text: String,large: Boolean) {
    if(text.isEmpty())return
    val c=LocalPalette.current;val shape=RoundedCornerShape(22.dp)
    RightToLeft {Column(Modifier.fillMaxWidth().background(c.amber.copy(alpha=.10f),shape).border(1.dp,c.amber.copy(alpha=.28f),shape).semantics(mergeDescendants=true) {}.padding(if(large) 20.dp else 15.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {Glyph("child",c.amber,Modifier.size(18.dp));Text(stringResource(R.string.learn_kid_title),color=c.amber,fontSize=13.sp,fontWeight=FontWeight.Bold)}
        Ar(text,size=if(large) 22f else 15.5f,line=1.7f)
    }}
}
@Composable private fun LessonBlock(l: Lesson,i: Int,library: LearnLibrary,d: Mushaf.Data?,open: (Citation)->Unit) {
    val c=LocalPalette.current;val b=l.body[i];val v=b.verse;val h=b.hadith
    when {
        v!=null -> Column(Modifier.fillMaxWidth(),horizontalAlignment=Alignment.CenterHorizontally) {
            val words=remember(d,b) {d?.words?.passage(v,b.words)}
            if(words!=null)VersePage(words) else Box(Modifier.fillMaxWidth().heightIn(min=90.dp),contentAlignment=Alignment.Center) {if(d==null)CircularProgressIndicator(color=c.mint)}
            citation(v,l,library,d)?.let {SourceChip(it,it.title,open)}
        }
        h!=null -> LessonHadith(b.quote.orEmpty(),b.narrator,citation(h,l,library,d))
        !b.saying.isNullOrEmpty() -> LessonSaying(b.saying.orEmpty(),b.narrator.orEmpty(),b.refs.firstOrNull()?.let {citation(it,l,library,d)},open)
        else -> RightToLeft {Column(Modifier.fillMaxWidth().padding(horizontal=2.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            b.text?.let {Ar(it,Modifier.fillMaxWidth(),size=16.5f,line=1.85f)}
            b.points.forEach {p->Row(Modifier.semantics(mergeDescendants=true) {},horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                val ink=c.mint;Box(Modifier.padding(top=8.dp).size(13.dp).drawBehind {najwaMark(Offset(size.width/2,size.height/2),size.height,ink)});Ar(p,Modifier.weight(1f),size=16.5f,line=1.75f)
            }}
            // What the block above or below cites itself is not said twice.
            val beside=listOf(i-1,i+1).mapNotNull(l.body::getOrNull).flatMap {listOfNotNull(it.verse,it.hadith)}.map {it.substringBefore('/')}.toSet()
            SourceChips(b.refs.filter {it.substringBefore('/') !in beside}.mapNotNull {citation(it,l,library,d)},open)
        }}
    }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun SourceChips(all: List<Citation>,open: (Citation)->Unit) {
    if(all.isEmpty())return
    val names=chips(all);FlowRow(horizontalArrangement=Arrangement.spacedBy(7.dp)) {all.forEachIndexed {i,cite->SourceChip(cite,names[i],open)}}
}
/** The source, small and near: touched, it opens. What opens nothing is not announced as a button. */
@Composable private fun SourceChip(cite: Citation,name: String,open: (Citation)->Unit) {
    val c=LocalPalette.current;val hint=stringResource(if(cite.page!=null) R.string.learn_open_page else R.string.quiz_open_verse);val said=cite.title+(cite.place?.takeIf {name!=cite.title}?.let {"، $it"} ?: "")
    Box((if(cite.verse!=null || cite.page!=null) Modifier.clip(RoundedCornerShape(16.dp)).clickable(role=Role.Button,onClickLabel=hint) {open(cite)} else Modifier).heightIn(min=48.dp).semantics {contentDescription=said},contentAlignment=Alignment.Center) {
        Row(Modifier.background(c.amber.copy(alpha=.12f),RoundedCornerShape(16.dp)).padding(horizontal=11.dp,vertical=6.dp).clearAndSetSemantics {},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
            Glyph(cite.glyph,c.amber,Modifier.size(13.dp));Text(name,Modifier.weight(1f,fill=false),color=c.amber,fontSize=12.5.sp,lineHeight=19.sp,fontWeight=FontWeight.Medium)
        }
    }
}
/** «عن أبي هريرة»: Arabic like the words it opens, and in the case that «عن» asks for. */
internal fun toldBy(narrator: String)=if(narrator.startsWith("من قول ")) narrator else "عن "+if(narrator.startsWith("أبو ")) "أبي "+narrator.drop(4) else narrator
/** A hadith in its own card: who told it, its words, and the book. */
@Composable private fun LessonHadith(quote: String,narrator: String?,cite: Citation?) {
    val c=LocalPalette.current
    RightToLeft {Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(c.mint.copy(alpha=.07f)).height(IntrinsicSize.Min).semantics(mergeDescendants=true) {}) {
        Box(Modifier.padding(vertical=18.dp).width(3.dp).fillMaxHeight().background(c.mint.copy(alpha=.55f),CircleShape))
        Column(Modifier.weight(1f).padding(16.dp),verticalArrangement=Arrangement.spacedBy(9.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Glyph("quote",c.mint,Modifier.size(16.dp));if(narrator!=null)Ar(toldBy(narrator),color=c.mint,size=13.5f,bold=true) else Text(stringResource(R.string.learn_hadith),color=c.mint,fontSize=13.5.sp,fontWeight=FontWeight.Bold)
            }
            Naskh("«$quote»",20f,Modifier.fillMaxWidth())
            cite?.let {Text(it.title+(it.detail?.let {" · $it"} ?: ""),color=c.amber,fontSize=12.5.sp,lineHeight=19.sp,fontWeight=FontWeight.Bold)}
        }
    }}
}
/** The words of a Companion or an imam, set apart from verse and hadith: gold, centred, under their own name and book. */
@Composable private fun LessonSaying(words: String,who: String,cite: Citation?,open: (Citation)->Unit) {
    val c=LocalPalette.current;val shape=RoundedCornerShape(24.dp);val ink=c.amber
    RightToLeft {Column(Modifier.fillMaxWidth().clip(shape).background(Madar.gold.copy(alpha=.09f)).border(1.dp,ink.copy(alpha=.24f),shape).padding(horizontal=20.dp,vertical=18.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(12.dp)) {
        Box(Modifier.widthIn(max=190.dp).fillMaxWidth().height(18.dp).drawBehind {
            val m=Offset(size.width/2,size.height/2);val gap=20.dp.toPx();val w=1.dp.toPx()
            drawLine(ink.copy(alpha=.35f),Offset(0f,m.y),Offset(m.x-gap,m.y),w);drawLine(ink.copy(alpha=.35f),Offset(m.x+gap,m.y),Offset(size.width,m.y),w);najwaMark(m,size.height,ink)
        })
        Naskh(words,21f,Modifier.fillMaxWidth(),align=TextAlign.Center)
        Ar(who,color=ink,size=14.5f,bold=true,align=TextAlign.Center)
        cite?.let {x->val text=listOfNotNull(x.title,x.detail).joinToString(stringResource(R.string.list_separator_23))
            Box((if(x.page!=null) Modifier.clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button,onClickLabel=stringResource(R.string.learn_open_page)) {open(x)} else Modifier).heightIn(min=48.dp).padding(horizontal=8.dp),contentAlignment=Alignment.Center) {Text(text,color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp,textAlign=TextAlign.Center)}
        }
    }}
}
@Composable private fun LessonSources(l: Lesson,library: LearnLibrary,d: Mushaf.Data?,open: (Citation)->Unit) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(horizontal=16.dp,vertical=14.dp)) {
        Row(Modifier.padding(bottom=6.dp).semantics {heading()},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {Glyph("book2",c.amber);Text(stringResource(R.string.learn_sources),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)}
        l.allRefs.mapNotNull {citation(it,l,library,d)}.forEach {x->
            val leads=x.verse!=null || x.page!=null
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).then(if(leads) Modifier.clickable(role=Role.Button,onClickLabel=stringResource(if(x.page!=null) R.string.learn_open_page else R.string.quiz_open_verse)) {open(x)} else Modifier.semantics(mergeDescendants=true) {}).heightIn(min=48.dp).padding(vertical=5.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Glyph(x.glyph,c.amber,Modifier.size(17.dp))
                Column(Modifier.weight(1f)) {Text(x.title,color=c.text,fontSize=14.5.sp,lineHeight=22.sp,fontWeight=FontWeight.Medium);x.detail?.let {Text(it,color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}}
                if(leads)Glyph(if(x.page!=null) "web" else "chevron",c.secondary,Modifier.size(15.dp))
            }
        }
    }}
}

/** Under today's question at home, for who has begun: the lesson that comes next. */
@Composable internal fun LearnHomeLine(onOpen: (String)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val s=LearnModel.state
    LaunchedEffect(Unit) {LearnModel.know(context)}
    // Only who learns here waits for the lessons to be read.
    LaunchedEffect(s.last==null) {if(s.last!=null)LearnModel.load(context)}
    val l=if(s.last==null) null else LearnModel.library?.next(s)
    if(l!=null)Panel(Modifier.fillMaxWidth().padding(top=12.dp)) {Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onOpen(l.id)}.padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(13.dp)) {
        SoftBadge("learn",c.amber);Column(Modifier.weight(1f)) {
            Text(stringResource(if(s.last in s.done) R.string.learn_next else R.string.learn_continue),color=c.amber,fontSize=12.sp,fontWeight=FontWeight.Bold);Text(arabicWords(l.title),color=c.text,fontSize=14.5.sp,lineHeight=22.sp,fontWeight=FontWeight.Bold)
        }
        Glyph("chevron",c.secondary,Modifier.size(15.dp))
    }}
}
