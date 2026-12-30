package org.najwa.app.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.print.PrintAttributes
import android.print.PrintManager
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.shown
import org.najwa.app.platform.Counts
import org.najwa.app.platform.DhikrArt
import org.najwa.app.platform.prayerLanguage
import org.najwa.app.platform.prayerName
import org.najwa.app.platform.say
import org.najwa.core.*

private val columns=listOf(Prayer.FAJR,Prayer.SUNRISE,Prayer.DHUHR,Prayer.ASR,Prayer.MAGHRIB,Prayer.ISHA)
/** A day of the month as it is written: in the page, in the picture and on paper. [fast]: the Sunnah marks it for fasting. */
private class TimetableRow(val date: LocalDate,val weekday: String,val day: String,val hijri: String,val times: List<String>,val fast: Boolean)
private class Timetable(val title: String,val under: String,val rows: List<TimetableRow>)

private fun timetable(context: Context,ym: YearMonth,p: Preferences,method: String): Timetable {
    val locale=context.prayerLanguage().resources.configuration.locales[0]
    val calculator=PrayerCalculator();val clock=DateTimeFormatter.ofPattern(if(p.hour24)"HH:mm" else "h:mm",Locale.US)
    fun n(s: String)=Counts.digits(context,s)
    val rows=(1..ym.lengthOfMonth()).map {ym.atDay(it)}.map {date->
        val day=calculator.calculate(date,p);val why=fastingReason(date,p)
        TimetableRow(date,date.dayOfWeek.getDisplayName(TextStyle.SHORT_STANDALONE,locale),n(date.dayOfMonth.toString()),hijriDay(date,p)?.let {n(it.toString())}.orEmpty(),
            columns.map {q->day.events.firstOrNull {it.prayer==q}?.time?.let {n(it.atZone(p.city.zoneId).format(clock))} ?: "—"},
            why!=null && why!=FastReason.MONDAY && why!=FastReason.THURSDAY)
    }
    return Timetable(n("${ym.month.getDisplayName(TextStyle.FULL_STANDALONE,locale)} ${ym.year}"),"${p.city.shown(context)} · $method",rows)
}

/** The month's times: on the page, as a picture to share, and on paper. */
@Composable fun TimetableScreen(p: Preferences,onBack: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var month by rememberSaveable {mutableStateOf(YearMonth.now(p.city.zoneId).toString())}
    val ym=YearMonth.parse(month)
    val method=localizedMethodName(p.method)
    val locale=LocalConfiguration.current.locales[0]
    var data by remember {mutableStateOf<Timetable?>(null)}
    LaunchedEffect(ym,p,method,locale) {data=withContext(Dispatchers.Default) {timetable(context,ym,p,method)}}
    val today=LocalDate.now(p.city.zoneId)
    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.timetable_title),"${p.city.shown()} · $method")
    Row(Modifier.fillMaxWidth().padding(bottom=8.dp),verticalAlignment=Alignment.CenterVertically) {
        // The arrows are read as the month they lead to.
        fun name(at: YearMonth)=at.month.getDisplayName(TextStyle.FULL_STANDALONE,locale)
        val previous=name(ym.minusMonths(1));val next=name(ym.plusMonths(1))
        TextButton(onClick={month=ym.minusMonths(1).toString()},Modifier.size(56.dp).semantics {contentDescription=previous}) {Glyph("back",c.mint,Modifier.size(22.dp))}
        Text(data?.title.orEmpty(),Modifier.weight(1f),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        TextButton(onClick={month=ym.plusMonths(1).toString()},Modifier.size(56.dp).semantics {contentDescription=next}) {Glyph("chevron",c.mint,Modifier.size(22.dp))}
    }
    val t=data ?: return
    TimetableTable(t,today)
    Spacer(Modifier.height(14.dp))
    var busy by remember {mutableStateOf(false)}
    Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Action(stringResource(R.string.timetable_share),Modifier.weight(1f),true) {
            if(busy)return@Action
            busy=true
            scope.launch {
                val file=withContext(Dispatchers.IO) {runCatching {timetableImage(context,ym,t)}.getOrNull()}
                busy=false
                if(file!=null)shareImage(context,file,context.say(R.string.timetable_share_text,t.title,p.city.shown(context)))
            }
        }
        Action(stringResource(R.string.timetable_print),Modifier.weight(1f)) {printTimetable(context,t)}
    }
    if(t.rows.any {it.fast})Row(Modifier.padding(top=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Glyph("moon",c.amber,Modifier.size(15.dp))
        Text(stringResource(R.string.timetable_fast_note_23),color=c.secondary,fontSize=12.sp,lineHeight=19.sp)
    }
    Text(stringResource(R.string.timetable_note),color=c.secondary,fontSize=12.sp,lineHeight=19.sp,modifier=Modifier.padding(top=10.dp))
}

