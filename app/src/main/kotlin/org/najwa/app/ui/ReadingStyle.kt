package org.najwa.app.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.material3.TextButton
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.QuranStore
import org.najwa.core.Tajweed
import kotlin.math.roundToInt

/** How the mushaf reads, as one value: changed in one form, seen on the page at once, and kept on the device. */
data class ReadingStyle(
    /** Paper with a light app, night with a dark one. */
    val follow: Boolean,val mode: ReadingMode,val page: Int,val ink: Int,
    val view: MushafView,val size: Float,val spacing: Float,val spread: Boolean,
    val tajweed: Boolean,/** Rules left in the colour of the text. */ val off: Set<Tajweed.Rule>,
    val auto: Boolean,val dwell: Int,val awake: Boolean,val byVerse: Boolean,
) {
    /** The rules to colour: none when the colouring is off. */
    val rules get()=if(tajweed) Tajweed.Rule.entries.toSet()-off else emptySet()
    fun shown(appDark: Boolean)=if(follow) (if(appDark) ReadingMode.NIGHT else ReadingMode.PAPER) else mode
    fun colors(appDark: Boolean)=shown(appDark).let {if(it==ReadingMode.CUSTOM) customColors(Color(page),Color(ink)) else readingColors(it)}

    fun write(context: Context) {
        if(mode==ReadingMode.CUSTOM)ReadingPrefs.setCustom(context,page,ink)
        ReadingPrefs.setMode(context,mode);ReadingPrefs.setFollows(context,follow)
        ReadingPrefs.setTajweed(context,tajweed);ReadingPrefs.setTajweedOff(context,off);ReadingPrefs.setKeepAwake(context,awake);ReadingPrefs.setByVerse(context,byVerse)
        MushafViewPrefs.setView(context,view);MushafViewPrefs.setLargeSize(context,size);MushafViewPrefs.setSpacing(context,spacing);MushafViewPrefs.setSpread(context,spread)
        QuranStore.setAutoRecord(context,auto);QuranStore.setDwell(context,dwell)
    }

    companion object {
        val SIZES=MushafViewPrefs.MIN_SIZE.toInt()..MushafViewPrefs.MAX_SIZE.toInt()
        /** Tenths: 0.4 to 2.4. */
        val SPACING=4..24
        fun read(context: Context): ReadingStyle {
            ReadingPrefs.loadCustom(context)
            return ReadingStyle(ReadingPrefs.follows(context),ReadingPrefs.mode(context),CustomReading.page,CustomReading.ink,
                MushafViewPrefs.view(context),MushafViewPrefs.largeSize(context),MushafViewPrefs.spacing(context),MushafViewPrefs.spread(context),
                ReadingPrefs.tajweed(context),ReadingPrefs.tajweedOff(context),QuranStore.autoRecord(context),QuranStore.dwell(context),
                ReadingPrefs.keepAwake(context),ReadingPrefs.byVerse(context))
        }
    }
}

/** The height of a line of flowing text for a chosen spacing: 1 is the mushaf's own. */
internal fun lineOf(size: Float,spacing: Float)=size*(1.35f+.65f*spacing)

private const val SAMPLE="بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ"

private val ruleNames=mapOf(Tajweed.Rule.SILENT to R.string.tajweed_silent,Tajweed.Rule.NASAL to R.string.tajweed_nasal,Tajweed.Rule.MADD to R.string.tajweed_madd,Tajweed.Rule.QALQALAH to R.string.tajweed_qalqalah)

/** A verse in tajweed colours. */
internal fun tajweedText(text: String,rules: Set<Tajweed.Rule>,r: ReadingColors): AnnotatedString = buildAnnotatedString {
    append(text)
    if(rules.isNotEmpty())Tajweed.spans(text).filter {it.rule in rules}.forEach {s->addStyle(SpanStyle(color=tajweedColor(s.rule,r)),s.start,s.end)}
}

