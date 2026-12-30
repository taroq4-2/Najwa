package org.najwa.app.ui

import android.content.Context
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.Instant
import java.util.UUID
import kotlin.math.min

// The studio of the lock screen: Najwa's designs and the person's own. What is drawn here is drawn by the same hand in the widget and
// in the lock screen's notification.

enum class StudioShape(val title: Int) {WIDE(R.string.studio_shape_wide_23),ROUND(R.string.studio_shape_round_23),LINE(R.string.studio_shape_line_23)}

// ── The pictures behind a design

private enum class Paper(val title: Int,val sky: List<Color>,val light: Boolean=false) {
    NIGHT(R.string.lock_round_paper_0_23,listOf(Color(0xFF07171D),Color(0xFF0B2A2C),Color(0xFF114A40))),
    DAWN(R.string.lock_round_paper_1_23,listOf(Color(0xFF0B2A2C),Color(0xFF114A40),Color(0xFF7D6A57),Color(0xFFD9A05F))),
    JADE(R.string.lock_round_paper_2_23,listOf(Color(0xFF22715C),Color(0xFF114A40),Color(0xFF07171D))),
    LIGHT(R.string.lock_round_paper_3_23,listOf(Color(0xFFFBFAF4),Color(0xFFF6F4EC),Color(0xFFE5ECDF)),true);
    val ink get()=if(light) Color(0xFF193C30) else Color.White
}
private fun Modifier.paper(p: Paper): Modifier=clipToBounds().background(Brush.verticalGradient(p.sky)).drawBehind {
    // Najwa's quiet orbits, wide bands round one corner.
    val x=if(layoutDirection==LayoutDirection.Rtl) 0f else size.width;val color=if(p.light) Color(0xFF2E7D65) else Color(0xFF7FD6B8)
    listOf(.95f,.72f,.48f).forEach {r->drawCircle(color.copy(alpha=.045f),size.width*r,Offset(x,0f));drawCircle(color.copy(alpha=.20f),size.width*r,Offset(x,0f),style=Stroke(1.dp.toPx()))}
}

// ── A design on the page

