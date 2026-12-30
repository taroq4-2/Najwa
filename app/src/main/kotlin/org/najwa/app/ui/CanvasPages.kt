package org.najwa.app.ui

import android.graphics.Color as Argb
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateRotation
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.layout.*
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.Instant
import java.util.UUID
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

// The person's own widget, from an empty board: pieces that are moved, sized and turned with the fingers, and drawing by hand.

private val SWATCHES=listOf(0xFFFFFFFF,0xFFF6F4EC,0xFFB8CBC0,0xFF8A9A92,0xFF3A4A44,0xFF101716,0xFFA5E8C4,0xFF2E9E78,0xFF126D53,0xFF114A40,0xFFF0C787,0xFFD9A05F,0xFFB08A46,0xFF8A5A2B,0xFFF2A7A0,0xFFD4574E,
    0xFFE58BB1,0xFFB5629B,0xFFC9C6E8,0xFF7C6BD6,0xFF4F3FA8,0xFF8CC8F0,0xFF3F7FBF,0xFF1B2447).map {it.toInt()}
private val SIGNS=listOf("mosque","moon","sun","sunrise","sunset","dawn","afternoon","night","sparkle","ringed","seal","flower","leaf","tree","drop","heart","hands","beads","book","learn","quote","words","check","flame","target","flag",
    "clocktime","timer","hourglass","alarm","bell","belloff","speaker","calendar","timetable","pin","map","signpost","plane","walk","people","person","family","child","trophy","medal","gift","bulb","bolt","eye","lock","phone","mail","image","camera","mic","headphones","play")
/** The pages a touch can open; the first follows what the board shows. */
private val DOORS=listOf("" to R.string.canvas_door_auto_23,"home" to R.string.en_tab_home,"reading" to R.string.mushaf_continue,"adhkar" to R.string.tab_adhkar,"tasbeeh" to R.string.tasbeeh_title,"qibla" to R.string.qibla_title,"log" to R.string.log_today,
    "timetable" to R.string.canvas_door_month_23,"hasanat" to R.string.lock_slot_hasanat_23,"learn" to R.string.tab_learn,"silence" to R.string.lock_slot_silence_23)

internal fun CanvasDesign.title(context: android.content.Context)=name.ifEmpty {context.say(R.string.studio_unnamed_23)}
@Composable private fun CanvasValue.label(): String=when {this==CanvasValue.CLOCK->stringResource(R.string.canvas_clock_23);prayer!=null->localizedPrayerName(prayer!!);else->stringResource(slot.title)}
private val CanvasShape.title get()=when(this) {CanvasShape.RECT->R.string.canvas_shape_rect_23;CanvasShape.CIRCLE->R.string.canvas_shape_circle_23;CanvasShape.STAR->R.string.canvas_shape_star_23;CanvasShape.CRESCENT->R.string.canvas_shape_crescent_23
    CanvasShape.ARCH->R.string.canvas_shape_arch_23;CanvasShape.PETALS->R.string.canvas_shape_petals_23;CanvasShape.HEX->R.string.canvas_shape_hex_23;CanvasShape.DIAMOND->R.string.canvas_shape_diamond_23;CanvasShape.TRIANGLE->R.string.canvas_shape_triangle_23
    CanvasShape.DROP->R.string.canvas_shape_drop_23;CanvasShape.HEART->R.string.canvas_shape_heart_23;CanvasShape.LINE->R.string.canvas_shape_line_23}
private val CanvasKind.title get()=when(this) {CanvasKind.VALUE->R.string.canvas_kind_value_23;CanvasKind.TEXT->R.string.canvas_kind_text_23;CanvasKind.SIGN->R.string.canvas_kind_sign_23;CanvasKind.SHAPE->R.string.canvas_kind_shape_23
    CanvasKind.BAR->R.string.canvas_kind_bar_23;CanvasKind.RING->R.string.canvas_kind_ring_23;CanvasKind.DRAW->R.string.canvas_kind_draw_23;CanvasKind.PICTURE->R.string.canvas_kind_picture_23}
private val CanvasKind.glyph get()=when(this) {CanvasKind.VALUE->"clocktime";CanvasKind.TEXT->"words";CanvasKind.SIGN->"mosque";CanvasKind.SHAPE->"seal";CanvasKind.BAR->"sliders";CanvasKind.RING->"ringed";CanvasKind.DRAW->"pencil";CanvasKind.PICTURE->"image"}
@Composable private fun CanvasPart.label(): String=when(kind) {CanvasKind.VALUE->value.label();CanvasKind.TEXT->text.replace('\n',' ').take(30).ifEmpty {stringResource(kind.title)};CanvasKind.SHAPE->stringResource(shape.title)
    CanvasKind.BAR,CanvasKind.RING->stringResource(kind.title)+" · "+value.label();else->stringResource(kind.title)}

/** A board as it will stand on the screen. */
@Composable internal fun Board(d: CanvasDesign,data: LockData,modifier: Modifier=Modifier,said: Boolean=true) {
    val context=LocalContext.current;val second=LocalSecond.current;val words=if(said) remember(d,data) {CanvasArt.spoken(context,d,data)} else ""
    Canvas(modifier.aspectRatio(d.frame.ratio.toFloat()).then(if(said) Modifier.semantics {contentDescription=words} else Modifier.clearAndSetSemantics {})) {
        data.live=second?.value?.takeIf {data.now.epochSecond/60==it.epochSecond/60}
        drawIntoCanvas {CanvasArt(context,it.nativeCanvas,d,data).draw(size.width,size.height)}
    }
}
@Composable internal fun rememberBoard(d: CanvasDesign,prefs: Preferences,now: Instant): LockData {
    val context=LocalContext.current;val needs=remember(d) {CanvasArt.asDesign(d)}
    return remember(needs,prefs,now.epochSecond/60) {LockData.of(context,needs,now,prefs)}
}
/** The screen it will stand on, dark or light, so that what is see-through is seen as such. */
private fun Modifier.wall(light: Boolean)=background(Brush.linearGradient(if(light) listOf(Color(0xFFEAD5AA),Color(0xFFF9F4E9)) else listOf(Color(0xFF081629),Color(0xFF38546C))))

