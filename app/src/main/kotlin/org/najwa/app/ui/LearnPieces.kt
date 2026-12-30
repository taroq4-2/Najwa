package org.najwa.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.BuildConfig
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*

// What the lessons and the challenge share: their Arabic words, their sky, the verse in its script, and the report of a mistake.

/** Large type, as chosen in the phone's settings: things that stood side by side stand one above the other. */
@Composable internal fun largeType()=LocalDensity.current.fontScale>1.45f

/** The digits chosen in the settings, for words that are Arabic in every language. */
@Composable internal fun arabicWords(text: String): String {
    val digits=WorshipDay.preferences(LocalContext.current).digits
    return remember(text,digits) {Phrases.render(text,digits,"ar")}
}
/** The lessons and the questions are Arabic whatever the app's language is: read from the right, and spoken in Arabic by TalkBack. */
@Composable internal fun Ar(text: String,modifier: Modifier=Modifier,color: Color=LocalPalette.current.text,size: Float=16f,line: Float=1.55f,bold: Boolean=false,semi: Boolean=false,align: TextAlign=TextAlign.Start,exact: Boolean=false) {
    // A parent's own question may be in another language, and is then left as it was written.
    val other=remember(text) {!org.najwa.app.platform.DhikrType.isRtl(text) && text.any(Char::isLetter)}
    Text(if(exact || other) text else arabicWords(text),modifier,color=color,fontSize=size.sp,lineHeight=(size*line).sp,fontWeight=if(bold || semi) FontWeight.Bold else null,
        style=LocalTextStyle.current.merge(if(other) TextStyle(textDirection=TextDirection.Ltr,textAlign=align) else TextStyle(textDirection=TextDirection.Rtl,localeList=LocaleList("ar"),textAlign=align)))
}
@Composable internal fun RightToLeft(content: @Composable ()->Unit)=CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl,content=content)
/** Words of the Quran in the mushaf's own script; never rewritten, not even their digits. */
@Composable internal fun Scripture(text: String,size: Float,modifier: Modifier=Modifier,color: Color=LocalPalette.current.text,align: TextAlign=TextAlign.Center) {
    Text(text,modifier,color=color,fontSize=size.sp,lineHeight=(size*1.95f).sp,fontFamily=QuranFont,
        style=LocalTextStyle.current.merge(TextStyle(textDirection=TextDirection.Rtl,localeList=LocaleList("ar"),textAlign=align)))
}
/** The words of a hadith or a saying, in the clear naskh. */
@Composable internal fun Naskh(text: String,size: Float,modifier: Modifier=Modifier,color: Color=LocalPalette.current.text,align: TextAlign=TextAlign.Start)=
    DhikrWords(arabicWords(text),LockFont.NASKH,size,modifier,1.25f,color,align)

/** The card's sky: the identity's gradient and quiet orbits in the stage's colour, as on the card of the next prayer. */
@Composable internal fun Modifier.sky(stage: Stage,radius: Int=30): Modifier {
    val c=LocalPalette.current;val shape=RoundedCornerShape(radius.dp);val a=c.stage(stage)
    return clip(shape).heroSurface(c,stage).border(1.dp,Brush.linearGradient(listOf(a.copy(alpha=.5f),a.copy(alpha=.10f),a.copy(alpha=.26f))),shape)
}

