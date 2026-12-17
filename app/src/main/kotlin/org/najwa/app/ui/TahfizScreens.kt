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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.Mushaf
import org.najwa.app.platform.QuranPageLetters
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
    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.t20_title),stringResource(R.string.t20_intro))

    // How it works, in three steps, only until the first child is added.
    if(students.isEmpty()) Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            listOf(Triple("people",R.string.t20_how1,R.string.t20_how1_help),Triple("note",R.string.t20_how2,R.string.t20_how2_help),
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

    students.forEach {s->StudentCard(s) {onStudent(s.id)}}
    Action(stringResource(R.string.t20_add),Modifier.fillMaxWidth().padding(top=4.dp),true) {adding=true}
    Spacer(Modifier.height(12.dp))
    SettingsCard(stringResource(R.string.t20_code),stringResource(R.string.t20_code_help)) {
        val has=remember(version) {TahfizStore.hasCode(context)}
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(stringResource(if(has) R.string.t20_code_on else R.string.t20_code_off),Modifier.weight(1f),color=if(has) c.mint else c.secondary,fontSize=14.sp)
            TextButton(onClick={codeDialog=true}) {Text(stringResource(if(has) R.string.t20_code_change else R.string.t20_code_set))}
            if(has) TextButton(onClick={TahfizStore.setCode(context,null);version++}) {Text(stringResource(R.string.t20_code_remove),color=c.amber)}
        }
    }
    Text(stringResource(R.string.t20_private),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=12.dp))
    if(adding) StudentEditor(null,{adding=false}) {TahfizStore.save(context,it);adding=false;version++;onStudent(it.id)}
    if(codeDialog) CodeDialog(true,{codeDialog=false}) {TahfizStore.setCode(context,it);codeDialog=false;version++}
}

