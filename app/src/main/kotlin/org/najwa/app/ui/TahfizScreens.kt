package org.najwa.app.ui

import android.content.Intent
import android.os.SystemClock
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.Counts
import org.najwa.app.platform.Mushaf
import org.najwa.app.platform.QuranPageLetters
import org.najwa.app.platform.Recitations
import org.najwa.app.platform.TahfizStore
import org.najwa.core.*
import java.time.LocalDate

/** A colour for each child, readable in both themes. */
@Composable private fun studentAccent(color: Int)=accent(listOf("teal","amber","blue","violet","pink","coral","teal","amber")[color.coerceIn(0,7)])

private fun today()=LocalDate.now()

// ─────────────────────────────── The circle: every child at a glance ───────────────────────────────

@Composable fun TahfizHome(onStudent: (String)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)}
    OnResume {version++}
    val students=remember(version) {TahfizStore.students(context)}
    var adding by remember {mutableStateOf(false)}
    var codeDialog by remember {mutableStateOf(false)}
    BackLink(stringResource(R.string.mushaf_title),onBack)
    PageHeading(stringResource(R.string.t20_title),stringResource(R.string.t20_intro))

    // How it works, in three steps, only until the first child is added.
    if(students.isEmpty()) Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            listOf(Triple("people",R.string.t20_how1,R.string.t20_how1_help),Triple("note",R.string.t20_how2,R.string.t20_how2_help_23),
                Triple("chart",R.string.t20_how3,R.string.t20_how3_help)).forEachIndexed {i,(glyph,title,help)->
                Row(verticalAlignment=Alignment.Top,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    IconBadge(glyph,accent(listOf("teal","amber","violet")[i]),40)
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(title),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                        Text(stringResource(help),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                    }
                }
            }
        }
    }

    var teacher by remember {mutableStateOf(TahfizStore.teacherMode(context))}
    if(students.size>=2) Row(Modifier.fillMaxWidth().padding(bottom=8.dp),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        listOf(false to R.string.c22_view_family,true to R.string.c22_view_teacher).forEach {(t,label)->
            val on=teacher==t
            Text(stringResource(label),Modifier.weight(1f).clip(RoundedCornerShape(99.dp)).background(if(on) c.mint else c.selected)
                .clickable(role=Role.Tab) {teacher=t;TahfizStore.setTeacherMode(context,t)}.semantics {selected=on}.padding(vertical=10.dp),
                color=if(on) c.bg else c.text,fontSize=14.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
        }
    }
    if(teacher && students.size>=2) TeacherCircle(students,onStudent)
    else students.forEach {s->StudentCard(s) {onStudent(s.id)}}
    Action(stringResource(R.string.t20_add),Modifier.fillMaxWidth().padding(top=4.dp),true) {adding=true}
    // A record sent from another phone: added, or joined with the one already here.
    var received by remember {mutableStateOf<Pair<String,Boolean>?>(null)}
    var badFile by remember {mutableStateOf(false)}
    val scope=rememberCoroutineScope()
    val picker=androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.OpenDocument()) {uri->
        if(uri==null) return@rememberLauncherForActivityResult
        scope.launch {
            val s=withContext(Dispatchers.IO) {runCatching {context.contentResolver.openInputStream(uri)?.use {it.readNBytesCompat(4_000_000)}?.toString(Charsets.UTF_8)}.getOrNull()?.let(TahfizStore::importText)}
            badFile=s==null
            received=s?.let {it.name to withContext(Dispatchers.IO) {TahfizStore.receive(context,it)}};version++
        }
    }
    Action(stringResource(R.string.c22_receive),Modifier.fillMaxWidth().padding(top=8.dp)) {picker.launch(arrayOf("application/json","application/octet-stream","text/plain"))}
    received?.let {(name,joined)->Text(stringResource(if(joined) R.string.c22_received_joined else R.string.c22_received_new,name),color=c.mint,fontSize=13.sp,modifier=Modifier.padding(top=6.dp))}
    if(badFile) Text(stringResource(R.string.c22_bad_file),color=c.amber,fontSize=13.sp,modifier=Modifier.padding(top=6.dp))
    Spacer(Modifier.height(12.dp))
    SettingsCard(stringResource(R.string.t20_code),stringResource(R.string.t20_code_help)) {
        val has=remember(version) {TahfizStore.hasCode(context)}
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(stringResource(if(has) R.string.t20_code_on else R.string.t20_code_off),Modifier.weight(1f),color=if(has) c.mint else c.secondary,fontSize=14.sp)
            TextButton(onClick={codeDialog=true}) {Text(stringResource(if(has) R.string.t20_code_change else R.string.t20_code_set))}
        }
    }
    Text(stringResource(R.string.t20_private),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=12.dp))
    if(adding) StudentEditor(null,{adding=false}) {TahfizStore.save(context,it);adding=false;version++;onStudent(it.id)}
    if(codeDialog) CodeSetter({codeDialog=false}) {TahfizStore.setCode(context,it);codeDialog=false;version++}
}

@Composable private fun StudentCard(s: Student,onOpen: ()->Unit) {
    val c=LocalPalette.current
    val a=studentAccent(s.color)
    val due=s.due(today()).size
    val wantsNew=s.wantsNew(today())
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp)) {
        Column(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Avatar(s,a,48)
                Column(Modifier.weight(1f)) {
                    Text(s.name,color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                    Text(numberText(R.string.t20_memorized_of,s.memorized,s.mastered),color=c.secondary,fontSize=12.sp)
                }
                if(due>0 || wantsNew) Box(Modifier.clip(RoundedCornerShape(12.dp)).background(a.tint).padding(horizontal=10.dp,vertical=6.dp)) {
                    Text(numberText(R.string.t20_today_tasks,due+(if(wantsNew) 1 else 0)),color=a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
                } else Glyph("check",c.mint,Modifier.size(20.dp))
            }
            PathBar(s,a)
        }
    }
}

@Composable private fun Avatar(s: Student,a: Tone,size: Int) {
    Box(Modifier.size(size.dp).background(a.tint,CircleShape).border(1.5.dp,a.ink,CircleShape),contentAlignment=Alignment.Center) {
        Text(s.name.trim().take(1),color=a.ink,fontSize=(size*.42f/androidx.compose.ui.platform.LocalDensity.current.fontScale).sp,fontWeight=FontWeight.Bold)
    }
}

/** The whole path as one bar: mastered, memorized, and the rest, in the order the child walks it. */
@Composable private fun PathBar(s: Student,a: Tone) {
    val c=LocalPalette.current
    val mastered=s.mastered/Tahfiz.PAGES.toFloat()
    val memorized=s.memorized/Tahfiz.PAGES.toFloat()
    Column(verticalArrangement=Arrangement.spacedBy(4.dp)) {
        Box(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.track)) {
            Box(Modifier.fillMaxWidth(memorized.coerceAtLeast(if(s.memorized>0) .01f else 0f)).fillMaxHeight().background(a.ink.copy(alpha=.45f)))
            Box(Modifier.fillMaxWidth(mastered).fillMaxHeight().background(a.ink))
        }
        Text(numberText(R.string.t20_path_share,Math.round(memorized*1000)/10.0),color=c.secondary,fontSize=11.sp)
    }
}

// ─────────────────────────────── One child ───────────────────────────────