internal fun DrawScope.najwaMark(at: Offset,size: Float,color: Color)=drawIntoCanvas {DhikrArt.mark(it.nativeCanvas,at.x,at.y,size,color.toArgb())}
/** Najwa's mark within its own full circle, the heart of the lessons' sky and of the challenge's orbits. */
internal fun DrawScope.heartOf(c: Palette,center: Offset,d: Float) {
    drawCircle(Brush.verticalGradient(listOf(c.accent.fill,c.accent.nightStart),center.y-d/2,center.y+d/2),d/2,center)
    drawCircle(Brush.verticalGradient(listOf(Color.White.copy(alpha=.5f),Color.White.copy(alpha=.05f)),center.y-d/2,center.y+d/2),d/2-.5.dp.toPx(),center,style=Stroke(1.dp.toPx()))
    najwaMark(center,d*.44f,Color.White)
}
private fun around(center: Offset,r: Float,degrees: Float): Offset {
    val a=Math.toRadians((degrees-90).toDouble());return Offset(center.x+r*Math.cos(a).toFloat(),center.y+r*Math.sin(a).toFloat())
}
/** Things glide to their places once, when the page opens. */
@Composable internal fun arrival(from: Float): Float {
    val still=rememberStill();var here by remember {mutableStateOf(still)}
    LaunchedEffect(Unit) {here=true}
    return animateFloatAsState(if(here) 0f else from,tween(1400),label="arrival").value
}
/** Najwa's mark with a star for each door around it: a star lights with the first lesson, and is whole when its door is finished. */
@Composable internal fun LearnSky(doors: List<Float>,modifier: Modifier) {
    val c=LocalPalette.current;val accent=c.stage(Stage.IQAMA);val turn=arrival(120f)
    Canvas(modifier.clearAndSetSemantics {}) {
        val d=size.minDimension;val center=Offset(size.width/2,size.height/2)
        drawCircle(accent.copy(alpha=.18f),d*.30f,center,style=Stroke(1.dp.toPx(),pathEffect=PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(),4.dp.toPx()))))
        drawCircle(accent.copy(alpha=.34f),d*.40f,center,style=Stroke(1.dp.toPx()))
        doors.forEachIndexed {i,v->
            val dot=d*(if(v>=1f) .062f else if(v>0f) .050f else .030f)
            val at=around(center,d*(if(i%2==0) .40f else .30f),i*360f/maxOf(doors.size,1)-turn)
            if(v>0f)drawCircle(accent.copy(alpha=.22f),dot,at)
            drawCircle(if(v>=1f) accent else accent.copy(alpha=if(v>0f) .75f else .38f),dot/2,at)
        }
        drawCircle(Brush.radialGradient(listOf(accent.copy(alpha=.36f),accent.copy(alpha=0f)),center,d*.27f),d*.27f,center)
        heartOf(c,center,d*.31f)
    }
}
internal val QuizLevel.stage get()=when(this) {QuizLevel.EASY->Stage.ADHAN;QuizLevel.MEDIUM->Stage.PRAYER;QuizLevel.ADVANCED->Stage.IQAMA;QuizLevel.EXPERT->Stage.SOON}
/** Najwa's mark with the four levels around it: an orbit is lit once its level has been passed. */
@Composable internal fun QuizOrbits(modifier: Modifier,orbits: List<QuizLevel> =QuizLevel.entries,lit: Set<QuizLevel> =emptySet(),tint: Color?=null,glides: Boolean=false) {
    val c=LocalPalette.current;val turn=if(glides) arrival(150f) else 0f
    Canvas(modifier.clearAndSetSemantics {}) {
        val d=size.minDimension;val center=Offset(size.width/2,size.height/2)
        orbits.forEach {l->
            val on=l in lit;val color=tint ?: c.stage(l.stage);val r=d*(.185f+.073f*l.number);val dot=d*(if(on) .066f else .048f)
            drawCircle(color.copy(alpha=if(on) .62f else .24f),r,center,style=Stroke((if(on) 1.6f else 1f).dp.toPx(),pathEffect=if(on) null else PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(),4.dp.toPx()))))
            val at=around(center,r,listOf(38f,292f,138f,218f)[l.ordinal]-turn)
            if(on)drawCircle(color.copy(alpha=.22f),dot*1.05f,at)
            drawCircle(if(on) color else color.copy(alpha=.42f),dot/2,at)
        }
        heartOf(c,center,d*.33f)
    }
}

