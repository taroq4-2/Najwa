package org.najwa.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.AyahMarks
import org.najwa.app.platform.Counts
import org.najwa.app.platform.FamilyStore
import org.najwa.app.platform.Mushaf
import org.najwa.app.platform.MushafSearch
import org.najwa.app.platform.QuranStore
import org.najwa.app.platform.WorshipDay
import org.najwa.app.platform.WorshipRecorder
import org.najwa.app.platform.WorshipSettingsStore
import org.najwa.core.MushafText
import java.time.LocalDate
import java.time.YearMonth

/** Where the reader opens: a page, a verse to light there, by heart, or for a shared khatma. */
data class ReaderTarget(val page: Int,val verse: Int?=null,val memorise: Boolean=false,val family: String?=null,
    /** Opened to look a verse up, from the challenge or a lesson: the place of reading stays where it was. */ val look: Boolean=false)

/** A whole number in the person's digits. */
@Composable internal fun digits(v: Int)=Counts.format(LocalContext.current,v.toLong())
/** Digits of any script as 0 to 9, the rest left out. */
internal fun plainDigits(s: String)=s.mapNotNull {ch->Character.digit(ch,10).takeIf {it>=0}?.let {'0'+it}}.joinToString("")
/** «٣ مارس», in the app's language and digits. */
@Composable internal fun shortDay(day: LocalDate,skeleton: String="dMMMM")=dayText(LocalContext.current,day,skeleton)
private val datePatterns=java.util.concurrent.ConcurrentHashMap<Pair<java.util.Locale,String>,String>()
internal fun dayText(context: android.content.Context,day: LocalDate,skeleton: String="dMMMM"): String {
    val locale=context.resources.configuration.locales[0]
    // Android works a pattern out slowly, and it never changes for a language.
    val pattern=datePatterns.getOrPut(locale to skeleton) {android.text.format.DateFormat.getBestDateTimePattern(locale,skeleton)}
    return Counts.digits(context,day.format(java.time.format.DateTimeFormatter.ofPattern(pattern,locale)))
}

/** A surah's name as the person reads it. */
@Composable internal fun title(s: Mushaf.Surah)=if(LocalConfiguration.current.locales[0].language=="ar") s.name else s.latin

/** «ربع الحزب ١٢», as the margin of the mushaf says it. */
@Composable internal fun hizbLabel(quarter: Int): String = stringResource(when(quarter%4) {
    1 -> R.string.hizb_1
    2 -> R.string.hizb_2
    3 -> R.string.hizb_3
    else -> R.string.hizb_0
},digits(quarter/4+1))

/** The four colours of highlighting: gold, green, blue and rose. */
/** The gold of «you are here» and of a finished day: a filling or a frame, never small words on a light page. */
private val goldMark=Color(0xFFD9A441)
internal val markColours=listOf(Color(0xFFE9C46A),Color(0xFF52B788),Color(0xFF4EA8DE),Color(0xFFE5989B))

/** A verse as it is copied and shared: its text, then where it is. */
internal fun cited(d: Mushaf.Data,verse: Int): String {
    val v=d.verses[verse]
    return "${d.displayText(v)}\n[${d.surahs[v.sura-1].name}: ${Mushaf.arabicDigits(v.aya)}]"
}
internal fun copyText(context: android.content.Context,text: String,said: Int) {
    context.getSystemService(android.content.ClipboardManager::class.java)?.setPrimaryClip(android.content.ClipData.newPlainText("najwa",text))
    android.widget.Toast.makeText(context,context.say(said),android.widget.Toast.LENGTH_SHORT).show()
}
internal fun shareText(context: android.content.Context,text: String) {
    runCatching {context.startActivity(android.content.Intent.createChooser(
        android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain").putExtra(android.content.Intent.EXTRA_TEXT,text),null))}
}

/** The app's colours on a page of the mushaf, so the index looks at home inside the reader. */
internal fun ReadingColors.palette()=Palette(page,band,ink,muted,frame,marker,accentInk,marker,frame,frame,page.luminance()<.4f)

/** The mushaf of the device, read once away from the interface. */
@Composable internal fun rememberMushaf(): Mushaf.Data? {
    val context=LocalContext.current
    val data by produceState<Mushaf.Data?>(null) {value=withContext(Dispatchers.IO) {runCatching {Mushaf.load(context)}.getOrNull()}}
    // The first search builds a normalised index of every verse; it is prepared quietly.
    LaunchedEffect(data) {data?.let {d->withContext(Dispatchers.Default) {runCatching {MushafSearch.warm(d)}}}}
    return data
}

/** A thin bar that fills from where reading begins. */
@Composable internal fun ProgressLine(value: Float,color: Color,modifier: Modifier=Modifier,height: Dp=8.dp) {
    val shown by animateFloatAsState(value.coerceIn(0f,1f),tween(300),label="line")
    Box(modifier.fillMaxWidth().height(height).clip(CircleShape).background(LocalPalette.current.track)) {
        Box(Modifier.fillMaxWidth(shown).fillMaxHeight().background(color,CircleShape))
    }
}

/** A ring around a number. */
@Composable internal fun RingOf(value: Float,color: Color,size: Dp,width: Dp,modifier: Modifier=Modifier,content: @Composable ColumnScope.()->Unit) {
    val track=LocalPalette.current.track
    val shown by animateFloatAsState(value.coerceIn(0f,1f),tween(400),label="ring")
    Box(modifier.size(size),contentAlignment=Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val w=width.toPx();val r=this.size.minDimension/2-w/2
            val at=Offset(center.x-r,center.y-r);val box=Size(r*2,r*2)
            drawArc(track,0f,360f,false,at,box,style=Stroke(w))
            if(shown>0f)drawArc(color,-90f,360f*shown,false,at,box,style=Stroke(w,cap=StrokeCap.Round))
        }
        Column(horizontalAlignment=Alignment.CenterHorizontally,content=content)
    }
}

@Composable internal fun SectionTitle(text: String,modifier: Modifier=Modifier) =
    Text(text,modifier.semantics {heading()},color=LocalPalette.current.text,fontSize=16.sp,fontWeight=FontWeight.Bold)

@Composable internal fun LinkRow(glyph: String,title: String,detail: String?=null,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button,onClick=onClick).heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically,
        horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Glyph(glyph,c.mint,Modifier.size(19.dp))
        Column(Modifier.weight(1f)) {
            Text(title,color=c.text,fontSize=14.sp,fontWeight=FontWeight.Medium)
            if(detail!=null)Text(detail,color=c.secondary,fontSize=12.sp)
        }
        Glyph("chevron",c.secondary,Modifier.size(15.dp))
    }
}

/** Something to press, and a menu when it is pressed long. */
@OptIn(ExperimentalFoundationApi::class)
@Composable internal fun WithMenu(items: @Composable ColumnScope.(()->Unit)->Unit,onClick: ()->Unit,modifier: Modifier=Modifier,content: @Composable ()->Unit) {
    var open by remember {mutableStateOf(false)}
    Box {
        Box(modifier.combinedClickable(onClick=onClick,onLongClick={open=true},onLongClickLabel=stringResource(R.string.menu_more),role=Role.Button)) {content()}
        DropdownMenu(open,{open=false}) {items {open=false}}
    }
}
@Composable private fun PinItem(surah: Int,done: ()->Unit) {
    val context=LocalContext.current
    val on=surah in AyahMarks.pinned(context)
    DropdownMenuItem({Text(stringResource(if(on) R.string.mushaf_unpin else R.string.mushaf_pin))},{AyahMarks.togglePin(context,surah);done()},
        leadingIcon={Glyph("pushpin",LocalPalette.current.secondary,Modifier.size(18.dp))})
}

/** Questions about a surah, only where there are enough of them. */
@Composable private fun AskItem(surah: Int,done: ()->Unit) {
    QuizWeigh();val door=LocalQuizDoor.current
    if(surah in QuizModel.surahs)DropdownMenuItem({Text(stringResource(R.string.link_surah_ask))},{done();door.about(surah,null)},leadingIcon={Glyph("trophy",LocalPalette.current.secondary,Modifier.size(18.dp))})
}