/** One shape of a design, fitted to its place. [lit]: the place an open row speaks of. */
@Composable private fun Shape(shape: StudioShape,design: LockDesign,data: LockData,ink: Color,modifier: Modifier,lit: Int?=null) {
    val context=LocalContext.current;val second=LocalSecond.current
    Canvas(modifier) {
        // The same second as the timer of the page: read here, so that only the drawing is made again.
        data.live=second?.value?.takeIf {data.now.epochSecond/60==it.epochSecond/60}
        val w=when(shape) {StudioShape.WIDE->LockArt.WIDE;StudioShape.ROUND->LockArt.TALL;StudioShape.LINE->250f};val h=if(shape==StudioShape.LINE) 24f else LockArt.TALL
        val k=min(size.width/w,size.height/h);val hand=LockInk(ink.toArgb())
        drawIntoCanvas {
            val c=it.nativeCanvas;c.save();c.translate((size.width-w*k)/2,(size.height-h*k)/2);c.scale(k,k)
            when(shape) {
                StudioShape.WIDE->LockArt.wide(context,c,design,data,0f,0f,w,h,hand,lit)
                StudioShape.ROUND->LockArt.round(context,c,design,data,0f,0f,h,hand)
                StudioShape.LINE->LockArt.line(context,c,design,data,0f,0f,w,h,15f,hand)
            }
            c.restore()
        }
    }
}
/** The three places of a design on a phone's lock screen. While editing, each is a touch away and the one in hand is framed. */
@Composable private fun Phone(design: LockDesign,data: LockData,paper: Paper,modifier: Modifier=Modifier,editing: StudioShape?=null,lit: Int?=null,pick: ((StudioShape)->Unit)?=null) {
    val context=LocalContext.current;val ink=paper.ink;val c=LocalPalette.current
    val said=stringResource(R.string.studio_preview_23,design.title(context))+". "+data.spoken(design,true)
    val clock=remember(data.now) {android.text.format.DateFormat.getTimeFormat(context).apply {timeZone=java.util.TimeZone.getTimeZone(data.zone)}.format(java.util.Date.from(data.now)).filter {it.isDigit() || it==':' || it=='٫'}.let {org.najwa.app.platform.Counts.digits(context,it)}}
    @Composable fun Modifier.frame(s: StudioShape,r: Int): Modifier = if(editing==null) this else {
        val name=stringResource(s.title)
        clip(RoundedCornerShape(r.dp)).border(if(editing==s) 2.dp else 1.dp,ink.copy(alpha=if(editing==s) .95f else .24f),RoundedCornerShape(r.dp))
            .selectable(editing==s,role=Role.Tab) {pick?.invoke(s)}.semantics {contentDescription=name}.padding(8.dp)
    }
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(30.dp)).border(1.dp,if(paper.light) c.border else Color.White.copy(alpha=.16f),RoundedCornerShape(30.dp)).paper(paper)
        .then(if(editing==null) Modifier.clearAndSetSemantics {contentDescription=said} else Modifier).padding(horizontal=12.dp,vertical=if(editing==null) 22.dp else 12.dp),
        horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(if(editing==null) 6.dp else 4.dp)) {
        Shape(StudioShape.LINE,design,data,ink,Modifier.frame(StudioShape.LINE,14).widthIn(max=290.dp).fillMaxWidth().height(28.dp))
        Text(clock,Modifier.clearAndSetSemantics {},color=ink.copy(alpha=.94f),fontSize=with(LocalDensity.current) {(if(editing==null) 66.dp else 46.dp).toSp()},fontWeight=FontWeight.SemiBold,maxLines=1,lineHeight=with(LocalDensity.current) {(if(editing==null) 72.dp else 50.dp).toSp()})
        Row(Modifier.widthIn(max=330.dp).fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(10.dp),verticalAlignment=Alignment.CenterVertically) {
            Shape(StudioShape.WIDE,design,data,ink,Modifier.weight(172f).frame(StudioShape.WIDE,20).aspectRatio(172f/76f),lit)
            Shape(StudioShape.ROUND,design,data,ink,Modifier.weight(80f).frame(StudioShape.ROUND,50).aspectRatio(1f))
        }
    }
}
@Composable private fun Papers(paper: Paper,onPick: (Paper)->Unit) {
    val c=LocalPalette.current;val name=stringResource(R.string.studio_wallpaper_23)
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.Center) {
        Paper.entries.forEach {p->
            val said=name+": "+stringResource(p.title)
            Box(Modifier.size(48.dp).clip(CircleShape).selectable(p==paper,role=Role.RadioButton) {onPick(p)}.semantics {contentDescription=said},contentAlignment=Alignment.Center) {
                Box(Modifier.size(36.dp).border(2.dp,if(p==paper) c.mint else Color.Transparent,CircleShape),contentAlignment=Alignment.Center) {Box(Modifier.size(26.dp).clip(CircleShape).background(Brush.verticalGradient(p.sky)).border(1.dp,c.border,CircleShape))}
            }
        }
    }
}
@Composable private fun Head(text: String)=Text(text,Modifier.padding(top=26.dp,bottom=10.dp).semantics {heading()},color=LocalPalette.current.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
@Composable private fun Small(text: String,modifier: Modifier=Modifier)=Text(text,modifier,color=LocalPalette.current.secondary,fontSize=13.sp,lineHeight=20.sp)

private fun paperStore(context: Context)=context.getSharedPreferences("studio",Context.MODE_PRIVATE)
private val LockMoment.title get()=when(this) {LockMoment.PRAYER->R.string.studio_moment_prayer_23;LockMoment.ADHKAR->R.string.studio_moment_adhkar_23;LockMoment.FRIDAY->R.string.studio_moment_friday_23;LockMoment.NIGHT->R.string.studio_moment_night_23}
private val LockMoment.help get()=when(this) {LockMoment.PRAYER->R.string.studio_moment_prayer_help_23;LockMoment.ADHKAR->R.string.studio_moment_adhkar_help_23;LockMoment.FRIDAY->R.string.studio_moment_friday_help_23;LockMoment.NIGHT->R.string.studio_moment_night_help_23}

/** The phone as it will be when that moment comes next. */
@Composable private fun rememberData(design: LockDesign,prefs: Preferences,now: Instant,moment: LockMoment?=null): LockData {
    val context=LocalContext.current;val minute=now.epochSecond/60
    return remember(design,prefs,minute,moment) {
        val at=moment?.let {LockDay.sample(it,design.moments,now,if(design.turns) prefs.copy(showIqamaCountdown=true) else prefs)} ?: now
        LockData.of(context,design,at,prefs)
    }
}

@OptIn(ExperimentalLayoutApi::class,ExperimentalFoundationApi::class)
@Composable fun StudioScreen(prefs: Preferences,now: Instant,/** A design that came by a link. */ sent: String?,onSeen: ()->Unit,/** A dhikr to make a design of. */ dhikr: String?,
                             onPrefs: (Preferences)->Unit,onAlerts: ()->Unit,onLog: ()->Unit,onWidgets: ()->Unit,onBoards: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var mine by remember {mutableStateOf(prefs.lockDesigns)}
    var focus by rememberSaveable {mutableStateOf(mine.firstOrNull()?.id ?: "next")}
    var editing by rememberSaveable {mutableStateOf<String?>(null)}
    var paper by remember {mutableStateOf(Paper.entries.getOrElse(paperStore(context).getInt("paper",0)) {Paper.NIGHT})}
    var naming by remember {mutableStateOf<Pair<LockDesign,Boolean>?>(null)}
    var gone by remember {mutableStateOf<Pair<Int,LockDesign>?>(null)}
    var sharing by remember {mutableStateOf<LockDesign?>(null)};var arranging by remember {mutableStateOf(false)};var pasting by remember {mutableStateOf(false)}
    var arrived by remember {mutableStateOf<LockDesign?>(null)};var bad by remember {mutableStateOf(false)}
    var seen by remember(focus) {mutableStateOf<LockMoment?>(null)}
    // Written soon after a change, and again if the settings were busy with another one.
    val latest by rememberUpdatedState(prefs);val keep by rememberUpdatedState(onPrefs)
    LaunchedEffect(mine) {delay(200);repeat(6) {if(latest.lockDesigns!=mine) {keep(latest.copy(lockDesigns=mine));delay(500)}};LockWidget.update(context)}
    DisposableEffect(Unit) {onDispose {if(latest.lockDesigns!=mine)keep(latest.copy(lockDesigns=mine))}}
    LaunchedEffect(sent) {if(sent!=null) {val d=LockDesign.decode(sent);if(d==null) bad=true else {arrived=d;editing=null};onSeen()}}
    LaunchedEffect(dhikr) {if(dhikr!=null) {
        // The words of one dhikr, alone and large.
        val d=LockDesign(rect=LockRect.WORDS,slots=listOf(LockSlot.TEXT,LockSlot.NONE,LockSlot.NONE,LockSlot.NONE),font=LockFont.NASKH,align=LockAlign.CENTER,round=LockRound.MARK,roundSlots=listOf(LockSlot.NONE,LockSlot.NONE),
            inline=listOf(LockSlot.PRAYER,LockSlot.ADHAN),mark=false,bar=false,text=dhikr)
        if(mine.size<LockDesign.MAX_DESIGNS)naming=d to false;onSeen()
    }}
    val full=mine.size>=LockDesign.MAX_DESIGNS
    val shown=(mine+LockDesign.ready).firstOrNull {it.id==focus} ?: LockDesign.ready.first()
    fun ask(d: LockDesign) {naming=d.copy(name=freeName(context,if(d.isReady) d.title(context) else context.say(R.string.studio_unnamed_23),mine)) to false}
    fun duplicate(d: LockDesign) {if(full)return;val copy=d.copy(id=UUID.randomUUID().toString(),name=freeName(context,d.title(context),mine));mine=mine.toMutableList().apply {add(mine.indexOfFirst {it.id==d.id}+1,copy)};focus=copy.id}
    fun delete(d: LockDesign) {val i=mine.indexOfFirst {it.id==d.id};if(i<0)return;gone=i to d;mine=mine-d;if(focus==d.id)focus=mine.getOrNull(i.coerceAtMost(mine.size-1))?.id ?: "next"}
    @Composable fun ColumnScope.actions(d: LockDesign,done: ()->Unit) {
        @Composable fun item(text: Int,glyph: String,on: Boolean=true,act: ()->Unit)=DropdownMenuItem({Text(stringResource(text))},{done();act()},enabled=on,leadingIcon={Glyph(glyph,c.secondary,Modifier.size(18.dp))})
        if(d.isReady)item(R.string.studio_use_23,"sparkle",!full) {ask(d)} else {
            item(R.string.studio_edit_23,"sliders") {focus=d.id;editing=d.id};item(R.string.studio_share_23,"share") {sharing=d};item(R.string.studio_duplicate_23,"copy",!full) {duplicate(d)}
            item(R.string.studio_rename_23,"pencil") {naming=d to true};if(mine.size>1)item(R.string.studio_arrange_23,"sort") {arranging=true}
            item(R.string.studio_delete_23,"trash") {delete(d)}
        }
    }

    BackLink(stringResource(R.string.setup_back),onBack)
    Row(Modifier.fillMaxWidth().padding(top=8.dp,bottom=14.dp),verticalAlignment=Alignment.CenterVertically) {
        Text(stringResource(R.string.studio_title),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=27.sp,fontWeight=FontWeight.Bold,lineHeight=36.sp)
        if(mine.size>1)RoundButton(stringResource(R.string.studio_arrange_23),{arranging=true},plain=true) {Glyph("sort",c.mint)}
    }
    FormGroup {LinkRow(stringResource(R.string.canvas_title_23),help=stringResource(R.string.canvas_open_line_23),glyph="pencil",onClick=onBoards)}
    if(bad)NoteRow(stringResource(R.string.studio_link_bad_23),stringResource(R.string.studio_paste_title_23)) {bad=false;pasting=true}
    gone?.let {(i,d)->
        LaunchedEffect(d.id) {delay(9000);gone=null}
        NoteRow(stringResource(R.string.studio_deleted_23,d.title(context)),stringResource(R.string.undo),good=true) {if(mine.size<LockDesign.MAX_DESIGNS)mine=mine.toMutableList().apply {add(i.coerceAtMost(size),d)};focus=d.id;gone=null}
    }
    // The design in focus on a phone, and what can be done with it.
    val data=rememberData(shown,prefs,now,seen);val worn=remember(data) {data.worn(shown)}
    Phone(worn,data,paper);Papers(paper) {paper=it;paperStore(context).edit().putInt("paper",it.ordinal).apply()}
    if(shown.moments.isNotEmpty())Segments(listOf<LockMoment?>(null)+LockMoment.entries.filter {it in shown.moments && !(it==LockMoment.FRIDAY && prefs.hideDetails)},seen,{stringResource(it?.title ?: R.string.studio_moment_now_23)}) {seen=it}
    Row(Modifier.fillMaxWidth().padding(vertical=8.dp),verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(shown.title(context),Modifier.semantics {heading()},color=c.text,fontSize=21.sp,fontWeight=FontWeight.Bold)
            Small(shown.help(context) ?: listOf(rectTitle(shown.rect),roundTitle(shown.round)).map {stringResource(it)}.joinToString(" · "))
        }
        if(!shown.isReady) {
            var menu by remember {mutableStateOf(false)}
            Box {RoundButton(stringResource(R.string.studio_more_23),{menu=true},plain=true) {Glyph("more",c.mint)};DropdownMenu(menu,{menu=false}) {actions(shown) {menu=false}}}
        }
    }
    MainButton(stringResource(if(shown.isReady) R.string.studio_use_23 else R.string.studio_edit_23),if(shown.isReady) "sparkle" else "sliders",!(shown.isReady && full)) {if(shown.isReady) ask(shown) else editing=shown.id}
    if(full)NoteRow(stringResource(R.string.studio_full_23,Counts.format(context,LockDesign.MAX_DESIGNS.toLong())))
    if(prefs.hideDetails)NoteRow(stringResource(R.string.studio_hidden_23),stringResource(R.string.studio_hidden_open_23),glyph="lock",onAction=onAlerts)
    PlaceIt(shown,prefs,onAlerts)

    @Composable fun grid(all: List<LockDesign>,new: Boolean) {
        val columns=if(LocalDensity.current.fontScale>1.5f) 1 else 2
        val cells: List<LockDesign?> = all+(if(new && !full) listOf(null) else emptyList())
        Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {cells.chunked(columns).forEach {row->Part(true) {
            Row(horizontalArrangement=Arrangement.spacedBy(12.dp),modifier=Modifier.height(IntrinsicSize.Min)) {
                row.forEach {d->
                    if(d==null)Column(Modifier.weight(1f).fillMaxHeight().heightIn(min=128.dp).clip(RoundedCornerShape(22.dp)).border(1.5.dp,c.border,RoundedCornerShape(22.dp)).clickable(role=Role.Button) {ask(LockDesign())}.padding(12.dp),
                        horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) {Glyph("plus",c.mint,Modifier.size(28.dp));Text(stringResource(R.string.studio_new_23),Modifier.padding(top=8.dp),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.SemiBold,textAlign=TextAlign.Center)}
                    else Box(Modifier.weight(1f)) {
                        var menu by remember {mutableStateOf(false)};val one=rememberData(d,prefs,now);val on=d.id==shown.id;val more=stringResource(R.string.studio_more_23)
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(if(on) c.selected else c.surface).border(if(on) 2.dp else 1.dp,if(on) c.mint else c.border,RoundedCornerShape(22.dp))
                            .combinedClickable(role=Role.Button,onLongClickLabel=more,onLongClick={menu=true}) {focus=d.id}.semantics {selected=on}.padding(8.dp)) {
                            Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).paper(Paper.NIGHT).padding(horizontal=9.dp,vertical=12.dp).clearAndSetSemantics {}) {Shape(StudioShape.WIDE,remember(one) {one.worn(d)},one,Color.White,Modifier.fillMaxWidth().aspectRatio(172f/76f))}
                            Text(d.title(context),Modifier.padding(start=6.dp,end=6.dp,top=8.dp,bottom=4.dp),color=c.text,fontSize=14.sp,lineHeight=19.sp,fontWeight=FontWeight.SemiBold)
                        }
                        DropdownMenu(menu,{menu=false}) {actions(d) {menu=false}}
                    }
                }
                if(row.size<columns)Spacer(Modifier.weight(1f))
            }
        }}}
    }
    Head(stringResource(R.string.studio_mine_23))
    if(mine.isEmpty())SettingsCard(stringResource(R.string.studio_new_23),stringResource(R.string.studio_empty_23)) {MainButton(stringResource(R.string.studio_new_23),"plus") {ask(LockDesign())}} else grid(mine,true)
    Head(stringResource(R.string.studio_ready_23));Small(stringResource(R.string.studio_ready_help_23),Modifier.padding(bottom=10.dp));grid(LockDesign.ready,false)
    Head(stringResource(R.string.studio_paste_title_23))
    FormGroup {LinkRow(stringResource(R.string.studio_paste_open_23),help=stringResource(R.string.studio_paste_help_23),glyph="copy") {pasting=true};RowLine();LinkRow(stringResource(R.string.studio_widgets_23),glyph="widget",onClick=onWidgets)}

    // ── Over the page

    editing?.let {id->mine.firstOrNull {it.id==id}?.let {d->
        LockEditor(d,prefs,now,paper,{paper=it;paperStore(context).edit().putInt("paper",it.ordinal).apply()},{n->mine=mine.map {if(it.id==n.id) n.sanitized() else it}},{naming=d to true},{sharing=mine.first {it.id==id}},onLog) {editing=null}
    }}
    naming?.let {(d,renames)->
        var name by remember {mutableStateOf(d.name)}
        AlertDialog(onDismissRequest={naming=null},containerColor=c.surface,title={Text(stringResource(if(renames) R.string.studio_rename_23 else R.string.studio_name_title_23),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)},text={
            Column {OutlinedTextField(name,{name=it.take(LockDesign.MAX_NAME)},Modifier.fillMaxWidth(),label={Text(stringResource(R.string.studio_name_hint_23))},singleLine=true);Small(stringResource(R.string.studio_name_help_23),Modifier.padding(top=8.dp))}
        },confirmButton={TextButton({
            val given=name.trim()
            if(renames) {if(given.isNotEmpty())mine=mine.map {if(it.id==d.id) it.copy(name=given).sanitized() else it}}
            else if(!full) {val copy=d.copy(id=UUID.randomUUID().toString(),name=given.ifEmpty {freeName(context,context.say(R.string.studio_unnamed_23),mine)}).sanitized();mine=mine+copy;focus=copy.id;editing=copy.id}
            naming=null
        }) {Text(stringResource(if(renames) R.string.action_save else R.string.studio_make_23),color=c.mint,fontWeight=FontWeight.Bold)}},dismissButton={TextButton({naming=null}) {Text(stringResource(R.string.action_cancel),color=c.secondary)}})
    }
    if(arranging)OverPage(stringResource(R.string.studio_arrange_23),{arranging=false}) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp)) {
            Small(stringResource(R.string.studio_arrange_help_23),Modifier.padding(vertical=10.dp))
            mine.forEachIndexed {i,d->Row(Modifier.fillMaxWidth().heightIn(min=60.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(d.title(context),Modifier.weight(1f),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Medium)
                val up=stringResource(R.string.q19_move_up,d.title(context));val down=stringResource(R.string.q19_move_down,d.title(context))
                fun move(to: Int) {mine=mine.toMutableList().apply {add(to,removeAt(i))}}
                if(i>0)RoundButton(up,{move(i-1)},plain=true) {Glyph("up",c.mint)} else Spacer(Modifier.size(48.dp))
                if(i<mine.size-1)RoundButton(down,{move(i+1)},plain=true) {Glyph("down",c.mint)} else Spacer(Modifier.size(48.dp))
            }}
            Spacer(Modifier.height(overBottom()))
        }
    }
    sharing?.let {ShareDesign(it) {sharing=null}}
    if(pasting) {
        var text by remember {mutableStateOf("")};var wrong by remember {mutableStateOf(false)}
        AlertDialog(onDismissRequest={pasting=false},containerColor=c.surface,title={Text(stringResource(R.string.studio_paste_title_23),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)},text={Column {
            Small(stringResource(R.string.studio_paste_help_23));OutlinedTextField(text,{text=it.take(4000);wrong=false},Modifier.fillMaxWidth().padding(top=10.dp),minLines=3,maxLines=6)
            if(wrong)NoteRow(stringResource(R.string.studio_link_bad_23))
        }},confirmButton={TextButton({LockDesign.decode(text)?.let {arrived=it;pasting=false} ?: run {wrong=true}},enabled=text.isNotBlank()) {Text(stringResource(R.string.studio_paste_show_23),color=c.mint,fontWeight=FontWeight.Bold)}},
            dismissButton={TextButton({pasting=false}) {Text(stringResource(R.string.action_cancel),color=c.secondary)}})
    }
    arrived?.let {d->OverPage(stringResource(R.string.studio_incoming_23),{arrived=null}) {
        val one=rememberData(d,prefs,now)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Small(stringResource(R.string.studio_incoming_help_23),Modifier.padding(top=8.dp));Phone(remember(one) {one.worn(d)},one,paper)
            Text(d.title(context),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold)
            if(d.text.isNotEmpty())Panel {Column(Modifier.padding(16.dp)) {Small(stringResource(R.string.studio_incoming_words_23));Text(d.text,Modifier.padding(top=6.dp),color=c.text,fontSize=16.sp)}}
            else if(LockSlot.TEXT in d.slots+d.roundSlots+d.inline)Small(stringResource(R.string.studio_incoming_blank_23))
            if(full)NoteRow(stringResource(R.string.studio_full_23,Counts.format(context,LockDesign.MAX_DESIGNS.toLong())))
            MainButton(stringResource(R.string.studio_incoming_add_23),"plus",!full) {
                val copy=d.copy(id=UUID.randomUUID().toString(),name=freeName(context,d.name.ifEmpty {context.say(R.string.studio_unnamed_23)},mine)).sanitized();mine=mine+copy;focus=copy.id;arrived=null
            }
            TextButton({arrived=null},Modifier.fillMaxWidth().heightIn(min=48.dp)) {Text(stringResource(R.string.studio_incoming_no_23),color=c.secondary)}
            Spacer(Modifier.height(overBottom()))
        }
    }}
}