/** A verse in the script of the mushaf, on its own quiet page. */
@Composable internal fun VersePage(text: String,modifier: Modifier=Modifier,size: Float=24f) {
    val c=LocalPalette.current
    Box(modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.surface.copy(alpha=.72f)).border(1.dp,c.amber.copy(alpha=.34f),RoundedCornerShape(20.dp)).padding(3.5.dp)
        .border(1.dp,c.amber.copy(alpha=.16f),RoundedCornerShape(16.5.dp)).padding(horizontal=12.dp,vertical=8.dp),contentAlignment=Alignment.Center) {Scripture(text,size,Modifier.fillMaxWidth())}
}

/** "sura:aya" as its place in the mushaf. */
internal fun Mushaf.Data.verseAt(place: String): Int? {
    val (s,a)=place.split(':').mapNotNull {it.substringBefore('-').substringBefore('/').toIntOrNull()}.takeIf {it.size==2} ?: return null
    return surahs.getOrNull(s-1)?.takeIf {a in 1..it.verses}?.let {it.start+a-1}
}
/** «سورة طه: ٤٧–٤٩», in the language of the app. */
@Composable internal fun cited(d: Mushaf.Data,sura: Int,from: Int,to: Int=from): String {
    val context=LocalContext.current;val s=d.surahs[sura-1];val name=if(Counts.language(context)=="ar") "سورة ${s.name}" else s.latin
    val aya={n: Int->Counts.format(context,n.toLong())}
    return "$name: ${aya(from)}"+if(to>from) "–${aya(to)}" else ""
}
/** The verse with its tafsir, over the page one is on. */
@Composable internal fun VerseOver(place: String?,onClose: ()->Unit,onMushaf: (ReaderTarget)->Unit) {
    if(place==null)return
    val d=rememberMushaf() ?: return;val v=d.verseAt(place) ?: return
    TafsirSheet(d,v,readingColors(if(LocalPalette.current.dark) ReadingMode.NIGHT else ReadingMode.PAPER),onClose) {at->onClose();onMushaf(ReaderTarget(d.pageOf(at),at,look=true))}
}

/** A book's page opens in the browser: Najwa itself never goes online. */
internal fun openWeb(context: Context,url: String)=launchExternal(context,Intent(Intent.ACTION_VIEW,Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))

// ── A mistake, told by the person's own message to the address on the contact page. Nothing goes out by itself. ──

/** What a mistake is told about: a question, or a lesson, whole as Najwa holds it. */
internal data class ReportItem(val id: String,val title: String,val source: String,val whole: String,val lesson: Boolean=false) {
    companion object {
        fun of(context: Context,q: QuizQuestion)=ReportItem(q.id,q.text,q.source,(listOf(q.text)+listOfNotNull(q.quote)+q.options.map {"• $it"}).joinToString("\n")+"\n\n"+
            context.say(R.string.quiz_option_right)+": "+q.options[q.answer]+"\n"+context.say(R.string.quiz_source)+": "+q.source)
        fun of(context: Context,l: Lesson,place: String)=ReportItem(l.id,l.title,context.say(R.string.tab_learn)+" · "+place,place+" · "+l.title,true)
    }
}
internal enum class ReportPlace(val title: Int) {ANSWER(R.string.quiz_report_answer),SOURCE(R.string.quiz_report_source),WORDING(R.string.quiz_report_wording),OTHER(R.string.quiz_report_other)}
internal const val REPORT_LIMIT=600
/** The question as Najwa holds it, and what the person wrote: never what they had answered, nor who they are. */
internal fun reportText(context: Context,item: ReportItem,place: ReportPlace?,details: String)=listOf(
    context.say(R.string.quiz_report_title)+(place?.let {" · "+context.say(it.title)} ?: "")+"\n"+context.say(if(item.lesson) R.string.learn_report_id else R.string.quiz_report_id)+": "+item.id,
    details.trim().take(REPORT_LIMIT),item.whole,"Najwa Android "+BuildConfig.VERSION_NAME).filter {it.isNotEmpty()}.joinToString("\n\n")