@Composable fun TahfizStudentScreen(id: String,onRecite: (Int)->Unit,onRead: (Int)->Unit,onLinks: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val d=rememberMushaf()
    var version by remember {mutableIntStateOf(0)}
    OnResume {version++}
    val s=remember(version,id) {TahfizStore.find(context,id)}
    var editing by remember {mutableStateOf(false)}
    BackLink(stringResource(R.string.t20_title),onBack)
    if(s==null || d==null) {Text(stringResource(R.string.mushaf_loading),color=c.secondary,modifier=Modifier.padding(30.dp));return}
    val a=studentAccent(s.color)
    val day=today()

    Row(Modifier.padding(top=10.dp,bottom=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
        Avatar(s,a,60)
        Column(Modifier.weight(1f)) {
            Text(s.name,color=c.text,fontSize=24.sp,fontWeight=FontWeight.Bold,modifier=Modifier.semantics {heading()})
            Text(stringResource(if(s.direction==TahfizDirection.FROM_NAS) R.string.t20_dir_nas else R.string.t20_dir_fatihah),color=c.secondary,fontSize=12.sp)
        }
        TextButton(onClick={editing=true}) {Text(stringResource(R.string.t20_edit))}
    }

    // Today: the new page (while the week still wants one) and the reviews that are due.
    SectionTitle(stringResource(R.string.t20_today))
    val next=s.nextNew()
    val due=s.due(day)
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(vertical=6.dp)) {
            if(next!=null && s.wantsNew(day)) TaskRow(stringResource(R.string.t20_new_page),pageTitle(d,next),a,true) {onRecite(next)}
            due.take(6).forEach {page->
                val p=s.pages.getValue(page)
                TaskRow(stringResource(R.string.t20_review),pageTitle(d,page)+" · "+rungLabel(p.rung),a,false) {onRecite(page)}
            }
            // The teacher's test across everything memorized: once a day, from two pages on.
            if(s.canLink) {
                if(s.linkedToday(day)) Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,
                    horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    IconBadge("check",accent("teal"),40)
                    Text(stringResource(R.string.h21_links_today),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
                } else TaskRow(stringResource(R.string.h21_f_links),numberText(R.string.h21_links_task,TahfizLinks.COUNT),accent("violet"),false,"note",onLinks)
            }
            if(due.isEmpty() && (next==null || !s.wantsNew(day))) Text(stringResource(R.string.t20_all_done),color=c.mint,fontSize=14.sp,
                modifier=Modifier.padding(16.dp))
        }
    }

    // Numbers that matter to a parent.
    val table=remember {QuranPageLetters.table(context)}
    val recitedLetters=remember(s) {table?.let {t->s.sessions.sumOf {t.getOrElse(it.page-1) {0}.toLong()}}}
    Row(Modifier.fillMaxWidth().padding(bottom=14.dp),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Metric(digits(s.memorized),stringResource(R.string.t20_m_memorized),a,Modifier.weight(1f))
        Metric(digits(s.mastered),stringResource(R.string.t20_m_mastered),a,Modifier.weight(1f))
        Metric(digits(s.streak(day)),stringResource(R.string.t20_m_streak),a,Modifier.weight(1f))
    }
    recitedLetters?.takeIf {it>0}?.let {
        Text(numberText(R.string.t20_hasanat,Counts.hasanat(context,it*10)),color=accent("amber").ink,fontSize=12.sp,lineHeight=18.sp,
            modifier=Modifier.padding(bottom=14.dp))
    }

    ForecastCard(s,d,next,a)
    CalendarCard(s,a)
    BadgesCard(s,d,a)

    // The path through the current juz, page by page, coloured by rung; any page can be recited or read.
    SectionTitle(stringResource(R.string.t20_path))
    val juzOrder=if(s.direction==TahfizDirection.FROM_NAS) (30 downTo 1).toList() else (1..30).toList()
    var juz by rememberSaveable(id) {mutableIntStateOf(next?.let {d.juzOf(it)} ?: juzOrder.first())}
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(bottom=10.dp),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        juzOrder.forEach {j->
            val pages=juzPagesOf(d,j)
            val share=pages.count {s.pages[it]?.memorized==true}/pages.size.toFloat()
            val on=j==juz
            Box(Modifier.clip(RoundedCornerShape(12.dp)).background(if(on) a.ink else if(share>0f) a.tint else c.surface)
                .border(1.dp,if(on) a.ink else c.border,RoundedCornerShape(12.dp)).clickable(role=Role.Tab) {juz=j}
                .semantics {selected=on}.padding(horizontal=12.dp,vertical=8.dp)) {
                Text(stringResource(R.string.juz,digits(j)),color=if(on) c.bg else c.text,fontSize=12.sp,fontWeight=FontWeight.Bold)
            }
        }
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        val pages=juzPagesOf(d,juz).let {if(s.direction==TahfizDirection.FROM_NAS) it.reversed() else it}
        Column(Modifier.padding(14.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            pages.chunked(5).forEach {row->
                Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    row.forEach {page->
                        val p=s.pages[page]
                        val rung=p?.rung ?: 0
                        val fill=when {rung>=Tahfiz.MASTERED->a.ink;rung>=Tahfiz.MEMORIZED->a.ink.copy(alpha=.16f+.05f*rung);else->c.track}
                        val label=pageTitle(d,page)+" · "+rungLabel(rung)
                        Box(Modifier.weight(1f).height(52.dp).clip(RoundedCornerShape(12.dp)).background(fill)
                            .border(if(page==next) 2.dp else 0.dp,if(page==next) a.ink else Color.Transparent,RoundedCornerShape(12.dp))
                            .clickable(role=Role.Button) {onRecite(page)}.semantics {contentDescription=label},contentAlignment=Alignment.Center) {
                            Column(horizontalAlignment=Alignment.CenterHorizontally) {
                                Text(digits(page),color=if(rung>=Tahfiz.MASTERED) c.bg else c.text,fontSize=13.sp,fontWeight=FontWeight.Bold)
                                if(rung>0) Text("★".repeat(((rung+1)/2).coerceIn(1,4)),color=if(rung>=Tahfiz.MASTERED) c.bg else c.text,fontSize=9.sp)
                            }
                        }
                    }
                    repeat(5-row.size) {Spacer(Modifier.weight(1f))}
                }
            }
            Row(horizontalArrangement=Arrangement.spacedBy(14.dp),modifier=Modifier.padding(top=6.dp)) {
                Legend(c.track,stringResource(R.string.t20_l_new));Legend(a.ink.copy(alpha=.45f),stringResource(R.string.t20_l_memorized));Legend(a.ink,stringResource(R.string.t20_l_mastered))
            }
        }
    }

    // Where the child stumbles: the ayat counted most across sessions, to start the next one with them.
    val weak=remember(s) {s.slips.entries.sortedByDescending {it.value}.take(5)}
    if(weak.isNotEmpty()) {
        SectionTitle(stringResource(R.string.t20_slips))
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
            Column(Modifier.padding(14.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                weak.forEach {(verse,n)->
                    val v=d.verses.getOrNull(verse) ?: return@forEach
                    val page=d.pageOf(verse)
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable {onRead(page)}.padding(6.dp),
                        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        Box(Modifier.size(34.dp).background(accent("coral").tint,CircleShape),contentAlignment=Alignment.Center) {
                            Text(digits(n),color=accent("coral").ink,fontSize=13.sp,fontWeight=FontWeight.Bold)
                        }
                        Column(Modifier.weight(1f)) {
                            Text(v.text,color=c.text,fontFamily=QuranFont,fontSize=17.sp)
                            Text(d.surahs[v.sura-1].name+" · "+digits(v.aya),color=c.secondary,fontSize=11.sp)
                        }
                    }
                }
            }
        }
    }

    // The promise: what the parent will give at a number of memorized pages.
    if(s.promise.isNotBlank() && s.promiseAt>0) {
        val gold=accent("amber")
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
            Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    IconBadge("sparkle",gold,38)
                    Column(Modifier.weight(1f)) {
                        Text(stringResource(R.string.t20_promise),color=c.secondary,fontSize=12.sp)
                        Text(s.promise,color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    }
                }
                val share=(s.memorized/s.promiseAt.toFloat()).coerceIn(0f,1f)
                Box(Modifier.fillMaxWidth().height(10.dp).clip(RoundedCornerShape(5.dp)).background(c.track)) {
                    Box(Modifier.fillMaxWidth(share).fillMaxHeight().background(gold.ink))
                }
                Text(if(share>=1f) stringResource(R.string.t20_promise_done) else numberText(R.string.t20_promise_left,s.promiseAt-s.memorized),
                    color=if(share>=1f) gold.ink else c.secondary,fontSize=12.sp,fontWeight=if(share>=1f) FontWeight.Bold else FontWeight.Normal)
            }
        }
    }

    // The last sessions.
    if(s.sessions.isNotEmpty()) {
        SectionTitle(stringResource(R.string.t20_sessions))
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
            Column(Modifier.padding(vertical=6.dp)) {
                s.sessions.takeLast(8).reversed().forEach {t->
                    Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(if(t.kind==SessionKind.LINKS) stringResource(R.string.h21_f_links) else pageTitle(d,t.page),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                            Text(localizedUiDate(t.date)+" · "+stringResource(when(t.kind) {SessionKind.NEW->R.string.t20_new_page;SessionKind.REVIEW->R.string.t20_review;SessionKind.LINKS->R.string.h21_f_links}),color=c.secondary,fontSize=11.sp)
                        }
                        GradeChip(t.score)
                    }
                }
            }
        }
    }

    // A weekly report the parent can send to a teacher or the other parent.
    Action(stringResource(R.string.t20_share),Modifier.fillMaxWidth()) {
        val text=weeklyReport(context,s,d)
        runCatching {context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,text),null))}
    }
    Action(stringResource(R.string.c22_send),Modifier.fillMaxWidth().padding(top=8.dp)) {sendRecord(context,s)}
    Text(stringResource(R.string.c22_send_help),color=c.secondary,fontSize=11.sp,lineHeight=16.sp,modifier=Modifier.padding(top=4.dp,bottom=8.dp))
    RecordingsCard(s,d)
    Spacer(Modifier.height(20.dp))
    if(editing) StudentEditor(s,{editing=false},onDelete={TahfizStore.delete(context,s.id);org.najwa.app.platform.Recitations.delete(context,s.id);editing=false;onBack()}) {TahfizStore.save(context,it);editing=false;version++}
}

