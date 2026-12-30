package org.najwa.app.ui

import android.content.Context
import android.view.accessibility.AccessibilityManager
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.ui.layout.layout
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.SaveableStateHolder
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import org.najwa.app.R
import org.najwa.core.*
import java.time.Duration
import java.time.Instant

/** The room the pages leave below their last line for the floating bar, and for the strip of the next prayer above it. */
val BAR_ROOM=84.dp
val STRIP_ROOM=52.dp

/**
 * Keep each scroll node with its own state and content. Never replace only the scroll state of a node that is still attached
 * during a navigation transition. [top] and [bottom]: the pages pass under the bars, and leave this room inside. [turns] brings
 * the page to its top; [onDown] says which way it moves, so the bar can step aside.
 */
@Composable fun ColumnScope.PageScroll(screen: Screen,wideHome: Boolean=true,top: Dp=0.dp,bottom: Dp=0.dp,turns: Int=0,onDown: (Boolean)->Unit={},
    stateHolder: SaveableStateHolder=rememberSaveableStateHolder(),content: @Composable ColumnScope.()->Unit) {
    LaunchedEffect(screen) {
        // Preserve a draft during configuration recreation, but clear it on leaving.
        if(screen!=Screen.CONTACT)stateHolder.removeState(Screen.CONTACT.name)
    }
    stateHolder.SaveableStateProvider(screen.name) {
        val scroll=rememberScrollState()
        val still=rememberStill()
        val entrance=remember {Animatable(1f)}
        val arrival=remember {Arrival(scroll.value>0)}
        LaunchedEffect(arrival) {arrival.bring()}
        LaunchedEffect(screen) {if(!still) {entrance.snapTo(.92f);entrance.animateTo(1f,tween(180))}}
        var turned by remember {mutableIntStateOf(turns)}
        LaunchedEffect(turns) {if(turns!=turned) {turned=turns;if(still) scroll.scrollTo(0) else scroll.animateScrollTo(0)}}
        val step=with(LocalDensity.current) {24.dp.roundToPx()}
        val say by rememberUpdatedState(onDown)
        LaunchedEffect(scroll) {
            var from=scroll.value
            snapshotFlow {scroll.value}.collect {v->
                if(v<step) {from=v;say(false)} else if(v>from+step) {from=v;say(true)} else if(v<from-step) {from=v;say(false)}
            }
        }
        // Home and the mushaf lie in two columns on a tablet or a wide window; the rest stays a comfortable width.
        val two=(screen==Screen.HOME && wideHome || screen==Screen.QURAN) && LocalConfiguration.current.screenWidthDp>=900
        Column(Modifier.weight(1f).widthIn(max=if(two)1120.dp else 640.dp).fillMaxWidth()
            // Each piece fades by itself: a fade of the page as one would draw it all twice, on a sheet of its own.
            .graphicsLayer {alpha=entrance.value;translationY=(1f-entrance.value)*80f;compositingStrategy=CompositingStrategy.ModulateAlpha}
            .verticalScroll(scroll).padding(horizontal=18.dp).padding(top=top,bottom=bottom)) {CompositionLocalProvider(LocalArrival provides arrival) {content()}}
    }
}

/** For TalkBack the bar keeps its whole shape: nothing moves away from a finger that is exploring the screen. */
private fun exploring(context: Context)=context.getSystemService(AccessibilityManager::class.java)?.let {it.isEnabled && it.isTouchExplorationEnabled}==true

/** The bar, and whether it is drawn [small]: read here, so that a page being scrolled is not drawn again for it. */
@Composable fun BottomBar(tab: Int,small: MutableState<Boolean>,countdown: WidgetPrayer?,now: Instant,p: Preferences,/** The page needs the strip's place, until it is scrolled. */ roomy: Boolean=false,onHome: ()->Unit,onTab: (Int)->Unit)=
    BottomNavigation(tab,small.value,countdown.takeIf {!roomy || small.value},now,p,onHome,{small.value=false},onTab)

/**
 * The bottom bar: five sections in a floating rounded bar. The open one widens into a tinted pill with its name; the others keep
 * their icon and a small name. On every page but home the strip of the next prayer stands above it. While the page is scrolled down
 * ([small]) both become one quiet row: the open section, and the strip beside it.
 */
