package org.najwa.app.ui

import android.content.Intent
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.najwa.app.R
import org.najwa.app.platform.Mushaf
import org.najwa.app.platform.TafsirStore
import org.najwa.core.Gloss
import org.najwa.core.Tafsir

/**
 * The woven tafsir: the ayah on top, then its tafsir as a thread of knots, one for each
 * phrase of the ayah and what it means, read from the first to the last. A tap on a knot
 * lights that phrase in the ayah. "The whole text" shows the tafsir as one paragraph with
 * the words of the Quran set apart in the mushaf's script.
 */
@Composable fun TafsirSheet(d: Mushaf.Data,verse: Int,r: ReadingColors,onDismiss: ()->Unit,onOpenInMushaf: ((Int)->Unit)?=null) {
    val context=LocalContext.current
    var index by remember {mutableIntStateOf(verse.coerceIn(0,d.verses.size-1))}
    val v=d.verses[index]
    val surah=d.surahs[v.sura-1]
    val text=remember(index) {TafsirStore.of(context,v.sura,v.aya).orEmpty()}
    val glosses=remember(text) {Tafsir.glosses(text) {findPhrase(d.displayText(v),it)!=null}}
    var lit by remember(index) {mutableStateOf<Int?>(null)}
    var whole by remember {mutableStateOf(false)}
    Dialog(onDismissRequest=onDismiss,properties=DialogProperties(usePlatformDefaultWidth=false)) {
        CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides LayoutDirection.Rtl) {
        Surface(shape=RoundedCornerShape(28.dp),color=r.page,border=BorderStroke(1.dp,r.frame),modifier=Modifier.fillMaxWidth(.94f).fillMaxHeight(.9f)) {
            Column(Modifier.padding(horizontal=18.dp,vertical=14.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(R.string.f22_title),color=r.muted,fontSize=12.sp)
                        Text("${surah.name} · ${Mushaf.arabicDigits(v.aya)}",color=r.accentInk,fontSize=17.sp,fontWeight=FontWeight.Bold,modifier=Modifier.semantics {heading()})
                    }
                    TextButton(onClick=onDismiss) {Text(stringResource(R.string.mushaf_done),color=r.accentInk)}
                }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                    // The ayah, with the phrase being read lit.
                    val ayah=d.displayText(v)
                    val litPhrase=lit?.let {glosses.getOrNull(it)?.phrase}
                    val litRange=litPhrase?.let {findPhrase(ayah,it)}
                    Text(buildAnnotatedString {
                        if(litRange==null) append(ayah) else {
                            append(ayah.substring(0,litRange.first))
                            withStyle(SpanStyle(background=r.marker.copy(alpha=.22f),color=r.accentInk)) {append(ayah.substring(litRange.first,litRange.last+1))}
                            append(ayah.substring(litRange.last+1))
                        }
                        append(" "+org.najwa.app.platform.MushafLayout.verseMark(v.aya))
                    },color=r.ink,fontSize=24.sp,lineHeight=44.sp,fontFamily=QuranFont,textAlign=TextAlign.Center,
                        modifier=Modifier.fillMaxWidth().background(r.band,RoundedCornerShape(20.dp)).padding(horizontal=14.dp,vertical=12.dp))
                    Row(Modifier.padding(vertical=12.dp),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Toggle(stringResource(R.string.f22_keys),!whole,r) {whole=false}
                        Toggle(stringResource(R.string.f22_whole),whole,r) {whole=true}
                    }
                    if(text.isEmpty()) Text(stringResource(R.string.f22_missing),color=r.muted,fontSize=14.sp)
                    else if(whole) WholeText(text,r)
                    else glosses.forEachIndexed {i,g->Knot(i,g,i==glosses.lastIndex,lit==i,r) {lit=if(lit==i) null else i}}
                    Text(stringResource(R.string.f22_credit),color=r.muted,fontSize=11.sp,lineHeight=16.sp,modifier=Modifier.padding(top=14.dp))
                }
                Row(Modifier.fillMaxWidth().padding(top=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    SheetButton(stringResource(R.string.f22_previous),index>0,r,Modifier.weight(1f)) {index--}
                    SheetButton(stringResource(R.string.f22_share),text.isNotEmpty(),r,Modifier.weight(1f)) {
                        val share="${d.displayText(v)} ﴿${surah.name} ${Mushaf.arabicDigits(v.aya)}﴾\n\n$text\n\n— ${context.getString(R.string.f22_source)}"
                        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,share),null))
                    }
                    SheetButton(stringResource(R.string.f22_next),index<d.verses.size-1,r,Modifier.weight(1f)) {index++}
                }
                if(onOpenInMushaf!=null) TextButton(onClick={onOpenInMushaf(index)},Modifier.fillMaxWidth()) {Text(stringResource(R.string.f22_open_mushaf),color=r.accentInk)}
            }
        }
        }
    }
}