@Composable private fun StudentCard(s: Student,onOpen: ()->Unit) {
    val c=LocalPalette.current
    val a=studentAccent(s.color)
    val due=s.due(today()).size
    val wantsNew=s.wantsNew(today())
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=24) {
        Column(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onOpen).padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Avatar(s,a,48)
                Column(Modifier.weight(1f)) {
                    Text(s.name,color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)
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

@Composable private fun Avatar(s: Student,a: Accent,size: Int) {
    Box(Modifier.size(size.dp).background(a.tint,CircleShape).border(1.5.dp,a.ink,CircleShape),contentAlignment=Alignment.Center) {
        Text(s.name.trim().take(1),color=a.ink,fontSize=(size*.42f).sp,fontWeight=FontWeight.Bold)
    }
}

/** The whole path as one bar: mastered, memorized, and the rest, in the order the child walks it. */
@Composable private fun PathBar(s: Student,a: Accent) {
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

@Composable fun TahfizStudentScreen(id: String,onRecite: (Int)->Unit,onRead: (Int)->Unit,onBack: ()->Unit) {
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
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
        Column(Modifier.padding(vertical=6.dp)) {
            if(next!=null && s.wantsNew(day)) TaskRow(stringResource(R.string.t20_new_page),pageTitle(d,next),a,true) {onRecite(next)}
            due.take(6).forEach {page->
                val p=s.pages.getValue(page)
                TaskRow(stringResource(R.string.t20_review),pageTitle(d,page)+" · "+rungLabel(p.rung),a,false) {onRecite(page)}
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
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
        val pages=juzPagesOf(d,juz).let {if(s.direction==TahfizDirection.FROM_NAS) it.reversed() else it}
        Column(Modifier.padding(14.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            pages.chunked(5).forEach {row->
                Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    row.forEach {page->
                        val p=s.pages[page]
                        val rung=p?.rung ?: 0
                        val fill=when {rung>=Tahfiz.MASTERED->a.ink;rung>=Tahfiz.MEMORIZED->a.ink.copy(alpha=.25f+.12f*rung);else->c.track}
                        val label=pageTitle(d,page)+" · "+rungLabel(rung)
                        Box(Modifier.weight(1f).height(52.dp).clip(RoundedCornerShape(12.dp)).background(fill)
                            .border(if(page==next) 2.dp else 0.dp,if(page==next) a.ink else Color.Transparent,RoundedCornerShape(12.dp))
                            .clickable(role=Role.Button) {onRecite(page)}.semantics {contentDescription=label},contentAlignment=Alignment.Center) {
                            Column(horizontalAlignment=Alignment.CenterHorizontally) {
                                Text(digits(page),color=if(rung>=Tahfiz.MASTERED) c.bg else c.text,fontSize=13.sp,fontWeight=FontWeight.Bold)
                                if(rung>0) Text("★".repeat(((rung+1)/2).coerceIn(1,4)),color=if(rung>=Tahfiz.MASTERED) c.bg else a.ink,fontSize=9.sp)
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
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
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
                            Text(v.text,color=c.text,fontFamily=QuranFont,fontSize=17.sp,maxLines=1,overflow=TextOverflow.Ellipsis)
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
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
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
        Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24) {
            Column(Modifier.padding(vertical=6.dp)) {
                s.sessions.takeLast(8).reversed().forEach {t->
                    Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(pageTitle(d,t.page),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)
                            Text(localizedUiDate(t.date)+" · "+stringResource(if(t.kind==SessionKind.NEW) R.string.t20_new_page else R.string.t20_review),color=c.secondary,fontSize=11.sp)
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
    Spacer(Modifier.height(20.dp))
    if(editing) StudentEditor(s,{editing=false},onDelete={TahfizStore.delete(context,s.id);editing=false;onBack()}) {TahfizStore.save(context,it);editing=false;version++}
}

@Composable private fun TaskRow(kind: String,title: String,a: Accent,new: Boolean,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onClick).padding(horizontal=16.dp,vertical=12.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        IconBadge(if(new) "plus" else "restore",a,40)
        Column(Modifier.weight(1f)) {
            Text(kind,color=a.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
            Text(title,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold,maxLines=2,overflow=TextOverflow.Ellipsis)
        }
        Box(Modifier.clip(RoundedCornerShape(12.dp)).background(a.ink).padding(horizontal=12.dp,vertical=8.dp)) {
            Text(stringResource(R.string.t20_recite),color=c.bg,fontSize=13.sp,fontWeight=FontWeight.Bold)
        }
    }
}

@Composable private fun Metric(value: String,label: String,a: Accent,modifier: Modifier) {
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
@Composable private fun pageTitle(d: Mushaf.Data,page: Int)=numberText(R.string.t20_page,page)+" · "+d.surahsOn(page).joinToString("، ") {it.name}

private fun juzPagesOf(d: Mushaf.Data,juz: Int): List<Int> {
    val first=d.pageOfJuz(juz)
    val last=if(juz==30) Mushaf.PAGES else d.pageOfJuz(juz+1)-1
    return (first..last.coerceAtLeast(first)).toList()
}

private fun weeklyReport(context: android.content.Context,s: Student,d: Mushaf.Data): String {
    val strings=context.resources
    val day=today()
    val week=s.sessions.filter {!it.date.isBefore(day.minusDays(6))}
    val average=if(week.isEmpty()) 0 else week.sumOf {it.score}/week.size
    val lines=buildList {
        add(strings.getString(R.string.t20_report_title,s.name))
        add(strings.getString(R.string.t20_report_line1,s.memorized,s.mastered))
        add(strings.getString(R.string.t20_report_line2,week.size,week.count {it.kind==SessionKind.NEW && it.score>=Tahfiz.PASS},average))
        s.nextNew()?.let {add(strings.getString(R.string.t20_report_next,it,d.surahsOn(it).joinToString("، ") {x->x.name}))}
        s.slips.entries.sortedByDescending {it.value}.take(3).mapNotNull {d.verses.getOrNull(it.key)}.takeIf {it.isNotEmpty()}?.let {list->
            add(strings.getString(R.string.t20_report_slips,list.joinToString("، ") {"${d.surahs[it.sura-1].name} ${it.aya}"}))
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
    var color by rememberSaveable {mutableIntStateOf(s?.color ?: 0)}
    var direction by rememberSaveable {mutableStateOf(s?.direction ?: TahfizDirection.FROM_NAS)}
    var perWeek by rememberSaveable {mutableIntStateOf(s?.newPerWeek ?: 3)}
    var promise by rememberSaveable {mutableStateOf(s?.promise ?: "")}
    var promiseAt by rememberSaveable {mutableStateOf((s?.promiseAt?.takeIf {it>0} ?: 23).toString())}
    var confirmDelete by remember {mutableStateOf(false)}
    val valid=name.isNotBlank() && name.trim().length<=40
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(if(s==null) R.string.t20_add else R.string.t20_edit))},text={
        Column(Modifier.verticalScrollable(),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            OutlinedTextField(name,{name=it.take(40)},label={Text(stringResource(R.string.t20_name))},singleLine=true,modifier=Modifier.fillMaxWidth())
            Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                (0..5).forEach {i->
                    val a=studentAccent(i)
                    Box(Modifier.size(32.dp).clip(CircleShape).background(a.ink).border(if(i==color) 3.dp else 0.dp,c.text,CircleShape)
                        .clickable(role=Role.RadioButton) {color=i}.semantics {selected=i==color})
                }
            }
            Text(stringResource(R.string.t20_direction),color=c.secondary,fontSize=13.sp)
            Choice(direction,TahfizDirection.entries.toList(),{context.getString(if(it==TahfizDirection.FROM_NAS) R.string.t20_dir_nas else R.string.t20_dir_fatihah)}) {direction=it}
            Text(numberText(R.string.t20_per_week,perWeek),color=c.secondary,fontSize=13.sp)
            Slider(perWeek.toFloat(),{perWeek=it.toInt().coerceIn(1,7)},valueRange=1f..7f,steps=5)
            OutlinedTextField(promise,{promise=it.take(80)},label={Text(stringResource(R.string.t20_promise_what))},singleLine=true,modifier=Modifier.fillMaxWidth())
            OutlinedTextField(promiseAt,{promiseAt=it.filter(Char::isDigit).take(3)},label={Text(stringResource(R.string.t20_promise_at))},singleLine=true,
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Number),modifier=Modifier.fillMaxWidth())
            if(onDelete!=null) TextButton(onClick={confirmDelete=true}) {Text(stringResource(R.string.t20_delete),color=c.amber)}
        }
    },confirmButton={TextButton(enabled=valid,onClick={
        val at=(promiseAt.toIntOrNull() ?: 0).coerceIn(0,Tahfiz.PAGES)
        onSave((s ?: Student(java.util.UUID.randomUUID().toString(),name.trim(),started=today())).copy(name=name.trim(),color=color,direction=direction,
            newPerWeek=perWeek,promise=promise.trim(),promiseAt=if(promise.isBlank()) 0 else at))
    }) {Text(stringResource(R.string.en_duration_save))}},dismissButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.en_duration_cancel))}})
    if(confirmDelete) AlertDialog(onDismissRequest={confirmDelete=false},title={Text(stringResource(R.string.t20_delete))},
        text={Text(stringResource(R.string.t20_delete_help,name))},
        confirmButton={TextButton(onClick={confirmDelete=false;onDelete?.invoke()}) {Text(stringResource(R.string.t20_delete),color=c.amber)}},
        dismissButton={TextButton(onClick={confirmDelete=false}) {Text(stringResource(R.string.en_duration_cancel))}})
}

@Composable private fun Modifier.verticalScrollable()=this.then(Modifier.verticalScroll(rememberScrollState()))

/** Four to six digits; when [setting], typed twice. */
@Composable private fun CodeDialog(setting: Boolean,onDismiss: ()->Unit,onDone: (String)->Unit) {
    var first by remember {mutableStateOf("")}
    var second by remember {mutableStateOf("")}
    val ok=first.length in 4..6 && (!setting || first==second)
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(if(setting) R.string.t20_code_set else R.string.t20_code_enter))},text={
        Column(verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Text(stringResource(if(setting) R.string.t20_code_set_help else R.string.t20_code_enter_help),fontSize=13.sp)
            OutlinedTextField(first,{first=it.filter(Char::isDigit).take(6)},singleLine=true,visualTransformation=PasswordVisualTransformation(),
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.NumberPassword),label={Text(stringResource(R.string.t20_code))})
            if(setting) OutlinedTextField(second,{second=it.filter(Char::isDigit).take(6)},singleLine=true,visualTransformation=PasswordVisualTransformation(),
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.NumberPassword),label={Text(stringResource(R.string.t20_code_again))})
        }
    },confirmButton={TextButton(enabled=ok,onClick={onDone(first)}) {Text(stringResource(R.string.setup_continue))}},
        dismissButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.en_duration_cancel))}})
}