/** Thirty-one lines on one page: one size for every time, the largest that fits its column. */
@Composable private fun TimetableTable(t: Timetable,today: LocalDate) {
    val c=LocalPalette.current
    val names=columns.map {localizedPrayerName(it)}
    val fastLabel=stringResource(R.string.timetable_fast_day)
    // Najwa's display font has tall line metrics; the system face keeps a table compact.
    val tight=LocalTextStyle.current.copy(fontFamily=FontFamily.Default,platformStyle=PlatformTextStyle(includeFontPadding=false),fontFeatureSettings="tnum",
        lineHeightStyle=LineHeightStyle(LineHeightStyle.Alignment.Center,LineHeightStyle.Trim.Both))
    val chosen=LocalDensity.current
    // The table is fitted to its columns whatever size of text was chosen, and Android enlarges small letters more than
    // large ones: it is drawn at the plain scale, and the chosen size only says how large it may grow.
    CompositionLocalProvider(LocalDensity provides androidx.compose.ui.unit.Density(chosen.density,1f)) {Panel(Modifier.fillMaxWidth(),radius=20) {
        BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal=8.dp,vertical=8.dp)) {
            val density=LocalDensity.current
            val unit=maxWidth/(DAY_WIDTH+NUMBER_WIDTH+HIJRI_WIDTH+columns.size)
            val measurer=rememberTextMeasurer()
            val size=remember(t,maxWidth,density) {
                val widest=t.rows.flatMap {it.times}.distinctBy {it.length}.maxOf {measurer.measure(it,tight.copy(fontSize=20.sp,fontWeight=FontWeight.Bold)).size.width}
                val fits=20f*with(density) {(unit-4.dp).toPx()}/widest
                minOf(fits*.98f,16f*chosen.fontScale)
            }
            // The names of the prayers are of one size too, the largest at which the longest keeps clear of its neighbour.
            val plain=LocalTextStyle.current
            val hijri=stringResource(R.string.timetable_hijri_23)
            val heading=remember(names,hijri,size,maxWidth,density) {
                fun fits(text: String,room: androidx.compose.ui.unit.Dp)=20f*with(density) {(room-7.dp).toPx()}/measurer.measure(text,plain.copy(fontSize=20.sp,fontWeight=FontWeight.Bold),softWrap=false).size.width
                minOf(size,names.minOf {fits(it,unit)},fits(hijri,unit*HIJRI_WIDTH)).coerceAtLeast(size*.45f)
            }
            Column {
                Row(Modifier.fillMaxWidth().padding(bottom=6.dp).clearAndSetSemantics {},verticalAlignment=Alignment.CenterVertically) {
                    FitText(stringResource(R.string.timetable_day),Modifier.weight(DAY_WIDTH+NUMBER_WIDTH),color=c.mint,size=heading,bold=true)
                    FitText(stringResource(R.string.timetable_hijri_23),Modifier.weight(HIJRI_WIDTH),color=c.mint,size=heading,bold=true,align=TextAlign.Center)
                    names.forEach {FitText(it,Modifier.weight(1f).padding(horizontal=1.dp),color=c.mint,size=heading,bold=true,least=.3f,align=TextAlign.Center)}
                }
                val comma=stringResource(R.string.list_separator_23)
                // The month is long: the days in sight first, and the rest on the frames that follow.
                val slowly=LocalArrival.current!=null
                var ready by remember(t) {mutableIntStateOf(if(slowly) 9 else t.rows.size)}
                LaunchedEffect(t) {while(ready<t.rows.size) {withFrameNanos {};ready+=4}}
                t.rows.take(ready).forEach {r->
                    val on=r.date==today
                    val ink=if(on) c.mint else if(r.date.dayOfWeek==DayOfWeek.FRIDAY) c.amber else c.text
                    val said="${r.weekday} ${r.day}$comma${r.hijri}"+(if(r.fast) " · $fastLabel" else "")+": "+names.indices.joinToString(comma) {"${names[it]} ${r.times[it]}"}
                    Row(Modifier.fillMaxWidth().background(if(on) c.selected else Color.Transparent,RoundedCornerShape(8.dp)).padding(vertical=6.dp).clearAndSetSemantics {contentDescription=said},verticalAlignment=Alignment.CenterVertically) {
                        FitText(r.weekday,Modifier.weight(DAY_WIDTH).padding(horizontal=2.dp),color=ink,size=size,bold=on,style=tight)
                        Text(r.day,Modifier.weight(NUMBER_WIDTH),color=ink,fontSize=size.sp,fontWeight=if(on)FontWeight.Bold else FontWeight.Medium,textAlign=TextAlign.Center,maxLines=1,softWrap=false,style=tight)
                        Row(Modifier.weight(HIJRI_WIDTH),horizontalArrangement=Arrangement.Center,verticalAlignment=Alignment.CenterVertically) {
                            Text(r.hijri,color=c.secondary,fontSize=size.sp,maxLines=1,softWrap=false,style=tight)
                            if(r.fast)Glyph("moon",c.amber,Modifier.padding(start=1.dp).size((size*.8f).dp))
                        }
                        r.times.forEach {Text(it,Modifier.weight(1f),color=ink,fontSize=size.sp,fontWeight=if(on)FontWeight.Bold else FontWeight.Normal,textAlign=TextAlign.Center,maxLines=1,softWrap=false,style=tight)}
                    }
                }
            }
        }
    }}
}
private const val DAY_WIDTH=1.25f
private const val NUMBER_WIDTH=.6f
private const val HIJRI_WIDTH=.85f