@Composable private fun TaskRow(kind: String,title: String,a: Tone,new: Boolean,glyph: String?=null,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onClick).padding(horizontal=16.dp,vertical=12.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        IconBadge(glyph ?: if(new) "plus" else "restore",a,40)
        Column(Modifier.weight(1f)) {
            Text(kind,color=a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
            Text(title,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
        }
        Box(Modifier.clip(RoundedCornerShape(12.dp)).background(a.ink).padding(horizontal=12.dp,vertical=8.dp)) {
            Text(stringResource(R.string.t20_recite),color=c.bg,fontSize=13.sp,fontWeight=FontWeight.Bold)
        }
    }
}

@Composable private fun Metric(value: String,label: String,a: Tone,modifier: Modifier) {
    val c=LocalPalette.current
    Column(modifier.clip(RoundedCornerShape(18.dp)).background(a.tint).padding(vertical=12.dp),horizontalAlignment=Alignment.CenterHorizontally) {
        Text(value,color=a.ink,fontSize=22.sp,fontWeight=FontWeight.Bold)
        Text(label,color=c.text,fontSize=11.sp,textAlign=TextAlign.Center)
    }
}

@Composable private fun Legend(color: Color,label: String) {
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(10.dp).clip(RoundedCornerShape(3.dp)).background(color))
        Text(label,color=LocalPalette.current.secondary,fontSize=11.sp)
    }
}

@Composable private fun GradeChip(score: Int) {
    val g=TahfizScore.grade(score)
    val a=accent(when(g) {TahfizScore.Grade.EXCELLENT->"amber";TahfizScore.Grade.VERY_GOOD->"teal";TahfizScore.Grade.GOOD->"blue";else->"coral"})
    Box(Modifier.clip(RoundedCornerShape(12.dp)).background(a.tint).padding(horizontal=10.dp,vertical=6.dp)) {
        Text(gradeLabel(g)+" · "+digits(score),color=a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
    }
}

@Composable private fun gradeLabel(g: TahfizScore.Grade)=stringResource(when(g) {
    TahfizScore.Grade.EXCELLENT->R.string.t20_g_excellent
    TahfizScore.Grade.VERY_GOOD->R.string.t20_g_very_good
    TahfizScore.Grade.GOOD->R.string.t20_g_good
    TahfizScore.Grade.AGAIN->R.string.t20_g_again
})
@Composable private fun rungLabel(rung: Int)=stringResource(when {
    rung>=Tahfiz.MASTERED->R.string.t20_l_mastered
    rung>=Tahfiz.MEMORIZED->R.string.t20_l_memorized
    else->R.string.t20_l_new
})

/** "Page 582 · An-Naba'" with the surahs on it. */
@Composable private fun pageTitle(d: Mushaf.Data,page: Int)=numberText(R.string.t20_page,page)+" · "+d.surahsOn(page).joinToString(stringResource(R.string.list_separator_23)) {it.name}

private fun juzPagesOf(d: Mushaf.Data,juz: Int): List<Int> {
    val first=d.pageOfJuz(juz)
    val last=if(juz==30) Mushaf.PAGES else d.pageOfJuz(juz+1)-1
    return (first..last.coerceAtLeast(first)).toList()
}

private fun weeklyReport(context: android.content.Context,s: Student,d: Mushaf.Data): String {
    val strings=context.resources
    val comma=strings.getString(R.string.list_separator_23)
    val day=today()
    val week=s.sessions.filter {!it.date.isBefore(day.minusDays(6))}
    val average=if(week.isEmpty()) 0 else week.sumOf {it.score}/week.size
    val lines=buildList {
        add(strings.getString(R.string.t20_report_title,s.name))
        add(strings.getString(R.string.t20_report_line1,s.memorized,s.mastered))
        add(strings.getString(R.string.t20_report_line2,week.size,week.count {it.kind==SessionKind.NEW && it.score>=Tahfiz.PASS},average))
        s.due(day).take(5).takeIf {it.isNotEmpty()}?.let {due->add(strings.getString(R.string.t20_report_due_23,due.joinToString(comma)))}
        s.nextNew()?.let {add(strings.getString(R.string.t20_report_next,it,d.surahsOn(it).joinToString(comma) {x->x.name}))}
        s.slips.entries.sortedByDescending {it.value}.take(3).mapNotNull {d.verses.getOrNull(it.key)}.takeIf {it.isNotEmpty()}?.let {list->
            add(strings.getString(R.string.t20_report_slips,list.joinToString(comma) {"${d.surahs[it.sura-1].name} ${it.aya}"}))
        }
        add(strings.getString(R.string.t20_report_footer))
    }
    return Counts.digits(context,lines.joinToString("\n"))
}

// ─────────────────────────────── Editors and the parent code ───────────────────────────────

@Composable private fun StudentEditor(s: Student?,onDismiss: ()->Unit,onDelete: (()->Unit)?=null,onSave: (Student)->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    var name by rememberSaveable {mutableStateOf(s?.name ?: "")}
    var color by rememberSaveable {mutableIntStateOf((s?.color ?: 0).let {if(it in 0..5) it else it%6})}
    var direction by rememberSaveable {mutableStateOf(s?.direction ?: TahfizDirection.FROM_NAS)}
    var perWeek by rememberSaveable {mutableIntStateOf(s?.newPerWeek ?: 3)}
    var promise by rememberSaveable {mutableStateOf(s?.promise ?: "")}
    var promiseAt by rememberSaveable {mutableIntStateOf(s?.promiseAt?.takeIf {it>0} ?: 20)}
    var confirmDelete by remember {mutableStateOf(false)}
    val valid=name.isNotBlank()
    OverPage(stringResource(if(s==null) R.string.t20_add else R.string.t20_edit),onDismiss) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).imePadding().padding(horizontal=18.dp).padding(bottom=overBottom())) {
            FormGroup {
                OutlinedTextField(name,{name=it.take(40)},label={Text(stringResource(R.string.t20_name))},singleLine=true,modifier=Modifier.fillMaxWidth().padding(top=8.dp))
                Row(Modifier.fillMaxWidth().padding(vertical=8.dp),horizontalArrangement=Arrangement.SpaceBetween) {
                    (0..5).forEach {i->
                        val a=studentAccent(i);val label=stringResource(R.string.color_n_23,digits(i+1))
                        Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.RadioButton) {color=i}.semantics {selected=i==color;contentDescription=label},contentAlignment=Alignment.Center) {
                            Box(Modifier.size(34.dp).background(a.ink,CircleShape),contentAlignment=Alignment.Center) {if(i==color)Glyph("check",c.bg,Modifier.size(17.dp))}
                        }
                    }
                }
            }
            FormGroup(stringResource(R.string.t20_direction)) {
                Segments(TahfizDirection.entries,direction,{stringResource(if(it==TahfizDirection.FROM_NAS) R.string.t20_dir_nas else R.string.t20_dir_fatihah)},most=1) {direction=it}
                StepRow(stringResource(R.string.t20_per_week_23),perWeek,1..7,label={digits(it)}) {perWeek=it}
            }
            FormGroup(stringResource(R.string.t20_promise)) {
                OutlinedTextField(promise,{promise=it.take(80)},label={Text(stringResource(R.string.t20_promise_what))},singleLine=true,modifier=Modifier.fillMaxWidth().padding(vertical=8.dp))
                if(promise.isNotBlank())StepRow(stringResource(R.string.t20_promise_at),promiseAt,5..Tahfiz.PAGES,5,label={digits(it)}) {promiseAt=it}
            }
            MainButton(stringResource(R.string.en_duration_save),"check",enabled=valid) {
                onSave((s ?: Student(java.util.UUID.randomUUID().toString(),name.trim(),started=today())).copy(name=name.trim(),color=color,direction=direction,
                    newPerWeek=perWeek,promise=promise.trim(),promiseAt=if(promise.isBlank()) 0 else promiseAt))
            }
            if(onDelete!=null)TextButton(onClick={confirmDelete=true},Modifier.fillMaxWidth()) {Text(stringResource(R.string.t20_delete),color=accent("coral").ink)}
        }
    }
    if(confirmDelete)AskDialog(stringResource(R.string.t20_delete),stringResource(R.string.t20_delete_help,name),stringResource(R.string.t20_delete),{confirmDelete=false}) {onDelete?.invoke()}
}