/** The four parts of the mushaf tab, in the order of their tabs. */
private enum class QuranPart(val label: Int) {KHATMA(R.string.q19_tab_khatma),SURAHS(R.string.index_surahs),JUZ(R.string.q19_tab_juz),MARKS(R.string.mushaf_marks),HIFZ(R.string.h21_tab)}

/**
 * The mushaf tab: the search, then where you stopped with what is left of the khatma, then four parts under one
 * row of tabs: the khatma (its map, the day's portion, the reward and the shared khatmas), surahs, juz and marks.
 */
@Composable fun QuranScreen(onOpen: (ReaderTarget)->Unit,onFamily: (String?)->Unit={},onStats: ()->Unit={},onSettings: ()->Unit={},onTahfiz: ()->Unit={},onTahfizStudent: (String)->Unit={}) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val d=rememberMushaf()
    var query by rememberSaveable {mutableStateOf("")}
    BackHandler(query.isNotEmpty()) {query=""}
    Row(verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {PageHeading(stringResource(R.string.mushaf_title),stringResource(R.string.mushaf_intro))}
        val settingsLabel=stringResource(R.string.quran_settings)
        Box(Modifier.padding(top=20.dp).size(48.dp).clip(CircleShape).clickable(role=Role.Button,onClick=onSettings).semantics {contentDescription=settingsLabel},
            contentAlignment=Alignment.Center) {Glyph("settings",c.text,Modifier.size(22.dp))}
    }
    SearchField(query) {query=it}
    Spacer(Modifier.height(14.dp))
    when {
        d==null -> Text(stringResource(R.string.mushaf_loading),color=c.secondary,fontSize=14.sp,modifier=Modifier.fillMaxWidth().padding(40.dp),textAlign=TextAlign.Center)
        query.isNotBlank() -> MushafResults(d,query,onOpen)
        else -> {
            var marks by remember {mutableIntStateOf(0)}
            // Any change to the khatma (the portion, a page set by hand) redraws everything that depends on it.
            var version by remember {mutableIntStateOf(0)}
            OnResume {version++}
            val q=remember(version) {QuranStore.read(context)}
            val ui=remember {context.getSharedPreferences("quran_hub",android.content.Context.MODE_PRIVATE)}
            var part by remember {mutableStateOf(QuranPart.entries.getOrElse(ui.getInt("part",0)) {QuranPart.KHATMA})}
            fun choose(p: QuranPart) {part=p;ui.edit().putInt("part",p.ordinal).apply()}
            val wide=LocalConfiguration.current.screenWidthDp>=900
            // A tablet or a wide window: the khatma on one side, the index on the other.
            if(wide) Row(horizontalArrangement=Arrangement.spacedBy(22.dp)) {
                Column(Modifier.weight(1f)) {
                    KhatmaHero(d,q,onOpen,version)
                    KhatmaPart(d,q,onOpen,onFamily,onStats) {version++}
                }
                Column(Modifier.weight(1f)) {
                    val index=QuranPart.entries.drop(1)
                    PartTabs(index,if(part==QuranPart.KHATMA) QuranPart.SURAHS else part,::choose)
                    if(part==QuranPart.HIFZ) HifzPart(onTahfiz,onTahfizStudent)
                    else IndexPart(d,q,if(part==QuranPart.KHATMA) QuranPart.SURAHS else part,marks,onOpen) {marks++}
                }
            } else {
                KhatmaHero(d,q,onOpen,version)
                PartTabs(QuranPart.entries,part,::choose)
                // From any part, one tap back to the page left open.
                if(part!=QuranPart.KHATMA)Resume(d,version,onOpen)
                Arriving {
                    if(part==QuranPart.KHATMA)KhatmaPart(d,q,onOpen,onFamily,onStats) {version++}
                    else Part(true) {if(part==QuranPart.HIFZ) HifzPart(onTahfiz,onTahfizStudent) else IndexPart(d,q,part,marks,onOpen) {marks++}}
                }
            }
            Text(stringResource(R.string.mushaf_source),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=12.dp))
        }
    }
}

@Composable private fun SearchField(query: String,onChange: (String)->Unit) {
    val c=LocalPalette.current
    val close=stringResource(R.string.common_close)
    OutlinedTextField(query,{onChange(it.take(80))},singleLine=true,modifier=Modifier.fillMaxWidth(),shape=RoundedCornerShape(18.dp),
        placeholder={Text(stringResource(R.string.mushaf_search_all),fontSize=14.sp,color=c.secondary)},
        leadingIcon={Glyph("search",c.secondary,Modifier.size(18.dp))},
        trailingIcon=if(query.isEmpty()) null else {{Box(Modifier.size(48.dp).clip(CircleShape).clickable {onChange("")}.semantics {contentDescription=close},contentAlignment=Alignment.Center) {
            Glyph("close",c.secondary,Modifier.size(16.dp))}}},
        colors=OutlinedTextFieldDefaults.colors(focusedBorderColor=c.mint,unfocusedBorderColor=c.border,focusedTextColor=c.text,unfocusedTextColor=c.text,cursorColor=c.mint,
            focusedContainerColor=c.surface,unfocusedContainerColor=c.surface))
}

/** One row of tabs, each the same width, the chosen one filled. */
@Composable private fun PartTabs(parts: List<QuranPart>,part: QuranPart,onChoose: (QuranPart)->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(20.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(20.dp)).padding(4.dp),
        horizontalArrangement=Arrangement.spacedBy(4.dp)) {
        parts.forEach {p->
            val on=p==part
            Box(Modifier.weight(stringResource(p.label).length.coerceIn(5,12).toFloat()).heightIn(min=48.dp).clip(RoundedCornerShape(16.dp)).background(if(on) c.green else Color.Transparent)
                .clickable(role=Role.Tab) {onChoose(p)}.semantics {selected=on}.padding(horizontal=4.dp),contentAlignment=Alignment.Center) {
                FitText(stringResource(p.label),color=if(on) c.bg else c.text,size=13f,bold=on,align=TextAlign.Center)
            }
        }
    }
}

@Composable private fun IndexPart(d: Mushaf.Data,q: QuranStore.State,part: QuranPart,marks: Int,onOpen: (ReaderTarget)->Unit,onMarks: ()->Unit) {
    when(part) {
        QuranPart.SURAHS -> {AtHand(d,marks,onOpen,onMarks);SurahList(d,onOpen,onMarks,q.page)}
        QuranPart.JUZ -> JuzList(d,onOpen,q.page)
        else -> MarksOf(d,onOpen,onMarks)
    }
}

