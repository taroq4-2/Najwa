package org.najwa.app.ui

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*

// One dhikr and the ways from it: where it is counted, and whether it comes in the changing adhkar.

/** What can be done with a dhikr from any page. [toLock]: null while no design can be made of it. */
class DhikrWays(val plan: DhikrPlan,val fits: (Dhikr)->Boolean,val onShown: (Dhikr,Boolean)->Unit,val onOpen: (Dhikr)->Unit,val toLock: ((Dhikr)->Unit)?=null)

internal fun shareDhikr(context: Context,d: Dhikr,words: String=d.text) {
    val text=listOf(words,Counts.digits(context,d.source),"— "+context.say(R.string.system_brand)).filter {it.isNotEmpty()}.joinToString("\n\n")
    runCatching {context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,text),context.say(R.string.adhkar_share)))}
}
/** What to do rather than words to say, in the reader's language. */
fun guideText(d: Dhikr): Int? = when(d.guide) {"guide_answer_adhan"->R.string.guide_answer_adhan_23;"guide_ask_after_adhan"->R.string.guide_ask_after_adhan_23;else->null}
private fun pageTitle(c: DhikrCategory)=AdhkarCategory.entries[c.ordinal].title

object DhikrTell {
    /** Its first words without their marks: a short name, always whole words. */
    fun name(d: Dhikr): String {
        val out=StringBuilder()
        for(w in d.text.filter {Character.getType(it)!=Character.NON_SPACING_MARK.toInt()}.split(Regex("[\\s،]+")).filter {it.isNotEmpty()}) {
            if(out.isEmpty())out.append(w.take(28)) else if(out.length+w.length<28)out.append(' ').append(w) else break
        }
        return out.toString()
    }
    /** How it comes in the changing adhkar, in a few words. */
    fun shown(c: Context,s: DhikrShown)=when(s) {
        DhikrShown.No->c.say(R.string.dhikr_in_no_23);DhikrShown.Turn->c.say(R.string.dhikr_in_turn_23);DhikrShown.Daily->c.say(R.string.dhikr_in_daily_23)
        is DhikrShown.Moment->c.say(R.string.dhikr_in_moment_23,android.icu.text.ListFormatter.getInstance(c.resources.configuration.locales[0]).format(s.categories.map {c.say(pageTitle(it))}))
    }
    fun place(c: Context,at: DhikrCounter)=when(at) {
        is DhikrCounter.Tasbeeh->c.say(R.string.dhikr_count_tasbeeh_23)
        is DhikrCounter.Page->AdhkarProgressStore.left(c,at.place).let {left->val page=c.say(pageTitle(at.place.category))
            if(left==0) c.say(R.string.dhikr_count_done_23,page) else c.say(R.string.dhikr_count_page_23,page,Counts.format(c,left.toLong()))}
    }
}

/** The menu under a dhikr: into the changing adhkar or out of it, onto the lock screen, and its own page. */
@Composable fun DhikrMore(d: Dhikr,ways: DhikrWays,left: Int=0,onDone: (()->Unit)?=null) {
    val c=LocalPalette.current;val context=LocalContext.current;var open by remember {mutableStateOf(false)}
    // A guidance is not a dhikr to repeat: nothing to offer under it but its completion.
    if(d.guide!=null && (left<=1 || onDone==null))return
    Box {
        RoundButton(stringResource(R.string.studio_more_23),{open=true},plain=true) {Glyph("more",c.secondary,Modifier.size(20.dp))}
        DropdownMenu(open,{open=false}) {
            @Composable fun item(text: Int,glyph: String,act: ()->Unit)=DropdownMenuItem({Text(stringResource(text))},{open=false;act()},leadingIcon={Glyph(glyph,c.mint,Modifier.size(20.dp))})
            if(left>1 && onDone!=null)item(R.string.adhkar_mark_done_23,"check",onDone)
            if(d.guide==null) {
                val on=remember(ways.plan,d) {ways.plan.shows(d.text).on};val fits=remember(ways.plan,d) {ways.fits(d)}
                if(on || fits)item(if(on)R.string.dhikr_take_out_23 else R.string.dhikr_put_in_23,if(on) "minus" else "plus") {ways.onShown(d,!on)}
                ways.toLock?.let {lock->if(DhikrArt.canLock(context,d))item(R.string.dhikr_to_lock_23,"lockscreen") {lock(d)}}
                item(R.string.dhikr_open_this_23,"tafsir") {ways.onOpen(d)}
            }
        }
    }
}