/** The three places a design can stand on an Android phone, and what this one allows. */
@Composable private fun PlaceIt(design: LockDesign,prefs: Preferences,onAlerts: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;val ask=rememberNotificationAsk()
    var notice by remember {mutableStateOf(LockPlace.notice(context))};var manual by remember {mutableStateOf(false)};var steps by remember {mutableStateOf(false)}
    val on=notice==design.id
    Head(stringResource(R.string.studio_place_title_23))
    FormGroup {
        SwitchRow(stringResource(R.string.studio_notice_23),on,stringResource(R.string.studio_notice_help_23),"lockscreen") {want->
            if(want && !LockNotice.allowed(context))ask()
            notice=if(want) design.id else null;LockPlace.setNotice(context,notice)
        }
        if(notice!=null && !LockNotice.allowed(context))NoteRow(stringResource(R.string.studio_notice_blocked_23),stringResource(R.string.studio_hidden_open_23),onAction=onAlerts)
        if(notice!=null && !on)NoteRow(stringResource(R.string.studio_notice_other_23,LockPlace.design(prefs,notice).title(context)),good=true)
        RowLine()
        LinkRow(stringResource(R.string.studio_home_23),help=stringResource(R.string.studio_home_help_23),glyph="widget") {LockPlace.next(context,design.id);manual=!LockWidget.requestPin(context)}
        if(manual)NoteRow(stringResource(R.string.studio_home_manual_23))
        RowLine()
        // Android has no question an app can ask about it: the versions are known, the makers' choices are not.
        if(LockPlace.galaxy) {
            var face by remember {mutableStateOf(false)}
            LinkRow(stringResource(R.string.studio_galaxy_23),help=stringResource(R.string.studio_galaxy_help_23),glyph="lock") {LockPlace.setFace(context,design.id);face=true}
            if(face)NoteRow(stringResource(R.string.studio_galaxy_steps_23),good=true)
        } else LinkRow(stringResource(R.string.studio_keyguard_23),help=stringResource(if(android.os.Build.VERSION.SDK_INT>=35) R.string.studio_keyguard_maybe_23 else R.string.studio_keyguard_no_23),glyph="lock")
        RowLine();LinkRow(stringResource(R.string.studio_way_open_23),glyph="phone") {steps=true}
    }
    if(steps)OverPage(stringResource(R.string.studio_guide_23),{steps=false}) {
        val still=listOf(R.string.studio_way_a1_23 to R.string.studio_way_a1_help_23,R.string.studio_way_a2_23 to R.string.studio_way_a2_help_23,R.string.studio_way_a3_23 to R.string.studio_way_a3_help_23,R.string.studio_way_a4_23 to R.string.studio_way_a4_help_23)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            still.forEachIndexed {i,(a,b)->Panel {Row(Modifier.padding(14.dp),horizontalArrangement=Arrangement.spacedBy(16.dp),verticalAlignment=Alignment.CenterVertically) {
                StepPicture(i,design,prefs,Modifier.size(104.dp,150.dp))
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.studio_way_step_23,Counts.format(context,i+1L),Counts.format(context,still.size.toLong())),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.SemiBold)
                    Text(stringResource(a),Modifier.padding(top=4.dp),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold,lineHeight=23.sp);Small(stringResource(b),Modifier.padding(top=4.dp))
                }
            }}}
            Spacer(Modifier.height(overBottom()))
        }
    }
}
/** A small phone that shows the step: the long press, the list of widgets, Najwa in it, and the design in its place. */
@Composable private fun StepPicture(step: Int,design: LockDesign,prefs: Preferences,modifier: Modifier) {
    val data=rememberData(design,prefs,Instant.now());val worn=remember(data) {data.worn(design)};val context=LocalContext.current;val rtl=LocalLayoutDirection.current==LayoutDirection.Rtl
    Canvas(modifier.clip(RoundedCornerShape(16.dp)).paper(Paper.NIGHT).border(1.dp,Color.White.copy(alpha=.2f),RoundedCornerShape(16.dp))) {
        val u=size.width/104;val ink=Color.White;fun box(x: Float,y: Float,w: Float,h: Float,r: Float,a: Float)=drawRoundRect(ink.copy(alpha=a),Offset((if(rtl) 104-x-w else x)*u,y*u),androidx.compose.ui.geometry.Size(w*u,h*u),androidx.compose.ui.geometry.CornerRadius(r*u))
        fun icons(a: Float) {for(r in 0..1)for(k in 0..3)box(10f+k*22,104f+r*20,14f,14f,4f,a)}
        fun touch(x: Float,y: Float) {val at=Offset((if(rtl) 104-x else x)*u,y*u);drawCircle(Color(0xFFF0B85A).copy(alpha=.35f),15*u,at);drawCircle(Color(0xFFF0B85A),8*u,at)}
        when(step) {
            0->{icons(.35f);touch(52f,56f)}
            1->{icons(.18f);box(18f,64f,68f,58f,10f,.92f);for(k in 0..2) {drawRoundRect(Color(0xFF193C30).copy(alpha=if(k==1) .9f else .3f),Offset((if(rtl) 104-28-42 else 28)*u,(76f+k*15)*u),androidx.compose.ui.geometry.Size((if(k==1) 42 else 34)*u,5*u),androidx.compose.ui.geometry.CornerRadius(3*u))};touch(74f,94f)}
            2->{box(8f,20f,88f,122f,10f,.92f);for(k in 0..3)drawRoundRect(Color(0xFF193C30).copy(alpha=if(k==1) .16f else .07f),Offset(14*u,(28f+k*28)*u),androidx.compose.ui.geometry.Size(76*u,23*u),androidx.compose.ui.geometry.CornerRadius(6*u))
                drawIntoCanvas {val n=it.nativeCanvas;n.save();n.scale(u,u);DhikrArt.mark(n,if(rtl) 78f else 26f,67.5f,15f,0xFF193C30.toInt());n.restore()};touch(60f,68f)}
            else->icons(.35f)
        }
        if(step==3)drawIntoCanvas {val n=it.nativeCanvas;n.save();n.scale(u,u);n.translate(9f,34f);n.scale(.5f,.5f);LockArt.wide(context,n,worn.copy(ground=true),data,0f,0f,LockArt.WIDE,LockArt.TALL,LockInk(0xFFFFFFFF.toInt()));n.restore()}
    }
}
@Composable private fun ShareDesign(d: LockDesign,onClose: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;var words by remember {mutableStateOf(false)}
    // Words the design does not even show are not sent with it.
    val has=d.text.isNotBlank();val link=remember(d,words) {d.link(words && has)};val code=remember(link) {runCatching {qrBitmap(link,720)}.getOrNull()}
    OverPage(stringResource(R.string.studio_share_23),onClose) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(14.dp)) {
            Text(d.title(context),Modifier.padding(top=10.dp),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            code?.let {Image(it.asImageBitmap(),stringResource(R.string.studio_qr_23,d.title(context)),Modifier.widthIn(max=280.dp).fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(20.dp)))}
            if(has)FormGroup {SwitchRow(stringResource(R.string.studio_share_words_23),words,stringResource(R.string.studio_share_words_help_23)) {words=it}}
            Small(stringResource(R.string.studio_share_note_23))
            MainButton(stringResource(R.string.studio_share_23),"share") {shareText(context,context.say(R.string.studio_share_text_23,d.title(context))+"\n\n"+link)}
            Spacer(Modifier.height(overBottom()))
        }
    }
}

