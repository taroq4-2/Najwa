package org.najwa.app.ui

import android.content.Intent
import android.graphics.Bitmap
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.PreferencesStore
import org.najwa.app.platform.launchExternal
import org.najwa.core.*
import java.io.File

// The certificates on their pages: the one just earned with its name and template, «شهاداتي», and how one gets on with time.

/** Small pictures, drawn one after another so that scrolling stays smooth, and kept while the app is open. */
private object QuizThumbs {
    private val kept=object: LruCache<String,Bitmap>(24*1024) {override fun sizeOf(key: String,value: Bitmap)=value.byteCount/1024};private val turn=Mutex()
    suspend fun picture(context: android.content.Context,d: QuizPaper,p: Preferences,width: Int): Bitmap? {
        val key=listOf(d.id,d.name,d.look,width,p.digits,p.hijriOffset,p.city.zoneId,Counts.language(context)).joinToString("|");kept.get(key)?.let {return it}
        return turn.withLock {kept.get(key) ?: withContext(Dispatchers.Default) {runCatching {QuizPress.picture(context,d,p,width)}.getOrNull()}?.also {kept.put(key,it)}}
    }
}
@Composable private fun settingsNow(): Preferences {val context=LocalContext.current;return remember(QuizModel.state) {PreferencesStore(context).read()}}
/** A certificate's face, its room held from the start so nothing jumps when it is drawn. */
@Composable private fun PaperPicture(d: QuizPaper,width: Int,radius: Int,modifier: Modifier=Modifier,said: Boolean=false,wait: Long=0) {
    val c=LocalPalette.current;val context=LocalContext.current;val p=settingsNow();var picture by remember(d.id) {mutableStateOf<Bitmap?>(null)};val shape=RoundedCornerShape(radius.dp)
    val words=if(said) remember(d,p) {QuizPress.spoken(context,d,p)} else ""
    LaunchedEffect(d,p,width) {if(picture!=null && wait>0)delay(wait);QuizThumbs.picture(context,d,p,width)?.let {picture=it}}
    Box(modifier.aspectRatio(842/595f).shadow(if(picture==null) 0.dp else 7.dp,shape).background(c.surface,shape).clip(shape).border(1.dp,c.border,shape).then(if(said) Modifier.semantics {contentDescription=words;role=Role.Image} else Modifier.clearAndSetSemantics {})) {
        picture?.let {Image(it.asImageBitmap(),null,Modifier.fillMaxSize(),contentScale=ContentScale.Fit)}
    }
}
private fun send(context: android.content.Context,file: File,type: String,words: String) {
    val uri=FileProvider.getUriForFile(context,"${context.packageName}.adhan.files",file)
    val out=Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM,uri).putExtra(Intent.EXTRA_TITLE,file.name).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    if(type.startsWith("image"))out.putExtra(Intent.EXTRA_TEXT,words)
    out.clipData=android.content.ClipData.newRawUri(file.name,uri)
    launchExternal(context,Intent.createChooser(out,null))
}

