package org.najwa.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.FamilyStore
import org.najwa.app.platform.say
import org.najwa.app.platform.WorshipDay
import org.najwa.core.FamilyKhatma
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit

private val gold=Color(0xFFD9A441)

/** «الأجزاء ١–١٠», or the juz one by one when they are not in a row. */
@Composable private fun juzText(list: List<Int>): String = juzText(LocalContext.current,list)
private fun juzText(context: android.content.Context,list: List<Int>): String {
    val l=list.sorted();fun n(v: Int)=org.najwa.app.platform.Counts.format(context,v.toLong())
    if(l.isEmpty())return ""
    if(l.size==1)return context.say(R.string.juz,n(l[0]))
    return context.say(R.string.family_juz_range,if(l.last()-l.first()+1==l.size) n(l.first())+"–"+n(l.last()) else l.joinToString(context.say(R.string.list_separator_23)) {n(it)})
}
/** What is sent to the family: how far the khatma is and what each one has left; [link] adds the way in. */
internal fun familyMessage(context: android.content.Context,k: FamilyKhatma,link: Boolean=true): String {
    val left=k.shares.mapNotNull {s->s.juz.filter {it !in k.done}.takeIf {it.isNotEmpty()}?.let {s.name+": "+juzText(context,it)}}
    return context.say(R.string.family_share_text,k.name,org.najwa.app.platform.Counts.format(context,k.done.size.toLong()))+
        (if(left.isEmpty()) "" else "\n\n"+context.say(R.string.family_left_header_23)+"\n"+left.joinToString("\n")+"\n")+if(link) "\n"+k.link else ""
}

/** A shared khatma in a list: its name, how much is finished, and this phone's share. */
@Composable internal fun FamilyRow(k: FamilyKhatma,onClick: ()->Unit) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth().padding(bottom=10.dp)) {
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button,onClick=onClick).padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
            RingOf(k.done.size/30f,gold,48.dp,5.dp) {Text(digits(k.done.size),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)}
            Column(Modifier.weight(1f)) {
                Text(k.name,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(R.string.family_done,digits(k.done.size),digits(30)),color=c.secondary,fontSize=12.sp)
                if(k.mine!=null && !k.complete)Text(if(k.left.isEmpty()) stringResource(R.string.family_mine_done) else stringResource(R.string.family_pages_left,digits(k.left.size)),color=c.mint,fontSize=12.sp)
            }
            Glyph("chevron",c.secondary,Modifier.size(16.dp))
        }
    }
}

/** Every shared khatma, how it works, and the ways to begin or join one. */
@Composable fun FamilyListScreen(onOpen: (String)->Unit,onIncoming: (FamilyKhatma)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var list by remember {mutableStateOf(FamilyStore.all(context))}
    var create by rememberSaveable {mutableStateOf(false)}
    var invalid by remember {mutableStateOf(false)}
    BackLink(stringResource(R.string.mushaf_title),onBack)
    PageHeading(stringResource(R.string.family_title),stringResource(R.string.family_intro))
    if(list.isEmpty())Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=24,selected=true) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            listOf(R.string.family_step1,R.string.family_step2,R.string.family_step3).forEachIndexed {i,step->
                Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.size(24.dp).background(c.green,CircleShape),contentAlignment=Alignment.Center) {Text(digits(i+1),color=c.bg,fontSize=(12/androidx.compose.ui.platform.LocalDensity.current.fontScale).sp,fontWeight=FontWeight.Bold)}
                    Text(stringResource(step),Modifier.weight(1f),color=c.text,fontSize=14.sp,lineHeight=22.sp)
                }
            }
        }
    }
    list.forEach {FamilyRow(it) {onOpen(it.id)}}
    if(list.size>=FamilyStore.MOST)Text(stringResource(R.string.family_full),color=c.amber,fontSize=13.sp)
    else Action(stringResource(R.string.family_new),Modifier.fillMaxWidth(),primary=true) {create=true}
    Spacer(Modifier.height(16.dp))
    SettingsCard(stringResource(R.string.family_join),stringResource(R.string.family_join_help)) {
        // Nothing is read from the clipboard before this button is pressed.
        Action(stringResource(R.string.family_paste),Modifier.fillMaxWidth()) {
            val text=runCatching {context.getSystemService(android.content.ClipboardManager::class.java)?.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()}.getOrNull()
            val k=text?.let {FamilyKhatma.decode(it)}
            invalid=k==null
            k?.let(onIncoming)
        }
        if(invalid)Text(stringResource(R.string.family_invalid),color=c.amber,fontSize=13.sp)
    }
    Text(stringResource(R.string.family_privacy),color=c.secondary,fontSize=12.sp,lineHeight=19.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth())
    if(create)FamilyCreateDialog({create=false}) {k->FamilyStore.put(context,k);list=FamilyStore.all(context);create=false;onOpen(k.id)}
}

