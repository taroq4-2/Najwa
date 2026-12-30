package org.najwa.app.ui

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.KidsTones
import java.util.UUID

// Lessons and questions a parent or a teacher makes for their children, asked by the same pages that ask Najwa's own.

private val KIDS_SIGNS=listOf("star","mosque","book","moon","sun","heart","flower","tree","leaf","drop","hands","beads","trophy","bulb","gift","family","child","plane")
@Composable private fun tone(i: Int): Color=Color(KidsTones.of(i)).let {if(LocalPalette.current.dark) androidx.compose.ui.graphics.lerp(it,Color.White,.32f) else it}

/** Every lesson made so far. [onAsk] begins the questions of one. */
@Composable fun KidsScreen(onAsk: (String)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)};val lessons=remember(version) {KidsStore.all(context)}
    var open by rememberSaveable {mutableStateOf<String?>(null)};var editing by rememberSaveable {mutableStateOf<String?>(null)}
    var said by remember {mutableStateOf<Int?>(null)}
    // Where the parent's code is set, the answers are not opened without it.
    var unlocked by rememberSaveable {mutableStateOf(!TahfizStore.hasCode(context))};var wants by remember {mutableStateOf<(()->Unit)?>(null)}
    fun parent(act: ()->Unit) {if(unlocked) act() else wants=act}
    val pick=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) {uri->if(uri!=null) {
        val l=runCatching {context.contentResolver.openInputStream(uri)?.use {KidsStore.importText(it.readNBytesCompat(1_000_000).toString(Charsets.UTF_8))}}.getOrNull()
        said=if(l==null) R.string.kids_import_bad_23 else {KidsStore.save(context,l);version++;R.string.kids_import_done_23}
    }}
    fun new() {val l=KidsLesson(tone=lessons.size%6);KidsStore.save(context,l);version++;editing=l.id}
    BackLink(stringResource(R.string.tab_quiz),onBack)
    Text(stringResource(R.string.kids_title_23),Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=26.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
    Text(stringResource(R.string.kids_intro_23),Modifier.padding(top=4.dp,bottom=14.dp),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
    Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {
        MainButton(stringResource(R.string.kids_new_23),"plus",lessons.size<KidsStore.MOST) {parent(::new)}
        said?.let {NoteRow(stringResource(it),good=it==R.string.kids_import_done_23)}
        lessons.forEach {l->
            val ink=tone(l.tone);val name=l.title.ifEmpty {stringResource(R.string.kids_untitled_23)}
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.surface).background(ink.copy(alpha=.07f)).border(1.dp,ink.copy(alpha=.28f),RoundedCornerShape(24.dp)).clickable(role=Role.Button) {open=l.id}.padding(14.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                Box(Modifier.size(52.dp).background(ink.copy(alpha=.16f),RoundedCornerShape(18.dp)),contentAlignment=Alignment.Center) {Glyph(l.sign,ink,Modifier.size(26.dp))}
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                    Text(name,color=c.text,fontSize=17.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold)
                    Text(if(l.ready.isEmpty()) stringResource(R.string.kids_no_questions_23) else stringResource(R.string.kids_count_23,Counts.format(context,l.ready.size.toLong())),color=c.secondary,fontSize=13.sp)
                }
                if(l.stars>0) {val stars=stringResource(R.string.quiz_kids_stars,Counts.format(context,l.stars.toLong()));Row(Modifier.clearAndSetSemantics {contentDescription=stars}) {repeat(3) {Glyph("star",if(it<l.stars) c.amber else c.border,Modifier.size(17.dp))}}}
                Glyph("chevron",c.secondary,Modifier.size(15.dp))
            }
        }
        FormGroup {LinkRow(stringResource(R.string.kids_import_23),help=stringResource(R.string.kids_import_help_23),glyph="download") {parent {runCatching {pick.launch(arrayOf("application/json","application/octet-stream","text/plain","*/*"))}}}}
        Text(stringResource(R.string.kids_private_23),color=c.secondary,fontSize=12.sp,lineHeight=19.sp)
    }
    wants?.let {act->OverPage(stringResource(R.string.t20_code),{wants=null}) {Column(Modifier.padding(horizontal=20.dp)) {CodeGate({wants=null}) {unlocked=true;wants=null;act()}}}}
    editing?.let {id->remember(id,version) {KidsStore.find(context,id)}?.let {l->LessonEditor(l,{KidsStore.save(context,it)},{KidsStore.delete(context,id);editing=null;open=null;version++}) {
        // One that was left with nothing in it is not kept.
        KidsStore.find(context,id)?.let {if(it.title.isEmpty() && it.text.isEmpty() && it.questions.isEmpty())KidsStore.delete(context,id)}
        editing=null;version++
    }}}
    if(editing==null)open?.let {id->lessons.firstOrNull {it.id==id}?.let {l->LessonPage(l,{open=null},{parent {editing=id}}) {onAsk(id)}}}
}