/** The certificate itself: seen, named, dressed and shared. */
@Composable internal fun QuizCertificateCard(given: QuizPaper) {
    val c=LocalPalette.current;val context=LocalContext.current;val scope=rememberCoroutineScope();val focus=LocalFocusManager.current;val keyboard=LocalSoftwareKeyboardController.current;val p=settingsNow()
    // As kept, with the name and the template chosen since.
    val d=QuizModel.paper(given.id) ?: given;var name by rememberSaveable(given.id) {mutableStateOf(d.name)};var asked by remember {mutableStateOf(false)};var busy by remember {mutableStateOf(false)};var failed by remember {mutableStateOf(false)}
    val asking=remember {FocusRequester()};val written=name.trim()
    // Kept on this certificate; a name already there is never wiped by an empty field.
    fun sign() {if(written.isNotEmpty() && written!=(QuizModel.paper(given.id) ?: given).name)QuizModel.sign(context,given.id,written)}
    // The name kept from before is offered on the test just taken, never put on an older one.
    LaunchedEffect(given.id) {if(name.isEmpty() && QuizModel.state.results.lastOrNull()?.id==given.id && QuizModel.state.name.isNotEmpty()) {name=QuizModel.state.name;QuizModel.sign(context,given.id,name)}}
    val leaving by rememberUpdatedState(::sign);DisposableEffect(given.id) {onDispose {leaving()}}
    val title=if(given is QuizPaper.All) R.string.quiz_all_title else if(d.passed) R.string.quiz_cert_title else R.string.quiz_part_title
    // The name in the field is the one that goes out, even before the keyboard is put away.
    fun share(pdf: Boolean) {
        if(written.isEmpty()) {asked=true;runCatching {asking.requestFocus()};return}
        focus.clearFocus();keyboard?.hide();sign();busy=true;failed=false;val now=QuizModel.paper(given.id) ?: d.named(written)
        scope.launch {val f=withContext(Dispatchers.Default) {runCatching {if(pdf) QuizPress.file(context,now,p) else QuizPress.image(context,now,p)}.getOrNull()};busy=false;if(f!=null)send(context,f,if(pdf) "application/pdf" else "image/png",QuizPress.spoken(context,now,p)) else failed=true}
    }
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.background(if(d.passed) c.amber.copy(alpha=.06f) else Color.Transparent).padding(16.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(11.dp)) {SoftBadge(if(d.passed) "medal" else "timetable",c.amber,42);Text(stringResource(title),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=17.sp,lineHeight=25.sp,fontWeight=FontWeight.Bold)}
        PaperPicture(if(written.isEmpty()) d else d.named(written),1300,12,Modifier.fillMaxWidth(),true,350)
        Column(verticalArrangement=Arrangement.spacedBy(6.dp)) {
            val missing=asked && written.isEmpty()
            OutlinedTextField(name,{name=it.replace('\n',' ').takeCodePoints60()},Modifier.fillMaxWidth().focusRequester(asking).onFocusChanged {if(!it.isFocused)sign()},singleLine=true,isError=missing,shape=RoundedCornerShape(15.dp),label={Text(stringResource(R.string.quiz_name_label))},placeholder={Text(stringResource(R.string.quiz_name_hint))},
                keyboardOptions=KeyboardOptions(capitalization=KeyboardCapitalization.Words,imeAction=ImeAction.Done),keyboardActions=KeyboardActions {sign();focus.clearFocus()})
            Text(stringResource(R.string.quiz_name_child),color=if(missing) c.amber else c.secondary,fontSize=12.5.sp,lineHeight=19.sp)
        }
        Column(verticalArrangement=Arrangement.spacedBy(6.dp)) {
            QuizPills("palette",stringResource(R.string.quiz_look_title),QuizLook.entries,d.look,{stringResource(when(it) {QuizLook.WOVEN->R.string.quiz_look_woven;QuizLook.NIGHT->R.string.quiz_look_night;QuizLook.SERENE->R.string.quiz_look_serene})}) {QuizModel.dress(context,given.id,it)}
            Text(stringResource(R.string.quiz_look_note),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)
        }
        GatherButton(stringResource(if(d.passed) R.string.quiz_cert_share else R.string.quiz_part_share),busy) {share(true)}
        SoftLink(stringResource(R.string.quiz_image_share),"image") {if(!busy)share(false)}
        if(failed)NoteRow(stringResource(R.string.quiz_share_failed_23))
    }}
}

