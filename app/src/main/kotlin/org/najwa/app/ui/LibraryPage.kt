package org.najwa.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.Dhikr

/** Every dhikr in the app: the daily pages first, then the rest by its occasion, with a search over all of them. */
@Composable fun LibraryScreen(ways: DhikrWays,onTop: ()->Unit,onDaily: (Int)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var query by rememberSaveable {mutableStateOf("")};var door by rememberSaveable {mutableStateOf<String?>(null)}
    val all=remember {DhikrLibrary.all(context)};val here=DhikrDoor.entries.firstOrNull {it.id==door}
    androidx.activity.compose.BackHandler(here!=null || query.isNotEmpty()) {if(query.isNotEmpty())query="" else {door=null;onTop()}}
    BackLink(stringResource(if(here!=null) R.string.lib_title_23 else R.string.adhkar_title)) {if(here!=null) {door=null;onTop()} else onBack()}
    Text(stringResource(here?.title ?: R.string.lib_title_23),Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=27.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
    if(here!=null) {
        val list=all.filter {it.door==here}
        Text(stringResource(R.string.lib_count_23,Counts.format(context,list.size.toLong())),Modifier.padding(top=2.dp,bottom=14.dp),color=c.secondary,fontSize=14.sp)
        Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {list.forEachIndexed {i,d->Part(i>3) {DhikrCard(d.dhikr,d.note,ways)}}}
        return
    }
    val total=remember {DhikrLibrary.count(context)}
    Text(stringResource(R.string.lib_intro_23,Counts.format(context,total.toLong())),Modifier.padding(top=4.dp,bottom=12.dp),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
    OutlinedTextField(query,{query=it.take(80)},Modifier.fillMaxWidth(),singleLine=true,shape=RoundedCornerShape(26.dp),placeholder={Text(stringResource(R.string.lib_search_23),color=c.secondary)},
        leadingIcon={Glyph("search",c.mint,Modifier.size(20.dp))},trailingIcon=if(query.isEmpty()) null else {{val clear=stringResource(R.string.close);IconButton({query=""},Modifier.semantics {contentDescription=clear}) {Glyph("close",c.secondary,Modifier.size(16.dp))}}})
    Spacer(Modifier.height(14.dp))
    if(query.isNotBlank()) {
        val found=remember(query) {DhikrLibrary.search(context,query).map {it.dhikr to it.note}.let {more->DhikrLibrary.searchDaily(query).map {it to ""}+more}.distinctBy {DhikrLibrary.letters(it.first.text)}}
        Text(stringResource(R.string.lib_count_23,Counts.format(context,found.size.toLong())),Modifier.padding(bottom=10.dp).semantics {liveRegion=LiveRegionMode.Polite},color=c.secondary,fontSize=13.sp)
        Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {found.take(60).forEachIndexed {i,(d,note)->Part(i>3) {DhikrCard(d,note,ways)}}}
        return
    }
    RowList(stringResource(R.string.lib_daily_pages_23)) {
        AdhkarCategory.entries.forEach {cat->row(onClick={onDaily(cat.ordinal)}) {RowSign(cat.glyph);RowWords(stringResource(cat.title));Text(Counts.format(context,cat.items().size.toLong()),color=c.secondary,fontSize=14.sp)}}
    }
    RowList(stringResource(R.string.lib_doors_23),stringResource(R.string.lib_note_23)) {
        DhikrDoor.entries.forEach {d->row(onClick={door=d.id;onTop()}) {RowSign(d.glyph);RowWords(stringResource(d.title));Text(Counts.format(context,all.count {it.door==d}.toLong()),color=c.secondary,fontSize=14.sp)}}
    }
}

/** One dhikr of the library: its words, when it is said, and where it comes from. A touch opens its own page. */
@Composable private fun DhikrCard(d: Dhikr,note: String,ways: DhikrWays) {
    val context=LocalContext.current;val c=LocalPalette.current;val look=remember {AdhkarLook.read(context)};val shape=RoundedCornerShape(24.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(c.surface).border(1.dp,c.border,shape).clickable(role=Role.Button) {ways.onOpen(d)}.padding(start=18.dp,end=18.dp,top=16.dp,bottom=8.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        if(note.isNotEmpty())RightToLeft {Text(note,Modifier.fillMaxWidth(),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)}
        DhikrWords(d.text,look.font,21f*look.scale,Modifier.fillMaxWidth(),look.spacing)
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(Counts.digits(context,d.source),Modifier.weight(1f),color=c.secondary,fontSize=12.sp,lineHeight=19.sp)
            if(d.count>1)Text(numberText(R.string.adhkar_times,d.count),color=c.amber,fontSize=13.sp,fontWeight=FontWeight.Bold)
            DhikrMore(d,ways)
        }
    }
}