// ── The editor

internal fun rectTitle(r: LockRect)=when(r) {
    LockRect.HERO->R.string.studio_rect_hero_23;LockRect.COLUMNS->R.string.studio_rect_columns_23;LockRect.LINES->R.string.studio_rect_lines_23;LockRect.TIMES->R.string.studio_rect_times_23;LockRect.ARC->R.string.studio_rect_arc_23
    LockRect.WORDS->R.string.studio_rect_words_23;LockRect.SOLO->R.string.studio_rect_solo_23;LockRect.DATE->R.string.studio_rect_date_23;LockRect.NIGHT->R.string.studio_rect_night_23;LockRect.WEEK->R.string.studio_rect_week_23
}
internal fun roundTitle(r: LockRound)=when(r) {
    LockRound.RING->R.string.studio_round_ring_23;LockRound.DIAL->R.string.studio_round_dial_23;LockRound.MARK->R.string.studio_round_mark_23;LockRound.STACK->R.string.studio_round_stack_23
    LockRound.SOLID->R.string.studio_round_solid_23;LockRound.ORBIT->R.string.studio_round_orbit_23;LockRound.MOON->R.string.studio_round_moon_23;LockRound.NIGHT->R.string.studio_round_night_23
}
private fun places(d: LockDesign,s: StudioShape): List<Int> = when(s) {
    StudioShape.WIDE->when(d.rect) {
        LockRect.HERO->listOf(R.string.studio_place_big_23,R.string.studio_place_side_23,R.string.studio_place_below_23,R.string.studio_place_beside_23)
        LockRect.COLUMNS->listOf(R.string.studio_place_column1_23,R.string.studio_place_column2_23,R.string.studio_place_column3_23);LockRect.LINES->listOf(R.string.studio_place_line1_23,R.string.studio_place_line2_23,R.string.studio_place_line3_23)
        LockRect.TIMES->listOf(R.string.studio_place_over_times_23);LockRect.ARC->listOf(R.string.studio_place_arc_name_23,R.string.studio_place_arc_value_23);LockRect.WORDS->listOf(R.string.studio_place_words_23)
        LockRect.SOLO->listOf(R.string.studio_place_solo_23,R.string.studio_place_under_solo_23);LockRect.DATE->listOf(R.string.studio_place_date1_23,R.string.studio_place_date2_23)
        LockRect.NIGHT->listOf(R.string.studio_place_vault_23);LockRect.WEEK->listOf(R.string.studio_place_week_23)
    }
    StudioShape.ROUND->when(d.round) {LockRound.MARK->listOf(R.string.studio_place_under_mark_23);LockRound.STACK->listOf(R.string.studio_place_middle_23);LockRound.MOON->listOf(R.string.studio_place_under_moon_23);else->listOf(R.string.studio_place_middle_23,R.string.studio_place_small_23)}
    StudioShape.LINE->listOf(R.string.studio_place_first_23,R.string.studio_place_second_23)
}
private fun LockDesign.at(s: StudioShape,i: Int)=when(s) {StudioShape.WIDE->slot(i);StudioShape.ROUND->roundSlot(i);StudioShape.LINE->inline.getOrElse(i) {LockSlot.NONE}}
private fun LockDesign.put(s: StudioShape,i: Int,v: LockSlot): LockDesign {
    fun List<LockSlot>.set(n: Int)=List(n) {if(it==i) v else getOrElse(it) {LockSlot.NONE}}
    return when(s) {StudioShape.WIDE->copy(slots=slots.set(4));StudioShape.ROUND->copy(roundSlots=roundSlots.set(2));StudioShape.LINE->copy(inline=inline.set(2))}
}
private val fillings=listOf(
    R.string.studio_group_prayer_23 to listOf(LockSlot.PRAYER,LockSlot.ADHAN,LockSlot.COUNTDOWN,LockSlot.IQAMA,LockSlot.AFTER,LockSlot.SILENCE),
    R.string.studio_group_time_23 to listOf(LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.SUNRISE,LockSlot.LAST_THIRD,LockSlot.CITY),
    R.string.studio_group_worship_23 to listOf(LockSlot.PRAYED,LockSlot.RAWATIB,LockSlot.STREAK,LockSlot.HASANAT,LockSlot.PAGES,LockSlot.ADHKAR,LockSlot.TASBEEH),
    R.string.studio_group_words_23 to listOf(LockSlot.DHIKR,LockSlot.TEXT))