/** «شهاداتي»: every certificate earned, by person when there are several. */
@Composable fun QuizShelfScreen(ways: QuizWays) {
    val c=LocalPalette.current;val context=LocalContext.current;LaunchedEffect(Unit) {QuizModel.load(context);QuizModel.settle(context)};val s=QuizModel.state
    val people=remember(s.results) {s.certificates.groupBy {nameKey(it.name)}.values.toList()}
    BackLink(stringResource(R.string.tab_quiz),ways.back);Text(stringResource(R.string.quiz_shelf_title),Modifier.padding(top=4.dp,bottom=14.dp).semantics {heading()},color=c.text,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
    if(!QuizModel.known)return
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        s.completions.reversed().forEach {key(it.id) {PaperFace(QuizPaper.All(it),Modifier.fillMaxWidth(),true) {ways.paper(it.id)}}}
        if(s.completions.none {it.owner==nameKey(s.name)}) {
            // How far the certificate for all four levels still is. Lit under several names: said, or the count would seem wrong.
            val lit=s.passedBy(s.name).keys
            Panel(Modifier.fillMaxWidth()) {Row(Modifier.semantics(mergeDescendants=true) {}.padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(15.dp)) {
                if(!largeType())QuizOrbits(Modifier.size(84.dp),lit=lit)
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(R.string.quiz_all_title),color=c.text,fontSize=16.5.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold);Text(stringResource(R.string.cert_all_passed,digits(lit.size),digits(4)),color=c.amber,fontSize=14.sp,fontWeight=FontWeight.Bold)
                    Text(stringResource(if(lit.size<QuizLevel.entries.count {(s.best(it) ?: 0)>=60}) R.string.quiz_all_one_name else R.string.quiz_all_waiting),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)
                }
            }}
        }
        if(people.isEmpty())Text(stringResource(R.string.quiz_shelf_empty),Modifier.fillMaxWidth().padding(top=20.dp),color=c.secondary,fontSize=15.sp,lineHeight=23.sp,textAlign=TextAlign.Center)
        val columns=if(largeType()) 1 else if(LocalConfiguration.current.screenWidthDp>=680) 4 else 2
        people.forEach {list->
            if(people.size>1)Text(list.first().name.ifEmpty {stringResource(R.string.quiz_no_name)},Modifier.padding(top=4.dp).semantics {heading()},color=c.text,fontSize=19.sp,lineHeight=28.sp,fontWeight=FontWeight.Bold)
            list.chunked(columns).forEach {row->Row(Modifier.height(IntrinsicSize.Max),horizontalArrangement=Arrangement.spacedBy(12.dp)) {row.forEach {r->key(r.id) {PaperFace(QuizPaper.Test(r),Modifier.weight(1f).fillMaxHeight()) {ways.paper(r.id)}}};repeat(columns-row.size) {Spacer(Modifier.weight(1f))}}}
        }
        if(people.isNotEmpty())Text(stringResource(R.string.quiz_shelf_help),Modifier.fillMaxWidth().padding(horizontal=12.dp),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp,textAlign=TextAlign.Center)
    }
}
/** A certificate on the shelf: its picture, whose it is, and what for. */
@Composable private fun PaperFace(d: QuizPaper,modifier: Modifier,large: Boolean=false,onOpen: ()->Unit) {
    val c=LocalPalette.current;val nameless=stringResource(R.string.quiz_no_name)
    Panel(modifier,if(large) 26 else 20) {Column(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).background(if(large) c.amber.copy(alpha=.09f) else Color.Transparent).padding(if(large) 16.dp else 11.dp),verticalArrangement=Arrangement.spacedBy(2.dp)) {
        PaperPicture(d,if(large) 1000 else 520,if(large) 14 else 10,Modifier.fillMaxWidth())
        Text(if(large) stringResource(R.string.quiz_all_title) else d.name.ifEmpty {nameless},Modifier.padding(top=8.dp),color=c.text,fontSize=if(large) 16.5.sp else 14.5.sp,lineHeight=if(large) 24.sp else 21.sp,fontWeight=FontWeight.Bold)
        // The name by itself, or one in the other direction would turn the percentage round.
        Text(when(d) {is QuizPaper.Test->stringResource(d.r.level.title)+" · "+percentText(d.percent)+" · "+stringResource(d.r.grade.title);is QuizPaper.All->"\u2068"+d.name.ifEmpty {nameless}+"\u2069 · "+percentText(d.percent)+" · "+stringResource(d.c.grade.title)},color=c.secondary,fontSize=12.5.sp,lineHeight=18.sp)
        Text(resultDay(d.date),color=c.secondary,fontSize=11.5.sp,lineHeight=17.sp)
    }}
}
/** One certificate opened again. */
@Composable fun QuizPaperScreen(id: String,ways: QuizWays,/** A newer certificate takes the page. */ onIssued: (String)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;LaunchedEffect(Unit) {QuizModel.load(context)};val d=QuizModel.paper(id)
    BackLink(stringResource(R.string.quiz_shelf_title),ways.back)
    Text(when(d) {is QuizPaper.Test->stringResource(d.r.level.title);is QuizPaper.All->stringResource(R.string.cert_all_levels);null->stringResource(R.string.quiz_shelf_title)},Modifier.padding(top=4.dp,bottom=14.dp).semantics {heading()},color=c.text,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
    if(d==null) {if(QuizModel.known)Text(stringResource(R.string.quiz_shelf_empty),color=c.secondary,fontSize=15.sp,lineHeight=23.sp);return}
    Column(verticalArrangement=Arrangement.spacedBy(14.dp)) {
        key(d.id) {QuizCertificateCard(d)}
        when(d) {
            is QuizPaper.Test->QuizLinkCard("book2",stringResource(R.string.quiz_answers),stringResource(R.string.quiz_right_count,d.r.right,d.r.total)) {ways.answers(d.r)}
            is QuizPaper.All->if(remember(QuizModel.state) {QuizModel.state.better(d.c,System.currentTimeMillis())}!=null)Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                Text(stringResource(R.string.quiz_all_better_text),color=c.text,fontSize=14.sp,lineHeight=22.sp);SoftLink(stringResource(R.string.quiz_all_better),"seal") {QuizModel.issueBetter(context,d.c)?.let(onIssued)}}}
        }
        SelectionContainer(Modifier.align(Alignment.CenterHorizontally)) {Text(androidx.compose.ui.res.stringResource(R.string.cert_serial)+" \u2066"+d.serial+"\u2069",color=c.secondary,fontSize=13.sp)}
        Text(stringResource(R.string.cert_honest),Modifier.fillMaxWidth().padding(horizontal=12.dp),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp,textAlign=TextAlign.Center)
    }
}