@Composable fun BottomNavigation(tab: Int,small: Boolean=false,countdown: WidgetPrayer?=null,now: Instant=Instant.EPOCH,p: Preferences=Preferences(),onHome: ()->Unit={},onGrow: ()->Unit={},onTab: (Int)->Unit) {
    val context=LocalContext.current
    val still=rememberStill()
    val shrink=small && !exploring(context)
    val items=listOf(stringResource(R.string.en_tab_home) to "home",stringResource(R.string.tab_mushaf) to "mushaf",stringResource(R.string.tab_adhkar) to "beads",
        stringResource(R.string.tab_learn) to "learn",stringResource(R.string.en_tab_settings) to "settings")
    val time=if(still) 0 else 220
    Box(Modifier.fillMaxWidth().padding(start=12.dp,end=12.dp,top=10.dp,bottom=8.dp),contentAlignment=Alignment.BottomCenter) {
        AnimatedContent(shrink,Modifier.widthIn(max=640.dp).fillMaxWidth(),transitionSpec={fadeIn(tween(time)) togetherWith fadeOut(tween(time))},contentAlignment=Alignment.BottomCenter,label="bar") {tiny->
            if(tiny) Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(8.dp),verticalAlignment=Alignment.CenterVertically) {
                val (label,glyph)=items[tab.coerceIn(items.indices)]
                val c=LocalPalette.current
                Box(Modifier.size(52.dp).bar(c,26.dp).background(c.selected).clickable(role=Role.Button,onClickLabel=label,onClick=onGrow).semantics {contentDescription=label},contentAlignment=Alignment.Center) {Glyph(glyph,c.mint,Modifier.size(23.dp))}
                if(countdown!=null) NextPrayerBar(countdown,now,p,Modifier.weight(1f).height(52.dp),onHome)
            } else Column(verticalArrangement=Arrangement.spacedBy(6.dp)) {
                if(countdown!=null) NextPrayerBar(countdown,now,p,Modifier.fillMaxWidth().height(48.dp),onHome)
                Sections(items,tab,time,onTab)
            }
        }
    }
}
private fun Modifier.bar(c: Palette,radius: Dp): Modifier {
    val shape=RoundedCornerShape(radius)
    return shadow(if(c.dark)0.dp else 10.dp,shape,ambientColor=c.mint.copy(alpha=.25f),spotColor=c.mint.copy(alpha=.25f)).clip(shape).background(c.surface).border(1.dp,c.border,shape)
}

@Composable private fun Sections(items: List<Pair<String,String>>,tab: Int,time: Int,onTab: (Int)->Unit) {
    val c=LocalPalette.current
    val measurer=androidx.compose.ui.text.rememberTextMeasurer()
    val style=LocalTextStyle.current
    val density=LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxWidth().bar(c,26.dp).padding(5.dp)) {
        // Every name is written whole, in every language and at every size of text: where five do not fit, the open one alone is named.
        val scale=density.fontScale.coerceAtMost(1.5f)
        val inner=maxWidth-16.dp
        fun wide(text: String,size: Float,bold: Boolean)=with(density) {measurer.measure(text,style.copy(fontSize=(size*scale/density.fontScale).sp,fontWeight=if(bold)FontWeight.Bold else FontWeight.Normal),maxLines=1).size.width.toDp()}
        val open=wide(items[tab].first,13f,true)+22.dp+8.dp+22.dp
        val rest=items.filterIndexed {i,_->i!=tab}.map {maxOf(wide(it.first,11f,false)+6.dp,48.dp)}
        val named=open+rest.fold(0.dp) {a,b->a+b}<=inner
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(4.dp),verticalAlignment=Alignment.CenterVertically) {
            var next=0
            items.forEachIndexed {i,(label,glyph)->
                val selected=i==tab
                val weight by animateFloatAsState(if(selected)(if(named) open.value*1.05f else inner.value-4*48f).coerceAtLeast(48f) else if(named) rest[next].value else 48f,tween(time),label="tab")
                if(!selected)next++
                val fill by animateColorAsState(if(selected)c.selected else Color.Transparent,tween(time),label="tabFill")
                Row(Modifier.weight(weight).height((54f+(scale-1f).coerceAtLeast(0f)*20f).dp).clip(RoundedCornerShape(21.dp)).background(fill).selectable(selected=selected,role=Role.Tab) {onTab(i)}
                    .semantics {contentDescription=label},horizontalArrangement=Arrangement.Center,verticalAlignment=Alignment.CenterVertically) {
                    if(selected) {
                        Glyph(glyph,c.mint,Modifier.size(22.dp))
                        FitText(label,Modifier.padding(start=8.dp).weight(1f,false).clearAndSetSemantics {},color=c.mint,size=13f*scale/density.fontScale,bold=true)
                    } else Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(3.dp)) {
                        Glyph(glyph,c.secondary,Modifier.size(21.dp))
                        if(named)Text(label,Modifier.clearAndSetSemantics {},color=c.secondary,fontSize=(11f*scale/density.fontScale).sp,maxLines=1,softWrap=false,lineHeight=(15f*scale/density.fontScale).sp)
                    }
                }
            }
        }
    }
}