/**
 * Every choice about reading, with a live sample: colours, view, sizes, tajweed rule by rule, recording and memorising.
 * The same form in the Quran settings and over the page being read. [onLive] follows a slider under the finger;
 * [onChange] is the choice itself, to be kept.
 */
@Composable fun ReadingStyleForm(s: ReadingStyle,appDark: Boolean,sample: Boolean=true,onLive: (ReadingStyle)->Unit={},onChange: (ReadingStyle)->Unit) {
    val c=LocalPalette.current
    val r=s.colors(appDark)
    val large=s.view==MushafView.LARGE
    if(sample)Text(tajweedText(SAMPLE,s.rules,r),Modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(22.dp)).background(r.page).border(1.dp,r.frame,RoundedCornerShape(22.dp)).padding(16.dp),
        color=r.ink,fontSize=if(large) s.size.sp else 24.sp,lineHeight=lineOf(if(large) s.size else 24f,if(large) s.spacing else 1f).sp,fontFamily=QuranFont,textAlign=TextAlign.Center)
    FormGroup(stringResource(R.string.qs20_theme)) {
        Segments(listOf(null,ReadingMode.PAPER,ReadingMode.NIGHT,ReadingMode.CUSTOM),if(s.follow) null else s.mode,
            {stringResource(when(it) {null -> R.string.reading_auto_23;ReadingMode.PAPER -> R.string.reading_mode_paper;ReadingMode.NIGHT -> R.string.reading_mode_night;else -> R.string.reading_mode_custom})},
            Modifier.padding(vertical=8.dp),most=if(LocalConfiguration.current.fontScale>1.3f) 2 else 4) {m->onChange(if(m==null) s.copy(follow=true) else s.copy(follow=false,mode=m))}
        if(s.follow)Text(stringResource(R.string.qs20_follow_help),color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(bottom=10.dp))
        if(!s.follow && s.mode==ReadingMode.CUSTOM) {
            Text(stringResource(R.string.reading_background),color=c.secondary,fontSize=13.sp)
            Swatches(CustomReading.pages,s.page) {onChange(s.copy(page=it))}
            Text(stringResource(R.string.reading_text_colour),color=c.secondary,fontSize=13.sp,modifier=Modifier.padding(top=8.dp))
            Swatches(CustomReading.inks,s.ink) {onChange(s.copy(ink=it))}
            if(contrastRatio(r.page,r.ink)<4.5f)NoteRow(stringResource(R.string.reading_low_contrast)) else Spacer(Modifier.height(8.dp))
        }
    }
    FormGroup(stringResource(R.string.mushaf_view),stringResource(R.string.mushaf_zoom_help_23)) {
        Segments(MushafView.entries,s.view,{stringResource(if(it==MushafView.PAGE) R.string.mushaf_view_page else R.string.mushaf_reflow)},Modifier.padding(vertical=8.dp)) {onChange(s.copy(view=it))}
        if(large) {
            SlideRow(stringResource(R.string.mushaf_text_size),s.size.roundToInt(),ReadingStyle.SIZES,2,label={digits(it)},onLive={onLive(s.copy(size=it.toFloat()))}) {onChange(s.copy(size=it.toFloat()))}
            RowLine()
            SlideRow(stringResource(R.string.line_spacing_23),(s.spacing*10).roundToInt(),ReadingStyle.SPACING,1,label={percentText(it*10)},onLive={onLive(s.copy(spacing=it/10f))}) {onChange(s.copy(spacing=it/10f))}
        }
        // Two facing pages matter only where they fit.
        else if(LocalConfiguration.current.smallestScreenWidthDp>=600)SwitchRow(stringResource(R.string.mushaf_spread),s.spread,stringResource(R.string.qs20_spread_help)) {onChange(s.copy(spread=it))}
    }
    FormGroup(stringResource(R.string.tajweed_title),if(s.tajweed) stringResource(R.string.tajweed_note) else null) {
        SwitchRow(stringResource(R.string.tajweed_title),s.tajweed,stringResource(R.string.tajweed_help)) {onChange(s.copy(tajweed=it))}
        if(s.tajweed)Tajweed.Rule.entries.forEach {rule->
            RowLine()
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Box(Modifier.size(14.dp).background(tajweedColor(rule,r),CircleShape).border(1.dp,c.border,CircleShape))
                Box(Modifier.weight(1f)) {SwitchRow(stringResource(ruleNames.getValue(rule)),rule !in s.off) {on->onChange(s.copy(off=if(on) s.off-rule else s.off+rule))}}
            }
        }
    }
    FormGroup(stringResource(R.string.mushaf_auto_title),numberText(R.string.mushaf_auto_text_23,s.dwell)) {
        SwitchRow(stringResource(R.string.mushaf_auto_title),s.auto) {onChange(s.copy(auto=it))}
        if(s.auto) {RowLine();SlideRow(stringResource(R.string.read_dwell_23),s.dwell,QuranStore.DWELL,1,presets=listOf(5,10,20,30,45,60),label={numberText(R.string.seconds_23,it)},short={digits(it)}) {onChange(s.copy(dwell=it))}}
        RowLine()
        SwitchRow(stringResource(R.string.qs20_awake),s.awake,stringResource(R.string.qs20_awake_help)) {onChange(s.copy(awake=it))}
    }
    FormGroup(stringResource(R.string.mushaf_memorize),stringResource(R.string.mushaf_memorize_help)) {
        Text(stringResource(R.string.memorise_by_23),color=c.text,fontSize=15.sp,modifier=Modifier.padding(top=10.dp))
        Segments(listOf(false,true),s.byVerse,{stringResource(if(it) R.string.memorise_verse_23 else R.string.memorise_word_23)},Modifier.padding(vertical=8.dp)) {onChange(s.copy(byVerse=it))}
    }
}