/** The lesson as the child meets it: its words, large and calm, then its questions. */
@Composable private fun LessonPage(l: KidsLesson,onClose: ()->Unit,onEdit: ()->Unit,onAsk: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val ink=tone(l.tone);val name=l.title.ifEmpty {stringResource(R.string.kids_untitled_23)}
    OverPage(stringResource(R.string.kids_title_23),onClose,action={RoundButton(stringResource(R.string.studio_edit_23),onEdit,plain=true) {Glyph("pencil",c.mint)}}) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp).padding(top=6.dp,bottom=16.dp),verticalArrangement=Arrangement.spacedBy(16.dp)) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp)).background(ink.copy(alpha=.11f)).border(1.dp,ink.copy(alpha=.3f),RoundedCornerShape(28.dp)).padding(22.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(12.dp)) {
                Box(Modifier.size(76.dp).background(ink.copy(alpha=.18f),CircleShape),contentAlignment=Alignment.Center) {Glyph(l.sign,ink,Modifier.size(38.dp))}
                Text(name,Modifier.semantics {heading()},color=c.text,fontSize=24.sp,lineHeight=34.sp,fontWeight=FontWeight.Bold,textAlign=androidx.compose.ui.text.style.TextAlign.Center)
                if(l.stars>0)QuizStars(l.stars)
            }
            if(l.text.isNotEmpty())Text(l.text,Modifier.fillMaxWidth(),color=c.text,fontSize=18.sp,lineHeight=32.sp,style=LocalTextStyle.current.copy(textDirection=androidx.compose.ui.text.style.TextDirection.Content))
            if(l.ready.isEmpty())NoteRow(stringResource(R.string.kids_no_questions_23),stringResource(R.string.kids_add_question_23),onAction=onEdit)
            FormGroup {LinkRow(stringResource(R.string.kids_share_23),help=stringResource(R.string.kids_share_help_23),glyph="share") {shareLesson(context,l)}}
        }
        if(l.ready.isNotEmpty())Box(Modifier.padding(horizontal=20.dp).padding(top=6.dp,bottom=overBottom())) {MainButton(stringResource(R.string.kids_start_23),"star",onClick=onAsk)}
    }
}
private fun shareLesson(context: android.content.Context,l: KidsLesson) {
    runCatching {
        val dir=java.io.File(context.cacheDir,"shared").apply {mkdirs()};val f=java.io.File(dir,"najwa-lesson.json").apply {writeText(KidsStore.exportText(l))}
        val uri=androidx.core.content.FileProvider.getUriForFile(context,context.packageName+".adhan.files",f)
        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("application/json").putExtra(Intent.EXTRA_STREAM,uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),l.title).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.onFailure {android.util.Log.w("Najwa","lesson",it)}
}

@Composable private fun Field(value: String,label: String,most: Int,lines: Int=1,wrong: Boolean=false,onChange: (String)->Unit)=OutlinedTextField(value,{onChange(it.take(most))},Modifier.fillMaxWidth(),label={Text(label)},isError=wrong,
    singleLine=lines==1,minLines=if(lines>1) 2 else 1,maxLines=lines,shape=RoundedCornerShape(18.dp),keyboardOptions=KeyboardOptions(capitalization=KeyboardCapitalization.Sentences),textStyle=LocalTextStyle.current.copy(textDirection=androidx.compose.ui.text.style.TextDirection.Content))