/** One line back to the page left open. */
@Composable private fun Resume(d: Mushaf.Data,version: Int,onOpen: (ReaderTarget)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val last=remember(version) {QuranStore.lastViewed(context)}
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onOpen(ReaderTarget(last))}.heightIn(min=52.dp).padding(horizontal=16.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Glyph("mushaf",c.mint,Modifier.size(19.dp))
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.mushaf_continue),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                Text(title(d.surahsOn(last).last())+" · "+digits(last),color=c.secondary,fontSize=12.sp)
            }
            Glyph("chevron",c.secondary,Modifier.size(15.dp))
        }
    }
}
/** Where you stopped, the way back, and what is left of the khatma in three numbers. */
@Composable private fun KhatmaHero(d: Mushaf.Data,q: QuranStore.State,onOpen: (ReaderTarget)->Unit,version: Int) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val last=remember(version) {QuranStore.lastViewed(context)}
    val khatmaPage=(q.page+1).coerceIn(1,Mushaf.PAGES)
    val left=Mushaf.PAGES-q.page
    val juzLeft=remember(q.page) {(1..30).count {j->juzShare(d,j,q.page)<1f}}
    val finish=remember(q,version) {QuranStore.finishDate(context,WorshipDay.today(context))}
    val jade=c.accent==org.najwa.core.Accent.JADE.shades
    val hero=Brush.linearGradient(if(!jade) (if(c.dark) listOf(c.accent.nightEnd,c.accent.nightStart) else listOf(c.accent.dayStart,Color(0xFFFBFAF4)))
        else if(c.dark) listOf(Color(0xFF184B3C),Color(0xFF0E2D26)) else listOf(Color(0xFFDDF2E6),Color(0xFFF7FBF8)))
    Column(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(28.dp)).background(hero).border(1.dp,c.green.copy(alpha=.35f),RoundedCornerShape(28.dp))
        .padding(18.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.mushaf_stopped),color=c.mint,fontSize=12.sp,fontWeight=FontWeight.Bold)
                FitText(d.surahsOn(last).last().name,color=c.text,size=32f,style=LocalTextStyle.current.copy(fontFamily=QuranFont))
                Text(stringResource(R.string.q19_page_juz_hizb,digits(last),digits(d.juzOf(last)),digits(d.hizbOf(last))),color=c.secondary,fontSize=13.sp)
            }
            RingOf(q.page/Mushaf.PAGES.toFloat(),c.green,if(largeType()) 112.dp else 88.dp,8.dp) {
                Text(percentText(q.page*100/Mushaf.PAGES),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)
                FitText(stringResource(R.string.quran_of_khatma),Modifier.widthIn(max=if(largeType()) 84.dp else 66.dp),color=c.secondary,size=10f,align=TextAlign.Center)
            }
        }
        // What is left, at a glance: pages, juz and the day it ends at this pace.
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).clip(RoundedCornerShape(18.dp)).background(c.surface.copy(alpha=if(c.dark) .45f else .8f)).padding(vertical=10.dp)) {
            Fact(digits(left),stringResource(R.string.q19_stat_pages_left_23),Modifier.weight(1f))
            VerticalDivider(color=c.border)
            Fact(digits(juzLeft),stringResource(R.string.q19_stat_juz_left_23),Modifier.weight(1f))
            VerticalDivider(color=c.border)
            Fact(shortDay(finish,"dMMM"),stringResource(R.string.q19_stat_finish),Modifier.weight(1f))
        }
        Button(onClick={onOpen(ReaderTarget(last))},modifier=Modifier.fillMaxWidth().heightIn(min=52.dp),shape=RoundedCornerShape(18.dp),
            colors=solidColors()) {
            Glyph("mushaf",androidx.compose.material3.LocalContentColor.current,Modifier.size(18.dp));Spacer(Modifier.width(8.dp))
            Text(stringResource(R.string.mushaf_continue),fontSize=16.sp,fontWeight=FontWeight.Bold)
        }
        if(q.page>0 && last!=khatmaPage)Action(stringResource(R.string.mushaf_to_khatma,digits(khatmaPage)),Modifier.fillMaxWidth()) {onOpen(ReaderTarget(khatmaPage))}
    }
}
@Composable private fun Fact(value: String,label: String,modifier: Modifier) {
    val c=LocalPalette.current
    Column(modifier.padding(horizontal=4.dp),horizontalAlignment=Alignment.CenterHorizontally) {
        Text(value,color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,maxLines=1)
        FitText(label,color=c.secondary,size=11f,align=TextAlign.Center)
    }
}

/** How much of juz [j] lies before [page] (the last page read of the khatma): 0 to 1. */
internal fun juzShare(d: Mushaf.Data,j: Int,page: Int): Float {
    val start=d.pageOfJuz(j);val end=if(j<30) d.pageOfJuz(j+1)-1 else Mushaf.PAGES
    // A juz that begins in the middle of a page shares that page with the one before.
    val last=end.coerceAtLeast(start)
    return ((page-start+1).toFloat()/(last-start+1)).coerceIn(0f,1f)
}

/** The khatma part: its map, the day's portion, the reward, the shared khatmas and the pages due for review. */
@Composable private fun KhatmaPart(d: Mushaf.Data,q: QuranStore.State,onOpen: (ReaderTarget)->Unit,onFamily: (String?)->Unit,onStats: ()->Unit,onChanged: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    // The juz just finished, for a moment of joy and whoever wants to tell it.
    val done=(1..30).lastOrNull {org.najwa.core.juzPages(it).last<=q.page} ?: 0
    if(done in 1..29 && q.page-org.najwa.core.juzPages(done).last<3) {
        val gold=accent("amber");val told=stringResource(R.string.juz_done_share_23,digits(done));val share=stringResource(R.string.share_text)
        Row(Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(22.dp)).background(gold.tint).padding(start=16.dp,end=6.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Glyph("sparkle",gold.ink,Modifier.size(20.dp))
            Text(stringResource(R.string.juz_done_23,digits(done)),Modifier.weight(1f).padding(vertical=12.dp),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
            Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.Button) {shareText(context,told)}.semantics {contentDescription=share},contentAlignment=Alignment.Center) {Glyph("share",gold.ink,Modifier.size(19.dp))}
        }
    }
    Part(true) {JuzMap(d,q.page,onOpen)}
    Part(true) {WirdCard(q,onStats,onChanged)}
    Part(true) {PonderCard(d,q.page)}
    Part(true) {RewardCard(q,onStats)}
    // Shared khatmas: this phone's share, or the way to begin one.
    val families=remember {FamilyStore.all(context)}
    if(families.isEmpty())Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onFamily(null)}.padding(14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            IconBadge("family",accent("amber"),40)
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.family_title),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(R.string.family_intro_short),color=c.secondary,fontSize=12.sp)
            }
            Glyph("chevron",c.secondary,Modifier.size(16.dp))
        }
    } else {
        Row(verticalAlignment=Alignment.CenterVertically) {
            SectionTitle(stringResource(R.string.family_title),Modifier.weight(1f))
            TextButton(onClick={onFamily(null)}) {Text(stringResource(R.string.family_all),color=c.mint)}
        }
        families.take(2).forEach {FamilyRow(it) {onFamily(it.id)}}
        Spacer(Modifier.height(4.dp))
    }
    Part(true) {Reviews(d,onOpen)}
}

/** Thirty cells, one per juz, filled as far as the khatma has come; a touch opens the juz. */
@Composable private fun JuzMap(d: Mushaf.Data,page: Int,onOpen: (ReaderTarget)->Unit) {
    val c=LocalPalette.current
    val done=(1..30).count {juzShare(d,it,page)>=1f}
    val current=(1..30).firstOrNull {juzShare(d,it,page)<1f}
    val gold=goldMark
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                SectionTitle(stringResource(R.string.q19_map_title),Modifier.weight(1f).padding(end=10.dp))
                Text(stringResource(R.string.family_done,digits(done),digits(30)),color=c.secondary,fontSize=12.sp)
            }
            (1..30).chunked(6).forEach {row->
                Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                    row.forEach {j->
                        val share=juzShare(d,j,page)
                        val here=j==current
                        val label=stringResource(R.string.juz,digits(j));val percent=percentText((share*100).toInt())
                        Box(Modifier.weight(1f).aspectRatio(1.15f).clip(RoundedCornerShape(12.dp)).background(c.track)
                            .then(if(here) Modifier.border(2.dp,c.amber,RoundedCornerShape(12.dp)) else Modifier)
                            .clickable(role=Role.Button) {onOpen(ReaderTarget(d.pageOfJuz(j),d.quarterStarts[(j-1)*8]))}
                            .semantics {contentDescription="$label $percent"},contentAlignment=Alignment.Center) {
                            // The fill rises from the bottom, as a vessel fills.
                            if(share>0f)Box(Modifier.fillMaxWidth().fillMaxHeight(share).align(Alignment.BottomCenter).background(if(share>=1f) c.green else c.green.copy(alpha=.45f)))
                            Text(digits(j),color=if(share>=1f) c.bg else c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                        }
                    }
                }
            }
            Row(horizontalArrangement=Arrangement.spacedBy(14.dp),verticalAlignment=Alignment.CenterVertically) {
                Legend(c.green,stringResource(R.string.q19_map_done))
                Legend(gold,stringResource(R.string.q19_map_now),ring=true)
                Legend(c.track,stringResource(R.string.q19_map_left))
            }
        }
    }
}
@Composable private fun Legend(color: Color,label: String,ring: Boolean=false) {
    val c=LocalPalette.current
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(11.dp).clip(RoundedCornerShape(3.dp)).then(if(ring) Modifier.border(2.dp,color,RoundedCornerShape(3.dp)) else Modifier.background(color)))
        Text(label,color=c.secondary,fontSize=11.sp)
    }
}