/** The boards made so far, and the way to a new one. */
@Composable fun BoardsScreen(prefs: Preferences,now: Instant,onBack: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var mine by remember {mutableStateOf(CanvasStore.all(context))};var editing by rememberSaveable {mutableStateOf<String?>(null)}
    var picking by rememberSaveable {mutableStateOf(false)};var deleting by remember {mutableStateOf<CanvasDesign?>(null)};var said by remember {mutableStateOf<Int?>(null)}
    fun save(l: List<CanvasDesign>) {mine=l;CanvasStore.save(context,l)}
    fun place(d: CanvasDesign) {CanvasStore.next(context,d.id);said=if(CanvasWidget.requestPin(context)) null else R.string.studio_home_manual_23}
    val full=mine.size>=CanvasDesign.MAX_DESIGNS
    BackLink(stringResource(R.string.setup_back),onBack)
    Text(stringResource(R.string.canvas_title_23),Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=27.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
    Text(stringResource(R.string.canvas_intro_23),Modifier.padding(top=4.dp,bottom=14.dp),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
    MainButton(stringResource(R.string.canvas_new_23),"plus",!full) {picking=true}
    said?.let {NoteRow(stringResource(it))}
    if(mine.isNotEmpty())ListTitle(stringResource(R.string.studio_mine_23))
    mine.forEach {d->
        val data=rememberBoard(d,prefs,now);var menu by remember {mutableStateOf(false)}
        Column(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(26.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(26.dp)).padding(10.dp)) {
            Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).wall(false).clickable(role=Role.Button,onClickLabel=context.say(R.string.studio_edit_23)) {editing=d.id}.padding(16.dp),contentAlignment=Alignment.Center) {
                Board(d,data,Modifier.heightIn(max=220.dp).widthIn(max=340.dp))
            }
            Row(Modifier.padding(start=6.dp,top=4.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(4.dp)) {
                Text(d.title(context),Modifier.weight(1f),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                Pill(stringResource(R.string.canvas_place_23),{place(d)},glyph="plus")
                Box {
                    RoundButton(stringResource(R.string.studio_more_23),{menu=true},plain=true) {Glyph("more",c.mint)}
                    DropdownMenu(menu,{menu=false}) {
                        @Composable fun item(t: Int,g: String,on: Boolean=true,act: ()->Unit)=DropdownMenuItem({Text(stringResource(t))},{menu=false;act()},enabled=on,leadingIcon={Glyph(g,c.secondary,Modifier.size(18.dp))})
                        item(R.string.studio_edit_23,"sliders") {editing=d.id}
                        item(R.string.studio_duplicate_23,"copy",!full) {save(mine.toMutableList().apply {add(mine.indexOf(d)+1,d.copy(id=UUID.randomUUID().toString()))})}
                        item(R.string.studio_delete_23,"trash") {deleting=d}
                    }
                }
            }
        }
    }
    deleting?.let {d->AskDialog(stringResource(R.string.studio_delete_23),stringResource(R.string.canvas_delete_ask_23,d.title(context)),stringResource(R.string.studio_delete_23),{deleting=null}) {save(mine-d);deleting=null}}
    if(picking)OverPage(stringResource(R.string.canvas_start_23),{picking=false}) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            Text(stringResource(R.string.canvas_start_help_23),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
            CanvasDesign.starts().forEach {(key,start)->
                val name=stringResource(when(key) {"next"->R.string.lock_slot_prayer_23;"ring"->R.string.canvas_start_ring_23;"times"->R.string.canvas_start_times_23;"dhikr"->R.string.lock_slot_dhikr_23;"day"->R.string.canvas_start_day_23;else->R.string.canvas_start_blank_23})
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(24.dp)).clickable(role=Role.Button) {
                    // Each piece is made anew, so that two boards never share one.
                    val d=start.copy(id=UUID.randomUUID().toString(),name=if(key=="blank") "" else name,parts=start.parts.map {it.copy(id=UUID.randomUUID().toString())});picking=false;save(mine+d);editing=d.id
                }.padding(10.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).wall(false).padding(14.dp),contentAlignment=Alignment.Center) {
                        Board(start,rememberBoard(start,prefs,now),Modifier.heightIn(max=170.dp).widthIn(max=300.dp),false);if(key=="blank")Glyph("plus",Color.White,Modifier.size(34.dp))
                    }
                    Text(name,Modifier.padding(top=8.dp,bottom=2.dp),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                }
            }
            Spacer(Modifier.height(overBottom()))
        }
    }
    editing?.let {id->mine.firstOrNull {it.id==id}?.let {d->BoardEditor(d,prefs,now,{n->save(mine.map {if(it.id==n.id) n.sanitized() else it})},{place(it)}) {editing=null}} ?: run {editing=null}}
}

/** What a finger that came down on the board is doing. */
private enum class Hold {NONE,MOVE,SIZE,TURN}