/** One line that is never cut: where it does not fit, its letters grow smaller, down to [least]; past that it takes a second line. */
@Composable fun FitText(text: String,modifier: Modifier=Modifier,color: Color=LocalPalette.current.text,size: Float=14f,bold: Boolean=false,least: Float=.6f,align: TextAlign?=null,style: androidx.compose.ui.text.TextStyle=LocalTextStyle.current) {
    // Measured against the room it is given, not against itself: when the room grows, as a tab opening does, the words grow with it.
    val measurer=androidx.compose.ui.text.rememberTextMeasurer()
    val density=LocalDensity.current
    fun wide(f: Float)=measurer.measure(text,style.copy(fontSize=(size*f).sp,fontWeight=if(bold)FontWeight.Bold else style.fontWeight),softWrap=false,density=density).size.width.coerceAtLeast(1)
    val whole=remember(text,size,bold,style,density) {wide(1f)}
    // Letters do not shrink evenly: the space between them stays, and Android enlarges small text more than large. So each
    // answer is measured again until it does fit.
    val answers=remember(text,size,bold,style,density) {HashMap<Int,Float>()}
    fun fitting(room: Int)=if(whole<=room) 1f else answers.getOrPut(room) {
        var f=room*.98f/whole
        for(i in 0 until 5) {if(f<=least)break;val w=wide(f);if(w<=room)break;f*=room*.98f/w}
        f.coerceAtLeast(least)
    }
    var fit by remember(text,size) {mutableFloatStateOf(1f)}
    val wrap=fit<=least
    Text(text,modifier.layout {m,room->
        if(room.hasBoundedWidth) {val f=fitting(room.maxWidth);if(kotlin.math.abs(f-fit)>.004f)fit=f}
        val placed=m.measure(room);layout(placed.width,placed.height) {placed.place(0,0)}
    },color=color,fontSize=(size*fit).sp,fontWeight=if(bold)FontWeight.Bold else null,maxLines=if(wrap) 3 else 1,softWrap=wrap,textAlign=align,style=style)
}

/** How much of a wait has passed. */
fun WidgetPrayer.passed(now: Instant): Float {
    val from=start ?: return 0f
    val whole=Duration.between(from,time).toMillis();if(whole<=0) return 0f
    return (Duration.between(from,now).toMillis().toFloat()/whole).coerceIn(0f,1f)
}

/** The next prayer above the bar, on every page but home: a touch goes home. */
@Composable fun NextPrayerBar(countdown: WidgetPrayer,now: Instant,p: Preferences,modifier: Modifier=Modifier,onHome: ()->Unit) {
    val c=LocalPalette.current
    val ink=c.stage(countdown.stage(now))
    // The strip has one height: larger words than it holds would be cut to a letter.
    val density=LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density,density.fontScale.coerceAtMost(1.3f))) {
        Row(modifier.bar(c,24.dp).clickable(role=Role.Button,onClick=onHome).padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Ring(eachSecond(now) {(countdown.passed(it)*120).toInt()/120f},ink,Modifier.size(24.dp),3.dp) {
                Image(androidx.compose.ui.res.painterResource(R.drawable.ic_najwa_mark),null,Modifier.size(13.dp),colorFilter=androidx.compose.ui.graphics.ColorFilter.tint(ink))
            }
            FitText(localizedPrayerName(countdown.prayer,countdown.moment,p),color=c.text,size=14f,bold=true)
            FitText(stringResource(when(countdown.phase) {CountdownPhase.IQAMA->R.string.system_to_iqama;CountdownPhase.PRAYER->R.string.widget_prayer_ends;else->R.string.system_to_adhan}),Modifier.weight(1f),color=c.secondary,size=12f)
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                SecondsLeft(countdown.time,now,p,ink)
            }
        }
    }
}
/** The only part of the strip that changes every second. */
@Composable private fun SecondsLeft(until: Instant,now: Instant,p: Preferences,ink: Color)=
    Text(p.digits.render(org.najwa.core.countdown(eachSecond(now) {Duration.between(it,until).seconds.coerceAtLeast(0)})),color=ink,fontSize=14.sp,fontWeight=FontWeight.Bold,maxLines=1,softWrap=false,style=LocalTextStyle.current.copy(fontFeatureSettings="tnum"))
/** The adhan this countdown belongs to: names Friday's noon as Jumu'ah in every phase. */
val WidgetPrayer.moment: Instant get()=if(phase==CountdownPhase.ADHAN) time else start ?: time