/** Names the khatma and its people; the thirty juz divide among them in order. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun FamilyCreateDialog(onDismiss: ()->Unit,onCreate: (FamilyKhatma)->Unit) {
    val c=LocalPalette.current
    val today=WorshipDay.today(LocalContext.current)
    var name by rememberSaveable {mutableStateOf("")}
    var people by rememberSaveable {mutableStateOf(listOf("",""))}
    var end by rememberSaveable {mutableStateOf<String?>(null)}
    var picking by remember {mutableStateOf(false)}
    val names=people.map {FamilyKhatma.plain(it,40)}
    val shares=FamilyKhatma.split(names.filter {it.isNotEmpty()})
    val ready=FamilyKhatma.plain(name,60).isNotEmpty() && names[0].isNotEmpty() && shares.size>=2
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(R.string.family_new))},text={
        Column(Modifier.verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(name,{name=it.take(60)},singleLine=true,label={Text(stringResource(R.string.family_name))},placeholder={Text(stringResource(R.string.family_name_hint))},modifier=Modifier.fillMaxWidth())
            Text(stringResource(R.string.family_people),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold,modifier=Modifier.padding(top=6.dp))
            people.forEachIndexed {i,p->
                val share=if(names[i].isEmpty()) null else shares.getOrNull(names.take(i).count {it.isNotEmpty()})
                Row(verticalAlignment=Alignment.CenterVertically) {
                    OutlinedTextField(p,{v->people=people.toMutableList().also {it[i]=v.take(40)}},singleLine=true,modifier=Modifier.weight(1f),
                        label={Text(stringResource(if(i==0)R.string.family_you else R.string.family_person))},supportingText=share?.let {{Text(juzText(it.juz))}})
                    if(i>0 && people.size>2) {
                        val label=stringResource(R.string.family_person_remove)
                        Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.Button) {people=people.filterIndexed {n,_->n!=i}}.semantics {contentDescription=label},contentAlignment=Alignment.Center) {Glyph("close",c.secondary,Modifier.size(16.dp))}
                    }
                }
            }
            if(people.size<30)TextButton(onClick={people=people+""}) {Glyph("plus",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(stringResource(R.string.family_add),color=c.mint)}
            Text(stringResource(R.string.family_split),color=c.secondary,fontSize=12.sp)
            Row(Modifier.fillMaxWidth().toggleable(end!=null,role=Role.Switch) {end=if(it) today.plusDays(29).toString() else null},verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.family_dated),Modifier.weight(1f),color=c.text,fontSize=14.sp);Switch(end!=null,null,colors=silenceSwitchColors())
            }
            end?.let {TextButton(onClick={picking=true}) {Text(stringResource(R.string.family_end)+": "+shortDay(LocalDate.parse(it),"dMMMMyyyy"),color=c.mint)}}
        }
    },confirmButton={TextButton(enabled=ready,onClick={
        FamilyKhatma(FamilyKhatma.newId(),FamilyKhatma.plain(name,60),shares,end?.let {LocalDate.parse(it)},mine=0).takeIf {it.isValid}?.let(onCreate)
    }) {Text(stringResource(R.string.action_save))}},dismissButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.action_cancel))}})
    if(picking)DayPicker(LocalDate.parse(end ?: today.toString()),today..today.plusYears(2),{picking=false}) {end=it.toString();picking=false}
}

/** One shared khatma: this phone's share and the way to read it, then everyone's. */
@Composable fun FamilyScreen(id: String,onRead: (ReaderTarget)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var khatma by remember(id) {mutableStateOf(FamilyStore.find(context,id))}
    var share by remember {mutableStateOf(false)}
    var remove by remember {mutableStateOf(false)}
    BackLink(stringResource(R.string.family_title),onBack)
    val k=khatma ?: return
    fun change(edit: (FamilyKhatma)->FamilyKhatma) {FamilyStore.change(context,id,edit);khatma=FamilyStore.find(context,id)}
    val days=k.end?.let {ChronoUnit.DAYS.between(WorshipDay.today(context),it).toInt()+1}

    Panel(Modifier.fillMaxWidth().padding(vertical=14.dp),radius=28,selected=true) {
        Row(Modifier.padding(18.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(18.dp)) {
            RingOf(k.done.size/30f,gold,86.dp,9.dp) {
                Text(digits(k.done.size),color=c.text,fontSize=22.sp,fontWeight=FontWeight.Bold)
                Text("/"+digits(30),color=c.secondary,fontSize=11.sp)
            }
            Column(Modifier.weight(1f)) {
                Text(k.name,color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(R.string.family_done,digits(k.done.size),digits(30)),color=c.secondary,fontSize=14.sp)
                if(days!=null && !k.complete)Text(if(days>0) stringResource(R.string.family_days,digits(days)) else stringResource(R.string.family_late),color=if(days>0) c.secondary else c.amber,fontSize=12.sp)
            }
        }
    }
    if(k.complete)Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.fillMaxWidth().padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Glyph("check",gold,Modifier.size(38.dp))
            Text(stringResource(R.string.family_complete),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            if(FamilyStore.all(context).size<FamilyStore.MOST)Action(stringResource(R.string.family_again),Modifier.fillMaxWidth(),primary=true) {FamilyStore.put(context,k.nextRound());onBack()}
            else Text(stringResource(R.string.family_full),color=c.amber,fontSize=13.sp)
            Text(stringResource(R.string.family_again_help),color=c.secondary,fontSize=12.sp,textAlign=TextAlign.Center)
        }
    } else MyShare(k,days,onRead) {i->change {it.copy(mine=i)}}
    Action(stringResource(R.string.family_share),Modifier.fillMaxWidth()) {share=true}
    Spacer(Modifier.height(14.dp))
    SettingsCard(stringResource(R.string.family_people),stringResource(R.string.family_tap_juz)) {
        k.shares.forEachIndexed {i,s->
            if(i>0)HorizontalDivider(color=c.border)
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                Text(s.name,color=c.text,fontSize=15.sp,fontWeight=if(k.mine==i)FontWeight.Bold else FontWeight.Medium,modifier=Modifier.weight(1f,false))
                if(k.isDone(i))Glyph("check",gold,Modifier.size(16.dp))
                Spacer(Modifier.weight(1f))
                Text(digits(s.juz.count {it in k.done})+"/"+digits(s.juz.size),color=c.secondary,fontSize=12.sp)
            }
            s.juz.chunked(5).forEach {row->Row(horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                row.forEach {j->
                    val on=j in k.done;val label=stringResource(R.string.juz,digits(j))
                    Box(Modifier.weight(1f).height(48.dp).clip(RoundedCornerShape(12.dp)).background(if(on) c.green else c.track.copy(alpha=.55f))
                        .toggleable(on,role=Role.Checkbox) {v->change {it.withJuz(j,v)}}.semantics {contentDescription=label},contentAlignment=Alignment.Center) {
                        Text(digits(j),color=if(on) c.bg else c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                    }
                }
                repeat(5-row.size) {Spacer(Modifier.weight(1f))}
            }}
        }
    }
    TextButton(onClick={remove=true},modifier=Modifier.fillMaxWidth()) {Text(stringResource(R.string.family_remove),color=MaterialTheme.colorScheme.error)}
    Text(stringResource(R.string.family_privacy),color=c.secondary,fontSize=12.sp,lineHeight=19.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth())
    if(remove)AlertDialog(onDismissRequest={remove=false},title={Text(stringResource(R.string.family_remove))},text={Text(stringResource(R.string.family_remove_ask))},
        confirmButton={TextButton(onClick={remove=false;FamilyStore.remove(context,id);onBack()}) {Text(stringResource(R.string.family_remove),color=MaterialTheme.colorScheme.error)}},
        dismissButton={TextButton(onClick={remove=false}) {Text(stringResource(R.string.action_cancel))}})
    if(share)QrDialog(k.name,k.link,familyMessage(context,k,link=false),note=stringResource(R.string.family_share_note)) {share=false}
}