/** Digits typed on any keyboard, as they are kept. */
private fun codeDigits(text: String)=text.filter(Char::isDigit).map {'0'+Character.digit(it,10)}.joinToString("").take(6)
@Composable private fun CodeField(value: String,label: String,wrong: Boolean=false,wait: Long=0,onChange: (String)->Unit)=
    OutlinedTextField(value,{onChange(codeDigits(it))},Modifier.fillMaxWidth(),singleLine=true,visualTransformation=PasswordVisualTransformation(),isError=wrong || wait>0,enabled=wait<=0,
        keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.NumberPassword),label={Text(label)},supportingText=when {
            wait>0->{{Text(stringResource(R.string.code_wait_23,"%d:%02d".format(java.util.Locale.ROOT,(wait+999)/60_000,(wait+999)/1000%60)))}}
            wrong->{{Text(stringResource(R.string.t20_code_wrong))}}
            else->null
        })
/** What is left of the wait after too many wrong codes, counting down while it is looked at. */
@Composable private fun codeWait(tries: Int): Long {
    val context=LocalContext.current
    var left by remember(tries) {mutableLongStateOf(TahfizStore.codeWait(context))}
    LaunchedEffect(tries) {while(left>0) {delay(250);left=TahfizStore.codeWait(context)}}
    return left
}

/** Sets, changes or removes the parent's code. The one there is now is asked for first; a forgotten one opens with the phone's own lock. */
@Composable private fun CodeSetter(onDismiss: ()->Unit,onSet: (String?)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val has=remember {TahfizStore.hasCode(context)}
    var known by remember {mutableStateOf(!has)}
    var current by remember {mutableStateOf("")};var wrong by remember {mutableStateOf(false)}
    var first by remember {mutableStateOf("")};var second by remember {mutableStateOf("")}
    var tries by remember {mutableIntStateOf(0)};val wait=if(known) 0 else codeWait(tries)
    val lock=remember {
        @Suppress("DEPRECATION")
        context.getSystemService(android.app.KeyguardManager::class.java).createConfirmDeviceCredentialIntent(context.say(R.string.t20_code),context.say(R.string.t20_code_forgot_help_23))
    }
    val owner=androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.StartActivityForResult()) {if(it.resultCode==android.app.Activity.RESULT_OK)known=true}
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(R.string.t20_code))},text={
        Column(Modifier.verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            if(!known) {
                CodeField(current,stringResource(R.string.t20_code_enter),wrong,wait) {current=it;wrong=false}
                TextButton(onClick={if(lock!=null)runCatching {owner.launch(lock)}},enabled=lock!=null) {Text(stringResource(R.string.t20_code_forgot_23),color=if(lock!=null) c.mint else c.secondary)}
                Text(stringResource(if(lock!=null) R.string.t20_code_forgot_help_23 else R.string.t20_code_no_lock_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            } else {
                Text(stringResource(R.string.t20_code_set_help),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
                CodeField(first,stringResource(R.string.t20_code)) {first=it}
                CodeField(second,stringResource(R.string.t20_code_again)) {second=it}
                if(has)TextButton(onClick={onSet(null)}) {Text(stringResource(R.string.t20_code_remove),color=accent("coral").ink)}
            }
        }
    },confirmButton={
        if(!known)TextButton(enabled=current.length>=4 && wait<=0,onClick={if(TahfizStore.tryCode(context,current)) known=true else {wrong=true;current="";tries++}}) {Text(stringResource(R.string.setup_continue))}
        else TextButton(enabled=first.length in 4..6 && first==second,onClick={onSet(first)}) {Text(stringResource(R.string.en_duration_save))}
    },dismissButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.en_duration_cancel))}})
}

// ─────────────────────────────── The veiled recitation ───────────────────────────────

private val marksSaver=listSaver<androidx.compose.runtime.snapshots.SnapshotStateMap<Int,AyahMark>,Int>({m->m.entries.flatMap {listOf(it.key,it.value.ordinal)}},{l->
    mutableStateMapOf<Int,AyahMark>().apply {l.chunked(2).forEach {(k,v)->put(k,AyahMark.entries[v])}}})