/** Where a quoted phrase sits in the ayah, comparing letters only: the tafsir is in plain script, the ayah in the mushaf's. */
internal fun findPhrase(ayah: String,phrase: String): IntRange? {
    fun base(c: Char): Char? = when(c) {
        in 'ً'..'ٟ','ٰ','ـ',in 'ۖ'..'ۭ' -> null
        'أ','إ','آ','ٱ','ء','ؤ','ئ' -> 'ا'
        'ى' -> 'ي'
        'ة' -> 'ه'
        ' ' -> null
        else -> if(c.isLetter()) c else null
    }
    val wanted=phrase.mapNotNull(::base).joinToString("").replace("ا","")
    if(wanted.length<2) return null
    val map=ArrayList<Int>(); val sb=StringBuilder()
    ayah.forEachIndexed {i,c->base(c)?.takeIf {it!='ا'}?.let {sb.append(it);map+=i}}
    val at=sb.indexOf(wanted); if(at<0) return null
    var end=map[at+wanted.length-1]
    // Take the marks that sit on the last letter too.
    while(end+1<ayah.length && base(ayah[end+1])==null && ayah[end+1]!=' ') end++
    return map[at]..end
}

@Composable private fun Knot(i: Int,g: Gloss,last: Boolean,on: Boolean,r: ReadingColors,onClick: ()->Unit) {
    val fill by animateColorAsState(if(on) r.marker else r.page,label="knot")
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable(role=Role.Button,onClick=onClick).semantics {selected=on}.height(IntrinsicSize.Min)) {
        // The thread: a line from knot to knot.
        Box(Modifier.width(30.dp).fillMaxHeight(),contentAlignment=Alignment.TopCenter) {
            if(!last) Canvas(Modifier.fillMaxHeight().width(2.dp)) {drawLine(r.frame,Offset(size.width/2,14.dp.toPx()),Offset(size.width/2,size.height),2.dp.toPx())}
            Box(Modifier.padding(top=4.dp).size(20.dp).background(fill,CircleShape).then(Modifier.background(r.marker.copy(alpha=if(on) 0f else .18f),CircleShape)),contentAlignment=Alignment.Center) {
                Text(Mushaf.arabicDigits(i+1),color=if(on) r.page else r.accentInk,fontSize=10.sp,fontWeight=FontWeight.Bold)
            }
        }
        Column(Modifier.weight(1f).padding(start=6.dp,bottom=14.dp,end=4.dp)) {
            if(g.phrase.isNotEmpty()) Text(g.phrase,color=r.accentInk,fontSize=20.sp,fontFamily=QuranFont,lineHeight=32.sp)
            Text(g.meaning,color=r.ink,fontSize=15.sp,lineHeight=24.sp)
        }
    }
}

@Composable private fun WholeText(text: String,r: ReadingColors) {
    val ranges=remember(text) {Tafsir.quotedRanges(text)}
    Text(buildAnnotatedString {
        var at=0
        ranges.forEach {rg->
            append(text.substring(at,rg.first))
            withStyle(SpanStyle(color=r.accentInk,fontFamily=QuranFont,fontWeight=FontWeight.Bold)) {append(text.substring(rg.first+1,rg.last))}
            at=rg.last+1
        }
        append(text.substring(at))
    },color=r.ink,fontSize=16.sp,lineHeight=28.sp)
}

@Composable private fun Toggle(label: String,on: Boolean,r: ReadingColors,onClick: ()->Unit) {
    Text(label,Modifier.clip(RoundedCornerShape(99.dp)).background(if(on) r.marker else r.band).clickable(role=Role.Tab,onClick=onClick).semantics {selected=on}
        .padding(horizontal=16.dp,vertical=8.dp),color=if(on) r.page else r.accentInk,fontSize=14.sp,fontWeight=FontWeight.Bold)
}

@Composable private fun SheetButton(label: String,enabled: Boolean,r: ReadingColors,modifier: Modifier,onClick: ()->Unit) {
    Surface(onClick=onClick,enabled=enabled,shape=RoundedCornerShape(16.dp),color=r.band,border=BorderStroke(.8.dp,r.frame),modifier=modifier) {
        Text(label,color=if(enabled) r.accentInk else r.muted.copy(alpha=.5f),fontSize=14.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center,modifier=Modifier.padding(vertical=10.dp))
    }
}