/**
 * The hoped-for reward of reading, by the approved rule of ten hasanat a letter (At-Tirmidhi 2910): today, this
 * khatma so far, what finishing it adds, and a whole khatma. Shown only while the worship companion is on and the
 * page letter table is bundled; the figures are a hope, never a promise, and the card says so.
 */
@Composable private fun RewardCard(q: QuranStore.State,onStats: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val companion=remember {WorshipSettingsStore.read(context).enabled}
    if(!companion)return
    val table=remember {org.najwa.app.platform.QuranPageLetters.table(context)} ?: return
    val per=org.najwa.core.WorshipCatalog.rule("quran.letters")?.outcomes?.firstOrNull()?.quantity ?: return
    val today by produceState<Long?>(null,q) {value=withContext(Dispatchers.Default) {runCatching {org.najwa.app.platform.DaySnapshot.get(context).sources.quran}.getOrNull()}}
    val whole=remember {table.sum().toLong()}
    val read=remember(q.page) {table.take(q.page).sum().toLong()}
    val gold=accent("amber")
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                IconBadge("star",gold,40)
                Column(Modifier.weight(1f)) {
                    SectionTitle(stringResource(R.string.q19_reward_title),Modifier)
                    Text(stringResource(R.string.q19_reward_rule),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
                }
            }
            // Today's reading first, the largest number: what the person did, not what is possible.
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(gold.tint).clickable(role=Role.Button,onClick=onStats).padding(14.dp),
                verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.q19_reward_today),color=gold.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
                    Text(today?.let {context.say(R.string.mushaf_hasanat,Counts.format(context,it))} ?: "…",color=c.text,fontSize=22.sp,fontWeight=FontWeight.Bold)
                }
                Glyph("chevron",gold.ink,Modifier.size(15.dp))
            }
            fun hoped(n: Long)=context.say(R.string.mushaf_hasanat,Counts.format(context,n))
            // Before the first page of a khatma, a whole khatma says it all.
            if(read>0) {
                RewardLine(stringResource(R.string.q19_reward_khatma),hoped(read*per),Counts.letters(context,read))
                ProgressLine(read/whole.toFloat(),goldMark,height=6.dp)
                RewardLine(stringResource(R.string.q19_reward_left),hoped((whole-read)*per),Counts.letters(context,whole-read))
            }
            RewardLine(stringResource(R.string.q19_reward_whole),hoped(whole*per),Counts.letters(context,whole))
            if(q.khatmas>0)Text(stringResource(R.string.q19_khatmas_done,digits(q.khatmas)),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.q19_reward_note),color=c.secondary,fontSize=11.sp,lineHeight=17.sp)
        }
    }
}
@Composable private fun RewardLine(label: String,value: String,detail: String) {
    val c=LocalPalette.current
    Row(verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(label,color=c.text,fontSize=14.sp,fontWeight=FontWeight.Medium)
            Text(detail,color=c.secondary,fontSize=11.sp)
        }
        Text(value,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
    }
}

/** The surahs kept at hand, then those opened last. */
@Composable private fun AtHand(d: Mushaf.Data,marks: Int,onOpen: (ReaderTarget)->Unit,onMarks: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val pinned=remember(marks) {AyahMarks.pinned(context)}
    val hand=remember(marks) {pinned+AyahMarks.recent(context).filter {it !in pinned}}
    if(hand.isNotEmpty())Column(Modifier.padding(bottom=12.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
        SectionTitle(stringResource(R.string.mushaf_at_hand),Modifier)
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            hand.forEach {n->
                val s=d.surahs[n-1]
                WithMenu({close->PinItem(n) {close();onMarks()};AskItem(n,close)},{AyahMarks.opened(context,n);onMarks();onOpen(ReaderTarget(s.page,s.start))},
                    Modifier.clip(CircleShape).background(c.surface).border(1.dp,c.border,CircleShape)) {
                    Row(Modifier.heightIn(min=48.dp).padding(horizontal=15.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
                        Glyph(if(n in pinned) "pushpin" else "clock",if(n in pinned) c.amber else c.secondary,Modifier.size(14.dp))
                        Text(title(s),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Medium)
                    }
                }
            }
        }
        if(pinned.isEmpty())Text(stringResource(R.string.mushaf_pin_hint),color=c.secondary,fontSize=12.sp)
    }
}

/** The day's portion: how much was read, what was read elsewhere, and the plan. */
@Composable private fun WirdCard(q: QuranStore.State,onStats: ()->Unit,onChanged: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val today=remember {WorshipDay.today(context)}
    // Read again after every change here, also one that leaves the khatma where it was.
    var version by remember {mutableIntStateOf(0)}
    val changed={version++;onChanged()}
    val read=remember(version) {QuranStore.today(context,today)}
    val streak=remember(version) {QuranStore.streak(context,today)}
    val companion=remember {WorshipSettingsStore.read(context).enabled}
    val canUndo=remember(version) {companion && WorshipRecorder.lastQuranRange(context)!=null}
    var plan by rememberSaveable {mutableStateOf(false)}
    var pageDialog by rememberSaveable {mutableStateOf(false)}
    var menu by remember {mutableStateOf(false)}
    var message by remember {mutableStateOf<String?>(null)}
    var outside by remember {mutableStateOf<Int?>(null)}
    fun add(pages: Int,sure: Boolean=false) {
        // Right after reading in the mushaf, ask first, so the same reading is not counted twice.
        if(!sure && QuranStore.recentMushafPages(context)>0) {outside=pages;return}
        val next=QuranStore.addPages(context,pages,today)
        message=if(next.khatmas>q.khatmas)context.say(R.string.quran_khatma_done)
            else if(read<next.goal && QuranStore.today(context,today)>=next.goal)context.say(R.string.quran_goal_done) else null
        changed()
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(11.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                SectionTitle(stringResource(R.string.day_wird_title),Modifier.weight(1f))
                if(streak>1)Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(5.dp)) {
                    Glyph("flame",accent("coral").ink,Modifier.size(16.dp))
                    Text(stringResource(R.string.streak_days,digits(streak)),color=accent("coral").ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
                }
            }
            ProgressLine(read/q.goal.toFloat(),if(read>=q.goal) c.green else accent("teal").ink)
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.quran_today_pages,digits(read),Counts.pages(context,q.goal)),Modifier.weight(1f),color=c.text,fontSize=13.sp)
                val end=remember(q,version) {QuranStore.finishDate(context,today)}
                Text(stringResource(R.string.mushaf_plan_finish,shortDay(end)),Modifier.weight(1f),color=c.secondary,fontSize=12.sp,textAlign=TextAlign.End)
            }
            message?.let {Text(it,color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)}
            if(read>=q.goal)QuizAfterWird()
            // Reading in the app's mushaf records itself; these buttons are for a printed mushaf or memory.
            Text(stringResource(R.string.quran_add_outside),color=c.secondary,fontSize=12.sp)
            Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                // A left-to-right mark keeps the plus before the number in Arabic layouts.
                listOf(1,2,5,10).forEach {n->OptionButton("‎+${digits(n)}",false,Modifier.weight(1f)) {add(n)}}
                val more=stringResource(R.string.menu_more)
                Box {
                    OptionButton("•••",false,Modifier.width(58.dp).semantics {contentDescription=more}) {menu=true}
                    DropdownMenu(menu,{menu=false}) {
                        DropdownMenuItem({Text(stringResource(R.string.quran_add_juz))},{menu=false;add(QuranStore.wholeJuz(context))})
                        DropdownMenuItem({Text(stringResource(R.string.quran_set_page))},{menu=false;pageDialog=true})
                        DropdownMenuItem({Text(stringResource(R.string.quran_undo))},{menu=false;QuranStore.undoLast(context,today);message=null;changed()},enabled=canUndo)
                    }
                }
            }
            HorizontalDivider(color=c.border)
            LinkRow("chart",stringResource(R.string.stats_title),stringResource(R.string.quran_week_23,digits(remember(version) {QuranStore.pagesOver(context,7,today)})),onStats)
            // A plan whose date has passed says so, instead of promising to finish on time.
            val passed=remember(q,version) {QuranStore.planPassed(context,today)}
            LinkRow("calendar",stringResource(R.string.mushaf_plan_title),if(passed) stringResource(R.string.plan_passed)
                else stringResource(R.string.mushaf_plan_pages,digits(q.goal))) {plan=true}
        }
    }
    outside?.let {pages->
        AlertDialog(onDismissRequest={outside=null},
            text={Text(stringResource(R.string.quran_recent_mushaf,Counts.pages(context,QuranStore.recentMushafPages(context))))},
            confirmButton={TextButton(onClick={outside=null;add(pages,true)}) {Text(stringResource(R.string.quran_add_anyway))}},
            dismissButton={TextButton(onClick={outside=null}) {Text(stringResource(R.string.action_cancel))}})
    }
    if(plan)AlertDialog(onDismissRequest={plan=false},title={Text(stringResource(R.string.mushaf_plan_title))},
        text={Column(Modifier.verticalScroll(rememberScrollState())) {
            // The same khatma plan as in Settings and the mushaf.
            KhatmaPlanPicker(q.goal,appPlanColors()) {org.najwa.app.platform.DayWidget.update(context);changed()}
            Text(stringResource(R.string.plan_adaptive_note),color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(top=8.dp))
        }},confirmButton={TextButton(onClick={plan=false}) {Text(stringResource(R.string.mushaf_done))}})
    if(pageDialog) {
        var text by rememberSaveable {mutableStateOf(if(q.page>0)q.page.toString() else "")}
        val value=text.toIntOrNull()?.takeIf {it in 0..QuranStore.PAGES}
        AlertDialog(onDismissRequest={pageDialog=false},title={Text(stringResource(R.string.quran_set_page_title))},text={
            OutlinedTextField(text,{text=plainDigits(it).take(3)},label={Text(stringResource(R.string.quran_page_label))},singleLine=true,isError=text.isNotEmpty() && value==null,
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Number),modifier=Modifier.fillMaxWidth())
        },confirmButton={TextButton(enabled=value!=null,onClick={QuranStore.moveTo(context,value ?: 0,today);changed();pageDialog=false}) {Text(stringResource(R.string.action_save))}},
            dismissButton={TextButton(onClick={pageDialog=false}) {Text(stringResource(R.string.action_cancel))}})
    }
}