// ─────────────────────────────── The veiled recitation ───────────────────────────────

/**
 * The child recites while the parent holds the phone: every ayah is veiled except its first word (the key the
 * parent may give). The parent marks only what went wrong; the ayat the child stumbled on before are flagged and
 * come first. At the end: the grade, the next review, and the page's place on the ladder.
 */
@Composable fun TahfizSessionScreen(id: String,page: Int,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val d=rememberMushaf()
    val s=remember(id) {TahfizStore.find(context,id)}
    var unlocked by rememberSaveable {mutableStateOf(!TahfizStore.hasCode(context))}
    var wrongCode by remember {mutableStateOf(false)}
    val marks=remember {mutableStateMapOf<Int,AyahMark>()}
    val shown=remember {mutableStateMapOf<Int,Boolean>()}
    var revealAll by rememberSaveable {mutableStateOf(false)}
    var finished by remember {mutableStateOf<Student?>(null)}
    val started=remember {SystemClock.elapsedRealtime()}
    var seconds by remember {mutableIntStateOf(0)}
    LaunchedEffect(Unit) {while(true) {delay(1000);seconds=((SystemClock.elapsedRealtime()-started)/1000).toInt()}}
    BackHandler(marks.isNotEmpty() && finished==null) {onBack()}
    BackLink(s?.name ?: stringResource(R.string.t20_title),onBack)
    if(s==null || d==null) {Text(stringResource(R.string.mushaf_loading),color=c.secondary,modifier=Modifier.padding(30.dp));return}
    if(!unlocked) {
        CodeGate(wrongCode,onBack) {code->if(TahfizStore.checkCode(context,code)) unlocked=true else wrongCode=true}
        return
    }
    val a=studentAccent(s.color)
    val first=d.firstIndex(page)
    val verses=d.page(page)
    val weak=s.weakest(verses.indices.map {first+it},3).toSet()
    val progress=s.pages[page]

    Panel(Modifier.fillMaxWidth().padding(top=8.dp,bottom=12.dp),radius=24) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(pageTitle(d,page),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
            Text(numberText(R.string.t20_session_meta,d.juzOf(page),seconds/60,seconds%60)+" · "+rungLabel(progress?.rung ?: 0),color=c.secondary,fontSize=12.sp)
            Text(stringResource(R.string.t20_session_help),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            Row(verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.t20_reveal_all),Modifier.weight(1f),color=c.text,fontSize=14.sp)
                Switch(revealAll,{revealAll=it},colors=silenceSwitchColors())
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
                    else Row(Modifier.weight(1f).clickable(role=Role.Button) {shown[index]=true}.semantics {contentDescription=context.getString(R.string.t20_reveal)},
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
                        Box(Modifier.weight(1f).heightIn(min=40.dp).clip(RoundedCornerShape(12.dp)).background(if(on) tone.ink else tone.tint)
                            .clickable(role=Role.RadioButton) {if(m==AyahMark.CLEAN) marks.remove(index) else marks[index]=m}.semantics {selected=on}
                            .padding(horizontal=4.dp),contentAlignment=Alignment.Center) {
                            Text(markLabel(m),color=if(on) c.bg else tone.ink,fontSize=12.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)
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
    val save={
        val updated=s.recite(page,all,today(),seconds)
        TahfizStore.save(context,updated)
        finished=updated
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
            }
        },confirmButton={TextButton(onClick=onBack) {Text(stringResource(R.string.mushaf_done))}})
    }
}