/** One dhikr, whole and with its source, as it was touched in the widget. [here]: the pages of this hour, the nearest first. */
@Composable fun DhikrOnePage(p: Preferences,d: Dhikr,here: List<DhikrCategory>,ways: DhikrWays,onCount: (DhikrCounter)->Unit,onPlan: ()->Unit,onClose: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    val look=remember {AdhkarLook.read(context)}
    // Read once on opening, so that nothing changes its place under the finger.
    val counter=remember(d) {counterFor(d.text,here,WorshipDay.today(context)) {at,day->AdhkarProgressStore.left(context,at,day)}}
    var asks by remember {mutableStateOf<DhikrCounter?>(null)};var picture by remember {mutableStateOf(false)}
    /** A long count of another dhikr is not lost without asking. */
    fun go(at: DhikrCounter) {
        val s=TasbeehStore.read(context)
        if(at is DhikrCounter.Tasbeeh && !s.counts(at.words) && s.count>33)asks=at else onCount(at)
    }
    OverPage(stringResource(R.string.dhikr_page_title_23),onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal=18.dp).padding(bottom=overBottom()),verticalArrangement=Arrangement.spacedBy(16.dp)) {
            Panel(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(20.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
                    DhikrWords(d.text,look.font,24f*look.scale,Modifier.fillMaxWidth().padding(vertical=8.dp),look.spacing,align=TextAlign.Center)
                    HorizontalDivider(color=c.border)
                    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Text(if(d.source.isEmpty()) stringResource(R.string.dhikr_source_own_23) else Counts.digits(context,d.source),Modifier.weight(1f),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
                        if(d.count>1)Text(numberText(R.string.adhkar_times,d.count),color=c.amber,fontSize=13.sp,fontWeight=FontWeight.Bold)
                        RoundButton(stringResource(R.string.dhikr_picture_23),{picture=true},plain=true) {Glyph("image",c.mint,Modifier.size(20.dp))}
                        RoundButton(stringResource(R.string.adhkar_share),{shareDhikr(context,d)},plain=true) {Glyph("share",c.mint,Modifier.size(20.dp))}
                    }
                }
            }
            if(counter!=null)Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(8.dp)) {
                MainButton(stringResource(R.string.dhikr_count_it_23),glyph="tap") {go(counter)}
                Text(remember(counter) {DhikrTell.place(context,counter)},color=c.secondary,fontSize=13.sp,lineHeight=20.sp,textAlign=TextAlign.Center)
            }
            FormGroup {
                val shown=remember(ways.plan) {ways.plan.shows(d.text)};val fits=remember(ways.plan) {ways.fits(d)}
                val can=fits || shown.on
                Row(Modifier.fillMaxWidth().clickable(can,role=Role.Switch) {ways.onShown(d,!shown.on)}.semantics(mergeDescendants=true) {toggleableState=if(shown.on) ToggleableState.On else ToggleableState.Off}.alpha(if(can)1f else .6f).padding(vertical=10.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    SoftBadge("repeat")
                    Column(Modifier.weight(1f)) {Text(stringResource(R.string.dhikr_in_title_23),color=c.text,fontSize=15.sp);Text(if(fits) DhikrTell.shown(context,shown) else stringResource(R.string.dhikr_in_long_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)}
                    Switch(shown.on,null,enabled=can,colors=SwitchDefaults.colors(checkedTrackColor=c.green))
                }
                ways.toLock?.let {lock->
                    val holds=DhikrArt.canLock(context,d);RowLine()
                    Box(Modifier.alpha(if(holds)1f else .6f)) {LinkRow(stringResource(R.string.dhikr_to_lock_23),help=stringResource(if(holds)R.string.dhikr_to_lock_help_23 else R.string.dhikr_to_lock_long_23),glyph="lockscreen",onClick=if(holds) {{lock(d)}} else null)}
                }
                // Its other pages, and the tasbeeh when the page of the hour comes first.
                if(d.source.isNotEmpty())remember(counter) {(AdhkarBook.places(d.text).map {DhikrCounter.Page(it)}+listOfNotNull(AdhkarBook.tasbeehWords(d.text)?.let {DhikrCounter.Tasbeeh(it)})).filter {it!=counter}}.forEach {at->
                    RowLine()
                    when(at) {
                        is DhikrCounter.Page->LinkRow(stringResource(R.string.dhikr_page_of_23,stringResource(pageTitle(at.place.category))),help=DhikrTell.place(context,at),glyph=AdhkarCategory.entries[at.place.category.ordinal].glyph) {go(at)}
                        is DhikrCounter.Tasbeeh->LinkRow(stringResource(R.string.tasbeeh_title),help=DhikrTell.place(context,at),glyph="tap") {go(at)}
                    }
                }
                RowLine()
                LinkRow(stringResource(R.string.dhikr_plan_link_23),help=stringResource(R.string.dhikr_plan_link_help_23),glyph="sliders",onClick=onPlan)
            }
        }
    }
    asks?.let {at->AskDialog(stringResource(R.string.dhikr_count_it_23),numberText(R.string.tasbeeh_lose_23,TasbeehStore.read(context).count),stringResource(R.string.dhikr_count_it_23),{asks=null}) {onCount(at)}}
    if(picture)DhikrPictureSheet(p,d) {picture=false}
}