private fun fontTitle(f: LockFont)=when(f) {
    LockFont.ROUNDED->R.string.lock_font_rounded;LockFont.PLAIN->R.string.lock_font_plain;LockFont.SERIF->R.string.lock_font_serif;LockFont.NASKH->R.string.lock_font_naskh
    LockFont.GEEZA->R.string.lock_font_geeza;LockFont.DAMASCUS->R.string.lock_font_damascus;LockFont.NILE->R.string.lock_font_nile
}

@OptIn(ExperimentalLayoutApi::class)
@Composable private fun LockEditor(start: LockDesign,prefs: Preferences,now: Instant,paper: Paper,onPaper: (Paper)->Unit,onChange: (LockDesign)->Unit,onRename: ()->Unit,onShare: ()->Unit,onLog: ()->Unit,onClose: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var d by remember(start.id) {mutableStateOf(start)};val original=remember(start.id) {start}
    // Another name given meanwhile is not lost under what is edited here.
    LaunchedEffect(start.name) {d=d.copy(name=start.name)}
    val past=remember(start.id) {mutableStateListOf<LockDesign>()};var typed by remember {mutableStateOf(false)}
    var shape by rememberSaveable {mutableStateOf(StudioShape.WIDE)};var filling by remember {mutableStateOf<Int?>(null)};var moment by remember {mutableStateOf<LockMoment?>(null)}
    var menu by remember {mutableStateOf(false)};var ready by remember {mutableStateOf(false)};var again by remember {mutableStateOf(false)}
    /** [grouped]: one more letter of the same words is not one more step back. */
    fun edit(n: LockDesign,grouped: Boolean=false) {
        if(n==d)return
        if(!(grouped && typed)) {past+=d;if(past.size>80)past.removeAt(0)};typed=grouped;d=n;moment=moment?.takeIf {it in n.moments};onChange(n)
    }
    OverPage(d.title(context),onClose,action={Row {
        RoundButton(stringResource(R.string.undo),{if(past.isNotEmpty()) {d=past.removeAt(past.size-1).copy(name=d.name);typed=false;onChange(d)}},plain=true) {Glyph("undo",if(past.isEmpty()) c.border else c.mint)}
        Box {
            RoundButton(stringResource(R.string.studio_more_23),{menu=true},plain=true) {Glyph("more",c.mint)}
            DropdownMenu(menu,{menu=false}) {
                @Composable fun item(text: Int,glyph: String,on: Boolean=true,act: ()->Unit)=DropdownMenuItem({Text(stringResource(text))},{menu=false;act()},enabled=on,leadingIcon={Glyph(glyph,c.secondary,Modifier.size(18.dp))})
                item(R.string.studio_rename_23,"pencil",act=onRename);item(R.string.studio_share_23,"share",act=onShare);item(R.string.studio_from_ready_23,"layers") {ready=true}
                item(R.string.studio_original_23,"restore",d.copy(name="")!=original.copy(name="")) {again=true}
            }
        }
    }}) {
        val data=rememberData(d,prefs,now,moment);val worn=remember(data,d) {if(moment==null) d else data.worn(d)}
        BoxWithConstraints(Modifier.fillMaxSize()) {
            // The picture stays in sight above its choices, or beside them where the screen is low.
            val side=maxHeight<460.dp && maxWidth>560.dp
            val picture: @Composable (Modifier)->Unit={m->Column(m) {Phone(worn,data,paper,editing=shape,lit=filling) {shape=it;filling=null}}}
            val choices: @Composable (Modifier)->Unit={m->Column(m.verticalScroll(rememberScrollState()).padding(horizontal=20.dp)) {
                Segments(StudioShape.entries,shape,{stringResource(it.title)},most=3) {shape=it;filling=null}
                if(shape!=StudioShape.LINE) {
                    Row(verticalAlignment=Alignment.CenterVertically) {Text(stringResource(R.string.studio_layout_23),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                        TextButton({
                            val allow={s: LockSlot->(prefs.prayerLog || s !in setOf(LockSlot.PRAYED,LockSlot.RAWATIB,LockSlot.STREAK)) && (s!=LockSlot.TEXT || d.text.isNotBlank()) && !(prefs.hideDetails && (s.personal || s==LockSlot.TEXT))}
                            edit(LockSurprise.design(d,kotlin.random.Random.nextLong().toULong(),data.context.prayerLayoutDirection==android.view.View.LAYOUT_DIRECTION_RTL,allow).copy(id=d.id,name=d.name,text=d.text))
                        },Modifier.heightIn(min=48.dp)) {Glyph("shuffle",c.mint,Modifier.size(18.dp));Spacer(Modifier.width(6.dp));Text(stringResource(R.string.studio_surprise_23),color=c.mint,fontWeight=FontWeight.SemiBold)}}
                    LazyRow(horizontalArrangement=Arrangement.spacedBy(10.dp),contentPadding=PaddingValues(vertical=6.dp)) {
                        if(shape==StudioShape.WIDE)items(LockRect.entries) {r->Tile(stringResource(rectTitle(r)),d.rect==r,{edit(d.lay(r))}) {Shape(StudioShape.WIDE,d.lay(r).copy(ground=false),data,Color.White,Modifier.size(112.dp,50.dp))}}
                        else items(LockRound.entries) {r->Tile(stringResource(roundTitle(r)),d.round==r,{edit(d.lay(r))}) {Shape(StudioShape.ROUND,d.lay(r),data,Color.White,Modifier.size(62.dp))}}
                    }
                } else Small(stringResource(R.string.studio_line_help_23),Modifier.padding(vertical=6.dp))
                val all=places(d,shape)
                FormGroup(stringResource(R.string.studio_fill_23)) {all.forEachIndexed {i,name->
                    if(i>0)RowLine();val s=d.at(shape,i);LinkRow(stringResource(name),stringResource(s.title),glyph=if(s==LockSlot.NONE) "plus" else data.value(s).glyph) {filling=i}
                }}
                val used=when(shape) {StudioShape.WIDE->d.slots.take(d.rect.places);StudioShape.ROUND->d.roundSlots.take(all.size);StudioShape.LINE->d.inline}
                if(!prefs.prayerLog && used.any {it in setOf(LockSlot.PRAYED,LockSlot.RAWATIB,LockSlot.STREAK)})NoteRow(stringResource(R.string.studio_log_off_23),stringResource(R.string.studio_log_open_23)) {onClose();onLog()}
                if(LockSlot.TEXT in used)FormGroup(stringResource(R.string.studio_words_23)) {
                    OutlinedTextField(d.text,{edit(d.copy(text=it.take(LockDesign.MAX_TEXT)),true)},Modifier.fillMaxWidth().padding(vertical=8.dp),placeholder={Text(stringResource(R.string.studio_words_hint_23))},minLines=2,maxLines=5)
                    Row {Small(stringResource(R.string.studio_words_help_23),Modifier.weight(1f));Small(stringResource(R.string.studio_words_count_23,Counts.format(context,d.text.length.toLong()),Counts.format(context,LockDesign.MAX_TEXT.toLong())))}
                }
                FormGroup(stringResource(R.string.studio_style_23)) {
                    LazyRow(horizontalArrangement=Arrangement.spacedBy(10.dp),contentPadding=PaddingValues(vertical=8.dp)) {items(LockFont.entries) {f->
                        Tile(stringResource(fontTitle(f)),d.font==f,{edit(d.copy(font=f))}) {Canvas(Modifier.size(84.dp,40.dp)) {
                            val s=if(f.arabicOnly) context.prayerLanguage().say(R.string.system_brand).takeIf {t->t.any {it in '\u0600'..'\u06FF'}} ?: "نجوى" else data.prayerName
                            drawIntoCanvas {val n=it.nativeCanvas;n.save();n.scale(density,density);val p=LockPen(context,n,d.copy(font=f,scale=1.0),data,84f,40f,LockInk(Color.White.toArgb()));val z=p.sized(24f,80f) {q->p.width(s,q)};p.line(s,z,(84-p.width(s,z))/2,28f,Color.White.toArgb());n.restore()}
                        }}
                    }}
                    if(d.font.arabicOnly && data.context.prayerLayoutDirection!=android.view.View.LAYOUT_DIRECTION_RTL)Small(stringResource(R.string.studio_font_arabic_23))
                    if(d.font!=LockFont.NASKH) {Small(stringResource(R.string.studio_weight_23),Modifier.padding(top=8.dp));Segments(LockWeight.entries,d.weight,{stringResource(when(it) {LockWeight.LIGHT->R.string.studio_weight_light_23;LockWeight.REGULAR->R.string.studio_weight_regular_23;LockWeight.BOLD->R.string.studio_weight_bold_23})}) {edit(d.copy(weight=it))}}
                    // The picture follows the finger; the choice is written when it is lifted.
                    var from by remember {mutableStateOf<LockDesign?>(null)}
                    SlideRow(stringResource(R.string.studio_size_23),Math.round(d.scale*100).toInt(),80..130,5,label={percentText(it)},onLive={if(from==null)from=d;d=d.copy(scale=it/100.0)}) {v->from?.let {f->d=f;from=null};edit(d.copy(scale=v/100.0))}
                    if(shape==StudioShape.WIDE) {Small(stringResource(R.string.studio_align_23));Segments(LockAlign.entries,d.align,{stringResource(if(it==LockAlign.LEADING) R.string.studio_align_leading_23 else R.string.studio_align_center_23)}) {edit(d.copy(align=it))}}
                    SwitchRow(stringResource(R.string.studio_mark_23),d.mark,stringResource(R.string.studio_mark_help_23)) {edit(d.copy(mark=it))}
                    if(shape!=StudioShape.LINE && !(shape==StudioShape.WIDE && d.rect in setOf(LockRect.SOLO,LockRect.DATE,LockRect.WEEK))) {RowLine();SwitchRow(stringResource(R.string.studio_bar_23),d.bar,stringResource(R.string.studio_bar_help_23)) {edit(d.copy(bar=it))}}
                    if(shape==StudioShape.WIDE) {RowLine();SwitchRow(stringResource(R.string.studio_ground_23),d.ground,stringResource(R.string.studio_ground_help_23)) {edit(d.copy(ground=it))}}
                }
                FormGroup(stringResource(R.string.studio_moments_23),stringResource(R.string.studio_moments_help_23)) {LockMoment.entries.forEachIndexed {i,m->
                    if(i>0)RowLine();val veiled=m==LockMoment.FRIDAY && prefs.hideDetails
                    SwitchRow(stringResource(m.title),m in d.moments,stringResource(if(veiled) R.string.studio_moment_friday_hidden_23 else m.help)) {on->edit(d.copy(moments=if(on) d.moments+m else d.moments-m));moment=if(on && !veiled) m else null}
                }}
                if(d.moments.isNotEmpty()) {Small(stringResource(R.string.studio_moments_see_23));Segments(listOf<LockMoment?>(null)+LockMoment.entries.filter {it in d.moments && !(it==LockMoment.FRIDAY && prefs.hideDetails)},moment,{stringResource(it?.title ?: R.string.studio_moment_base_23)}) {moment=it}}
                Papers(paper,onPaper)
                Spacer(Modifier.height(overBottom()))
            }}
            if(side)Row(Modifier.fillMaxSize()) {picture(Modifier.weight(1f).padding(12.dp));choices(Modifier.weight(1.1f).fillMaxHeight())}
            else Column(Modifier.fillMaxSize()) {picture(Modifier.padding(horizontal=16.dp,vertical=6.dp));choices(Modifier.weight(1f))}
        }
    }
    filling?.let {i->val now1=d.at(shape,i)
        OverPage(stringResource(places(d,shape).getOrElse(i) {R.string.studio_fill_23}),{filling=null}) {
            val data=rememberData(d,prefs,now)
            Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp)) {
                fun pick(s: LockSlot) {edit(d.put(shape,i,s));filling=null}
                FormGroup {Choice(stringResource(R.string.lock_slot_none_23),"","close",now1==LockSlot.NONE) {pick(LockSlot.NONE)}}
                fillings.forEach {(title,list)->FormGroup(stringResource(title)) {list.forEachIndexed {n,s->
                    if(n>0)RowLine();val v=data.value(s);Choice(stringResource(s.title),if(v.long) "" else v.text,v.glyph,now1==s) {pick(s)}
                }}}
                Spacer(Modifier.height(overBottom()))
            }
        }
    }
    if(ready)OverPage(stringResource(R.string.studio_from_ready_23),{ready=false}) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            LockDesign.ready.forEach {r->val one=rememberData(r,prefs,now)
                Panel {Column(Modifier.fillMaxWidth().clickable(role=Role.Button) {edit(r.copy(id=d.id,name=d.name,text=d.text));ready=false}.padding(12.dp)) {
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).paper(Paper.NIGHT).padding(14.dp).clearAndSetSemantics {},horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        Shape(StudioShape.WIDE,r,one,Color.White,Modifier.weight(172f).aspectRatio(172f/76f));Shape(StudioShape.ROUND,r,one,Color.White,Modifier.weight(76f).aspectRatio(1f))
                    }
                    Text(r.title(context),Modifier.padding(top=8.dp),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold);Small(r.help(context).orEmpty())
                }}
            }
            Spacer(Modifier.height(overBottom()))
        }
    }
    if(again)AskDialog(stringResource(R.string.studio_original_23),stringResource(R.string.studio_original_help_23),stringResource(R.string.studio_original_23),{again=false},calm=true) {edit(original.copy(name=d.name));again=false}
}
@Composable private fun Tile(name: String,on: Boolean,onPick: ()->Unit,content: @Composable ()->Unit) {
    val c=LocalPalette.current
    Column(Modifier.clip(RoundedCornerShape(18.dp)).selectable(on,role=Role.RadioButton,onClick=onPick).padding(3.dp),horizontalAlignment=Alignment.CenterHorizontally) {
        Box(Modifier.clip(RoundedCornerShape(15.dp)).paper(Paper.NIGHT).border(if(on) 2.5.dp else 0.dp,if(on) c.mint else Color.Transparent,RoundedCornerShape(15.dp)).padding(9.dp).clearAndSetSemantics {}) {content()}
        Text(name,Modifier.widthIn(max=128.dp).padding(top=5.dp,bottom=3.dp),color=if(on) c.mint else c.secondary,fontSize=12.sp,lineHeight=16.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Normal,textAlign=TextAlign.Center)
    }
}
@Composable private fun Choice(name: String,value: String,glyph: String,on: Boolean,onPick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().selectable(on,role=Role.RadioButton,onClick=onPick).heightIn(min=54.dp).padding(vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        Glyph(glyph,if(on) c.mint else c.secondary,Modifier.size(20.dp));Text(name,Modifier.weight(1f),color=c.text,fontSize=15.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Normal)
        if(value.isNotEmpty())FitText(value,Modifier.widthIn(max=130.dp),color=c.secondary,size=13f);if(on)Glyph("check",c.mint,Modifier.size(18.dp))
    }
}