/** The memorised pages whose review has come. */
@Composable private fun Reviews(d: Mushaf.Data,onOpen: (ReaderTarget)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)}
    var every by remember {mutableStateOf(false)}
    val all=remember(version) {AyahMarks.memo(context)}
    if(all.isEmpty())return
    val due=remember(version) {AyahMarks.memoDue(context)}
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                SectionTitle(stringResource(R.string.memo_title),Modifier.weight(1f))
                if(due.isNotEmpty())Text(digits(due.size),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold)
            }
            if(due.isEmpty())Text(stringResource(R.string.memo_none,digits(all.size)),color=c.secondary,fontSize=13.sp)
            due.take(5).forEach {p->
                WithMenu({close->DropdownMenuItem({Text(stringResource(R.string.memo_remove))},{AyahMarks.dropMemo(context,p);close();version++})},
                    {onOpen(ReaderTarget(p,memorise=true))},Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))) {
                    Row(Modifier.heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        Text(d.surahsOn(p).last().name,Modifier.weight(1f),color=c.text,fontSize=20.sp,fontFamily=QuranFont)
                        Text(digits(p),color=c.secondary,fontSize=14.sp)
                        Glyph("chevron",c.secondary,Modifier.size(15.dp))
                    }
                }
            }
            HorizontalDivider(color=c.border)
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button) {every=true}.heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.memo_all_23,digits(all.size)),Modifier.weight(1f),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
                Glyph("chevron",c.secondary,Modifier.size(15.dp))
            }
        }
    }
    QuizHifzCard(all.keys)
    if(every)MemoPages(d,onOpen,{version++}) {every=false}
}

/** Every page being memorised and the day it comes back, the nearest first: any of them can be reviewed early or let go. */
@Composable private fun MemoPages(d: Mushaf.Data,onOpen: (ReaderTarget)->Unit,onChanged: ()->Unit,onClose: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)}
    var doomed by remember {mutableStateOf<Int?>(null)}
    /** The page just let go, for one touch back. */
    var gone by remember {mutableStateOf<Map<Int,org.najwa.core.MemoPlan.Memo?>?>(null)}
    val list=remember(version) {AyahMarks.memo(context).entries.sortedWith(compareBy({it.value.due},{it.key}))}
    fun changed() {version++;onChanged()}
    LaunchedEffect(gone) {if(gone!=null) {kotlinx.coroutines.delay(6000);gone=null}}
    OverPage(stringResource(R.string.memo_title),onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal=18.dp).padding(bottom=overBottom())) {
        gone?.let {g->NoteRow(stringResource(R.string.t20_page,g.keys.first()),stringResource(R.string.undo),good=true) {AyahMarks.restoreMemo(context,g);gone=null;changed()}}
        Panel(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(horizontal=16.dp,vertical=6.dp)) {
                list.forEachIndexed {i,(p,memo)->
                    if(i>0)HorizontalDivider(color=c.border)
                    val remove=stringResource(R.string.memo_remove)
                    Row(verticalAlignment=Alignment.CenterVertically) {
                        Row(Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button) {onClose();onOpen(ReaderTarget(p,memorise=true))}.heightIn(min=60.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                            Column(Modifier.weight(1f)) {
                                Text(d.surahsOn(p).last().name,color=c.text,fontSize=20.sp,fontFamily=QuranFont)
                                Text(stringResource(R.string.memo_next,dayText(context,memo.due)),color=c.secondary,fontSize=12.sp)
                            }
                            Text(digits(p),color=c.secondary,fontSize=14.sp)
                        }
                        Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.Button) {doomed=p}.semantics {contentDescription=remove+" "+p},contentAlignment=Alignment.Center) {Glyph("trash",c.secondary,Modifier.size(17.dp))}
                    }
                }
            }
        }
        }
    }
    doomed?.let {p->AskDialog(stringResource(R.string.memo_remove),stringResource(R.string.t20_page,p),stringResource(R.string.memo_remove),{doomed=null}) {
        gone=mapOf(p to AyahMarks.memo(context)[p]);AyahMarks.dropMemo(context,p);doomed=null;changed();if(AyahMarks.memo(context).isEmpty())onClose()}}
}

/** Surahs, juz with their hizbs, and marks. The same in the mushaf's page and inside the reader. */
@Composable internal fun MushafIndexView(d: Mushaf.Data,onOpen: (ReaderTarget)->Unit,onMarks: ()->Unit={}) {
    val c=LocalPalette.current
    var part by rememberSaveable {mutableIntStateOf(0)}
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(18.dp)).padding(4.dp),horizontalArrangement=Arrangement.spacedBy(4.dp)) {
        listOf(R.string.index_surahs,R.string.index_juz,R.string.mushaf_marks).forEachIndexed {i,label->Pill(stringResource(label),part==i,Modifier.weight(1f)) {part=i}}
    }
    Spacer(Modifier.height(10.dp))
    when(part) {
        0 -> SurahList(d,onOpen,onMarks)
        1 -> JuzList(d,onOpen)
        else -> MarksOf(d,onOpen,onMarks)
    }
}