@Composable private fun MyShare(k: FamilyKhatma,days: Int?,onRead: (ReaderTarget)->Unit,onWho: (Int?)->Unit) {
    val c=LocalPalette.current
    var menu by remember {mutableStateOf(false)}
    val mine=k.mine?.let {k.shares.getOrNull(it)}
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            if(mine!=null) {
                val left=k.left;val all=mine.juz.sumOf {org.najwa.core.juzPages(it).count()}
                Row(verticalAlignment=Alignment.CenterVertically) {
                    SectionTitle(stringResource(R.string.family_mine),Modifier.weight(1f))
                    Text(juzText(mine.juz),color=c.secondary,fontSize=13.sp)
                }
                ProgressLine((all-left.size)/all.coerceAtLeast(1).toFloat(),c.green)
                if(left.isEmpty())Text(stringResource(R.string.family_mine_done),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold)
                else {
                    val text=stringResource(R.string.family_pages_left,digits(left.size))
                    Text(if(days!=null && days>1) text+" · "+stringResource(R.string.family_pace,digits((left.size+days-1)/days)) else text,color=c.secondary,fontSize=12.sp)
                    Action(stringResource(R.string.family_read,digits(left.first())),Modifier.fillMaxWidth(),primary=true) {onRead(ReaderTarget(left.first(),family=k.id))}
                }
                Text(stringResource(R.string.family_apart),color=c.secondary,fontSize=12.sp)
            } else {
                SectionTitle(stringResource(R.string.family_who),Modifier)
                Text(stringResource(R.string.family_who_help),color=c.secondary,fontSize=12.sp)
            }
            Box {
                TextButton(onClick={menu=true}) {Glyph("family",c.mint,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(mine?.name ?: stringResource(R.string.family_who),color=c.mint)}
                DropdownMenu(menu,{menu=false}) {
                    k.shares.forEachIndexed {i,s->DropdownMenuItem({Text(s.name)},{menu=false;if(i!=k.mine)onWho(i)},trailingIcon=if(i==k.mine) {{Glyph("check",c.mint,Modifier.size(16.dp))}} else null)}
                    DropdownMenuItem({Text(stringResource(R.string.family_follow))},{menu=false;onWho(null)})
                }
            }
        }
    }
}

