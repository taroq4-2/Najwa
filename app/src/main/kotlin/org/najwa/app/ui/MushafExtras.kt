package org.najwa.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import org.najwa.app.R
import org.najwa.app.platform.AyahMarks
import org.najwa.app.platform.Counts
import org.najwa.app.platform.Mushaf
import org.najwa.app.platform.MushafLayout
import org.najwa.app.platform.QuranStore

/** Reading view: the printed page, or the page's verses in large flowing text. */
enum class MushafView {PAGE,LARGE}

object MushafViewPrefs {
    private fun prefs(context: android.content.Context)=context.getSharedPreferences("reading",android.content.Context.MODE_PRIVATE)
    fun view(context: android.content.Context)=runCatching {MushafView.valueOf(prefs(context).getString("view",null) ?: "")}.getOrDefault(MushafView.PAGE)
    fun setView(context: android.content.Context,v: MushafView)=prefs(context).edit().putString("view",v.name).apply()
    /** Flowing text sizes (sp): pinching below the smallest returns to the printed page. */
    const val MIN_SIZE=22f
    const val MAX_SIZE=60f
    const val DOUBLE_TAP_SIZE=34f
    /** The printed page's text, in sp, as the start of a pinch. */
    const val PAGE_SIZE=24f
    /** Two facing pages on a wide screen held sideways. */
    fun spread(context: android.content.Context)=prefs(context).getBoolean("spread",true)
    fun setSpread(context: android.content.Context,on: Boolean)=prefs(context).edit().putBoolean("spread",on).apply()
    /** Space between the lines of flowing text: 1 is the mushaf's own. */
    fun spacing(context: android.content.Context)=prefs(context).getFloat("spacing",1f).coerceIn(.4f,2.4f)
    fun setSpacing(context: android.content.Context,v: Float)=prefs(context).edit().putFloat("spacing",v.coerceIn(.4f,2.4f)).apply()
    fun largeSize(context: android.content.Context)=prefs(context).getFloat("largeSize",32f).coerceIn(MIN_SIZE,MAX_SIZE)
    fun setLargeSize(context: android.content.Context,size: Float)=prefs(context).edit().putFloat("largeSize",size.coerceIn(MIN_SIZE,MAX_SIZE)).apply()
}

/**
 * Large reading: the verses as flowing text in a large size, each page followed by the next one below it. Easier on
 * the eyes, and read verse by verse by screen readers.
 */