/**
 * The child recites while the parent holds the phone: every ayah is veiled except its first word (the key the
 * parent may give). The parent marks only what went wrong; the ayat the child stumbled on before are flagged and
 * come first. At the end: the grade, the next review, and the page's place on the ladder.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable fun TahfizSessionScreen(id: String,page: Int,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val d=rememberMushaf()
    val s=remember(id) {TahfizStore.find(context,id)}
    var unlocked by rememberSaveable {mutableStateOf(!TahfizStore.hasCode(context))}
    // Kept when the phone is turned; asked about before they are left.
    val marks=rememberSaveable(saver=marksSaver) {mutableStateMapOf<Int,AyahMark>()}
    var leaving by remember {mutableStateOf(false)}
    if(leaving)AskDialog(stringResource(R.string.recite_leave_title_23),stringResource(R.string.recite_leave_text_23),stringResource(R.string.recite_leave_23),{leaving=false}) {marks.clear();onBack()}
    val shown=remember {mutableStateMapOf<Int,Boolean>()}
    var revealAll by rememberSaveable {mutableStateOf(false)}
    var recorded by rememberSaveable {mutableStateOf(false)}
    var finished by remember {mutableStateOf<Student?>(null)}
    // Turned after it was recorded: its result is shown again, and it is not recorded twice.
    LaunchedEffect(Unit) {if(recorded && finished==null)finished=TahfizStore.find(context,id)}
    var tafsirAt by remember {mutableStateOf<Int?>(null)}
    val started=remember {SystemClock.elapsedRealtime()}
    var seconds by remember {mutableIntStateOf(0)}
    LaunchedEffect(Unit) {while(true) {delay(1000);seconds=((SystemClock.elapsedRealtime()-started)/1000).toInt()}}
    BackHandler(marks.isNotEmpty() && finished==null) {leaving=true}
    BackLink(s?.name ?: stringResource(R.string.t20_title)) {if(marks.isNotEmpty() && !recorded)leaving=true else onBack()}
    if(s==null || d==null) {Text(stringResource(R.string.mushaf_loading),color=c.secondary,modifier=Modifier.padding(30.dp));return}
    if(!unlocked) {
        CodeGate(onBack) {unlocked=true}
        return
    }
    val a=studentAccent(s.color)
    val first=d.firstIndex(page)
    val verses=d.page(page)
    val weak=s.weakest(verses.indices.map {first+it},3).toSet()
    val progress=s.pages[page]
    tafsirAt?.let {v->
        val appDark=c.dark
        val r=remember(appDark) {readingColors(ReadingPrefs.resolve(context,appDark))}
        TafsirSheet(d,v,r,onDismiss={tafsirAt=null})
    }

    Panel(Modifier.fillMaxWidth().padding(top=8.dp,bottom=12.dp)) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(pageTitle(d,page),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
            Text(numberText(R.string.t20_session_meta,d.juzOf(page),seconds/60,seconds%60)+" · "+rungLabel(progress?.rung ?: 0),color=c.secondary,fontSize=12.sp)
            Text(stringResource(R.string.t20_session_help),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            FlowRow(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                // Understanding what is memorised: the page's tafsir, from its first ayah, for after the recitation.
                TextButton(onClick={tafsirAt=first},contentPadding=PaddingValues(horizontal=4.dp)) {
                    Glyph("tafsir",c.mint,Modifier.size(18.dp));Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.f22_understand),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
                }
                if (LocalContext.current.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_MICROPHONE)) RecordButton(s.id,page)
            }
            Row(verticalAlignment=Alignment.CenterVertically) {
                SwitchRow(stringResource(R.string.t20_reveal_all),revealAll) {revealAll=it}
            }
        }
    }
    if(weak.isNotEmpty()) Surface(shape=RoundedCornerShape(16.dp),color=accent("coral").tint,modifier=Modifier.fillMaxWidth().padding(bottom=12.dp)) {
        Text(numberText(R.string.t20_weak_first,weak.size),color=accent("coral").ink,fontSize=13.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(12.dp))
    }

    verses.forEachIndexed {i,v->
        val index=first+i
        val mark=marks[index] ?: AyahMark.CLEAN
        val open=revealAll || shown[index]==true
        val isWeak=index in weak
        Panel(Modifier.fillMaxWidth().padding(bottom=10.dp),radius=20,selected=isWeak) {
            Column(Modifier.padding(14.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment=Alignment.Top,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.size(30.dp).background(if(isWeak) accent("coral").tint else a.tint,CircleShape),contentAlignment=Alignment.Center) {
                        Text(digits(v.aya),color=if(isWeak) accent("coral").ink else a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
                    }
                    if(open) Text(v.text,Modifier.weight(1f).clickable {shown[index]=false},color=c.text,fontFamily=QuranFont,fontSize=22.sp,lineHeight=40.sp)
                    else Row(Modifier.weight(1f).clickable(role=Role.Button) {shown[index]=true}.semantics {contentDescription=context.say(R.string.t20_reveal)},
                        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Text(v.text.trim().split(' ').first(),color=c.text,fontFamily=QuranFont,fontSize=22.sp)
                        // The veil: a soft band the length of the rest of the ayah.
                        val rest=(v.text.length/90f).coerceIn(.25f,1f)
                        Box(Modifier.weight(1f).height(26.dp)) {
                            Box(Modifier.fillMaxWidth(rest).fillMaxHeight().clip(RoundedCornerShape(13.dp)).background(c.track))
                        }
                    }
                }
                Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    AyahMark.entries.forEach {m->
                        val on=mark==m
                        val tone=accent(when(m) {AyahMark.CLEAN->"teal";AyahMark.HESITATION->"amber";AyahMark.PROMPTED->"blue";AyahMark.MISSED->"coral"})
                        Box(Modifier.weight(1f).heightIn(min=48.dp).clip(RoundedCornerShape(12.dp)).background(if(on) tone.ink else tone.tint)
                            .clickable(role=Role.RadioButton) {if(m==AyahMark.CLEAN) marks.remove(index) else marks[index]=m}.semantics {selected=on}
                            .padding(horizontal=4.dp),contentAlignment=Alignment.Center) {
                            FitText(markLabel(m),color=if(on) c.bg else tone.ink,size=12f,bold=true,align=TextAlign.Center)
                        }
                    }
                }
            }
        }
    }
    val all=verses.indices.associate {(first+it) to (marks[first+it] ?: AyahMark.CLEAN)}
    val score=TahfizScore.of(all.values)
    Text(numberText(R.string.t20_live_score,score),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=8.dp))
    var askUnmarked by remember(page) {mutableStateOf(false)}
    val ranges=rememberRanges(d)
    var earned by remember {mutableStateOf(emptyList<Milestone>())}
    val save={
        val updated=s.recite(page,all,today(),seconds)
        TahfizStore.save(context,updated)
        earned=TahfizMilestones.earned(s,updated,ranges.juz,ranges.surahs)
        finished=updated;recorded=true
    }
    // A page left all clean is often a parent who forgot to mark: ask once before it counts.
    Action(stringResource(R.string.t20_finish),Modifier.fillMaxWidth(),true) {if(marks.isEmpty() && verses.size>=3) askUnmarked=true else save()}
    if(askUnmarked) AlertDialog(onDismissRequest={askUnmarked=false},title={Text(stringResource(R.string.t20_unmarked_title))},
        text={Text(stringResource(R.string.t20_unmarked_text))},
        confirmButton={TextButton({askUnmarked=false;save()}) {Text(stringResource(R.string.t20_unmarked_yes))}},
        dismissButton={TextButton({askUnmarked=false}) {Text(stringResource(R.string.t20_unmarked_back))}})
    Spacer(Modifier.height(24.dp))

    finished?.let {u->
        val p=u.pages.getValue(page)
        val grade=TahfizScore.grade(p.lastScore)
        val letters=remember {QuranPageLetters.table(context)?.getOrNull(page-1)?.toLong()}
        AlertDialog(onDismissRequest=onBack,title={Text(gradeLabel(grade),fontWeight=FontWeight.Bold)},text={
            Column(verticalArrangement=Arrangement.spacedBy(10.dp)) {
                Text(numberText(R.string.t20_result_score,p.lastScore),fontSize=16.sp)
                Text(stringResource(R.string.t20_result_rung,rungLabel(p.rung)),fontSize=14.sp)
                Text(stringResource(R.string.t20_result_next,localizedUiDate(p.due)),fontSize=14.sp)
                letters?.let {Text(numberText(R.string.t20_result_hasanat,Counts.hasanat(context,it*10)),fontSize=13.sp,color=accent("amber").ink)}
                if(grade==TahfizScore.Grade.AGAIN) Text(stringResource(R.string.t20_result_again),fontSize=13.sp,color=c.secondary)
                else Text(stringResource(R.string.t20_result_praise,u.name),fontSize=13.sp,color=c.secondary)
                earned.forEach {m->
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(accent("amber").tint).padding(10.dp),
                        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        Glyph(milestoneGlyph(m),accent("amber").ink,Modifier.size(22.dp))
                        Text(stringResource(R.string.h21_new_badge,milestoneLabel(m,d)),color=accent("amber").ink,fontSize=14.sp,fontWeight=FontWeight.Bold)
                    }
                }
            }
        },confirmButton={TextButton(onClick=onBack) {Text(stringResource(R.string.mushaf_done))}},
            dismissButton=earned.filter {it.certified}.takeIf {it.isNotEmpty()}?.let {list->{
                // Several surahs can close on one page (An-Nas, Al-Falaq, Al-Ikhlas): one certificate names them all.
                val label=list.map {certified(it,d)}.joinToString(stringResource(R.string.list_separator_23))
                TextButton(onClick={shareCertificate(context,u.name,label)}) {Text(stringResource(R.string.h21_share_cert))}
            }})
    }
}

@Composable private fun markLabel(m: AyahMark)=stringResource(when(m) {
    AyahMark.CLEAN->R.string.t20_mark_clean
    AyahMark.HESITATION->R.string.t20_mark_hesitation
    AyahMark.PROMPTED->R.string.t20_mark_prompted
    AyahMark.MISSED->R.string.t20_mark_missed
})

@Composable internal fun CodeGate(onBack: ()->Unit,onOpen: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    var code by remember {mutableStateOf("")};var wrong by remember {mutableStateOf(false)}
    var tries by remember {mutableIntStateOf(0)};val wait=codeWait(tries)
    Panel(Modifier.fillMaxWidth().padding(top=20.dp)) {
        Column(Modifier.padding(20.dp),verticalArrangement=Arrangement.spacedBy(12.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            IconBadge("shield",accent("violet"),52)
            Text(stringResource(R.string.t20_code_enter),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.t20_code_enter_help),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center)
            CodeField(code,stringResource(R.string.t20_code),wrong,wait) {code=it;wrong=false}
            Action(stringResource(R.string.setup_continue),Modifier.fillMaxWidth(),true) {if(wait<=0 && code.isNotEmpty()) {if(TahfizStore.tryCode(context,code)) onOpen() else {wrong=true;code="";tries++}}}
            TextButton(onClick=onBack) {Text(stringResource(R.string.en_duration_cancel))}
        }
    }
}


// ─────────────────────────────── 1.11: forecast, calendar, badges ───────────────────────────────

/** The page ranges of each juz and each surah, for the milestones. */
private class PageRanges(val juz: List<IntRange>,val surahs: List<IntRange>)
@Composable private fun rememberRanges(d: Mushaf.Data)=remember(d) {
    val first=IntArray(d.surahs.size) {-1}; val last=IntArray(d.surahs.size)
    d.verses.forEachIndexed {i,v->if(first[v.sura-1]<0) first[v.sura-1]=i;last[v.sura-1]=i}
    PageRanges((1..30).map {juzPagesOf(d,it).let {p->p.first()..p.last()}},d.surahs.indices.map {d.pageOf(first[it])..d.pageOf(last[it])})
}