private const val POSTER_INK=0xFF19352E.toInt()
private const val POSTER_SOFT=0xFF58756A.toInt()
private const val POSTER_GREEN=0xFF126D53.toInt()
private const val POSTER_GOLD=0xFF9A6A20.toInt()

/** The month on one sheet, to share: Najwa's paper, its mark, and the same marks as on the page. */
private fun timetableImage(context: Context,ym: YearMonth,t: Timetable): File {
    val strings=context.prayerLanguage()
    val rtl=strings.resources.configuration.layoutDirection==android.view.View.LAYOUT_DIRECTION_RTL
    val width=1440;val edge=68f;val rowH=52f;val top=250f
    val notes=listOfNotNull(strings.say(R.string.timetable_fast_note_23).takeIf {t.rows.any {r->r.fast}},strings.say(R.string.man_dates),strings.say(R.string.timetable_footer))
    val height=(top+rowH*t.rows.size+60+notes.size*42+40).toInt()
    val bitmap=Bitmap.createBitmap(width,height,Bitmap.Config.ARGB_8888)
    val canvas=android.graphics.Canvas(bitmap)
    canvas.drawColor(0xFFFBFAF4.toInt())
    val regular=runCatching {androidx.core.content.res.ResourcesCompat.getFont(context,R.font.noto_sans_arabic_regular)}.getOrNull() ?: Typeface.DEFAULT
    val bold=runCatching {androidx.core.content.res.ResourcesCompat.getFont(context,R.font.noto_sans_arabic_bold)}.getOrNull() ?: Typeface.DEFAULT_BOLD
    val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    /** A line no wider than [room]. */
    fun text(s: String,x: Float,y: Float,size: Float,color: Int,face: Typeface=regular,align: Paint.Align=Paint.Align.CENTER,room: Float=Float.MAX_VALUE) {
        paint.typeface=face;paint.textSize=size;paint.color=color;paint.textAlign=align
        val w=paint.measureText(s);if(w>room)paint.textSize=size*room/w
        canvas.drawText(s,x,y,paint)
    }
    val start=if(rtl) width-edge else edge;val side=if(rtl) -1 else 1
    val align=if(rtl) Paint.Align.RIGHT else Paint.Align.LEFT
    DhikrArt.mark(canvas,start+side*32f,100f,72f,POSTER_GREEN)
    text(t.title,start+side*88f,96f,48f,POSTER_INK,bold,align,width-2*edge-88f)
    text(t.under,start+side*88f,142f,27f,POSTER_SOFT,regular,align,width-2*edge-88f)
    val widths=listOf(DAY_WIDTH,NUMBER_WIDTH,HIJRI_WIDTH)+columns.map {1f}
    val unit=(width-2*edge)/widths.sum()
    val centres=widths.indices.map {i->start+side*unit*(widths.take(i).sum()+widths[i]/2)}
    text(strings.say(R.string.timetable_day),start+side*unit*(DAY_WIDTH+NUMBER_WIDTH)/2,top-24,25f,POSTER_GREEN,bold)
    text(strings.say(R.string.timetable_hijri_23),centres[2],top-24,25f,POSTER_GREEN,bold,room=unit*HIJRI_WIDTH-6)
    columns.forEachIndexed {i,q->text(strings.prayerName(q),centres[i+3],top-24,25f,POSTER_GREEN,bold,room=unit-8)}
    paint.color=0x33126D53;canvas.drawRect(edge,top-6,width-edge,top-4,paint)
    t.rows.forEachIndexed {row,r->
        val y=top+rowH*row+38
        val ink=if(r.date.dayOfWeek==DayOfWeek.FRIDAY) POSTER_GOLD else POSTER_INK
        if(row%2==1) {paint.color=0x0D126D53;canvas.drawRect(edge,y-37,width-edge,y+15,paint)}
        text(r.weekday,centres[0],y,26f,ink,room=unit*DAY_WIDTH-6)
        text(r.day,centres[1],y,26f,ink,bold)
        text(r.hijri,centres[2]-side*(if(r.fast) 9 else 0),y,26f,POSTER_SOFT)
        if(r.fast)crescent(canvas,centres[2]+side*24f,y-9f,8f)
        r.times.forEachIndexed {i,s->text(s,centres[i+3],y,26f,ink)}
    }
    notes.forEachIndexed {i,s->text(s,width/2f,top+rowH*t.rows.size+70+i*42,22f,POSTER_SOFT,room=width-2*edge)}
    val dir=File(context.cacheDir,"shared").apply {mkdirs()}
    val file=File(dir,"najwa-${ym}.png")
    file.outputStream().use {bitmap.compress(Bitmap.CompressFormat.PNG,100,it)}
    bitmap.recycle()
    return file
}
private fun crescent(canvas: android.graphics.Canvas,x: Float,y: Float,r: Float) {
    val moon=Path().apply {addCircle(x,y,r,Path.Direction.CW)}
    moon.op(Path().apply {addCircle(x+r*.55f,y-r*.35f,r*.86f,Path.Direction.CW)},Path.Op.DIFFERENCE)
    canvas.drawPath(moon,Paint(Paint.ANTI_ALIAS_FLAG).apply {color=POSTER_GOLD})
}