/** [page]: the last page read of the khatma, to mark the surahs already read in it (0 marks none). */
@Composable private fun SurahList(d: Mushaf.Data,onOpen: (ReaderTarget)->Unit,onMarks: ()->Unit,page: Int=0) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var kind by rememberSaveable {mutableIntStateOf(0)}
    var fromEnd by rememberSaveable {mutableStateOf(false)}
    var menu by remember {mutableStateOf(false)}
    val kinds=listOf(R.string.index_all,R.string.mushaf_meccan,R.string.mushaf_medinan)
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
        Box {
            TextButton(onClick={menu=true}) {Glyph("filter",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(stringResource(kinds[kind]),color=c.mint)}
            DropdownMenu(menu,{menu=false}) {kinds.forEachIndexed {i,k->DropdownMenuItem({Text(stringResource(k))},{kind=i;menu=false},
                trailingIcon=if(i==kind) {{Glyph("check",c.mint,Modifier.size(16.dp))}} else null)}}
        }
        TextButton(onClick={fromEnd=!fromEnd}) {Glyph("sort",c.mint,Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(stringResource(if(fromEnd) R.string.index_from_end else R.string.index_from_start),color=c.mint)}
    }
    val list=remember(kind,fromEnd) {d.surahs.filter {kind==0 || it.meccan==(kind==1)}.let {if(fromEnd) it.reversed() else it}}
    Panel(Modifier.fillMaxWidth()) {
        list.forEachIndexed {i,s->
            if(i>0)HorizontalDivider(Modifier.padding(start=64.dp),color=c.border.copy(alpha=.6f))
            val end=if(s.number<114) d.pageOf(d.surahs[s.number].start-1) else Mushaf.PAGES
            SurahRow(s,onMarks,when {page<=0 -> null;end<=page -> true;s.page<=page+1 -> false;else -> null}) {AyahMarks.opened(context,s.number);onMarks();onOpen(ReaderTarget(s.page,s.start))}
        }
    }
}

/** [read]: true once the khatma has passed the surah, false for the surah it has reached, null otherwise. */
@Composable private fun SurahRow(s: Mushaf.Surah,onMarks: ()->Unit,read: Boolean?=null,onClick: ()->Unit) {
    val c=LocalPalette.current
    val arabic=LocalConfiguration.current.locales[0].language=="ar"
    WithMenu({close->PinItem(s.number) {close();onMarks()};AskItem(s.number,close)},onClick,Modifier.fillMaxWidth()) {
        Row(Modifier.padding(horizontal=14.dp,vertical=9.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            NumberBadge(s.number,read)
            Column(Modifier.weight(1f)) {
                Text(title(s),color=c.text,fontSize=if(arabic)21.sp else 16.sp,fontFamily=if(arabic)QuranFont else null,fontWeight=if(arabic)null else FontWeight.Bold)
                if(read==false)Text(stringResource(R.string.q19_here),color=c.amber,fontSize=11.sp,fontWeight=FontWeight.Bold)
                Text(Counts.digits(LocalContext.current,stringResource(R.string.mushaf_surah_info,stringResource(if(s.meccan)R.string.mushaf_meccan else R.string.mushaf_medinan),s.verses)),color=c.secondary,fontSize=12.sp)
            }
            Text(digits(s.page),color=c.secondary,fontSize=14.sp)
        }
    }
}
/** The number of a surah or juz; [read] true fills it (read in this khatma), false rings it in gold (where the khatma is). */
@Composable private fun NumberBadge(n: Int,read: Boolean?=null) {
    val c=LocalPalette.current
    val shape=RoundedCornerShape(13.dp)
    val said=if(read==true) stringResource(R.string.q19_map_done) else null
    Box(Modifier.size(38.dp).background(if(read==true) c.green else if(c.selected==c.surface) c.track else c.selected,shape)
        .then(if(read==false) Modifier.border(2.dp,c.amber,shape) else Modifier)
        .semantics {if(said!=null)stateDescription=said},contentAlignment=Alignment.Center) {
        Text(digits(n),color=if(read==true) c.bg else c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
    }
}

/** Thirty juz, each opening on its two hizbs and their quarters, and the places of sajdah. */
@Composable private fun JuzList(d: Mushaf.Data,onOpen: (ReaderTarget)->Unit,page: Int=0) {
    val c=LocalPalette.current
    var opened by rememberSaveable {mutableStateOf(listOf<Int>())}
    var sajdahs by rememberSaveable {mutableStateOf(false)}
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        for(j in 1..30) {
            if(j>1)HorizontalDivider(Modifier.padding(start=64.dp),color=c.border.copy(alpha=.6f))
            val start=d.quarterStarts[(j-1)*8];val first=d.verses[start];val on=j in opened
            Row(verticalAlignment=Alignment.CenterVertically) {
                Row(Modifier.weight(1f).clickable(role=Role.Button) {onOpen(ReaderTarget(d.pageOfJuz(j),start))}.padding(start=14.dp,top=9.dp,bottom=9.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    val share=if(page>0) juzShare(d,j,page) else 0f
                    NumberBadge(j,when {share>=1f -> true;page>0 && share>0f -> false;else -> null})
                    Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                        Text(stringResource(R.string.juz,digits(j)),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                        Text(stringResource(R.string.index_from,title(d.surahs[first.sura-1]),digits(first.aya)),color=c.secondary,fontSize=12.sp)
                        // The juz being read: how far into it the khatma is.
                        if(share>0f && share<1f)ProgressLine(share,c.green,Modifier.padding(top=2.dp,end=8.dp),height=4.dp)
                    }
                    Text(digits(d.pageOfJuz(j)),color=c.secondary,fontSize=14.sp)
                }
                val label=stringResource(R.string.index_hizbs,digits(j))
                Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.Button) {opened=if(on) opened-j else opened+j}.semantics {contentDescription=label},contentAlignment=Alignment.Center) {
                    Glyph(if(on)"up" else "down",c.mint,Modifier.size(17.dp))
                }
            }
            if(on)for(q in (j-1)*8 until j*8) {
                val i=d.quarterStarts[q];val v=d.verses[i]
                val words=remember(q) {v.text.split(' ').filter {it!="۞"}.take(5).joinToString(" ")}
                Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onOpen(ReaderTarget(d.pageOf(i),i))}.heightIn(min=48.dp).padding(start=64.dp,end=16.dp,top=6.dp,bottom=6.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text(hizbLabel(q),color=c.text,fontSize=13.sp,fontWeight=if(q%4==0)FontWeight.Bold else FontWeight.Normal)
                        Text(words,color=c.secondary,fontSize=16.sp,fontFamily=QuranFont)
                    }
                    Text("${title(d.surahs[v.sura-1])} · ${digits(v.aya)}",color=c.secondary,fontSize=12.sp)
                }
            }
        }
    }
    Panel(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {sajdahs=!sajdahs}.padding(16.dp),verticalAlignment=Alignment.CenterVertically) {
            SectionTitle(stringResource(R.string.index_sajdahs,digits(d.sajdahs.size)),Modifier.weight(1f))
            Glyph(if(sajdahs)"up" else "down",c.mint,Modifier.size(17.dp))
        }
        if(sajdahs)d.sajdahs.forEach {i->
            val v=d.verses[i]
            Row(Modifier.fillMaxWidth().clickable(role=Role.Button) {onOpen(ReaderTarget(d.pageOf(i),i))}.heightIn(min=48.dp).padding(horizontal=16.dp),verticalAlignment=Alignment.CenterVertically) {
                Text("${title(d.surahs[v.sura-1])} · ${digits(v.aya)}",Modifier.weight(1f),color=c.text,fontSize=14.sp)
                Text(digits(d.pageOf(i)),color=c.secondary,fontSize=14.sp)
            }
        }
    }
}