/** A shared khatma that came by link: nothing is kept before a yes. */
@Composable internal fun FamilyIncoming(k: FamilyKhatma,onDismiss: ()->Unit,onKept: (String)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val known=remember(k) {FamilyStore.find(context,k.id)}
    val full=known==null && remember(k) {FamilyStore.all(context).size>=FamilyStore.MOST}
    fun join(i: Int?) {FamilyStore.put(context,k.copy(mine=i,read=emptySet()));onKept(k.id)}
    AlertDialog(onDismissRequest=onDismiss,title={Text(k.name)},text={
        Column(Modifier.verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.family_people)+": "+digits(k.shares.size)+"\n"+stringResource(R.string.family_finished)+": "+digits(k.done.size)+"/"+digits(30),color=c.text,fontSize=14.sp)
            Text(stringResource(if(known==null)R.string.family_incoming else R.string.family_update),color=c.secondary,fontSize=13.sp)
            when {
                known!=null -> {
                    val news=(k.done-known.done).sorted()
                    Text(if(news.isEmpty()) stringResource(R.string.family_nothing_new) else stringResource(R.string.family_news,news.map {digits(it)}.joinToString(stringResource(R.string.list_separator_23))),color=c.text,fontSize=14.sp)
                    // Who reads what never changes unseen.
                    if(k.name!=known.name || k.end!=known.end || k.shares!=known.shares)NoteRow(stringResource(R.string.family_changes_23))
                }
                full -> Text(stringResource(R.string.family_full),color=c.amber,fontSize=14.sp)
                else -> {
                    Text(stringResource(R.string.family_who),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                    k.shares.forEachIndexed {i,s->Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.selected).clickable(role=Role.Button) {join(i)}.heightIn(min=48.dp).padding(horizontal=14.dp),
                        verticalAlignment=Alignment.CenterVertically) {
                        Text(s.name,Modifier.weight(1f),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Medium);Text(juzText(s.juz),color=c.secondary,fontSize=12.sp)
                    }}
                    TextButton(onClick={join(null)}) {Text(stringResource(R.string.family_follow),color=c.mint)}
                }
            }
        }
    },confirmButton={
        if(known!=null)TextButton(onClick={FamilyStore.change(context,k.id) {it.merged(k)};onKept(k.id)}) {Text(stringResource(R.string.family_update_do))}
    },dismissButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.action_cancel))}})
}