@OptIn(ExperimentalLayoutApi::class)
@Composable private fun BoardEditor(start: CanvasDesign,prefs: Preferences,now: Instant,onSave: (CanvasDesign)->Unit,onPlace: (CanvasDesign)->Unit,onClose: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;val scope=rememberCoroutineScope()
    var d by remember {mutableStateOf(start)};val past=remember {mutableStateListOf<CanvasDesign>()};val ahead=remember {mutableStateListOf<CanvasDesign>()}
    var picked by rememberSaveable {mutableStateOf<String?>(null)};var tab by rememberSaveable {mutableIntStateOf(0)};var drawing by rememberSaveable {mutableStateOf(false)}
    var light by rememberSaveable {mutableStateOf(false)};var layers by remember {mutableStateOf(false)};var naming by remember {mutableStateOf(false)};var failed by remember {mutableStateOf(false)}
    var pen by remember {mutableStateOf(CanvasPart(kind=CanvasKind.DRAW,color=SWATCHES[10],line=12.0))};val strokes=remember {mutableStateListOf<List<Offset>>()}
    /** A change that can be taken back. [from]: how it stood before, when the finger has changed it meanwhile. */
    fun put(n: CanvasDesign,from: CanvasDesign=d) {if(n==from) {d=n;return};past+=from;if(past.size>60)past.removeAt(0);ahead.clear();d=n.sanitized();onSave(d)}
    fun undo() {past.removeLastOrNull()?.let {ahead+=d;d=it;onSave(it);if(it.part(picked)==null)picked=null}}
    fun redo() {ahead.removeLastOrNull()?.let {past+=d;d=it;onSave(it);if(it.part(picked)==null)picked=null}}
    var before by remember {mutableStateOf<CanvasDesign?>(null)}
    /** While a slider or a finger moves: seen at once, one step to take back when it is let go. */
    fun live(n: CanvasDesign) {if(before==null)before=d;d=n.sanitized()}
    fun settle() {before?.let {b->before=null;put(d,b)}}
    fun add(p: CanvasPart) {if(d.parts.size>=CanvasDesign.MAX_PARTS)return;put(d.copy(parts=d.parts+p));picked=p.id;tab=0}
    val ink=if(android.graphics.Color.luminance(d.ground.color)>.5f && d.ground.alpha>40) 0xFF193C30.toInt() else -1
    fun fresh(k: CanvasKind)=d.height.let {h->when(k) {
        CanvasKind.VALUE->CanvasPart(kind=k,y=h/2,w=420.0,h=min(110.0,h*.4),color=ink);CanvasKind.TEXT->CanvasPart(kind=k,y=h/2,w=500.0,h=min(110.0,h*.4),color=ink,text=context.say(R.string.canvas_text_first_23))
        CanvasKind.SIGN->min(150.0,h*.5).let {CanvasPart(kind=k,y=h/2,w=it,h=it,color=SWATCHES[10])};CanvasKind.SHAPE->min(200.0,h*.6).let {CanvasPart(kind=k,y=h/2,w=it,h=it,color=SWATCHES[7],shape=CanvasShape.STAR)}
        CanvasKind.BAR->CanvasPart(kind=k,y=h*.8,w=700.0,h=18.0,color=SWATCHES[6],round=100);CanvasKind.RING->min(260.0,h*.75).let {CanvasPart(kind=k,y=h/2,w=it,h=it,color=SWATCHES[6],line=it*.09)}
        else->CanvasPart(kind=k,y=h/2,w=min(400.0,h),h=min(400.0,h*.9),color=ink)
    }}
    var forGround by remember {mutableStateOf(false)}
    val choose=rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) {uri->if(uri!=null)scope.launch {
        val name=withContext(Dispatchers.IO) {CanvasStore.keepPicture(context,uri)};failed=name==null;if(name==null)return@launch
        val p=d.part(picked)
        if(forGround)put(d.copy(ground=d.ground.copy(picture=name))) else if(p?.kind==CanvasKind.PICTURE)put(d.with(p.copy(picture=name))) else add(fresh(CanvasKind.PICTURE).copy(picture=name))
    }}
    fun picture(ground: Boolean) {forGround=ground;runCatching {choose.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))}.onFailure {failed=true}}
    fun drawn() {
        // The lines become one piece, in the box that holds them.
        val all=strokes.toList();strokes.clear();drawing=false;val flat=all.flatten();if(flat.isEmpty())return
        val l=flat.minOf {it.x};val r=flat.maxOf {it.x};val t=flat.minOf {it.y};val b=flat.maxOf {it.y};val w=max(r-l,CanvasPart.MIN.toFloat());val h=max(b-t,CanvasPart.MIN.toFloat())
        add(pen.copy(id=UUID.randomUUID().toString(),x=(l+w/2).toDouble(),y=(t+h/2).toDouble(),w=w.toDouble(),h=h.toDouble(),strokes=all.map {s->CanvasStroke(s.flatMap {listOf((it.x-l)/w,(it.y-t)/h)})}))
    }
    val part=d.part(picked);val data=rememberBoard(d,prefs,now)

    OverPage(d.title(context),{if(drawing) {drawing=false;strokes.clear()} else onClose()},action={RoundButton(stringResource(R.string.studio_rename_23),{naming=true},plain=true) {Glyph("pencil",c.mint)}}) {
        Row(Modifier.fillMaxWidth().padding(horizontal=12.dp),verticalAlignment=Alignment.CenterVertically) {
            @Composable fun tool(label: Int,glyph: String,on: Boolean=true,mirror: Boolean=false,act: ()->Unit) {
                val name=stringResource(label);IconButton(act,enabled=on,modifier=Modifier.semantics {contentDescription=name}) {Glyph(glyph,if(on) c.mint else c.border,Modifier.size(22.dp).then(if(mirror) Modifier.graphicsMirror() else Modifier))}
            }
            tool(R.string.undo,"undo",past.isNotEmpty() && !drawing) {undo()};tool(R.string.canvas_redo_23,"undo",ahead.isNotEmpty() && !drawing,true) {redo()}
            Spacer(Modifier.weight(1f))
            tool(R.string.canvas_wall_23,if(light) "sun" else "moon") {light=!light};tool(R.string.canvas_layers_23,"layers",d.parts.isNotEmpty() && !drawing) {layers=true}
            tool(R.string.canvas_place_23,"widget",!drawing) {onPlace(d)}
        }
        // The board under the fingers.
        BoxWithConstraints(Modifier.fillMaxWidth().wall(light).clipToBounds().padding(vertical=18.dp,horizontal=18.dp),contentAlignment=Alignment.Center) {
            val most=(androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp*.36f).dp;val ratio=d.frame.ratio.toFloat();val wide=minOf(maxWidth,most*ratio)
            val touch=with(LocalDensity.current) {30.dp.toPx()};val arm=with(LocalDensity.current) {34.dp.toPx()};val knob=with(LocalDensity.current) {7.dp.toPx()}
            var guides by remember {mutableStateOf<Pair<Float?,Float?>>(null to null)};val second=LocalSecond.current
            val latest by rememberUpdatedState(d);val chosen by rememberUpdatedState(picked);val hint=stringResource(R.string.canvas_board_hint_23)
            Canvas(Modifier.width(wide).height(wide/ratio).semantics {contentDescription=hint}.pointerInput(drawing,ratio) {
                val u=size.width/CanvasDesign.WIDTH.toFloat()
                awaitEachGesture {
                    val down=awaitFirstDown();val at=down.position
                    if(drawing) {
                        val line=mutableListOf(at/u);strokes+=line.toList()
                        while(true) {val e=awaitPointerEvent();val p=e.changes.firstOrNull {it.id==down.id} ?: break;if(!p.pressed)break;p.consume()
                            if((p.position/u-line.last()).getDistance()>3f && line.size<CanvasPart.MAX_POINTS) {line+=p.position/u;strokes[strokes.lastIndex]=line.toList()}}
                        return@awaitEachGesture
                    }
                    val b=latest;val own=b.part(chosen)?.takeIf {!it.hidden && !it.locked}
                    fun corner(p: CanvasPart,sx: Int,sy: Int,out: Float=0f): Offset {val a=Math.toRadians(p.turn);val x=sx*p.w/2;val y=sy*(p.h/2)+sy*out/u;return Offset(((p.x+x*cos(a)-y*sin(a))*u).toFloat(),((p.y+x*sin(a)+y*cos(a))*u).toFloat())}
                    val pull=own?.let {p->listOf(-1 to -1,1 to -1,-1 to 1,1 to 1).minByOrNull {(sx,sy)->(corner(p,sx,sy)-at).getDistance()}?.takeIf {(sx,sy)->(corner(p,sx,sy)-at).getDistance()<touch*.75f}}
                    val held=if(own!=null && b.holds(own,at,u)) own else null
                    val under=b.at((at.x/u).toDouble(),(at.y/u).toDouble(),null)
                    val hold=when {own!=null && !own.live && (corner(own,0,-1,arm)-at).getDistance()<touch*.75f->Hold.TURN;pull!=null->Hold.SIZE;held!=null || under!=null->Hold.MOVE;else->Hold.NONE}
                    val target=if(hold==Hold.MOVE) held ?: under!! else own
                    var moved=false;var sum=Offset.Zero;var zoom=1f;var spin=0f
                    while(true) {
                        val e=awaitPointerEvent();if(e.changes.none {it.pressed})break
                        val fingers=e.changes.count {it.pressed};sum+=e.calculatePan();if(fingers>1) {zoom*=e.calculateZoom();spin+=e.calculateRotation()}
                        if(!moved && sum.getDistance()<viewConfiguration.touchSlop && abs(zoom-1)<.03f && abs(spin)<3f)continue
                        if(target==null) {e.changes.forEach {it.consume()};continue}
                        if(!moved) {moved=true;if(chosen!=target.id)picked=target.id};e.changes.forEach {it.consume()}
                        val finger=(e.changes.firstOrNull {it.id==down.id} ?: e.changes.first()).position
                        val n=when(hold) {
                            Hold.TURN->{
                                var a=Math.toDegrees(atan2((finger.y/u-target.y),(finger.x/u-target.x)))+90
                                // It settles on the upright and the quarters.
                                (a/45).roundToInt().let {if(abs(a-it*45)<4)a=it*45.0};target.copy(turn=a)
                            }
                            Hold.SIZE->pull!!.let {(sx,sy)->
                                // The opposite corner stays where it is.
                                val a=Math.toRadians(target.turn);val far=corner(target,-sx,-sy)/u;val dx=finger.x/u-far.x;val dy=finger.y/u-far.y
                                var w=(sx*(dx*cos(-a)-dy*sin(-a))).coerceAtLeast(CanvasPart.MIN);var h=(sy*(dx*sin(-a)+dy*cos(-a))).coerceAtLeast(CanvasPart.MIN)
                                if(target.kind==CanvasKind.SIGN || target.kind==CanvasKind.RING || target.kind==CanvasKind.PICTURE || target.kind==CanvasKind.DRAW) {val k=max(w/target.w,h/target.h);w=target.w*k;h=target.h*k}
                                target.copy(w=w,h=h,x=far.x+(sx*w/2*cos(a)-sy*h/2*sin(a)),y=far.y+(sx*w/2*sin(a)+sy*h/2*cos(a)))
                            }
                            else->{
                                var x=target.x+sum.x/u;var y=target.y+sum.y/u;var gx: Float?=null;var gy: Float?=null
                                // Drawn to the middle of the board, and into line with the other pieces.
                                val others=b.shown.filter {it.id!=target.id};(listOf(500.0)+others.map {it.x}).minByOrNull {abs(it-x)}?.takeIf {abs(it-x)<9}?.let {x=it;gx=it.toFloat()}
                                (listOf(b.height/2)+others.map {it.y}).minByOrNull {abs(it-y)}?.takeIf {abs(it-y)<9}?.let {y=it;gy=it.toFloat()};guides=gx to gy
                                target.copy(x=x,y=y,w=target.w*zoom,h=target.h*zoom,turn=target.turn+spin)
                            }
                        }
                        live(b.with(n))
                    }
                    guides=null to null
                    if(moved)settle() else if(sum.getDistance()<viewConfiguration.touchSlop && hold!=Hold.TURN && hold!=Hold.SIZE) {val next=b.at((at.x/u).toDouble(),(at.y/u).toDouble(),chosen);if(next?.id!=chosen)tab=0;picked=next?.id}
                }
            }) {
                val u=size.width/CanvasDesign.WIDTH.toFloat();data.live=second?.value?.takeIf {data.now.epochSecond/60==it.epochSecond/60}
                drawIntoCanvas {CanvasArt(context,it.nativeCanvas,d,data).draw(size.width,size.height)}
                val hand=if(light) Color(0xFF126D53) else Color(0xFFF0C787)
                drawRect(hand.copy(alpha=.35f),style=Stroke(1.dp.toPx(),pathEffect=PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(),6.dp.toPx()))))
                if(drawing) {strokes.forEach {s->val p=android.graphics.Path().apply {moveTo(s[0].x*u,s[0].y*u);s.drop(1).forEach {lineTo(it.x*u,it.y*u)};if(s.size==1)rLineTo(.1f,0f)}
                    drawPath(p.asComposePath(),Color(pen.color).copy(alpha=pen.alpha/100f),style=Stroke(pen.line.toFloat()*u,cap=androidx.compose.ui.graphics.StrokeCap.Round,join=androidx.compose.ui.graphics.StrokeJoin.Round))};return@Canvas}
                guides.first?.let {drawLine(Color(0xFFE5578E),Offset(it*u,0f),Offset(it*u,size.height),1.dp.toPx())};guides.second?.let {drawLine(Color(0xFFE5578E),Offset(0f,it*u),Offset(size.width,it*u),1.dp.toPx())}
                d.part(picked)?.takeIf {!it.hidden}?.let {p->
                    drawContext.canvas.save();drawContext.transform.rotate(p.turn.toFloat(),Offset((p.x*u).toFloat(),(p.y*u).toFloat()))
                    val l=((p.x-p.w/2)*u).toFloat();val t=((p.y-p.h/2)*u).toFloat();val w=(p.w*u).toFloat();val h=(p.h*u).toFloat()
                    drawRect(hand,Offset(l,t),androidx.compose.ui.geometry.Size(w,h),style=Stroke(1.5.dp.toPx()))
                    if(!p.locked) {
                        fun dot(x: Float,y: Float) {drawCircle(Color.White,knob,Offset(x,y));drawCircle(hand,knob,Offset(x,y),style=Stroke(2.dp.toPx()))}
                        dot(l,t);dot(l+w,t);dot(l,t+h);dot(l+w,t+h)
                        if(!p.live) {drawLine(hand,Offset(l+w/2,t),Offset(l+w/2,t-arm),1.5.dp.toPx());dot(l+w/2,t-arm)}
                    }
                    drawContext.canvas.restore()
                }
            }
        }
        // What can be done with the piece in hand, or with the board.
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(remember(picked==null,drawing,tab) {ScrollState(0)}).padding(horizontal=18.dp).padding(top=12.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            if(failed)NoteRow(stringResource(R.string.canvas_picture_failed_23),glyph="warning")
            if(drawing) {
                Text(stringResource(R.string.canvas_draw_help_23),color=c.secondary,fontSize=14.sp,lineHeight=21.sp)
                FormGroup {ColourRow(stringResource(R.string.canvas_colour_23),pen.color) {v,_->pen=pen.copy(color=v ?: pen.color)};RowLine()
                    SlideRow(stringResource(R.string.canvas_thick_23),pen.line.roundToInt(),2..60,label={plain(it)},onLive={pen=pen.copy(line=it.toDouble())}) {pen=pen.copy(line=it.toDouble())}}
                Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Action(stringResource(R.string.canvas_line_back_23),Modifier.weight(1f)) {strokes.removeLastOrNull()};Action(stringResource(R.string.setup_iqama_done_23),Modifier.weight(1f),true) {drawn()}
                }
            } else if(part==null) {
                Text(stringResource(R.string.canvas_add_23),Modifier.semantics {heading()},color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                val full=d.parts.size>=CanvasDesign.MAX_PARTS
                FlowRow(horizontalArrangement=Arrangement.spacedBy(8.dp),verticalArrangement=Arrangement.spacedBy(8.dp),maxItemsInEachRow=4) {
                    CanvasKind.entries.forEach {k->
                        Column(Modifier.weight(1f).clip(RoundedCornerShape(18.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(18.dp)).clickable(enabled=!full,role=Role.Button) {
                            when(k) {CanvasKind.DRAW->{picked=null;strokes.clear();drawing=true};CanvasKind.PICTURE->picture(false);else->add(fresh(k))}
                        }.padding(vertical=12.dp,horizontal=4.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
                            Glyph(k.glyph,if(full) c.border else c.mint,Modifier.size(24.dp));FitText(stringResource(k.title),color=c.text,size=13f,align=TextAlign.Center)
                        }
                    }
                }
                if(full)NoteRow(stringResource(R.string.canvas_full_23,Counts.format(context,CanvasDesign.MAX_PARTS.toLong())))
                GroundRows(d,{live(it)},{settle()},{put(it)}) {picture(true)}
            } else PartRows(part,d,tab,{tab=it},{n->live(d.with(n))},{settle()},{n->put(d.with(n))},{picture(false)},{n,keep->put(n);if(keep!=null)picked=keep}) {picked=null}
            Spacer(Modifier.height(overBottom()))
        }
    }
    if(layers)OverPage(stringResource(R.string.canvas_layers_23),{layers=false}) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp)) {
            Text(stringResource(R.string.canvas_layers_help_23),Modifier.padding(vertical=10.dp),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
            d.parts.asReversed().forEach {p->
                val name=p.label();val show=stringResource(if(p.hidden) R.string.canvas_show_23 else R.string.canvas_hide_23)+": "+name;val lock=stringResource(if(p.locked) R.string.canvas_unlock_23 else R.string.canvas_lock_23)+": "+name
                val up=stringResource(R.string.q19_move_up,name);val down=stringResource(R.string.q19_move_down,name)
                Row(Modifier.fillMaxWidth().heightIn(min=56.dp).clip(RoundedCornerShape(14.dp)).selectable(p.id==picked,role=Role.Button) {picked=p.id;layers=false}.background(if(p.id==picked) c.selected else Color.Transparent).padding(horizontal=6.dp),verticalAlignment=Alignment.CenterVertically) {
                    Glyph(p.kind.glyph,Color(p.color).copy(alpha=1f),Modifier.size(20.dp));Text(name,Modifier.weight(1f).padding(horizontal=10.dp),color=if(p.hidden) c.secondary else c.text,fontSize=15.sp,maxLines=2)
                    @Composable fun b(label: String,g: String,on: Boolean=true,quiet: Boolean=false,act: ()->Unit)=IconButton(act,Modifier.size(44.dp).semantics {contentDescription=label},enabled=on) {Glyph(g,if(quiet) c.secondary.copy(alpha=.55f) else if(on) c.mint else c.border,Modifier.size(19.dp))}
                    b(up,"up",d.parts.last()!=p) {put(d.raised(p.id,1))};b(down,"down",d.parts.first()!=p) {put(d.raised(p.id,-1))}
                    b(show,if(p.hidden) "eyeoff" else "eye") {put(d.with(p.copy(hidden=!p.hidden)))};b(lock,"lock",quiet=!p.locked) {put(d.with(p.copy(locked=!p.locked)))}
                }
                RowLine()
            }
            Spacer(Modifier.height(overBottom()))
        }
    }
    if(naming) {
        var name by remember {mutableStateOf(d.name)}
        AlertDialog(onDismissRequest={naming=false},containerColor=c.surface,title={Text(stringResource(R.string.studio_rename_23),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)},
            text={OutlinedTextField(name,{name=it.take(CanvasDesign.MAX_NAME)},Modifier.fillMaxWidth(),label={Text(stringResource(R.string.studio_name_hint_23))},singleLine=true)},
            confirmButton={TextButton({naming=false;put(d.copy(name=name.trim()))}) {Text(stringResource(R.string.action_save),color=c.mint,fontWeight=FontWeight.Bold)}},dismissButton={TextButton({naming=false}) {Text(stringResource(R.string.action_cancel),color=c.secondary)}})
    }
}
private fun CanvasDesign.holds(p: CanvasPart,at: Offset,u: Float)=p.holds((at.x/u).toDouble(),(at.y/u).toDouble(),10.0)
private fun Modifier.graphicsMirror()=graphicsLayer {scaleX=-1f}
@Composable private fun plain(n: Int)=Counts.format(LocalContext.current,n.toLong())