@Composable private fun markLabel(m: AyahMark)=stringResource(when(m) {
    AyahMark.CLEAN->R.string.t20_mark_clean
    AyahMark.HESITATION->R.string.t20_mark_hesitation
    AyahMark.PROMPTED->R.string.t20_mark_prompted
    AyahMark.MISSED->R.string.t20_mark_missed
})

@Composable private fun CodeGate(wrong: Boolean,onBack: ()->Unit,onCode: (String)->Unit) {
    val c=LocalPalette.current
    var code by remember {mutableStateOf("")}
    Panel(Modifier.fillMaxWidth().padding(top=20.dp),radius=24) {
        Column(Modifier.padding(20.dp),verticalArrangement=Arrangement.spacedBy(12.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            IconBadge("shield",accent("violet"),52)
            Text(stringResource(R.string.t20_code_enter),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.t20_code_enter_help),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center)
            OutlinedTextField(code,{code=it.filter(Char::isDigit).take(6)},singleLine=true,visualTransformation=PasswordVisualTransformation(),
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.NumberPassword),isError=wrong,
                supportingText=if(wrong) {{Text(stringResource(R.string.t20_code_wrong))}} else null)
            Action(stringResource(R.string.setup_continue),Modifier.fillMaxWidth(),true) {onCode(code)}
            TextButton(onClick=onBack) {Text(stringResource(R.string.en_duration_cancel))}
        }
    }
}