/** A surah, a juz, half or the whole: worth a certificate. */
private val Milestone.certified get()=kind in setOf(MilestoneKind.SURAH,MilestoneKind.JUZ,MilestoneKind.HALF,MilestoneKind.KHATM)

private fun milestoneGlyph(m: Milestone)=when(m.kind) {
    MilestoneKind.FIRST_PAGE->"sparkle"; MilestoneKind.SURAH->"book"; MilestoneKind.JUZ->"mushaf"; MilestoneKind.PAGES_50->"chart"
    MilestoneKind.HALF,MilestoneKind.KHATM->"star"; MilestoneKind.STREAK_7,MilestoneKind.STREAK_30->"flame"; MilestoneKind.EXCELLENT_10->"check"
}

@Composable private fun milestoneLabel(m: Milestone,d: Mushaf.Data)=when(m.kind) {
    MilestoneKind.FIRST_PAGE->stringResource(R.string.h21_m_first)
    MilestoneKind.SURAH->stringResource(R.string.h21_m_surah,d.surahs[m.value-1].name)
    MilestoneKind.JUZ->stringResource(R.string.h21_m_juz,digits(m.value))
    MilestoneKind.PAGES_50->numberText(R.string.h21_m_pages,m.value)
    MilestoneKind.HALF->stringResource(R.string.h21_m_half)
    MilestoneKind.KHATM->stringResource(R.string.h21_m_khatm)
    MilestoneKind.STREAK_7,MilestoneKind.STREAK_30->numberText(R.string.h21_m_streak,m.value)
    MilestoneKind.EXCELLENT_10->numberText(R.string.h21_m_excellent,m.value)
}

/** The certificate as a picture, with its words beside it for whoever cannot see one. */
private fun shareCertificate(context: android.content.Context,name: String,what: String) {
    val text=Counts.digits(context,context.say(R.string.h21_cert,name,what,dayText(context,today(),"dMMMMyyyy")))
    runCatching {shareImage(context,org.najwa.app.platform.HifzCertificate.file(context,text),text)}
}
/** What the certificate says was memorised. */
@Composable private fun certified(m: Milestone,d: Mushaf.Data)=if(m.kind==MilestoneKind.KHATM) stringResource(R.string.h21_cert_khatm_23) else milestoneLabel(m,d)

/** When the current juz and the whole mushaf will be done, at the child's own pace. */
@Composable private fun ForecastCard(s: Student,d: Mushaf.Data,next: Int?,a: Tone) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val day=today()
    SectionTitle(stringResource(R.string.h21_forecast))
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            if(next==null) {Text(stringResource(R.string.h21_finish_done),color=a.ink,fontSize=15.sp,fontWeight=FontWeight.Bold);return@Column}
            val pace=s.pace(day)
            Text(numberText(R.string.h21_pace,String.format(java.util.Locale.ROOT,"%.1f",pace).removeSuffix(".0")),color=c.secondary,fontSize=12.sp)
            val juz=d.juzOf(next)
            val juzLeft=juzPagesOf(d,juz).count {s.pages[it]?.memorized!=true}
            val allLeft=Tahfiz.PAGES-s.memorized
            Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                listOf(stringResource(R.string.h21_finish_juz,digits(juz)) to s.finishBy(day,juzLeft),
                    stringResource(R.string.h21_finish_all) to s.finishBy(day,allLeft)).forEachIndexed {i,(label,date)->
                    Column(Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).background(if(i==0) a.tint else c.track).padding(12.dp),
                        verticalArrangement=Arrangement.spacedBy(4.dp)) {
                        Text(label,color=c.secondary,fontSize=12.sp)
                        Text(date?.let {Counts.digits(context,localizedUiDateIn(context,it))} ?: "—",color=if(i==0) a.ink else c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    }
                }
            }
        }
    }
}

/** Four weeks, one square a day, filled by the best recitation of the day. */
@Composable private fun CalendarCard(s: Student,a: Tone) {
    val c=LocalPalette.current
    val days=remember(s) {s.calendar(today())}
    if(days.all {it==null}) return
    SectionTitle(stringResource(R.string.h21_calendar))
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            val ends=today()
            days.chunked(7).forEachIndexed {w,week->
                Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    week.forEachIndexed {n,score->
                        val said=localizedUiDate(ends.minusDays((days.size-1-(w*7+n)).toLong()))+stringResource(R.string.list_separator_23)+(score?.let {percentText(it)} ?: "—")
                        val fill=when {score==null->c.track;score>=Tahfiz.EXCELLENT->a.ink;score>=Tahfiz.PASS->a.ink.copy(alpha=.55f);else->accent("coral").ink.copy(alpha=.6f)}
                        Box(Modifier.weight(1f).aspectRatio(1f).clip(RoundedCornerShape(8.dp)).background(fill).semantics {contentDescription=said})
                    }
                }
            }
            Text(numberText(R.string.h21_calendar_days,days.count {it!=null}),color=c.secondary,fontSize=12.sp)
        }
    }
}

/** Every badge reached, the latest first; a surah or juz badge shares its certificate. */
@Composable private fun BadgesCard(s: Student,d: Mushaf.Data,a: Tone) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val ranges=rememberRanges(d)
    val all=remember(s) {TahfizMilestones.of(s,ranges.juz,ranges.surahs).reversed()}
    SectionTitle(stringResource(R.string.h21_badges))
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(vertical=14.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            if(all.isEmpty()) {Text(stringResource(R.string.h21_badges_empty),color=c.secondary,fontSize=13.sp,modifier=Modifier.padding(horizontal=16.dp));return@Column}
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal=12.dp),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                all.forEach {m->
                    val gold=accent(if(m.certified) "amber" else "teal")
                    val label=milestoneLabel(m,d);val what=certified(m,d);val share=stringResource(R.string.h21_share_cert)
                    Column(Modifier.width(100.dp).clip(RoundedCornerShape(18.dp)).background(gold.tint)
                        .then(if(m.certified) Modifier.clickable(role=Role.Button,onClickLabel=share) {shareCertificate(context,s.name,what)} else Modifier)
                        .padding(vertical=12.dp,horizontal=6.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                        Box(Modifier.size(44.dp).background(gold.ink,CircleShape),contentAlignment=Alignment.Center) {Glyph(milestoneGlyph(m),c.bg,Modifier.size(22.dp))}
                        Text(label,color=gold.ink,fontSize=12.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
                    }
                }
            }
            if(all.any {it.certified}) Text(stringResource(R.string.h21_badges_help),color=c.secondary,fontSize=11.sp,modifier=Modifier.padding(horizontal=16.dp))
        }
    }
}

// ─────────────────────────────── 1.11: the Hifz part of the Quran tab ───────────────────────────────

/**
 * The circle in its own tab of the Quran section. Before it is turned on: what it is and one button to start. After:
 * each child with what is due today, one touch from their page.
 */