/** Ribbons, notes, kept verses and colours. */
@Composable private fun MarksOf(d: Mushaf.Data,onOpen: (ReaderTarget)->Unit,onMarks: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var version by remember {mutableIntStateOf(0)}
    val changed={version++;onMarks()}
    val pages=remember(version) {AyahMarks.pages(context)}
    val notes=remember(version) {AyahMarks.notes(context)}
    val kept=remember(version) {AyahMarks.bookmarks(context)}
    val colours=remember(version) {AyahMarks.colours(context)}
    if(pages.isEmpty() && notes.isEmpty() && kept.isEmpty() && colours.isEmpty())
        Text(stringResource(R.string.mushaf_marks_none),color=c.secondary,fontSize=14.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(28.dp))
    pages.forEach {p->
        WithMenu({close->DropdownMenuItem({Text(stringResource(R.string.mushaf_mark_remove))},{AyahMarks.togglePage(context,p);close();changed()})},{onOpen(ReaderTarget(p))},
            Modifier.fillMaxWidth().padding(bottom=8.dp).clip(RoundedCornerShape(18.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(18.dp))) {
            Row(Modifier.heightIn(min=52.dp).padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("bookmark",accent("coral").ink,Modifier.size(18.dp))
                Text(d.surahsOn(p).last().name,Modifier.weight(1f),color=c.text,fontSize=20.sp,fontFamily=QuranFont)
                Text(digits(p),color=c.secondary,fontSize=14.sp)
            }
        }
    }
    notes.keys.sorted().forEach {v->VerseRow(d,v,onOpen,colour=colours[v],note=notes[v],onChanged=changed)}
    kept.filter {it !in notes}.sorted().forEach {v->VerseRow(d,v,onOpen,kept=true,onChanged=changed)}
    colours.keys.filter {it !in notes && it !in kept}.sorted().forEach {v->VerseRow(d,v,onOpen,colour=colours[v],onChanged=changed)}
}

/** A verse in a list, with what was searched for in colour, and what can be done with it. */
@Composable private fun VerseRow(d: Mushaf.Data,verse: Int,onOpen: (ReaderTarget)->Unit,colour: Int?=null,note: String?=null,kept: Boolean=false,match: String?=null,onChanged: ()->Unit={}) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val v=d.verses[verse];val page=d.pageOf(verse)
    // What was written by hand is not lost to a stray touch.
    var asks by remember(verse) {mutableStateOf(false)}
    if(asks)AskDialog(stringResource(R.string.note_delete),note.orEmpty(),stringResource(R.string.note_delete),{asks=false}) {AyahMarks.note(context,verse,"");onChanged()}
    val text=remember(verse,match,c) {d.displayText(v).let {t->buildAnnotatedString {
        append(t)
        match?.let {m->MushafText.match(m,t)}?.let {r->addStyle(SpanStyle(color=c.mint,background=c.mint.copy(alpha=.12f)),r.first,r.last+1)}
    }}}
    WithMenu({close->
        DropdownMenuItem({Text(stringResource(R.string.mushaf_copy))},{close();copyText(context,cited(d,verse),R.string.mushaf_copied)})
        DropdownMenuItem({Text(stringResource(R.string.share_text))},{close();shareText(context,cited(d,verse))})
        // Revise it by heart: the page opens with its words covered.
        DropdownMenuItem({Text(stringResource(R.string.mushaf_memorize))},{close();onOpen(ReaderTarget(page,verse,memorise=true))})
        if(note!=null)DropdownMenuItem({Text(stringResource(R.string.note_delete))},{close();asks=true})
        if(kept || colour!=null)DropdownMenuItem({Text(stringResource(R.string.mushaf_mark_remove))},{
            close();if(colour!=null)AyahMarks.colour(context,verse,null) else AyahMarks.toggle(context,AyahMarks.Kind.BOOKMARK,verse);onChanged()})
    },{onOpen(ReaderTarget(page,verse))},Modifier.fillMaxWidth().padding(bottom=8.dp).clip(RoundedCornerShape(18.dp)).background(c.surface)
        .border(if(colour==null)1.dp else 2.dp,colour?.let {markColours[it]} ?: c.border,RoundedCornerShape(18.dp))) {
        Column(Modifier.fillMaxWidth().padding(14.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Text(text,color=c.text,fontSize=19.sp,lineHeight=34.sp,fontFamily=QuranFont,
                style=LocalTextStyle.current.copy(textDirection=TextDirection.Rtl),textAlign=TextAlign.Right,modifier=Modifier.fillMaxWidth())
            if(note!=null)Row(horizontalArrangement=Arrangement.spacedBy(7.dp),verticalAlignment=Alignment.CenterVertically) {
                Glyph("note",c.mint,Modifier.size(16.dp))
                Text(note,color=c.text,fontSize=14.sp)
            }
            Row {
                Text("${title(d.surahs[v.sura-1])} · ${digits(v.aya)}",Modifier.weight(1f),color=c.secondary,fontSize=12.sp)
                Text(stringResource(R.string.mushaf_open_page,digits(page)),color=c.secondary,fontSize=12.sp)
            }
        }
    }
}

/** What the search found: places typed by name or number, surahs, then verses. */
@Composable internal fun MushafResults(d: Mushaf.Data,query: String,onOpen: (ReaderTarget)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val jumps=remember(query) {MushafSearch.jumps(d,query)}
    val names=remember(query) {MushafSearch.surahs(d,query)}
    // What the results belong to, so "nothing found" is said only once the search has ended.
    val found by produceState<Pair<String,List<MushafSearch.Hit>>?>(null,query) {value=query to withContext(Dispatchers.Default) {MushafSearch.search(d,query)}}
    val hits=found?.second.orEmpty()
    var most by remember(query) {mutableIntStateOf(30)}
    val surah: @Composable (Int)->Unit={n->Panel(Modifier.fillMaxWidth().padding(bottom=8.dp),radius=18) {
        SurahRow(d.surahs[n-1],{}) {AyahMarks.opened(context,n);onOpen(ReaderTarget(d.surahs[n-1].page))}
    }}
    jumps.forEach {j->
        when(j) {
            is MushafText.Jump.Verse -> VerseRow(d,d.surahs[j.sura-1].start+j.aya-1,onOpen)
            is MushafText.Jump.Surah -> surah(j.number)
            is MushafText.Jump.Page -> Place(stringResource(R.string.mushaf_open_page,digits(j.page)),title(d.surahsOn(j.page).last())) {onOpen(ReaderTarget(j.page))}
            is MushafText.Jump.Juz -> Place(stringResource(R.string.juz,digits(j.juz)),title(d.surahsOn(d.pageOfJuz(j.juz)).last())) {onOpen(ReaderTarget(d.pageOfJuz(j.juz),d.quarterStarts[(j.juz-1)*8]))}
            is MushafText.Jump.Hizb -> Place(hizbLabel((j.hizb-1)*4),title(d.surahsOn(d.pageOfHizb(j.hizb)).last())) {onOpen(ReaderTarget(d.pageOfHizb(j.hizb),d.quarterStarts[(j.hizb-1)*4]))}
        }
    }
    names.filter {s->jumps.none {it is MushafText.Jump.Surah && it.number==s.number}}.take(8).forEach {surah(it.number)}
    if(hits.isNotEmpty())Text(stringResource(R.string.mushaf_search_count,digits(hits.size)+if(hits.size>=200)"+" else ""),color=c.secondary,fontSize=13.sp,modifier=Modifier.padding(bottom=8.dp))
    else if(names.isEmpty() && jumps.isEmpty() && found?.first==query)Column(Modifier.fillMaxWidth().padding(28.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(8.dp)) {
        Glyph("search",c.secondary,Modifier.size(30.dp))
        Text(stringResource(R.string.mushaf_search_none),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
        Text(stringResource(R.string.mushaf_search_tips),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center)
    }
    hits.take(most).forEach {h->VerseRow(d,h.verse,onOpen,match=query)}
    if(hits.size>most)Action(stringResource(R.string.search_more),Modifier.fillMaxWidth()) {most+=40}
}
@Composable private fun Place(title: String,detail: String,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().padding(bottom=8.dp).clip(RoundedCornerShape(18.dp)).background(c.surface).border(1.dp,c.border,RoundedCornerShape(18.dp))
        .clickable(role=Role.Button,onClick=onClick).heightIn(min=52.dp).padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Glyph("book",c.mint,Modifier.size(19.dp))
        Text(title,Modifier.weight(1f),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
        Text(detail,color=c.secondary,fontSize=13.sp)
    }
}

/** Going elsewhere without leaving the reader: a slider over the pages, the index and the search. */
@Composable internal fun MushafJump(d: Mushaf.Data,page: Int,r: ReadingColors,onDismiss: ()->Unit,onOpen: (ReaderTarget)->Unit) {
    var query by rememberSaveable {mutableStateOf("")}
    Dialog(onDismissRequest=onDismiss,properties=DialogProperties(usePlatformDefaultWidth=false,decorFitsSystemWindows=false)) {
        CompositionLocalProvider(LocalPalette provides r.palette()) {
            val c=LocalPalette.current
            Column(Modifier.fillMaxSize().background(c.bg).safeDrawingPadding(),horizontalAlignment=Alignment.CenterHorizontally) {
                Row(Modifier.fillMaxWidth().padding(horizontal=8.dp),verticalAlignment=Alignment.CenterVertically) {
                    val close=stringResource(R.string.common_close)
                    Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.Button,onClick=onDismiss).semantics {contentDescription=close},contentAlignment=Alignment.Center) {Glyph("close",c.mint,Modifier.size(18.dp))}
                    Text(stringResource(R.string.mushaf_go),color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold,modifier=Modifier.semantics {heading()})
                }
                Column(Modifier.widthIn(max=720.dp).fillMaxWidth().padding(horizontal=18.dp).weight(1f).verticalScroll(rememberScrollState())) {
                    SearchField(query) {query=it}
                    Spacer(Modifier.height(12.dp))
                    if(query.isNotBlank())MushafResults(d,query,onOpen) else {
                        PageSlider(d,page,onOpen)
                        MushafIndexView(d,onOpen)
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }
}
@Composable private fun PageSlider(d: Mushaf.Data,page: Int,onOpen: (ReaderTarget)->Unit) {
    val c=LocalPalette.current
    var slide by rememberSaveable {mutableFloatStateOf(page.toFloat())}
    val p=slide.toInt().coerceIn(1,Mushaf.PAGES)
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(16.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(title(d.surahsOn(p).last()),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
                    Text(stringResource(R.string.mushaf_last,digits(p),digits(d.juzOf(p))),color=c.secondary,fontSize=12.sp)
                }
                Button(onClick={onOpen(ReaderTarget(p))},enabled=p!=page,colors=solidColors()) {Text(stringResource(R.string.mushaf_go_page),fontWeight=FontWeight.Bold)}
            }
            // The first page on the right, as in the mushaf.
            val label=stringResource(R.string.mushaf_go_page)
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                Slider(slide,{slide=it},valueRange=1f..Mushaf.PAGES.toFloat(),modifier=Modifier.semantics {contentDescription=label},
                    colors=SliderDefaults.colors(thumbColor=c.mint,activeTrackColor=c.mint,inactiveTrackColor=c.track))
            }
        }
    }
}

/** How the reading goes: days, months and runs, from what is kept on the phone. */
@Composable fun ReadingStatsScreen(onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val today=remember {WorshipDay.today(context)}
    val days=remember {QuranStore.days(context)}
    val q=remember {QuranStore.read(context)}
    val read=(0L until 30L).reversed().map {days[today.minusDays(it)] ?: 0}
    val on=read.count {it>0}
    BackLink(stringResource(R.string.mushaf_title),onBack)
    PageHeading(stringResource(R.string.stats_title),stringResource(R.string.stats_note))
    listOf(
        Triple(R.string.stats_week,QuranStore.pagesOver(context,7,today),"calendar"),Triple(R.string.stats_month,QuranStore.pagesOver(context,30,today),"calendar"),
        Triple(R.string.stats_streak,QuranStore.streak(context,today),"flame"),Triple(R.string.stats_best,QuranStore.best(context),"star"),
        Triple(R.string.stats_average,if(on==0) 0 else Math.round(read.sum()/on.toFloat()),"book"),Triple(R.string.stats_khatmas,q.khatmas,"check")
    ).chunked(2).forEach {row->
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max).padding(bottom=10.dp),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            row.forEach {(label,value,glyph)->Panel(Modifier.weight(1f).fillMaxHeight(),radius=20) {
                Row(Modifier.padding(13.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    IconBadge(glyph,accent("teal"),36)
                    Column {Text(digits(value),color=c.text,fontSize=21.sp,fontWeight=FontWeight.Bold);Text(stringResource(label),color=c.secondary,fontSize=12.sp,lineHeight=16.sp)}
                }
            }}
        }
    }
    val said=stringResource(R.string.stats_days,digits(on),digits(30))
    SettingsCard(stringResource(R.string.stats_last30)) {
        val top=(read.maxOrNull() ?: 1).coerceAtLeast(1)
        Row(Modifier.fillMaxWidth().height(112.dp).clearAndSetSemantics {contentDescription=said},horizontalArrangement=Arrangement.spacedBy(3.dp),verticalAlignment=Alignment.Bottom) {
            read.forEach {n->Box(Modifier.weight(1f).fillMaxHeight((n/top.toFloat()).coerceAtLeast(.05f))
                .background(if(n==0) c.track else if(n>=q.goal) goldMark else c.green,RoundedCornerShape(3.dp)))}
        }
        Text(said,color=c.secondary,fontSize=12.sp)
        Text(stringResource(R.string.stats_gold),color=c.secondary,fontSize=12.sp)
    }
    val months=days.filterValues {it>0}.entries.groupBy {YearMonth.from(it.key)}.mapValues {(_,v)->v.sumOf {it.value}}.entries.sortedByDescending {it.key}.take(12)
    if(months.isNotEmpty())SettingsCard(stringResource(R.string.stats_months)) {
        val most=months.maxOf {it.value}
        months.forEach {(m,n)->Column(verticalArrangement=Arrangement.spacedBy(5.dp)) {
            Row {Text(shortDay(m.atDay(1),"MMMMyyyy"),Modifier.weight(1f),color=c.text,fontSize=14.sp);Text(Counts.pages(context,n),color=c.secondary,fontSize=13.sp)}
            ProgressLine(n/most.toFloat(),c.green,height=6.dp)
        }}
    }
    // Completed khatmas, newest first.
    val log=remember {QuranStore.khatmaLog(context)}
    if(log.isNotEmpty())SettingsCard(stringResource(R.string.khatma_log_title)) {
        log.take(12).forEach {(date,took)->Row {
            Text(shortDay(date,"dMMMMyyyy"),Modifier.weight(1f),color=c.text,fontSize=14.sp)
            if(took!=null)Text(stringResource(R.string.count_days,digits(took)),color=c.secondary,fontSize=13.sp)
        }}
    }
}



/**
 * Ponder an ayah: one ayah a day from the page the khatma stands at, with the first knot of its
 * tafsir. A tap opens the woven tafsir. The ayah stays the same all day and moves on with the reading.
 */
@Composable private fun PonderCard(d: Mushaf.Data,khatmaPage: Int) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val page=(khatmaPage+1).coerceIn(1,Mushaf.PAGES)
    val today=java.time.LocalDate.now().toEpochDay()
    val verse=remember(page,today) {
        val first=d.firstIndex(page); val n=d.page(page).size
        first+Math.floorMod(today,n.toLong()).toInt()
    }
    val v=d.verses[verse]
    val gloss=remember(verse) {org.najwa.core.Tafsir.glosses(org.najwa.app.platform.TafsirStore.of(context,v.sura,v.aya).orEmpty(),d.displayText(v)).firstOrNull {it.phrase.isNotEmpty()}}
    var open by remember {mutableStateOf(false)}
    val appDark=c.dark
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.fillMaxWidth().clickable(role=Role.Button) {open=true}.padding(16.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                IconBadge("tafsir",accent("violet"),36)
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.f22_ponder),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                    Text("${d.surahs[v.sura-1].name} · ${Mushaf.arabicDigits(v.aya)}",color=c.secondary,fontSize=12.sp)
                }
                Glyph("chevron",c.secondary,Modifier.size(18.dp))
            }
            Text(d.displayText(v),color=c.text,fontSize=19.sp,lineHeight=34.sp,fontFamily=QuranFont)
            gloss?.let {g->
                Text(buildAnnotatedString {
                    withStyle(SpanStyle(color=c.mint,fontWeight=FontWeight.Bold)) {append(g.phrase)}
                    append(": "+g.meaning)
                },color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
            }
        }
    }
    if(open) {
        val r=remember(appDark) {readingColors(ReadingPrefs.resolve(context,appDark))}
        TafsirSheet(d,verse,r,onDismiss={open=false})
    }
}