/** Makes a lesson, or changes one. Everything is kept as it is written. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun LessonEditor(start: KidsLesson,onSave: (KidsLesson)->Unit,onDelete: ()->Unit,onClose: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;var l by remember(start.id) {mutableStateOf(start)};var question by rememberSaveable {mutableStateOf<String?>(null)};var fresh by remember {mutableStateOf<KidsQuestion?>(null)};var asks by remember {mutableStateOf(false)}
    fun put(n: KidsLesson) {l=n;onSave(n)}
    OverPage(stringResource(if(start.title.isEmpty()) R.string.kids_new_23 else R.string.studio_edit_23),onClose,action={RoundButton(stringResource(R.string.studio_delete_23),{asks=true},plain=true) {Glyph("trash",accent("coral").ink)}}) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp).padding(top=6.dp,bottom=16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Field(l.title,stringResource(R.string.kids_name_23),60) {put(l.copy(title=it))}
            FlowRow(horizontalArrangement=Arrangement.spacedBy(6.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {KIDS_SIGNS.forEachIndexed {i,s->val name=stringResource(R.string.canvas_kind_sign_23)+" "+Counts.format(context,i+1L);val on=s==l.sign;val ink=tone(l.tone)
                Box(Modifier.size(48.dp).clip(RoundedCornerShape(16.dp)).background(if(on) ink.copy(alpha=.18f) else c.surface).border(if(on) 2.dp else 1.dp,if(on) ink else c.border,RoundedCornerShape(16.dp)).selectable(on,role=Role.RadioButton) {put(l.copy(sign=s))}.semantics {contentDescription=name},contentAlignment=Alignment.Center) {Glyph(s,if(on) ink else c.secondary,Modifier.size(22.dp))}}}
            Row(horizontalArrangement=Arrangement.spacedBy(6.dp)) {repeat(6) {i->val on=i==l.tone;val said=stringResource(R.string.canvas_colour_23)+" "+Counts.format(context,i+1L)
                Box(Modifier.size(48.dp).clip(CircleShape).selectable(on,role=Role.RadioButton) {put(l.copy(tone=i))}.semantics {contentDescription=said}.border(2.dp,if(on) c.text else Color.Transparent,CircleShape).padding(7.dp).background(tone(i),CircleShape))}}
            Field(l.text,stringResource(R.string.kids_text_23),6000,14) {put(l.copy(text=it))}
            Text(stringResource(R.string.kids_text_help_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            Text(stringResource(R.string.kids_questions_23),Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
            l.questions.forEachIndexed {i,q->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.surface).border(1.dp,if(q.isReady) c.border else c.amber,RoundedCornerShape(20.dp)).clickable(role=Role.Button) {question=q.id}.padding(horizontal=14.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    Text(Counts.format(context,i+1L),color=tone(l.tone),fontSize=16.sp,fontWeight=FontWeight.Bold)
                    Column(Modifier.weight(1f)) {
                        Text(q.text.ifEmpty {stringResource(R.string.kids_untitled_question_23)},color=c.text,fontSize=15.sp,lineHeight=22.sp,maxLines=2,overflow=androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                        Text(if(q.isReady) q.options[q.answer] else stringResource(R.string.kids_incomplete_23),color=if(q.isReady) c.mint else c.amber,fontSize=13.sp,maxLines=1,overflow=androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    }
                    Glyph("pencil",c.secondary,Modifier.size(17.dp))
                }
            }
            if(l.questions.size<KidsLesson.MOST_QUESTIONS)Action(stringResource(R.string.kids_add_question_23),Modifier.fillMaxWidth(),l.questions.isEmpty()) {fresh=KidsQuestion();question=fresh!!.id}
        }
        Box(Modifier.padding(horizontal=20.dp).padding(top=6.dp,bottom=overBottom())) {MainButton(stringResource(R.string.setup_iqama_done_23),onClick=onClose)}
    }
    if(asks)AskDialog(stringResource(R.string.studio_delete_23),stringResource(R.string.kids_delete_ask_23),stringResource(R.string.studio_delete_23),{asks=false},onYes=onDelete)
    question?.let {id->
        val at=l.questions.firstOrNull {it.id==id} ?: fresh?.takeIf {it.id==id}
        if(at==null)question=null else QuestionEditor(at,l.questions.any {it.id==id},{q->put(l.copy(questions=if(l.questions.any {it.id==id}) l.questions.map {if(it.id==id) q else it} else l.questions+q));question=null;fresh=null},
            {q->put(l.copy(questions=if(l.questions.any {it.id==id}) l.questions.map {if(it.id==id) q else it} else l.questions+q));fresh=KidsQuestion(id=UUID.randomUUID().toString());question=fresh!!.id},{put(l.copy(questions=l.questions.filterNot {it.id==id}));question=null}) {question=null;fresh=null}
    }
}

/** One question: its words, two to four answers with the right one marked, and what is said after it. */
@Composable private fun QuestionEditor(start: KidsQuestion,old: Boolean,onDone: (KidsQuestion)->Unit,onMore: (KidsQuestion)->Unit,onDelete: ()->Unit,onClose: ()->Unit) {
    val c=LocalPalette.current;var q by remember(start.id) {mutableStateOf(start)};var tried by remember(start.id) {mutableStateOf(false)};var leaving by remember {mutableStateOf(false)}
    val letters=listOf("أ","ب","ج","د");val clean=q.sanitized();val same=clean.filled.size!=clean.filled.toSet().size
    fun leave() {if(clean!=start.sanitized() && !clean.isReady || clean!=start.sanitized())leaving=true else onClose()}
    OverPage(stringResource(R.string.kids_question_23),::leave,action=if(old) {{RoundButton(stringResource(R.string.studio_delete_23),onDelete,plain=true) {Glyph("trash",accent("coral").ink)}}} else null) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp).padding(top=6.dp,bottom=16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Field(q.text,stringResource(R.string.kids_question_text_23),400,5,tried && q.text.isBlank()) {q=q.copy(text=it)}
            Text(stringResource(R.string.kids_mark_right_23),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
            q.options.forEachIndexed {i,o->val right=i==q.answer;val said=stringResource(R.string.kids_is_right_23,letters[i])
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    // The same letter and the same sign as the child will see.
                    Box(Modifier.size(48.dp).clip(CircleShape).selectable(right,role=Role.RadioButton) {q=q.copy(answer=i)}.semantics {contentDescription=said}.background(if(right) c.mint else c.mint.copy(alpha=.12f)),contentAlignment=Alignment.Center) {
                        if(right)Glyph("check",c.bg,Modifier.size(20.dp)) else Text(letters[i],color=c.mint,fontSize=17.sp,fontWeight=FontWeight.Bold)}
                    Box(Modifier.weight(1f)) {Field(o,stringResource(R.string.kids_answer_23,letters[i]),160,2,tried && o.isBlank() && (i<2 || right)) {t->q=q.copy(options=q.options.toMutableList().also {it[i]=t})}}
                    if(q.options.size>2) {val drop=stringResource(R.string.studio_delete_23)+" "+letters[i];IconButton({q=q.copy(options=q.options.filterIndexed {k,_->k!=i},answer=if(q.answer==i) 0 else if(q.answer>i) q.answer-1 else q.answer)},Modifier.semantics {contentDescription=drop}) {Glyph("close",c.secondary,Modifier.size(17.dp))}}
                }
            }
            if(q.options.size<KidsQuestion.MOST)Pill(stringResource(R.string.kids_add_answer_23),{q=q.copy(options=q.options+"")},glyph="plus")
            Field(q.note,stringResource(R.string.kids_note_23),600,5) {q=q.copy(note=it)}
            Field(q.source,stringResource(R.string.kids_source_23),200) {q=q.copy(source=it)}
            if(tried && !clean.isReady)NoteRow(stringResource(if(same) R.string.kids_same_23 else R.string.kids_missing_23))
        }
        Row(Modifier.padding(horizontal=20.dp).padding(top=6.dp,bottom=overBottom()),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            if(!old)Action(stringResource(R.string.kids_save_more_23),Modifier.weight(1f)) {tried=true;if(clean.isReady) {tried=false;onMore(clean)}}
            Action(stringResource(R.string.action_save),Modifier.weight(1f),true) {tried=true;if(clean.isReady)onDone(clean)}
        }
    }
    if(leaving)AskDialog(stringResource(R.string.kids_leave_23),stringResource(R.string.kids_leave_text_23),stringResource(R.string.kids_leave_yes_23),{leaving=false}) {leaving=false;onClose()}
}
