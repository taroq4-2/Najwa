package org.najwa.app.ui

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.MosqueStore
import org.najwa.app.prayerDispatcher
import org.najwa.core.*
import java.io.File
import java.util.UUID

/** A QR code drawn on the device (no network). */
internal fun qrBitmap(text: String,size: Int=640): Bitmap {
    val matrix=QRCodeWriter().encode(text,BarcodeFormat.QR_CODE,size,size,mapOf(EncodeHintType.MARGIN to 2,EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M))
    val pixels=IntArray(size*size) {i->if(matrix[i%size,i/size])0xFF071715.toInt() else 0xFFFFFFFF.toInt()}
    return Bitmap.createBitmap(pixels,size,size,Bitmap.Config.ARGB_8888)
}

internal fun saveQr(context: Context,bitmap: Bitmap,name: String): File {
    val dir=File(context.cacheDir,"shared").apply {mkdirs()}
    return File(dir,"$name.png").also {file->file.outputStream().use {bitmap.compress(Bitmap.CompressFormat.PNG,100,it)}}
}

@Composable fun QrDialog(title: String,link: String,shareText: String,note: String?=null,onDismiss: ()->Unit) {
    val context=LocalContext.current
    val bitmap=remember(link) {runCatching {qrBitmap(link)}.getOrNull()}
    AlertDialog(onDismissRequest=onDismiss,title={Text(title)},text={
        Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(10.dp)) {
            bitmap?.let {Image(it.asImageBitmap(),null,Modifier.size(240.dp).background(androidx.compose.ui.graphics.Color.White,RoundedCornerShape(12.dp)).padding(6.dp))}
            Text(note ?: stringResource(R.string.qr_help),color=LocalPalette.current.secondary,fontSize=12.sp)
        }
    },confirmButton={
        TextButton(onClick={
            runCatching {context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,"$shareText\n$link"),null))}
        }) {Text(stringResource(R.string.share_link))}
    },dismissButton={
        TextButton(onClick={bitmap?.let {shareImage(context,saveQr(context,it,"najwa-qr"),"$shareText\n$link")}}) {Text(stringResource(R.string.share_qr))}
    })
}