@Composable fun HifzPart(onCircle: ()->Unit,onStudent: (String)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)}
    OnResume {version++}
    val on=remember(version) {TahfizPrefs.enabled(context)}
    val a=accent("violet")
    if(!on) {
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=28) {
            Column(Modifier.padding(20.dp),verticalArrangement=Arrangement.spacedBy(16.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                    IconBadge("people",a,56)
                    Text(stringResource(R.string.h21_landing_title),Modifier.weight(1f),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold)
                }
                Text(stringResource(R.string.h21_landing_text),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
                listOf(Triple("note",R.string.h21_f_veil,R.string.h21_f_veil_help),Triple("restore",R.string.h21_f_links,R.string.h21_f_links_help),
                    Triple("star",R.string.h21_f_badges,R.string.h21_f_badges_help),Triple("calendar",R.string.h21_f_forecast,R.string.h21_f_forecast_help)).forEachIndexed {i,(g,t,h)->
                    Row(verticalAlignment=Alignment.Top,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                        IconBadge(g,accent(listOf("teal","violet","amber","blue")[i]),40)
                        Column(Modifier.weight(1f)) {
                            Text(stringResource(t),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                            Text(stringResource(h),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                        }
                    }
                }
                Action(stringResource(R.string.h21_start),Modifier.fillMaxWidth(),true) {TahfizPrefs.setEnabled(context,true);version++;onCircle()}
            }
        }
        return
    }
    val students=remember(version) {TahfizStore.students(context)}
    if(students.isEmpty()) {
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
            Column(Modifier.padding(20.dp),verticalArrangement=Arrangement.spacedBy(12.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                IconBadge("people",a,52)
                Text(stringResource(R.string.t20_entry_empty),color=c.text,fontSize=15.sp,textAlign=TextAlign.Center)
                Action(stringResource(R.string.h21_add_first),Modifier.fillMaxWidth(),true,onCircle)
            }
        }
        return
    }
    students.forEach {s->StudentCard(s) {onStudent(s.id)}}
    Action(stringResource(R.string.h21_open),Modifier.fillMaxWidth().padding(bottom=14.dp),false,onCircle)
}

// ─────────────────────────────── 1.11: ayah links ───────────────────────────────

/**
 * The teacher's test: the end of one memorized ayah is read out, the child carries on with the next. Five joins, the
 * ones the child slips on first; the answer stays veiled until the parent reveals it, then one touch marks it.
 */
@Composable fun TahfizLinksScreen(id: String,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val d=rememberMushaf()
    val s=remember(id) {TahfizStore.find(context,id)}
    var unlocked by rememberSaveable {mutableStateOf(!TahfizStore.hasCode(context))}
    // Kept when the phone is turned; asked about before they are left.
    val marks=rememberSaveable(saver=marksSaver) {mutableStateMapOf<Int,AyahMark>()}
    var leaving by remember {mutableStateOf(false)}
    if(leaving)AskDialog(stringResource(R.string.recite_leave_title_23),stringResource(R.string.recite_leave_text_23),stringResource(R.string.recite_leave_23),{leaving=false}) {marks.clear();onBack()}
    var recorded by rememberSaveable {mutableStateOf(false)}
    BackLink(s?.name ?: stringResource(R.string.t20_title)) {if(marks.isNotEmpty() && !recorded)leaving=true else onBack()}
    if(s==null || d==null) {Text(stringResource(R.string.mushaf_loading),color=c.secondary,modifier=Modifier.padding(30.dp));return}
    if(!unlocked) {CodeGate(onBack) {unlocked=true};return}
    val seed=rememberSaveable {System.nanoTime()}
    val questions=remember(d) {TahfizLinks.pick(s,{p->d.firstIndex(p) until d.firstIndex(p)+d.page(p).size},{d.verses[it].sura},random=kotlin.random.Random(seed))}
    var at by rememberSaveable {mutableIntStateOf(0)}
    var revealed by rememberSaveable {mutableStateOf(false)}
    var finished by remember {mutableStateOf<Student?>(null)}
    // Turned after it was recorded: its result is shown again, and it is not recorded twice.
    LaunchedEffect(Unit) {if(recorded && finished==null)finished=TahfizStore.find(context,id)}
    val started=remember {SystemClock.elapsedRealtime()}
    BackHandler(marks.isNotEmpty() && finished==null) {leaving=true}
    val a=accent("violet")
    PageHeading(stringResource(R.string.h21_f_links),stringResource(R.string.h21_links_help,s.name))
    if(questions.isEmpty()) {Text(stringResource(R.string.h21_links_none),color=c.secondary,modifier=Modifier.padding(20.dp));return}
    val q=questions[at.coerceIn(0,questions.lastIndex)]
    val cue=d.verses[q.cue]; val answer=d.verses[q.answer]

    // Where we are: one dot per question.
    Row(Modifier.fillMaxWidth().padding(bottom=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        Text(numberText(R.string.h21_question,at+1,questions.size),Modifier.weight(1f),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
        questions.forEachIndexed {i,x->
            val m=marks[x.answer]
            val said=m?.let {markLabel(it)}
            Box(Modifier.size(18.dp).clip(CircleShape).background(when {m==null->if(i==at) a.ink else c.track;m==AyahMark.CLEAN->accent("teal").ink;else->accent("coral").ink}).semantics {if(said!=null)contentDescription=said},contentAlignment=Alignment.Center) {
                if(m!=null)Glyph(if(m==AyahMark.CLEAN) "check" else "close",c.bg,Modifier.size(11.dp))
            }
        }
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp)) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.h21_cue)+" · "+d.surahs[cue.sura-1].name+" "+digits(cue.aya),color=a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
            val words=cue.text.trim().split(' ')
            Text((if(words.size>6) "… " else "")+words.takeLast(6).joinToString(" "),color=c.text,fontFamily=QuranFont,fontSize=24.sp,lineHeight=42.sp)
        }
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=24,selected=!revealed) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.h21_answer)+" · "+digits(answer.aya),color=c.secondary,fontSize=12.sp,fontWeight=FontWeight.Bold)
            if(revealed) Text(answer.text,color=c.text,fontFamily=QuranFont,fontSize=22.sp,lineHeight=40.sp)
            else Box(Modifier.fillMaxWidth().height(56.dp).clip(RoundedCornerShape(16.dp)).background(c.track).clickable(role=Role.Button) {revealed=true},
                contentAlignment=Alignment.Center) {Text(stringResource(R.string.h21_show_answer),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)}
        }
    }
    if(revealed) Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        AyahMark.entries.forEach {m->
            val tone=accent(when(m) {AyahMark.CLEAN->"teal";AyahMark.HESITATION->"amber";AyahMark.PROMPTED->"blue";AyahMark.MISSED->"coral"})
            Box(Modifier.weight(1f).heightIn(min=48.dp).clip(RoundedCornerShape(14.dp)).background(tone.tint).clickable(role=Role.Button) {
                marks[q.answer]=m
                if(at<questions.lastIndex) {at++;revealed=false}
                else {
                    val seconds=((SystemClock.elapsedRealtime()-started)/1000).toInt()
                    val updated=s.reciteLinks(marks.toMap(),d.pageOf(questions.first().answer),today(),seconds)
                    TahfizStore.save(context,updated)
                    finished=updated;recorded=true
                }
            }.padding(horizontal=4.dp),contentAlignment=Alignment.Center) {
                FitText(markLabel(m),color=tone.ink,size=13f,bold=true,align=TextAlign.Center)
            }
        }
    }
    Spacer(Modifier.height(24.dp))
    finished?.let {u->
        val clean=marks.values.count {it==AyahMark.CLEAN}
        val healed=marks.count {(v,m)->m==AyahMark.CLEAN && (s.slips[v] ?: 0)>0}
        val score=TahfizScore.of(marks.values)
        AlertDialog(onDismissRequest=onBack,title={Text(stringResource(R.string.h21_links_done),fontWeight=FontWeight.Bold)},text={
            Column(verticalArrangement=Arrangement.spacedBy(10.dp)) {
                GradeChip(score)
                Text(numberText(R.string.h21_links_result,clean,marks.size),fontSize=16.sp)
                if(healed>0) Text(numberText(R.string.h21_links_healed,healed),fontSize=14.sp,color=accent("teal").ink)
                Text(stringResource(R.string.t20_result_praise,u.name),fontSize=13.sp,color=c.secondary)
            }
        },confirmButton={TextButton(onClick=onBack) {Text(stringResource(R.string.mushaf_done))}})
    }
}