/** Which design a widget wears, by its name, and which of its places. */
@Composable fun LockChoice(prefs: Preferences,now: LockPlace.Worn,onClose: ()->Unit,onLook: ()->Unit,onDone: (LockPlace.Worn)->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;var pick by remember {mutableStateOf(LockPlace.design(prefs,now.design).id)};var shape by remember {mutableStateOf(now.shape)};val at=remember {Instant.now()}
    OverPage(stringResource(R.string.lock_widget_name_23),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Small(stringResource(R.string.lock_widget_help_23))
            LinkRow(stringResource(R.string.widget_look_open_23),glyph="palette",onClick=onLook)
            Segments(LockPlace.Shape.entries,shape,{stringResource(when(it) {LockPlace.Shape.AUTO->R.string.widget_shape_auto_23;LockPlace.Shape.WIDE->R.string.studio_shape_wide_23;LockPlace.Shape.ROUND->R.string.studio_shape_round_23})}) {shape=it}
            (prefs.lockDesigns+LockDesign.ready).forEach {d->
                val one=rememberData(d,prefs,at);val on=d.id==pick
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(if(on) c.selected else c.surface).border(if(on) 2.dp else 1.dp,if(on) c.mint else c.border,RoundedCornerShape(20.dp)).selectable(on,role=Role.RadioButton) {pick=d.id}.padding(10.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.clip(RoundedCornerShape(14.dp)).paper(Paper.NIGHT).padding(8.dp).clearAndSetSemantics {}) {if(shape==LockPlace.Shape.ROUND) Shape(StudioShape.ROUND,remember(one) {one.worn(d)},one,Color.White,Modifier.size(60.dp)) else Shape(StudioShape.WIDE,remember(one) {one.worn(d)},one,Color.White,Modifier.size(136.dp,60.dp))}
                    Text(d.title(context),Modifier.weight(1f),color=c.text,fontSize=15.sp,lineHeight=21.sp,fontWeight=FontWeight.SemiBold)
                }
            }
            Spacer(Modifier.height(8.dp))
        }
        Column(Modifier.padding(horizontal=20.dp).navigationBarsPadding()) {MainButton(stringResource(R.string.action_save),"check") {onDone(LockPlace.Worn(pick,shape))}}
    }
}