@Composable internal fun LargeReadingFlow(d: Mushaf.Data,state: LazyListState,r: ReadingColors,size: Float,spacing: Float,marks: PageDecor,onTap: ()->Unit,onDoubleTap: ()->Unit,onLongPress: (Int)->Unit) {
    LazyColumn(Modifier.widthIn(max=820.dp).fillMaxSize().background(r.page),state,contentPadding=PaddingValues(top=16.dp,bottom=60.dp)) {
        items(Mushaf.PAGES,key={it}) {i->LargeReadingPage(d,i+1,r,size,spacing,marks,onTap,onDoubleTap,onLongPress)}
    }
}
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable private fun LargeReadingPage(d: Mushaf.Data,page: Int,r: ReadingColors,size: Float,spacing: Float,marks: PageDecor,onTap: ()->Unit,onDoubleTap: ()->Unit,onLongPress: (Int)->Unit) {
    val verses=d.page(page)
    val base=d.firstIndex(page)
    // Verses run on in one paragraph per surah, as in a printed mushaf; a surah that starts here opens with its heading.
    val runs=remember(page) {
        val out=mutableListOf<MutableList<Int>>()
        verses.forEachIndexed {n,v->if(v.aya==1 || out.isEmpty())out+=mutableListOf(n) else out.last()+=n}
        out
    }
    Column(Modifier.fillMaxWidth().padding(horizontal=18.dp,vertical=6.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        runs.forEach {run->
            val first=verses[run.first()]
            if(first.aya==1) {
                val s=d.surahs[first.sura-1]
                Surface(shape=RoundedCornerShape(12.dp),color=r.band,border=BorderStroke(.8.dp,r.frame),modifier=Modifier.fillMaxWidth()) {
                    Text("سورة ${s.name}",color=r.accentInk,fontSize=(size*.8f).sp,fontFamily=QuranFont,textAlign=TextAlign.Center,modifier=Modifier.padding(vertical=6.dp))
                }
                if(first.sura!=1 && first.sura!=9)BoxWithConstraints(Modifier.fillMaxWidth()) {
                    // One line at any size, as it is printed: the largest sizes shrink it to the width.
                    val wide=androidx.compose.ui.text.rememberTextMeasurer().measure(d.basmalah,
                        androidx.compose.ui.text.TextStyle(fontSize=size.sp,fontFamily=QuranFont),softWrap=false).size.width
                    Text(d.basmalah,color=r.ink,fontSize=(size*minOf(1f,constraints.maxWidth*.97f/wide)).sp,fontFamily=QuranFont,
                        maxLines=1,softWrap=false,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth())
                }
            }
            val text=buildAnnotatedString {
                run.forEach {n->
                    val v=verses[n];val index=base+n
                    val tone=when {
                        index==marks.flash -> r.marker.copy(alpha=.3f)
                        index in marks.highlighted -> markColours[marks.highlighted.getValue(index)].copy(alpha=.36f)
                        else -> androidx.compose.ui.graphics.Color.Unspecified
                    }
                    val start=length
                    val verseStart=length
                    val verseText=d.displayText(v)
                    withStyle(SpanStyle(background=tone)) {append(verseText)}
                    if(marks.tajweed.isNotEmpty())org.najwa.core.Tajweed.spans(verseText,verseStart=true,verseEnd=true).filter {it.rule in marks.tajweed}.forEach {s->
                        addStyle(SpanStyle(color=tajweedColor(s.rule,r)),verseStart+s.start,verseStart+s.end)}
                    // The Complex font's own verse ornament.
                    withStyle(SpanStyle(color=r.marker,background=tone)) {append(MushafLayout.VERSE_MARK_GAP+MushafLayout.verseMark(v.aya))}
                    if(index in marks.bookmarked)withStyle(SpanStyle(color=r.marker)) {append(" ◆")}
                    addStringAnnotation("verse",index.toString(),start,length)
                    append(" ")
                }
            }
            var layout by remember {mutableStateOf<androidx.compose.ui.text.TextLayoutResult?>(null)}
            // A verse reached by the search comes into view, however long its page is.
            val shown=remember {androidx.compose.foundation.relocation.BringIntoViewRequester()}
            LaunchedEffect(marks.flash,layout!=null) {
                val set=layout;val at=marks.flash?.let {v->text.getStringAnnotations("verse",0,text.length).firstOrNull {it.item==v.toString()}}
                if(set!=null && at!=null) {
                    val line=set.getLineForOffset(at.start)
                    shown.bringIntoView(androidx.compose.ui.geometry.Rect(0f,set.getLineTop(line),set.size.width.toFloat(),set.getLineBottom(line)+set.size.width*.3f))
                }
            }
            Text(text,color=r.ink,fontSize=size.sp,lineHeight=lineOf(size,spacing).sp,fontFamily=QuranFont,
                style=LocalTextStyle.current.copy(textDirection=TextDirection.Rtl,textAlign=TextAlign.Justify),
                onTextLayout={layout=it},
                modifier=Modifier.fillMaxWidth().bringIntoViewRequester(shown).pointerInput(text) {
                    detectTapGestures(onTap={onTap()},onDoubleTap={onDoubleTap()},onLongPress={pos->
                        val offset=layout?.getOffsetForPosition(pos) ?: return@detectTapGestures
                        text.getStringAnnotations("verse",offset,offset).firstOrNull()?.item?.toIntOrNull()?.let(onLongPress)
                    })
                })
        }
        // Where this page ends and the next begins.
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp),modifier=Modifier.padding(vertical=6.dp)) {
            HorizontalDivider(Modifier.weight(1f),color=r.frame)
            if(d.hasSajdah(page))Text("۩ سجدة",color=r.marker,fontSize=13.sp)
            Text(Mushaf.arabicDigits(page),color=r.muted,fontSize=13.sp)
            HorizontalDivider(Modifier.weight(1f),color=r.frame)
        }
    }
}

/**
 * A verse as a shareable card: the text in the King Fahd Complex font on mushaf paper, its reference and the app's
 * name, drawn on the device (nothing is uploaded) and shared through the share sheet you choose.
 */