/** Prints (or saves as PDF) through Android's print service; no network is involved. */
private var printView: WebView?=null
private fun printTimetable(context: Context,t: Timetable) {
    val strings=context.prayerLanguage()
    val rtl=strings.resources.configuration.layoutDirection==android.view.View.LAYOUT_DIRECTION_RTL
    fun esc(s: String)=s.replace("&","&amp;").replace("<","&lt;")
    val html=buildString {
        append("<html dir='${if(rtl)"rtl" else "ltr"}'><head><meta charset='utf-8'><style>")
        append("body{font-family:sans-serif;margin:24px;color:#19352e}h1{margin:0;font-size:22px;color:#126d53}p{margin:4px 0 12px;color:#58756a;font-size:12px}")
        append("table{width:100%;border-collapse:collapse;font-size:12px}th{background:#e3f0ea;color:#126d53;padding:5px}td{padding:4px;text-align:center;border-bottom:1px solid #e3ebe6}")
        append(".f td{color:#9a6a20}.h{color:#58756a}</style></head><body><h1>").append(esc(t.title)).append("</h1><p>").append(esc(t.under)).append("</p><table><tr>")
        append("<th colspan='2'>").append(esc(strings.say(R.string.timetable_day))).append("</th><th>").append(esc(strings.say(R.string.timetable_hijri_23))).append("</th>")
        columns.forEach {append("<th>").append(esc(strings.prayerName(it))).append("</th>")}
        append("</tr>")
        t.rows.forEach {r->
            append(if(r.date.dayOfWeek==DayOfWeek.FRIDAY) "<tr class='f'>" else "<tr>").append("<td>").append(esc(r.weekday)).append("</td><td><b>").append(r.day).append("</b></td><td class='h'>").append(r.hijri)
            if(r.fast)append(" &#9790;")
            append("</td>")
            r.times.forEach {append("<td>").append(it).append("</td>")}
            append("</tr>")
        }
        append("</table><p style='margin-top:12px'>")
        if(t.rows.any {it.fast})append("&#9790; ").append(esc(strings.say(R.string.timetable_fast_note_23))).append("<br>")
        append(esc(strings.say(R.string.man_dates))).append("<br>").append(esc(strings.say(R.string.timetable_footer))).append("</p></body></html>")
    }
    val view=WebView(context)
    printView=view
    view.webViewClient=object: WebViewClient() {
        override fun onPageFinished(webView: WebView,url: String?) {
            runCatching {
                val name="${strings.say(R.string.system_brand)} ${t.title}"
                context.getSystemService(PrintManager::class.java).print(name,webView.createPrintDocumentAdapter(name),
                    PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build())
            }
            printView=null
        }
    }
    view.loadDataWithBaseURL(null,html,"text/html","utf-8",null)
}