/** Mosques with their own iqama times, switched with one touch and shared by link or QR code. */
@OptIn(ExperimentalLayoutApi::class)
@Composable fun MosqueScreen(runtime: NajwaRuntime,p: Preferences,importCode: String?,onImportHandled: ()->Unit,onBack: ()->Unit,onChanged: ()->Unit) {
    val c=LocalPalette.current
    val scope=rememberCoroutineScope()
    var mosques by remember {mutableStateOf(runtime.mosqueList())}
    var editing by rememberSaveable(stateSaver=KeptMosque) {mutableStateOf<Mosque?>(null)}
    var adding by rememberSaveable(stateSaver=KeptMosque) {mutableStateOf<Mosque?>(null)}
    var sharing by remember {mutableStateOf<Mosque?>(null)}
    var removing by remember {mutableStateOf<Mosque?>(null)}
    var incoming by remember {mutableStateOf<Mosque?>(null)}
    var code by rememberSaveable {mutableStateOf("")}
    var invalid by remember {mutableStateOf(false)}
    // A mosque of the same name is the same mosque with new times.
    fun meet(m: Mosque) {incoming=m.copy(id=mosques.firstOrNull {it.name==m.name}?.id ?: m.id)}
    LaunchedEffect(importCode) {
        if(importCode!=null) {MosqueCode.decode(importCode)?.let(::meet) ?: run {code=importCode;invalid=true};onImportHandled()}
    }
    fun run(block: ()->Unit) {scope.launch {withContext(prayerDispatcher) {block()};mosques=runtime.mosqueList();onChanged()}}
    val full=mosques.size>=MosqueStore.MOST
    FormPage(stringResource(R.string.mosque_title),stringResource(R.string.mosque_intro),stringResource(R.string.settings_back),onBack) {
        if(p.iqamaClock.isNotEmpty())FormGroup {NoteRow(stringResource(R.string.mosque_clock_23),glyph="info")}
        if(mosques.isEmpty())FormGroup {
            Column(Modifier.fillMaxWidth().padding(vertical=18.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(8.dp)) {
                Glyph("mosque",c.mint,Modifier.size(38.dp))
                Text(stringResource(R.string.mosque_empty_title),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(R.string.mosque_empty_help),color=c.secondary,fontSize=14.sp,lineHeight=21.sp,textAlign=TextAlign.Center)
            }
        }
        mosques.forEach {m->key(m.id) {
            val active=p.activeMosque==m.id
            Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=22,selected=active) {
                Column(Modifier.padding(horizontal=16.dp,vertical=12.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Text(m.name,Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                        if(active)Text(stringResource(R.string.mosque_active),Modifier.background(c.accent.light,CircleShape).padding(horizontal=10.dp,vertical=3.dp),color=androidx.compose.ui.graphics.Color.White,fontSize=11.sp,fontWeight=FontWeight.Bold)
                    }
                    MinutesLine(m)
                    FlowRow(horizontalArrangement=Arrangement.spacedBy(2.dp)) {
                        if(!active)TextButton(onClick={run {runtime.applyMosque(m)}}) {Text(stringResource(R.string.mosque_use),color=c.mint,fontWeight=FontWeight.Bold)}
                        TextButton(onClick={editing=m}) {Text(stringResource(R.string.mosque_edit),color=c.mint)}
                        TextButton(onClick={sharing=m}) {Text(stringResource(R.string.mosque_share),color=c.mint)}
                        TextButton(onClick={removing=m}) {Text(stringResource(R.string.mosque_delete),color=accent("coral").ink)}
                    }
                }
            }
        }}
        if(full)FormGroup {NoteRow(numberText(R.string.mosque_full_23,MosqueStore.MOST),glyph="info")}
        else MainButton(stringResource(R.string.mosque_add),"plus") {
            // The iqama as it is today, a fixed hour counted in minutes from its adhan.
            val today=runCatching {runtime.calculator.calculate(java.time.LocalDate.now(p.city.zoneId),p).events.associateBy {it.prayer}}.getOrDefault(emptyMap())
            adding=Mosque(UUID.randomUUID().toString(),NEW_NAME,dailyPrayers.associateWith {q->(today[q]?.let(p::clockIqama) ?: p.iqamaMinutes.getValue(q)).coerceIn(1,120)})
        }
        Spacer(Modifier.height(14.dp))
        FormGroup(stringResource(R.string.mosque_import),stringResource(R.string.mosque_import_help)+"\n"+stringResource(R.string.mosque_note)) {
            OutlinedTextField(code,{code=it.take(2000);invalid=false},Modifier.fillMaxWidth().padding(top=8.dp),label={Text(stringResource(R.string.mosque_import))},singleLine=true,isError=invalid)
            if(invalid)Text(stringResource(R.string.mosque_import_invalid),Modifier.padding(top=4.dp).semantics {liveRegion=LiveRegionMode.Polite},color=c.amber,fontSize=12.sp)
            TextButton(onClick={MosqueCode.decode(code)?.let {meet(it);code=""} ?: run {invalid=true}},enabled=code.isNotBlank()) {Text(stringResource(R.string.mosque_continue),color=if(code.isBlank()) c.secondary else c.mint,fontWeight=FontWeight.Bold)}
        }
    }
    (editing ?: adding)?.let {m->MosqueEditor(m,{editing=null;adding=null}) {saved,apply->editing=null;adding=null;run {runtime.saveMosque(saved,apply)}}}
    sharing?.let {m->QrDialog(m.name,MosqueCode.link(m),stringResource(R.string.mosque_share_text,m.name),note=stringResource(R.string.mosque_note)) {sharing=null}}
    removing?.let {m->AskDialog(m.name,stringResource(R.string.mosque_delete_ask_23),stringResource(R.string.mosque_delete),{removing=null}) {run {runtime.deleteMosque(m.id)}}}
    // Shown before anything changes.
    incoming?.let {m->OverPage(m.name,{incoming=null}) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal=18.dp).padding(bottom=overBottom())) {
            val known=mosques.any {it.id==m.id}
            FormGroup(stringResource(R.string.mosque_incoming_help),listOfNotNull(stringResource(R.string.mosque_replaces_23).takeIf {known},stringResource(R.string.mosque_clock_23).takeIf {p.iqamaClock.isNotEmpty()}).joinToString("\n").ifEmpty {null}) {
                dailyPrayers.sortedBy {it.ordinal}.forEach {q->LinkRow(localizedPrayerName(q),minutesText(m.iqamaMinutes.getValue(q)))}
                m.jumuahSilence?.let {LinkRow(stringResource(R.string.mosque_jumuah_23),minutesText(it))}
            }
            if(full && !known)NoteRow(numberText(R.string.mosque_full_23,MosqueStore.MOST),glyph="info") else {
                MainButton(stringResource(R.string.mosque_save_use),"check") {incoming=null;run {runtime.saveMosque(m,true)}}
                OutlinedButton({incoming=null;run {runtime.saveMosque(m,false)}},Modifier.fillMaxWidth().heightIn(min=52.dp).padding(top=4.dp)) {Text(stringResource(R.string.mosque_save_only),color=c.mint)}
            }
        }
    }}
}
/** What a mosque being added is called until it is named: never shown, never saved. */
private const val NEW_NAME="\u0000"