/** The child's record as a file, sent with any app (a message, an email, Bluetooth); opened in Najwa on the other phone. */
internal fun sendRecord(context: android.content.Context,s: Student) {
    val dir=java.io.File(context.cacheDir,"shared").apply {mkdirs()}
    val safe=s.name.filter {it.isLetterOrDigit()}.ifBlank {"hifz"}
    val file=java.io.File(dir,"najwa-hifz-$safe.json")
    file.writeText(TahfizStore.exportText(s))
    val uri=androidx.core.content.FileProvider.getUriForFile(context,"${context.packageName}.adhan.files",file)
    val send=Intent(Intent.ACTION_SEND).setType("application/json").putExtra(Intent.EXTRA_STREAM,uri)
        .putExtra(Intent.EXTRA_TEXT,context.say(R.string.c22_send_text,s.name)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    runCatching {context.startActivity(Intent.createChooser(send,null))}
}

/** The recitations recorded in sessions: listen back to how the child sounded a week or a month ago. */
@Composable private fun RecordingsCard(s: Student,d: Mushaf.Data) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)}
    val takes=remember(version) {Recitations.list(context,s.id)}
    var playing by remember {mutableStateOf<java.io.File?>(null)}
    var doomed by remember {mutableStateOf<Recitations.Take?>(null)}
    var all by rememberSaveable {mutableStateOf(false)}
    DisposableEffect(Unit) {onDispose {Recitations.stopPlaying()}}
    OnPause {Recitations.stopPlaying();playing=null}
    if(takes.isEmpty()) return
    SectionTitle(stringResource(R.string.c22_recordings))
    Panel(Modifier.fillMaxWidth().padding(bottom=8.dp)) {
        Column(Modifier.padding(vertical=4.dp)) {
            takes.take(if(all) Recitations.KEEP else 6).forEach {t->
                val on=playing==t.file
                val date=dayText(context,t.at.toLocalDate(),"dMMM")
                val play=stringResource(if(on) R.string.sound_stop_23 else R.string.sound_play_23)
                Row(Modifier.fillMaxWidth().heightIn(min=56.dp).clickable(role=Role.Button,onClickLabel=play) {
                    if(on) {Recitations.stopPlaying();playing=null}
                    else {Recitations.play(context,t.file) {playing=null};playing=Recitations.playing}
                }.padding(start=16.dp,end=6.dp,top=6.dp,bottom=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.size(36.dp).background(if(on) c.accent.light else c.selected,CircleShape),contentAlignment=Alignment.Center) {Glyph(if(on) "stop" else "play",if(on) Color.White else c.mint,Modifier.size(16.dp))}
                    Column(Modifier.weight(1f)) {
                        Text(pageTitle(d,t.page),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                        Text(date+" · "+numberText(R.string.c22_seconds,(t.file.length()/8000).toInt()),color=c.secondary,fontSize=12.sp)
                    }
                    RoundButton(stringResource(R.string.c22_recording_delete_23),{doomed=t},plain=true) {Glyph("trash",c.secondary,Modifier.size(18.dp))}
                }
            }
            if(!all && takes.size>6)TextButton({all=true},Modifier.padding(horizontal=8.dp)) {Text(stringResource(R.string.show_all_23),color=c.mint)}
        }
    }
    Text(stringResource(R.string.c22_recordings_private),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
    doomed?.let {t->AskDialog(stringResource(R.string.c22_recording_delete_23),pageTitle(d,t.page)+" · "+dayText(context,t.at.toLocalDate(),"dMMMM"),stringResource(R.string.c22_recording_delete_23),{doomed=null}) {
        if(playing==t.file) {Recitations.stopPlaying();playing=null};t.file.delete();version++}}
}

/** The teacher's circle: every child in one list, the oldest waiting review first, and the week's report for all. */
@Composable private fun TeacherCircle(students: List<Student>,onStudent: (String)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val day=today()
    val rows=remember(students,day) {TahfizCircle.today(students,day)}
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp)) {
        Column(Modifier.padding(vertical=6.dp)) {
            rows.forEachIndexed {i,row->
                val s=row.student; val a=studentAccent(s.color)
                Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onStudent(s.id)}.padding(horizontal=14.dp,vertical=10.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Avatar(s,a,36)
                    Column(Modifier.weight(1f)) {
                        Text(s.name,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                        Text(listOfNotNull(
                            if(row.due>0) numberText(R.string.c22_due_reviews,row.due) else stringResource(R.string.c22_nothing_due),
                            if(row.wantsNew) stringResource(R.string.c22_wants_new) else null,
                            numberText(R.string.c22_memorized,s.memorized)).joinToString(" · "),color=c.secondary,fontSize=12.sp)
                    }
                    if(row.overdueDays>0) Text(numberText(R.string.c22_late_days,row.overdueDays),Modifier.background(c.amber.copy(alpha=.16f),RoundedCornerShape(99.dp)).padding(horizontal=10.dp,vertical=4.dp),
                        color=c.amber,fontSize=11.sp,fontWeight=FontWeight.Bold)
                }
                if(i<rows.lastIndex) HorizontalDivider(color=c.border,modifier=Modifier.padding(horizontal=14.dp))
            }
        }
    }
    Action(stringResource(R.string.c22_circle_report),Modifier.fillMaxWidth().padding(bottom=12.dp)) {
        val text=circleReport(context,students,day)
        runCatching {context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,text),null))}
    }
}

/** The circle's week in plain text, one line per child, for the parents' group or the mosque. */
internal fun circleReport(context: android.content.Context,students: List<Student>,day: LocalDate): String {
    fun n(v: Int)=org.najwa.app.platform.Counts.digits(context,v.toString())
    val lines=TahfizCircle.week(students,day).mapIndexed {i,w->
        "${n(i+1)}. ${w.name}: "+context.say(R.string.c22_report_line,n(w.newPages),n(w.reviews),n(w.links),w.average?.let {n(it)} ?: "—",n(w.memorized),n(w.days))
    }
    return (listOf(context.say(R.string.c22_report_title),"")+lines+listOf("",context.say(R.string.c22_report_footer))).joinToString("\n")
}

/** Records the recitation while the parent listens; the take is kept with the child's sessions. */
@Composable private fun RecordButton(student: String,page: Int) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var rec by remember {mutableStateOf<Recitations.Recording?>(null)}
    var saved by remember {mutableStateOf(false)}
    // The microphone is not allowed: said beside the button, with the way to allow it.
    var denied by remember {mutableStateOf(false)}
    var started by remember {mutableLongStateOf(0L)}
    var seconds by remember {mutableIntStateOf(0)}
    LaunchedEffect(rec) {while(rec!=null) {seconds=((SystemClock.elapsedRealtime()-started)/1000).toInt();delay(500)}}
    fun stop() {rec?.let {saved=it.stop()};rec=null}
    DisposableEffect(Unit) {onDispose {rec?.stop()}}
    // A call, or the phone locked by its button, ends the recording there and then, rather than counting on over silence.
    OnPause {stop()}
    val view=androidx.compose.ui.platform.LocalView.current
    DisposableEffect(rec) {view.keepScreenOn=rec!=null;onDispose {view.keepScreenOn=false}}
    fun begin() {denied=false;rec=Recitations.start(context,student,page);started=SystemClock.elapsedRealtime();seconds=0;saved=false}
    val ask=androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) {ok->if(ok) begin() else denied=true}
    val on=rec!=null
    val label=when {on->numberText(R.string.c22_recording,"%d:%02d".format(java.util.Locale.US,seconds/60,seconds%60));saved->stringResource(R.string.c22_saved);else->stringResource(R.string.c22_record).removePrefix("● ")}
    Column {
        Row(Modifier.clip(CircleShape).background(if(on) c.amber.copy(alpha=.18f) else c.selected).clickable(role=Role.Button) {
            if(on) stop()
            else if(androidx.core.content.ContextCompat.checkSelfPermission(context,android.Manifest.permission.RECORD_AUDIO)==android.content.pm.PackageManager.PERMISSION_GRANTED) begin()
            else ask.launch(android.Manifest.permission.RECORD_AUDIO)
        }.heightIn(min=48.dp).padding(horizontal=16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Glyph(if(on) "stop" else if(saved) "check" else "mic",if(on) c.amber else c.mint,Modifier.size(17.dp))
            Text(label,color=if(on) c.amber else c.text,fontSize=13.sp,fontWeight=FontWeight.Bold)
        }
        if(denied)NoteRow(stringResource(R.string.c22_mic_denied_23),stringResource(R.string.settings_fix)) {
            runCatching {context.startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.fromParts("package",context.packageName,null)))}}
    }
}
/** What must stop when the page is left for another app or the phone is locked. */
@Composable private fun OnPause(act: ()->Unit) {
    val now by rememberUpdatedState(act)
    val owner=androidx.lifecycle.compose.LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val watch=androidx.lifecycle.LifecycleEventObserver {_,event->if(event==androidx.lifecycle.Lifecycle.Event.ON_STOP)now()}
        owner.lifecycle.addObserver(watch);onDispose {owner.lifecycle.removeObserver(watch)}
    }
}
