package org.najwa.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.Counts
import org.najwa.app.platform.QuranStore
import org.najwa.app.platform.prayerNameResource
import org.najwa.core.Preferences
import org.najwa.core.Prayer
import org.najwa.core.WIRD_PRAYERS
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Colours for the plan picker, so the same control sits in the app's settings and on the mushaf page. */
data class PlanColors(val surface: Color,val selected: Color,val ink: Color,val muted: Color,val accent: Color,val onAccent: Color,val border: Color)

@Composable fun appPlanColors(): PlanColors {
    val c=LocalPalette.current
    return PlanColors(c.surface,c.selected,c.text,c.secondary,c.mint,c.bg,c.border)
}
fun readingPlanColors(r: ReadingColors)=PlanColors(r.band,r.band,r.ink,r.muted,r.marker,r.page,r.frame)

/** Khatma lengths offered everywhere, with their names. */
val khatmaOptions=listOf(7 to R.string.mushaf_plan_7,10 to R.string.mushaf_plan_10,15 to R.string.mushaf_plan_15,
    20 to R.string.mushaf_plan_20,30 to R.string.mushaf_plan_30,60 to R.string.mushaf_plan_60)

/**
 * The one khatma plan: pick how long the khatma takes (a dated plan whose daily portion adapts if you fall behind),
 * or fine-tune pages a day; see the day it ends. Used by Settings, the Quran page and the mushaf, all writing the same plan.
 */
@Composable fun KhatmaPlanPicker(goal: Int,colors: PlanColors,onChanged: (Int)->Unit) {
    val context=LocalContext.current
    var current by remember(goal) {mutableIntStateOf(goal)}
    var planDays by remember {mutableIntStateOf(QuranStore.planDays(context))}
    var version by remember {mutableIntStateOf(0)}
    fun refresh() {current=QuranStore.read(context).goal;planDays=QuranStore.planDays(context);version++;onChanged(current)}
    val position=remember(version) {QuranStore.read(context).page}
    Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
        khatmaOptions.chunked(3).forEach {row->
            Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                row.forEach {(days,label)->
                    // Pages a day to finish in this many days from where you are now.
                    val pages=((QuranStore.PAGES-position)+days-1)/days
                    val on=planDays==days
                    Column(Modifier.weight(1f).heightIn(min=if(androidx.compose.ui.platform.LocalDensity.current.fontScale>1.4f) 88.dp else 0.dp).clip(RoundedCornerShape(16.dp)).background(if(on)colors.accent else colors.surface)
                        .border(.8.dp,if(on)colors.accent else colors.border,RoundedCornerShape(16.dp))
                        .selectable(on,role=Role.RadioButton) {QuranStore.setPlan(context,days);refresh()}.padding(horizontal=4.dp,vertical=10.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) {
                        FitText(stringResource(label),color=if(on)colors.onAccent else colors.ink,size=14f,bold=true,least=.4f)
                        FitText(Counts.pages(context,pages.coerceAtLeast(1)),color=if(on)colors.onAccent.copy(alpha=.85f) else colors.muted,size=11f,least=.4f)
                    }
                }
            }
        }
        Row(verticalAlignment=Alignment.CenterVertically,modifier=Modifier.padding(top=4.dp)) {
            PlanStep("−",stringResource(R.string.mushaf_plan_less),colors) {QuranStore.setGoal(context,current-1);refresh()}
            Text(stringResource(R.string.mushaf_plan_pages,Counts.format(context,current.toLong())),color=colors.ink,fontSize=15.sp,
                fontWeight=FontWeight.Bold,modifier=Modifier.weight(1f),textAlign=TextAlign.Center)
            PlanStep("+",stringResource(R.string.mushaf_plan_more),colors) {QuranStore.setGoal(context,current+1);refresh()}
        }
        // Or the day it should end: before Ramadan, before a journey.
        var pick by remember {mutableStateOf(false)}
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(colors.surface).border(.8.dp,colors.border,RoundedCornerShape(16.dp)).clickable(role=androidx.compose.ui.semantics.Role.Button) {pick=true}
            .heightIn(min=48.dp).padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Glyph("calendar",colors.accent,Modifier.size(18.dp))
            Text(stringResource(R.string.plan_by_date_23),color=colors.ink,fontSize=14.sp,fontWeight=FontWeight.Bold,modifier=Modifier.weight(1f))
            Glyph("chevron",colors.muted,Modifier.size(14.dp))
        }
        if(pick) {
            val today=remember {org.najwa.app.platform.WorshipDay.today(context)}
            DayPicker(remember {QuranStore.finishDate(context)},today..today.plusDays(364),onDismiss={pick=false}) {day->pick=false;QuranStore.setPlan(context,(day.toEpochDay()-today.toEpochDay()).toInt()+1);refresh()}
        }
        val finish=remember(current,version) {QuranStore.finishDate(context)}
        val date=finish.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(context.resources.configuration.locales[0]))
        Text(stringResource(R.string.mushaf_plan_finish,Counts.digits(context,date)),
            color=colors.accent,fontSize=13.sp,modifier=Modifier.fillMaxWidth(),textAlign=TextAlign.Center)
        // With a dated plan, the portion grows when you fall behind so the khatma still ends on time.
        if(planDays>0)Text(stringResource(R.string.plan_adaptive_note),color=colors.muted,fontSize=11.sp,modifier=Modifier.fillMaxWidth(),textAlign=TextAlign.Center)
    }
}

@Composable private fun PlanStep(text: String,label: String,colors: PlanColors,onClick: ()->Unit) {
    Surface(onClick=onClick,shape=CircleShape,color=colors.surface,border=BorderStroke(.8.dp,colors.border),
        modifier=Modifier.size(44.dp).semantics {contentDescription=label}) {
        Box(contentAlignment=Alignment.Center) {Glyph(if(text=="+") "plus" else "minus",colors.accent,Modifier.size(20.dp))}
    }
}