@Composable private fun MinutesLine(m: Mosque) {
    val context=LocalContext.current
    val names=dailyPrayers.sortedBy {it.ordinal}.map {localizedPrayerName(it) to m.iqamaMinutes.getValue(it)}
    Text(names.joinToString(" · ") {(name,n)->"$name ${Counts.format(context,n.toLong())}"},color=LocalPalette.current.secondary,fontSize=13.sp,lineHeight=20.sp)
}

private val KeptMosque=androidx.compose.runtime.saveable.listSaver<Mosque?,Any>({m->if(m==null) emptyList() else listOf<Any>(m.id,m.name,m.jumuahSilence ?: -1)+m.iqamaMinutes.flatMap {listOf<Any>(it.key.name,it.value)}},
    {l->if(l.isEmpty()) null else Mosque(l[0] as String,l[1] as String,l.drop(3).chunked(2).associate {(p,v)->Prayer.valueOf(p as String) to v as Int},(l[2] as Int).takeIf {it>=0})})

/** The name and the minutes after each adhan; a new mosque begins with today's own. */
@Composable private fun MosqueEditor(m: Mosque,onDismiss: ()->Unit,onSave: (Mosque,Boolean)->Unit) {
    val c=LocalPalette.current
    var name by rememberSaveable {mutableStateOf(if(m.name==NEW_NAME) "" else m.name)}
    val minutes=rememberSaveable(saver=androidx.compose.runtime.saveable.listSaver<androidx.compose.runtime.snapshots.SnapshotStateMap<Prayer,Int>,Int>({map->map.flatMap {listOf(it.key.ordinal,it.value)}},
        {l->mutableStateMapOf<Prayer,Int>().apply {l.chunked(2).forEach {(p,v)->put(Prayer.entries[p],v)}}})) {mutableStateMapOf<Prayer,Int>().apply {putAll(m.iqamaMinutes)}}
    var jumuah by rememberSaveable {mutableStateOf(m.jumuahSilence)}
    val clean=cleanName(name,60)
    fun build()=Mosque(m.id,clean,minutes.toMap(),jumuah)
    OverPage(stringResource(R.string.mosque_editor_title),onDismiss) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).imePadding().padding(horizontal=18.dp).padding(bottom=overBottom())) {
            FormGroup {OutlinedTextField(name,{name=it.take(60)},Modifier.fillMaxWidth().padding(vertical=8.dp),label={Text(stringResource(R.string.mosque_name))},singleLine=true)}
            FormGroup(null,stringResource(R.string.mosque_minutes_help)) {
                dailyPrayers.sortedBy {it.ordinal}.forEach {q->StepRow(localizedPrayerName(q),minutes.getValue(q),1..120) {minutes[q]=it}}
            }
            FormGroup {
                SwitchRow(stringResource(R.string.mosque_jumuah_23),jumuah!=null) {jumuah=if(it) 60 else null}
                jumuah?.let {StepRow(stringResource(R.string.mosque_jumuah_minutes_23),it,5..120,5) {v->jumuah=v}}
            }
            MainButton(stringResource(R.string.mosque_save_use),"check",enabled=clean.isNotEmpty()) {onSave(build(),true)}
            OutlinedButton({onSave(build(),false)},Modifier.fillMaxWidth().heightIn(min=52.dp).padding(top=4.dp),enabled=clean.isNotEmpty()) {Text(stringResource(R.string.mosque_save_only),color=if(clean.isNotEmpty()) c.mint else c.secondary)}
        }
    }
}