internal fun reportMail(item: ReportItem,text: String)=("Najwa · "+item.id).let {subject->Intent(Intent.ACTION_SENDTO,Uri.parse("mailto:$CONTACT_EMAIL?subject="+Uri.encode(subject)+"&body="+Uri.encode(text)))
    .putExtra(Intent.EXTRA_SUBJECT,subject).putExtra(Intent.EXTRA_TEXT,text)}

/** Under the source of an answered question, and at the end of a lesson. */
@Composable internal fun ReportButton(item: ReportItem) {
    val c=LocalPalette.current;var open by remember {mutableStateOf(false)}
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable(role=Role.Button) {open=true}.heightIn(min=48.dp).padding(horizontal=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.Center) {
        Glyph("flag",c.secondary,Modifier.size(17.dp));Spacer(Modifier.width(8.dp))
        Text(stringResource(if(item.lesson) R.string.learn_report else R.string.quiz_report),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center)
    }
    if(open)ReportPage(item) {open=false}
}
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun ReportPage(item: ReportItem,onClose: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    var place by remember {mutableStateOf<ReportPlace?>(null)};var details by remember {mutableStateOf("")};var noMail by remember {mutableStateOf(false)};var copied by remember {mutableStateOf(false)};var whole by remember {mutableStateOf(false)}
    val text=reportText(context,item,place,details)
    OverPage(stringResource(R.string.quiz_report_title),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(16.dp)) {
            Text(stringResource(if(item.lesson) R.string.learn_report_text else R.string.quiz_report_text),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
            Panel(Modifier.fillMaxWidth()) {RightToLeft {Column(Modifier.fillMaxWidth().padding(15.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {Ar(item.title,size=16f,bold=true);Ar(item.source,color=c.amber,size=12.5f)}}}
            Text(stringResource(R.string.quiz_report_where),Modifier.semantics {heading()},color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
            FlowRow(horizontalArrangement=Arrangement.spacedBy(8.dp)) {ReportPlace.entries.filter {!item.lesson || it!=ReportPlace.ANSWER}.forEach {p->Chip(stringResource(p.title),place==p) {place=if(place==p) null else p}}}
            OutlinedTextField(details,{details=it.take(REPORT_LIMIT)},Modifier.fillMaxWidth(),label={Text(stringResource(R.string.quiz_report_details))},minLines=3,maxLines=8,shape=RoundedCornerShape(16.dp))
            Column {
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button) {whole=!whole}.heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically) {
                    Text(stringResource(R.string.quiz_report_message),Modifier.weight(1f),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold);Glyph(if(whole) "up" else "down",c.mint,Modifier.size(18.dp))
                }
                if(whole)SelectionContainer {Text(text,Modifier.padding(vertical=6.dp),color=c.text,fontSize=13.sp,lineHeight=21.sp)}
                Text(stringResource(R.string.quiz_report_only),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            }
            if(noMail)Column {
                Text(stringResource(R.string.contact_no_email_app),color=c.amber,fontSize=13.sp,lineHeight=20.sp)
                LinkRow(CONTACT_EMAIL,glyph=if(copied) "check" else "copy",value=if(copied) stringResource(R.string.contact_email_copied) else null) {
                    context.getSystemService(ClipboardManager::class.java)?.setPrimaryClip(ClipData.newPlainText("email",CONTACT_EMAIL));copied=true
                }
            }
        }
        Column(Modifier.padding(horizontal=20.dp).padding(top=8.dp,bottom=overBottom()-10.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
            MainButton(stringResource(R.string.contact_send_23),"mail") {if(!launchExternal(context,reportMail(item,text)))noMail=true}
            TextButton({shareText(context,text)},Modifier.fillMaxWidth().heightIn(min=48.dp)) {Glyph("share",c.mint,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.quiz_report_share),color=c.mint,fontWeight=FontWeight.Bold)}
        }
    }
}