/** The colours at hand, any other by its hue, and none where that is allowed. The second answer: the finger still moves. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun ColourRow(title: String,color: Int?,none: Boolean=false,onChange: (Int?,Boolean)->Unit) {
    val c=LocalPalette.current;var own by rememberSaveable(title) {mutableStateOf(false)};val any=stringResource(R.string.canvas_colour_own_23)
    Column(Modifier.fillMaxWidth().padding(vertical=10.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Text(title,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Medium)
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(2.dp)) {
            @Composable fun dot(on: Boolean,said: String,act: ()->Unit,inside: @Composable BoxScope.()->Unit)=Box(Modifier.size(44.dp).clip(CircleShape).selectable(on,role=Role.RadioButton,onClick=act).semantics {contentDescription=said}
                .border(2.dp,if(on) c.mint else Color.Transparent,CircleShape).padding(6.dp).clip(CircleShape),contentAlignment=Alignment.Center,content=inside)
            if(none) {val name=stringResource(R.string.canvas_none_23);dot(color==null,name,{onChange(null,false)}) {Box(Modifier.fillMaxSize().border(1.dp,c.border,CircleShape));Glyph("close",c.secondary,Modifier.size(15.dp))}}
            dot(own,any,{own=!own}) {Box(Modifier.fillMaxSize().background(Brush.sweepGradient(listOf(Color.Red,Color.Yellow,Color.Green,Color.Cyan,Color.Blue,Color.Magenta,Color.Red))))}
            SWATCHES.forEach {s->dot(color==s,"#%06X".format(s and 0xFFFFFF),{onChange(s,false)}) {Box(Modifier.fillMaxSize().background(Color(s)).border(1.dp,c.border,CircleShape))}}
        }
        if(own) {
            val hsv=remember(color) {FloatArray(3).also {Argb.colorToHSV(color ?: -1,it)}};var hue by remember {mutableFloatStateOf(hsv[0])}
            // The hue is kept by itself: grey and black have none to come back to.
            LaunchedEffect(color) {if(hsv[1]>.02f && hsv[2]>.02f)hue=hsv[0]}
            val alpha=Argb.alpha(color ?: -1)
            @Composable fun slide(name: Int,value: Float,most: Float,brush: List<Color>,act: (Float)->Int) {
                val label=stringResource(name);Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Text(label,Modifier.width(74.dp),color=c.secondary,fontSize=12.sp)
                    Box(Modifier.weight(1f),contentAlignment=Alignment.Center) {
                        // As the slider itself, it begins where the language begins.
                        Box(Modifier.fillMaxWidth().height(14.dp).clip(CircleShape).background(Brush.horizontalGradient(if(androidx.compose.ui.platform.LocalLayoutDirection.current==androidx.compose.ui.unit.LayoutDirection.Rtl) brush.reversed() else brush)))
                        Slider(value.coerceIn(0f,most),{onChange(act(it),true)},valueRange=0f..most,onValueChangeFinished={onChange(color,false)},colors=SliderDefaults.colors(thumbColor=Color.White,activeTrackColor=Color.Transparent,inactiveTrackColor=Color.Transparent),
                            modifier=Modifier.fillMaxWidth().semantics {contentDescription=label})
                    }
                }
            }
            fun of(h: Float,s: Float,v: Float)=Argb.HSVToColor(alpha,floatArrayOf(h,s,v))
            slide(R.string.canvas_hue_23,hue,360f,(0..6).map {Color(Argb.HSVToColor(floatArrayOf(it*60f,.8f,.9f)))}) {hue=it;of(it,max(hsv[1],.05f),max(hsv[2],.05f))}
            slide(R.string.canvas_saturation_23,hsv[1],1f,listOf(Color(of(hue,0f,hsv[2])).copy(alpha=1f),Color(of(hue,1f,hsv[2])).copy(alpha=1f))) {of(hue,it,hsv[2])}
            slide(R.string.canvas_bright_23,hsv[2],1f,listOf(Color.Black,Color(of(hue,hsv[1],1f)).copy(alpha=1f))) {of(hue,hsv[1],it)}
            var code by remember(color) {mutableStateOf("%06X".format((color ?: -1) and 0xFFFFFF))}
            OutlinedTextField(code,{t->code=t.filter {it.isLetterOrDigit()}.uppercase(java.util.Locale.ROOT).take(6);if(code.length==6)code.toIntOrNull(16)?.let {onChange(it or (alpha shl 24),false)}},Modifier.fillMaxWidth(),singleLine=true,prefix={Text("#")},label={Text(stringResource(R.string.canvas_code_23))},
                keyboardOptions=androidx.compose.foundation.text.KeyboardOptions(keyboardType=androidx.compose.ui.text.input.KeyboardType.Ascii))
        }
    }
}

/** The board itself: its proportion, its ground, and what a touch on it opens. */
@Composable private fun GroundRows(d: CanvasDesign,onLive: (CanvasDesign)->Unit,onSettle: ()->Unit,onPut: (CanvasDesign)->Unit,onPicture: ()->Unit) {
    val g=d.ground;val c=LocalPalette.current
    fun live(n: CanvasGround) {onLive(d.copy(ground=n))};fun put(n: CanvasGround) {onPut(d.copy(ground=n))}
    @Composable fun colour(title: Int,v: Int?,none: Boolean=false,make: (Int?)->CanvasGround)=ColourRow(stringResource(title),v,none) {x,moving->if(moving) live(make(x)) else {live(make(x));onSettle()}}
    @Composable fun slide(title: Int,v: Int,r: IntRange,step: Int=1,label: @Composable (Int)->String={percentText(it)},make: (Int)->CanvasGround)=SlideRow(stringResource(title),v,r,step,label=label,onLive={live(make(it))}) {live(make(it));onSettle()}
    FormGroup(stringResource(R.string.canvas_frame_23)) {
        Segments(CanvasFrame.entries,d.frame,{stringResource(when(it) {CanvasFrame.SQUARE->R.string.canvas_frame_square_23;CanvasFrame.WIDE->R.string.studio_shape_wide_23;CanvasFrame.BANNER->R.string.canvas_frame_banner_23;CanvasFrame.CARD->R.string.canvas_frame_card_23;CanvasFrame.TALL->R.string.canvas_frame_tall_23})},most=3) {onPut(d.framed(it))}
    }
    FormGroup(stringResource(R.string.canvas_ground_23)) {
        colour(R.string.canvas_colour_23,g.color) {g.copy(color=it ?: g.color)};RowLine()
        colour(R.string.canvas_colour2_23,g.color2,true) {g.copy(color2=it)}
        if(g.color2!=null) {RowLine();slide(R.string.canvas_angle_23,g.angle,0..345,15,{plain(it)+"°"}) {g.copy(angle=it)}}
        RowLine();slide(R.string.canvas_opacity_23,g.alpha,0..100) {g.copy(alpha=it)}
        RowLine();slide(R.string.canvas_round_23,g.round,0..100) {g.copy(round=it)}
        RowLine();slide(R.string.canvas_edge_23,g.line.roundToInt(),0..40,label={plain(it)}) {g.copy(line=it.toDouble())}
        if(g.line>0) {RowLine();colour(R.string.canvas_edge_colour_23,g.lineColor) {g.copy(lineColor=it ?: g.lineColor)}}
    }
    FormGroup(stringResource(R.string.canvas_pattern_23)) {
        Segments(CanvasPattern.entries,g.pattern,{stringResource(when(it) {CanvasPattern.NONE->R.string.canvas_none_23;CanvasPattern.STARS->R.string.canvas_pattern_stars_23;CanvasPattern.DOTS->R.string.canvas_pattern_dots_23;CanvasPattern.LINES->R.string.canvas_pattern_lines_23
            CanvasPattern.GRID->R.string.canvas_pattern_grid_23;CanvasPattern.ORBITS->R.string.canvas_pattern_orbits_23;CanvasPattern.WAVES->R.string.canvas_pattern_waves_23})},most=4) {put(g.copy(pattern=it))}
        if(g.pattern!=CanvasPattern.NONE) {
            ColourRow(stringResource(R.string.canvas_pattern_colour_23),g.patternColor or (0xFF shl 24)) {x,moving->val a=Argb.alpha(g.patternColor);val n=g.copy(patternColor=((x ?: -1) and 0xFFFFFF) or (a shl 24));live(n);if(!moving)onSettle()}
            RowLine();slide(R.string.canvas_opacity_23,Argb.alpha(g.patternColor)*100/255,2..100) {g.copy(patternColor=(g.patternColor and 0xFFFFFF) or ((it*255/100) shl 24))}
            RowLine();slide(R.string.canvas_size_23,g.patternSize,30..300,10) {g.copy(patternSize=it)}
        }
    }
    FormGroup(stringResource(R.string.canvas_picture_ground_23),stringResource(R.string.canvas_picture_note_23)) {
        LinkRow(stringResource(if(g.picture.isEmpty()) R.string.canvas_picture_pick_23 else R.string.canvas_picture_change_23),glyph="image",onClick=onPicture)
        if(g.picture.isNotEmpty()) {RowLine();slide(R.string.canvas_shade_23,g.shade,0..90) {g.copy(shade=it)};RowLine();LinkRow(stringResource(R.string.canvas_picture_drop_23),glyph="trash") {put(g.copy(picture=""))}}
    }
    FormGroup {MenuRow(stringResource(R.string.canvas_door_23),DOORS.map {it.first},d.door,{k->stringResource(DOORS.firstOrNull {it.first==k}?.second ?: R.string.canvas_door_auto_23)},glyph="tap") {onPut(d.copy(door=it))}}
    Text(stringResource(R.string.canvas_clock_note_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
}

/** One piece: what it is, how it looks, and where it stands. */
@OptIn(ExperimentalLayoutApi::class)
@Composable private fun PartRows(p: CanvasPart,d: CanvasDesign,tab: Int,onTab: (Int)->Unit,onLive: (CanvasPart)->Unit,onSettle: ()->Unit,onPut: (CanvasPart)->Unit,onPicture: ()->Unit,/** The whole board anew, and the piece to hold after it. */ onBoard: (CanvasDesign,String?)->Unit,onLeave: ()->Unit) {
    val c=LocalPalette.current
    @Composable fun colour(title: Int,v: Int?,none: Boolean=false,make: (Int?)->CanvasPart)=ColourRow(stringResource(title),v,none) {x,moving->onLive(make(x));if(!moving)onSettle()}
    @Composable fun slide(title: Int,v: Int,r: IntRange,step: Int=1,label: @Composable (Int)->String={percentText(it)},make: (Int)->CanvasPart)=SlideRow(stringResource(title),v.coerceIn(r),r,step,label=label,onLive={onLive(make(it))}) {onLive(make(it));onSettle()}
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Glyph(p.kind.glyph,c.mint,Modifier.size(20.dp));Text(p.label(),Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=androidx.compose.ui.text.style.TextOverflow.Ellipsis);Pill(stringResource(R.string.setup_iqama_done_23),onLeave)
    }
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
        @Composable fun act(label: Int,g: String,on: Boolean=true,color: Color=c.mint,go: ()->Unit) {val name=stringResource(label);IconButton(go,Modifier.semantics {contentDescription=name},enabled=on) {Glyph(g,if(on) color else c.border,Modifier.size(22.dp))}}
        act(R.string.studio_duplicate_23,"copy",d.parts.size<CanvasDesign.MAX_PARTS) {val n=p.copy(id=UUID.randomUUID().toString(),x=(p.x+30).coerceAtMost(1000.0),y=(p.y+30).coerceAtMost(d.height));onBoard(d.copy(parts=d.parts+n),n.id)}
        act(R.string.canvas_front_23,"up",d.parts.last().id!=p.id) {onBoard(d.raised(p.id,1),null)};act(R.string.canvas_back_23,"down",d.parts.first().id!=p.id) {onBoard(d.raised(p.id,-1),null)}
        act(if(p.locked) R.string.canvas_unlock_23 else R.string.canvas_lock_23,"lock",color=if(p.locked) c.mint else c.secondary.copy(alpha=.55f)) {onPut(p.copy(locked=!p.locked))}
        act(R.string.studio_delete_23,"trash",color=accent("coral").ink) {onBoard(d.without(p.id),null);onLeave()}
    }
    Segments(listOf(0,1,2),tab,{stringResource(listOf(R.string.canvas_tab_what_23,R.string.canvas_tab_look_23,R.string.canvas_tab_where_23)[it])},onChange=onTab)
    val words=p.kind==CanvasKind.VALUE || p.kind==CanvasKind.TEXT
    when(tab) {
        0->{
            when(p.kind) {
                CanvasKind.VALUE->FormGroup {
                    MenuRow(stringResource(R.string.canvas_kind_value_23),CanvasValue.entries,p.value,{it.label()}) {onPut(p.copy(value=it))};RowLine()
                    Segments(CanvasSay.entries,p.say,{stringResource(when(it) {CanvasSay.VALUE->R.string.canvas_say_value_23;CanvasSay.NAME->R.string.canvas_say_name_23;CanvasSay.BOTH->R.string.canvas_say_both_23})}) {onPut(p.copy(say=it))}
                }
                CanvasKind.TEXT->FormGroup {OutlinedTextField(p.text,{onLive(p.copy(text=it.take(CanvasPart.MAX_TEXT)))},Modifier.fillMaxWidth().padding(vertical=8.dp),label={Text(stringResource(R.string.canvas_kind_text_23))},minLines=2,maxLines=6);DisposableEffect(p.id) {onDispose {onSettle()}}}
                CanvasKind.SIGN->FormGroup {FlowRow(Modifier.fillMaxWidth().padding(vertical=8.dp),horizontalArrangement=Arrangement.spacedBy(4.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {SIGNS.forEachIndexed {i,s->val name=stringResource(R.string.canvas_kind_sign_23)+" "+Counts.format(LocalContext.current,i+1L)
                    Box(Modifier.size(48.dp).clip(RoundedCornerShape(14.dp)).background(if(s==p.sign) c.selected else Color.Transparent).border(if(s==p.sign) 2.dp else 1.dp,if(s==p.sign) c.mint else c.border,RoundedCornerShape(14.dp)).selectable(s==p.sign,role=Role.RadioButton) {onPut(p.copy(sign=s))}.semantics {contentDescription=name},contentAlignment=Alignment.Center) {
                        Canvas(Modifier.size(24.dp)) {val k=size.width/24;drawIntoCanvas {it.nativeCanvas.save();it.nativeCanvas.scale(k,k);it.nativeCanvas.drawPath(LockSigns.path(s),android.graphics.Paint(1).apply {color=if(s==p.sign) c.mint.toArgbInt() else c.text.toArgbInt();style=android.graphics.Paint.Style.STROKE;strokeWidth=1.8f;strokeCap=android.graphics.Paint.Cap.ROUND;strokeJoin=android.graphics.Paint.Join.ROUND});it.nativeCanvas.restore()}}
                    }}}}
                CanvasKind.SHAPE->FormGroup {FlowRow(Modifier.fillMaxWidth().padding(vertical=8.dp),horizontalArrangement=Arrangement.spacedBy(6.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {CanvasShape.entries.forEach {s->
                    val name=stringResource(s.title);Box(Modifier.size(56.dp).clip(RoundedCornerShape(16.dp)).background(if(s==p.shape) c.selected else Color.Transparent).border(if(s==p.shape) 2.dp else 1.dp,if(s==p.shape) c.mint else c.border,RoundedCornerShape(16.dp)).selectable(s==p.shape,role=Role.RadioButton) {
                        // A line is long and thin; a shape made of one has room to be seen.
                        onPut(if(s==CanvasShape.LINE && p.shape!=s) p.copy(shape=s,w=500.0,h=CanvasPart.MIN) else if(p.shape==CanvasShape.LINE && s!=p.shape) p.copy(shape=s,w=200.0,h=min(200.0,d.height*.6)) else p.copy(shape=s))
                    }.semantics {contentDescription=name},contentAlignment=Alignment.Center) {Canvas(Modifier.size(30.dp)) {drawPath(CanvasArt.shape(s,size.width,size.height,30).asComposePath(),if(s==p.shape) c.mint else c.text,style=Stroke(1.8.dp.toPx()))}}}}}
                CanvasKind.BAR,CanvasKind.RING->FormGroup(note=stringResource(R.string.canvas_share_note_23)) {MenuRow(stringResource(R.string.canvas_share_23),CanvasValue.shares,p.value,{if(it==CanvasValue.PRAYER) stringResource(R.string.canvas_share_time_23) else it.label()}) {onPut(p.copy(value=it))}}
                CanvasKind.PICTURE->FormGroup(note=stringResource(R.string.canvas_picture_note_23)) {LinkRow(stringResource(R.string.canvas_picture_change_23),glyph="image",onClick=onPicture)}
                CanvasKind.DRAW->Text(stringResource(R.string.canvas_draw_done_23),color=c.secondary,fontSize=14.sp,lineHeight=21.sp)
            }
        }
        1->{
            if(words)FormGroup(stringResource(R.string.canvas_letters_23),if(p.live) stringResource(R.string.canvas_clock_note_23) else null) {
                if(!p.live) {
                    MenuRow(stringResource(R.string.canvas_font_23),LockFont.entries,p.font,{stringResource(when(it) {LockFont.ROUNDED->R.string.lock_font_rounded;LockFont.PLAIN->R.string.lock_font_plain;LockFont.SERIF->R.string.lock_font_serif;LockFont.NASKH->R.string.lock_font_naskh
                        LockFont.GEEZA->R.string.lock_font_geeza;LockFont.DAMASCUS->R.string.lock_font_damascus;LockFont.NILE->R.string.lock_font_nile})}) {onPut(p.copy(font=it))};RowLine()
                    SwitchRow(stringResource(R.string.canvas_bold_23),p.bold) {onPut(p.copy(bold=it))};RowLine()
                }
                Segments(CanvasAlign.entries,p.align,{stringResource(when(it) {CanvasAlign.START->R.string.canvas_align_start_23;CanvasAlign.CENTER->R.string.canvas_align_center_23;CanvasAlign.END->R.string.canvas_align_end_23})}) {onPut(p.copy(align=it))}
            }
            if(p.kind!=CanvasKind.PICTURE)FormGroup {
                colour(R.string.canvas_colour_23,p.color) {p.copy(color=it ?: p.color)}
                if(!p.live) {RowLine();colour(R.string.canvas_colour2_23,p.color2,true) {p.copy(color2=it)}}
            }
            FormGroup {
                slide(R.string.canvas_opacity_23,p.alpha,5..100) {p.copy(alpha=it)}
                if(p.kind==CanvasKind.SHAPE && p.shape!=CanvasShape.LINE) {RowLine();SwitchRow(stringResource(R.string.canvas_outline_23),p.line>0) {onPut(p.copy(line=if(it) 8.0 else 0.0))}}
                if(p.kind==CanvasKind.RING || p.kind==CanvasKind.DRAW || p.kind==CanvasKind.SIGN || p.kind==CanvasKind.PICTURE || p.kind==CanvasKind.SHAPE && (p.line>0 || p.shape==CanvasShape.LINE)) {
                    RowLine();slide(R.string.canvas_thick_23,p.line.roundToInt(),(if(p.kind==CanvasKind.PICTURE) 0 else 1)..80,label={plain(it)}) {p.copy(line=it.toDouble())}}
                if(p.kind==CanvasKind.BAR || p.kind==CanvasKind.PICTURE || p.kind==CanvasKind.SHAPE && p.shape==CanvasShape.RECT) {RowLine();slide(R.string.canvas_round_23,p.round,0..100) {p.copy(round=it)}}
                if(p.kind==CanvasKind.BAR || p.kind==CanvasKind.RING) {RowLine();slide(R.string.canvas_track_23,p.track,0..100) {p.copy(track=it)}}
                if(!p.live && p.kind!=CanvasKind.PICTURE) {RowLine();slide(R.string.canvas_shadow_23,p.shadow,0..100) {p.copy(shadow=it)}}
            }
        }
        else->{
            FormGroup {
                slide(R.string.canvas_width_23,(p.w/10).roundToInt(),2..150) {p.copy(w=it*10.0)};RowLine();slide(R.string.canvas_height_23,(p.h/d.height*100).roundToInt(),2..150) {p.copy(h=d.height*it/100)}
                if(!p.live) {RowLine();slide(R.string.canvas_turn_23,p.turn.roundToInt(),-180..180,label={plain(it)+"°"}) {p.copy(turn=it.toDouble())}}
            }
            FormGroup(stringResource(R.string.canvas_place_on_23)) {
                // Physical directions: a piece goes where its arrow points, in every language.
                androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides androidx.compose.ui.unit.LayoutDirection.Ltr) {Row(Modifier.fillMaxWidth().padding(vertical=8.dp),horizontalArrangement=Arrangement.SpaceEvenly) {
                    @Composable fun nudge(label: Int,turn: Float,dx: Int,dy: Int) {val name=stringResource(label);IconButton({onPut(p.copy(x=(p.x+dx).coerceIn(0.0,1000.0),y=(p.y+dy).coerceIn(0.0,d.height)))},Modifier.semantics {contentDescription=name}) {Canvas(Modifier.size(22.dp)) {
                        drawContext.transform.rotate(turn,center);val u=size.width/24;drawPath(androidx.compose.ui.graphics.Path().apply {moveTo(5*u,15*u);lineTo(12*u,8*u);lineTo(19*u,15*u)},c.mint,style=Stroke(2.2f*u,cap=androidx.compose.ui.graphics.StrokeCap.Round,join=androidx.compose.ui.graphics.StrokeJoin.Round))}}}
                    nudge(R.string.canvas_left_23,-90f,-5,0);nudge(R.string.canvas_up_23,0f,0,-5);nudge(R.string.canvas_down_23,180f,0,5);nudge(R.string.canvas_right_23,90f,5,0)
                }}
                RowLine();Row(horizontalArrangement=Arrangement.spacedBy(8.dp),modifier=Modifier.padding(vertical=6.dp)) {
                    Pill(stringResource(R.string.canvas_middle_across_23),{onPut(p.copy(x=500.0))},Modifier.weight(1f));Pill(stringResource(R.string.canvas_middle_down_23),{onPut(p.copy(y=d.height/2))},Modifier.weight(1f))
                }
                Pill(stringResource(R.string.canvas_fill_23),{onPut(p.copy(x=500.0,y=d.height/2,w=1000.0,h=d.height,turn=0.0))},Modifier.fillMaxWidth())
            }
        }
    }
}
private fun Color.toArgbInt()=android.graphics.Color.argb((alpha*255).toInt(),(red*255).toInt(),(green*255).toInt(),(blue*255).toInt())

/** Which board a widget on the screen is to wear. */
@Composable fun BoardChoice(prefs: Preferences,now: String?,onClose: ()->Unit,onMake: ()->Unit,onDone: (String)->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;val all=remember {CanvasStore.all(context)};val at=remember {Instant.now()}
    OverPage(stringResource(R.string.canvas_widget_23),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Text(stringResource(if(all.isEmpty()) R.string.canvas_none_yet_23 else R.string.canvas_choose_23),color=c.secondary,fontSize=14.sp,lineHeight=21.sp)
            all.forEach {d->
                val on=d.id==now
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(if(on) c.selected else c.surface).border(if(on) 2.dp else 1.dp,if(on) c.mint else c.border,RoundedCornerShape(24.dp)).selectable(on,role=Role.RadioButton) {onDone(d.id)}.padding(10.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).wall(false).padding(14.dp),contentAlignment=Alignment.Center) {Board(d,rememberBoard(d,prefs,at),Modifier.heightIn(max=160.dp).widthIn(max=300.dp),false)}
                    Text(d.title(context),Modifier.padding(top=8.dp),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                }
            }
            MainButton(stringResource(R.string.canvas_open_editor_23),"pencil",onClick=onMake);Spacer(Modifier.height(overBottom()))
        }
    }
}