/** The same form over the page being read, in the page's own colours: every choice shows behind it at once. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable internal fun ReadingStyleSheet(s: ReadingStyle,appDark: Boolean,r: ReadingColors,onLive: (ReadingStyle)->Unit,onChange: (ReadingStyle)->Unit,onDismiss: ()->Unit) {
    val palette=remember(r) {r.palette()}
    ModalBottomSheet(onDismissRequest=onDismiss,sheetState=rememberModalBottomSheetState(),containerColor=r.desk,contentColor=r.ink,scrimColor=Color.Transparent) {
        CompositionLocalProvider(LocalPalette provides palette) {
            Row(Modifier.fillMaxWidth().padding(start=22.dp,end=12.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.reading_appearance),Modifier.weight(1f).semantics {heading()},color=r.ink,fontSize=19.sp,fontWeight=FontWeight.Bold)
                TextButton(onClick=onDismiss) {Text(stringResource(R.string.mushaf_done),color=r.accentInk,fontWeight=FontWeight.Bold)}
            }
            Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal=18.dp).navigationBarsPadding().padding(bottom=20.dp)) {ReadingStyleForm(s,appDark,sample=false,onLive=onLive,onChange=onChange)}
        }
    }
}

/** Round samples to choose a colour from. */
@Composable internal fun Swatches(colors: List<Int>,current: Int,onPick: (Int)->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    @OptIn(ExperimentalLayoutApi::class)
    FlowRow(Modifier.fillMaxWidth().padding(vertical=4.dp)) {
        colors.forEachIndexed {i,argb->
            val on=argb==current
            val name=org.najwa.app.platform.Counts.format(context,i+1L)
            Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.RadioButton) {onPick(argb)}.semantics {selected=on;role=Role.RadioButton;contentDescription=name},contentAlignment=Alignment.Center) {
                Box(Modifier.size(36.dp).background(Color(argb),CircleShape).border(if(on) 3.dp else 1.dp,if(on) c.mint else c.border,CircleShape))
            }
        }
    }
}