/** How one gets on with time: a line for one level, and each subject before and lately. */
@Composable internal fun QuizProgressCard(results: List<QuizResult>) {
    val c=LocalPalette.current;var chosen by rememberSaveable {mutableStateOf<QuizLevel?>(null)};val levels=remember(results) {QuizProgress.levels(results)};val level=chosen ?: results.last().level
    val p=remember(results,level) {QuizProgress(results,level)};val topics=remember(results,level) {QuizProgress.topics(results,level)};val color=level.color()
    Panel(Modifier.fillMaxWidth()) {Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(16.dp)) {
        Column {Text(stringResource(R.string.quiz_progress_title),Modifier.semantics {heading()},color=c.text,fontSize=16.5.sp,fontWeight=FontWeight.Bold);Text(stringResource(R.string.quiz_progress_text),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}
        if(levels.size>1)QuizPills("target",stringResource(R.string.quiz_fact_level),levels,level,{stringResource(it.title)},most=2) {chosen=it}
        if(p.isLine) {
            key(level) {ProgressChart(p,color)}
            p.change?.let {(a,b)->Text(stringResource(R.string.quiz_progress_change,percentText(a),percentText(b)),color=c.text,fontSize=13.5.sp,lineHeight=21.sp)}
            HorizontalDivider(color=c.border)
            Column {Text(stringResource(R.string.quiz_progress_topics),Modifier.semantics {heading()},color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold);Text(stringResource(if(topics.isEmpty()) R.string.quiz_progress_topics_few else R.string.quiz_progress_topics_text),color=c.secondary,fontSize=12.5.sp,lineHeight=19.sp)}
            topics.forEach {TopicChange(it,color)}
        } else NoteRow(stringResource(R.string.quiz_progress_few,digits(p.points.size)),good=true,glyph="chart")
    }}
}
@Composable private fun ProgressChart(p: QuizProgress,color: Color) {
    val c=LocalPalette.current;val haptics=LocalHapticFeedback.current;val rtl=LocalLayoutDirection.current==LayoutDirection.Rtl;var touched by remember {mutableStateOf<Int?>(null)};val n=p.points.size
    val shown=p.points.firstOrNull {it.turn==touched} ?: p.points.last();val said=p.points.map {stringResource(R.string.quiz_progress_test,digits(it.turn))+stringResource(R.string.list_separator_23)+resultDay(it.date)+": "+percentText(it.percent)}
    Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Row(Modifier.clearAndSetSemantics {},verticalAlignment=Alignment.Bottom,horizontalArrangement=Arrangement.spacedBy(8.dp)) {Text(percentText(shown.percent),color=c.text,fontSize=23.sp,fontWeight=FontWeight.Bold);Text(resultDay(shown.date),Modifier.padding(bottom=4.dp),color=c.secondary,fontSize=12.5.sp)}
        Row(Modifier.fillMaxWidth().height(170.dp)) {
            Box(Modifier.width(IntrinsicSize.Max).fillMaxHeight().clearAndSetSemantics {}) {listOf(100,60,0).forEach {v->Text(percentText(v),Modifier.align(androidx.compose.ui.BiasAlignment(-1f,1f-2f*v/108f)),color=c.secondary,fontSize=11.sp)}}
            Spacer(Modifier.width(8.dp))
            // The oldest first, from the side that reading starts from. Each point is a stop for who listens.
            Box(Modifier.weight(1f).fillMaxHeight()) {
                androidx.compose.foundation.Canvas(Modifier.fillMaxSize().pointerInput(n,rtl) {
                    fun find(x: Float) {val part=(x/size.width).coerceIn(0f,1f);val f=if(rtl) 1-part else part;val t=(f*n+.5f).toInt().coerceIn(1,n);if(t!=touched) {touched=t;haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)}}
                    awaitEachGesture {val down=awaitFirstDown();find(down.position.x);horizontalDrag(down.id) {find(it.position.x);it.consume()}}
                }) {
                    val top=9.dp.toPx();val room=size.height-2*top
                    fun y(v: Int)=top+room*(1-v/108f)
                    fun x(t: Int)=((t-.5f)/n).let {(if(rtl) 1-it else it)*size.width}
                    for(v in listOf(0,100))drawLine(c.border,Offset(0f,y(v)),Offset(size.width,y(v)),1.dp.toPx())
                    drawLine(c.secondary.copy(alpha=.55f),Offset(0f,y(60)),Offset(size.width,y(60)),1.dp.toPx(),pathEffect=PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(),4.dp.toPx())))
                    drawPath(Path().apply {p.points.forEachIndexed {i,a->if(i==0)moveTo(x(a.turn),y(a.percent)) else lineTo(x(a.turn),y(a.percent))}},color,style=Stroke(2.dp.toPx(),cap=StrokeCap.Round,join=StrokeJoin.Round))
                    p.points.forEach {a->val r=(if(a.id==shown.id) 8.dp else 5.5.dp).toPx();drawCircle(c.surface,r,Offset(x(a.turn),y(a.percent)));drawCircle(color,r-2.dp.toPx(),Offset(x(a.turn),y(a.percent)))}
                }
                Row(Modifier.fillMaxSize()) {said.forEach {t->Box(Modifier.weight(1f).fillMaxHeight().semantics {contentDescription=t})}}
            }
        }
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
            androidx.compose.foundation.Canvas(Modifier.size(20.dp,2.dp)) {drawLine(c.secondary,Offset(0f,size.height/2),Offset(size.width,size.height/2),1.dp.toPx(),pathEffect=PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(),4.dp.toPx())))}
            Text(stringResource(R.string.quiz_progress_pass)+" "+percentText(60),color=c.secondary,fontSize=12.sp)
        }
    }
}
/** Each subject: a hollow mark where it stood, a full one where it stands. */
@Composable private fun TopicChange(t: QuizProgress.Topic,color: Color) {
    val c=LocalPalette.current;val rtl=LocalLayoutDirection.current==LayoutDirection.Rtl
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants=true) {},verticalArrangement=Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {Glyph(t.topic.glyph,c.mint,Modifier.size(17.dp));Text(stringResource(t.topic.title),Modifier.weight(1f),color=c.text,fontSize=14.sp);Text(stringResource(R.string.quiz_progress_change_topic,percentText(t.before),percentText(t.lately)),color=c.secondary,fontSize=12.sp)}
        androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(12.dp).clearAndSetSemantics {}) {
            val r=size.height/2;val w=size.width-2*r;val y=size.height/2
            fun x(v: Int)=(r+w*v/100f).let {if(rtl) size.width-it else it}
            val a=x(t.before);val b=x(t.lately)
            drawLine(c.border,Offset(r,y),Offset(size.width-r,y),4.dp.toPx(),StrokeCap.Round);drawLine(color.copy(alpha=.45f),Offset(a,y),Offset(b,y),4.dp.toPx())
            drawCircle(c.surface,r,Offset(a,y));drawCircle(color,r-1.dp.toPx(),Offset(a,y),style=Stroke(2.dp.toPx()));drawCircle(color,r,Offset(b,y))
        }
    }
}