/** What was just done with a dhikr, said for a moment over the page. */
@Composable fun DhikrNote(on: Boolean,text: String) {
    val c=LocalPalette.current
    Surface(shape=RoundedCornerShape(22.dp),color=c.surface,border=androidx.compose.foundation.BorderStroke(1.dp,c.border),shadowElevation=8.dp,modifier=Modifier.padding(horizontal=24.dp)) {
        Row(Modifier.padding(horizontal=16.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Glyph(if(on) "check" else "minus",c.mint,Modifier.size(20.dp))
            Column {
                Text(stringResource(if(on)R.string.dhikr_added_23 else R.string.dhikr_removed_23),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                if(on)Text(text,color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            }
        }
    }
}

// ── Settings of the adhkar pages

@Composable fun AdhkarSettingsScreen(p: org.najwa.core.Preferences,onSave: (org.najwa.core.Preferences)->Unit,onReading: ()->Unit,onReminders: ()->Unit,onPlan: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var look by remember {mutableStateOf(AdhkarLook.read(context))}
    fun change(l: AdhkarLook) {look=l;AdhkarLook.write(context,l)}
    var bead by remember {mutableStateOf(TasbeehStore.read(context).haptics)}
    var worship by remember {mutableStateOf(WorshipSettingsStore.read(context))}
    var again by remember {mutableStateOf<AdhkarCategory?>(null)};var tick by remember {mutableIntStateOf(0)}
    val r=adhkarColors(look.colors,ReadingPrefs.resolve(context,c.dark))
    FormPage(stringResource(R.string.adhkar_settings_23),null,stringResource(R.string.settings_back),onBack) {
        Sticky({
            Surface(shape=RoundedCornerShape(24.dp),color=r.page,border=androidx.compose.foundation.BorderStroke(1.dp,r.frame),shadowElevation=4.dp,modifier=Modifier.fillMaxWidth()) {
                Box(Modifier.heightIn(max=210.dp).verticalScroll(rememberScrollState()).padding(20.dp)) {
                    DhikrWords((Adhkar.morning.getOrNull(1) ?: Adhkar.morning[0]).text,look.font,23f*look.scale,Modifier.fillMaxWidth(),look.spacing,r.ink,TextAlign.Center)
                }
            }
        }) {
        FormGroup(stringResource(R.string.font_header_23)) {
            FontGrid(AdhkarLook.FONTS,look.font) {change(look.copy(font=it))}
            RowLine()
            SlideRow(stringResource(R.string.mushaf_text_size),Math.round(look.scale*100),70..220,5,label={percentText(it)},onLive={look=look.copy(scale=it/100f)}) {change(look.copy(scale=it/100f))}
            RowLine()
            SlideRow(stringResource(R.string.line_spacing_23),Math.round(look.spacing*100),30..240,10,label={percentText(it)},onLive={look=look.copy(spacing=it/100f)}) {change(look.copy(spacing=it/100f))}
            RowLine()
            SwitchRow(stringResource(R.string.adhkar_colors_23),look.colors,stringResource(R.string.adhkar_colors_help_23),glyph="palette") {change(look.copy(colors=it))}
            RowLine()
            LinkRow(stringResource(R.string.quran_settings),glyph="mushaf",onClick=onReading)
        }
        }
        FormGroup(stringResource(R.string.adhkar_behaviour_23)) {
            Segments(listOf(false,true),look.list,{stringResource(if(it)R.string.adhkar_view_list else R.string.adhkar_view_cards)},Modifier.padding(vertical=12.dp)) {change(look.copy(list=it))}
            RowLine()
            SwitchRow(stringResource(R.string.adhkar_autonext_23),look.autoNext) {change(look.copy(autoNext=it))}
            RowLine()
            SwitchRow(stringResource(R.string.adhkar_source_23),look.source) {change(look.copy(source=it))}
            RowLine()
            SwitchRow(stringResource(R.string.companion_focus),worship.focus,stringResource(R.string.companion_focus_help)) {worship=worship.copy(focus=it);WorshipSettingsStore.write(context,worship)}
            RowLine()
            SwitchRow(stringResource(R.string.haptics_23),look.haptics) {change(look.copy(haptics=it))}
            RowLine()
            SwitchRow(stringResource(R.string.tasbeeh_keep_awake),look.awake) {change(look.copy(awake=it))}
        }
        // Felt as it is chosen, so that it is chosen by the finger.
        FormGroup(stringResource(R.string.touch_title_23),stringResource(R.string.touch_help_23)) {
            Segments(org.najwa.core.TouchStrength.entries,p.touch,{stringResource(when(it) {org.najwa.core.TouchStrength.LIGHT->R.string.touch_light_23;org.najwa.core.TouchStrength.MEDIUM->R.string.touch_medium_23;org.najwa.core.TouchStrength.STRONG->R.string.touch_strong_23})}) {
                org.najwa.app.platform.CountTouch.felt(context,false,it);onSave(p.copy(touch=it))
            }
        }
        FormGroup {
            LinkRow(stringResource(R.string.dhikr_title),glyph="repeat",onClick=onPlan)
            RowLine()
            LinkRow(stringResource(R.string.adhkar_reminders),glyph="bell",onClick=onReminders)
        }
        FormGroup(stringResource(R.string.adhkar_title),stringResource(R.string.restart_confirm_text)) {
            AdhkarCategory.entries.forEachIndexed {i,a->
                if(i>0)RowLine()
                val done=remember(tick) {AdhkarProgressStore.doneItems(context,a.key,a.items().size)}
                Row(Modifier.fillMaxWidth().heightIn(min=52.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    Glyph(a.glyph,c.mint,Modifier.size(20.dp));Text(stringResource(a.title),Modifier.weight(1f),color=c.text,fontSize=15.sp)
                    TextButton(onClick={again=a},enabled=done>0) {Text(stringResource(R.string.restart_confirm))}
                }
            }
        }
    }
    again?.let {a->AskDialog(stringResource(a.title),stringResource(R.string.restart_confirm_text),stringResource(R.string.restart_confirm),{again=null}) {
        AdhkarProgressStore.restart(context,a.key,a.items().map {it.count});DayWidget.update(context);tick++
    }}
}
/** The mushaf's reading colours, or the app's own when these are not wanted for the adhkar. */
@Composable internal fun adhkarColors(reading: Boolean,mode: ReadingMode): ReadingColors {
    val c=LocalPalette.current
    return if(reading) readingColors(mode) else ReadingColors(page=c.surface,ink=c.text,muted=c.secondary,marker=c.mint,frame=c.border,band=c.selected,accentInk=c.amber,desk=c.bg)
}