internal fun verseCard(context: android.content.Context,text: String,reference: String): java.io.File {
    val typeface=androidx.core.content.res.ResourcesCompat.getFont(context,R.font.kfgqpc_hafs) ?: android.graphics.Typeface.SERIF
    val width=1080;val pad=110
    val ink=android.text.TextPaint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {this.typeface=typeface;textSize=60f;color=0xFF2A2418.toInt()}
    val layout=android.text.StaticLayout.Builder.obtain(text,0,text.length,ink,width-pad*2)
        .setAlignment(android.text.Layout.Alignment.ALIGN_CENTER).setLineSpacing(26f,1f)
        .setTextDirection(android.text.TextDirectionHeuristics.RTL).build()
    val height=pad*2+layout.height+190
    val bitmap=android.graphics.Bitmap.createBitmap(width,height,android.graphics.Bitmap.Config.ARGB_8888)
    val canvas=android.graphics.Canvas(bitmap)
    canvas.drawColor(0xFFF8F3E6.toInt())
    val frame=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {style=android.graphics.Paint.Style.STROKE;color=0xFFC9A86A.toInt();strokeWidth=4f}
    canvas.drawRoundRect(36f,36f,width-36f,height-36f,34f,34f,frame)
    frame.strokeWidth=1.5f
    canvas.drawRoundRect(52f,52f,width-52f,height-52f,26f,26f,frame)
    canvas.save();canvas.translate(pad.toFloat(),pad.toFloat());layout.draw(canvas);canvas.restore()
    val small=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {this.typeface=typeface;textAlign=android.graphics.Paint.Align.CENTER}
    small.textSize=40f;small.color=0xFF8A6A2F.toInt()
    canvas.drawText(reference,width/2f,(pad+layout.height+90).toFloat(),small)
    small.textSize=28f;small.color=0xFF9C927E.toInt();small.typeface=android.graphics.Typeface.DEFAULT
    canvas.drawText("نجوى · Najwa",width/2f,(height-70).toFloat(),small)
    val dir=java.io.File(context.cacheDir,"shared").apply {mkdirs()}
    val file=java.io.File(dir,"najwa-verse.png")
    file.outputStream().use {bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG,100,it)}
    bitmap.recycle()
    return file
}

/** What a long press on a verse offers: keep it, colour it, write about it, share or copy it, and learn it by heart. */
@Composable fun VerseActions(d: Mushaf.Data,verse: Int,r: ReadingColors,onDismiss: ()->Unit,onMemorise: ()->Unit={},onTafsir: (()->Unit)?=null,onChanged: ()->Unit) {
    val context=LocalContext.current
    val v=d.verses[verse]
    val surah=d.surahs[v.sura-1]
    var marked by remember {mutableStateOf(verse in AyahMarks.bookmarks(context))}
    var colour by remember {mutableStateOf(AyahMarks.colours(context)[verse])}
    var note by remember {mutableStateOf(AyahMarks.notes(context)[verse].orEmpty())}
    Dialog(onDismissRequest=onDismiss) {
        Surface(shape=RoundedCornerShape(26.dp),color=r.page,border=BorderStroke(1.dp,r.frame),modifier=Modifier.fillMaxWidth()) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(18.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                Text("${surah.name} · ${Mushaf.arabicDigits(v.aya)}",color=r.accentInk,fontSize=14.sp,fontWeight=FontWeight.Bold)
                Text(d.displayText(v),color=r.ink,fontSize=20.sp,fontFamily=QuranFont)
                if(onTafsir!=null) VerseChip(stringResource(R.string.f22_open),true,r,Modifier.fillMaxWidth(),onTafsir)
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.mushaf_highlight),color=r.muted,fontSize=13.sp,modifier=Modifier.weight(1f))
                    val names=listOf(R.string.mark_gold,R.string.mark_green,R.string.mark_blue,R.string.mark_rose).map {stringResource(it)}
                    markColours.forEachIndexed {i,tone->
                        Box(Modifier.size(48.dp).clip(CircleShape).selectable(colour==i) {colour=if(colour==i) null else i;AyahMarks.colour(context,verse,colour);onChanged()}
                            .semantics {contentDescription=names[i]},contentAlignment=Alignment.Center) {
                            Box(Modifier.size(32.dp).background(tone,CircleShape).border(if(colour==i)3.dp else 1.dp,if(colour==i) r.ink else r.frame,CircleShape))
                        }
                    }
                }
                OutlinedTextField(note,{note=it.take(AyahMarks.NOTE_LIMIT);AyahMarks.note(context,verse,note);onChanged()},placeholder={Text(stringResource(R.string.note_hint),fontSize=14.sp)},
                    maxLines=5,modifier=Modifier.fillMaxWidth(),colors=OutlinedTextFieldDefaults.colors(focusedBorderColor=r.marker,unfocusedBorderColor=r.frame,
                        focusedTextColor=r.ink,unfocusedTextColor=r.ink,cursorColor=r.marker,focusedPlaceholderColor=r.muted,unfocusedPlaceholderColor=r.muted))
                Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                    VerseChip(stringResource(if(marked) R.string.mushaf_mark_remove else R.string.mushaf_mark_add),marked,r,Modifier.weight(1f)) {
                        AyahMarks.toggle(context,AyahMarks.Kind.BOOKMARK,verse);marked=!marked;onChanged()}
                    VerseChip(stringResource(R.string.mushaf_memorize),false,r,Modifier.weight(1f),onMemorise)
                }
                QuizWeigh();val door=LocalQuizDoor.current
                if(v.sura in QuizModel.surahs)VerseChip(stringResource(R.string.link_surah_test,surah.name),false,r,Modifier.fillMaxWidth()) {onDismiss();door.about(v.sura,verse)}
                VerseChip(stringResource(R.string.share_text),false,r,Modifier.fillMaxWidth()) {shareText(context,cited(d,verse));onDismiss()}
                VerseChip(stringResource(R.string.mushaf_share_image),false,r,Modifier.fillMaxWidth()) {
                    val reference="${surah.name} ${Mushaf.arabicDigits(v.aya)}"
                    runCatching {shareImage(context,verseCard(context,d.displayText(v)+" "+MushafLayout.verseMark(v.aya),reference),reference)}
                    onDismiss()
                }
                VerseChip(stringResource(R.string.mushaf_copy),false,r,Modifier.fillMaxWidth()) {
                    copyText(context,cited(d,verse),R.string.mushaf_copied)
                    onDismiss()
                }
            }
        }
    }
}

@Composable private fun VerseChip(text: String,on: Boolean,r: ReadingColors,modifier: Modifier,onClick: ()->Unit) {
    Surface(onClick=onClick,shape=RoundedCornerShape(16.dp),color=if(on)r.marker else r.band,border=BorderStroke(.8.dp,if(on)r.marker else r.frame),modifier=modifier) {
        Text(text,color=if(on)r.page else r.accentInk,fontSize=14.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center,modifier=Modifier.padding(vertical=10.dp))
    }
}

/**
 * The moment a khatma ends: thanks, how long it took, a Quranic supplication (Al-Baqarah 127), and the next khatma.
 */
@Composable fun KhatmaMoment(r: ReadingColors,onNext: ()->Unit,onDismiss: ()->Unit) {
    val context=LocalContext.current
    val q=QuranStore.read(context)
    val last=QuranStore.khatmaLog(context).firstOrNull()
    Dialog(onDismissRequest=onDismiss) {
        Surface(shape=RoundedCornerShape(28.dp),color=r.page,border=BorderStroke(1.dp,r.marker),modifier=Modifier.fillMaxWidth()) {
            Column(Modifier.padding(22.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(10.dp)) {
                Text("۞",color=r.marker,fontSize=34.sp,fontFamily=QuranFont)
                Text(stringResource(R.string.khatma_done_title),color=r.ink,fontSize=22.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
                Text(stringResource(R.string.khatma_done_text,Counts.format(context,q.khatmas.toLong())),color=r.muted,fontSize=14.sp,textAlign=TextAlign.Center)
                last?.second?.let {Text(stringResource(R.string.khatma_done_days,stringResource(R.string.count_days,Counts.format(context,it.toLong()))),color=r.muted,fontSize=13.sp)}
                Text("رَبَّنَا تَقَبَّلْ مِنَّآ ۖ إِنَّكَ أَنتَ ٱلسَّمِيعُ ٱلْعَلِيمُ",color=r.ink,fontSize=24.sp,fontFamily=QuranFont,textAlign=TextAlign.Center,
                    modifier=Modifier.padding(vertical=6.dp))
                Text("البقرة ١٢٧",color=r.muted,fontSize=12.sp)
                Button(onClick=onNext,shape=RoundedCornerShape(50),colors=ButtonDefaults.buttonColors(containerColor=r.marker,contentColor=r.page)) {
                    Text(stringResource(R.string.khatma_next),fontWeight=FontWeight.Bold)
                }
                TextButton(onClick=onDismiss) {Text(stringResource(R.string.mushaf_done),color=r.accentInk)}
            }
        }
    }
}
