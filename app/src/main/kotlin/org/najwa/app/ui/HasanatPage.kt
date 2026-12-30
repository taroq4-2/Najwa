package org.najwa.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.DaySnapshot
import org.najwa.app.platform.DaySummary
import org.najwa.app.platform.WorshipSettings
import org.najwa.core.*

/** The day's hoped-for hasanat: the number against the day's goal, what each worship gave, and the evidence it rests on. */
@Composable fun HasanatScreen(settings: WorshipSettings,refresh: Int,onQuran: ()->Unit,onAdhkar: (Int)->Unit,onPrayers: ()->Unit,onGoal: ()->Unit,onBack: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val gold=accent("amber")
    val loaded by produceState<DaySummary?>(null,refresh,settings) {value=withContext(Dispatchers.Default) {runCatching {DaySnapshot.get(context,settings)}.getOrNull()}}
    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.day_hasanat_title),"")
    val s=loaded ?: return
    val earned=s.virtues.hasanat ?: 0L
    // The person's own goal when it counts hasanat, else what the whole of today's worship would bring.
    val target=s.goal?.takeIf {s.goalKind==GoalKind.HASANAT}?.target ?: maxOf(s.hasanatTarget ?: earned,earned)
    Column(Modifier.fillMaxWidth().padding(bottom=18.dp).semantics(mergeDescendants=true) {},horizontalAlignment=Alignment.CenterHorizontally) {
        RingOf(if(target>0) (earned.toFloat()/target).coerceIn(0f,1f) else 0f,if(c.dark) gold.ink else GOLD,230.dp,18.dp) {
            Column(Modifier.widthIn(max=165.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                FitText(Counts.format(context,earned),color=c.text,size=44f,bold=true,align=TextAlign.Center)
                if(target>earned)Text(stringResource(R.string.widget_hasanat_left_23,Counts.format(context,target-earned)),color=c.secondary,fontSize=13.sp,textAlign=TextAlign.Center)
                else if(earned>0)Text(stringResource(R.string.day_goal_reached),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            }
        }
    }
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(horizontal=16.dp,vertical=8.dp)) {
            Source(stringResource(R.string.day_src_quran),"mushaf",accent("teal"),s.sources.quran,earned,onQuran)
            HorizontalDivider(color=c.border)
            Source(stringResource(R.string.day_src_adhkar),"beads",accent("violet"),s.sources.adhkar,earned) {onAdhkar(if(s.adhkarNow==StepKind.MORNING_ADHKAR) 0 else 1)}
            HorizontalDivider(color=c.border)
            Source(stringResource(R.string.day_src_prayers),"mosque",accent("blue"),s.sources.prayers,earned,onPrayers)
        }
    }
    FormGroup {LinkRow(stringResource(R.string.day_goal_title),if(s.goalKind==GoalKind.HASANAT) Counts.format(context,target) else null,glyph="target",onClick=onGoal)}
    Box(Modifier.fillMaxWidth().padding(bottom=14.dp).background(gold.tint,RoundedCornerShape(20.dp)).padding(16.dp)) {Text(stringResource(R.string.reward_disclaimer),color=c.text,fontSize=13.sp,lineHeight=21.sp)}
    SectionTitle(stringResource(R.string.evidence_title))
    if(s.virtues.qualified.isEmpty())Text(stringResource(R.string.evidence_none),color=c.secondary,fontSize=14.sp)
    s.virtues.qualified.forEach {q->
        Panel(Modifier.fillMaxWidth().padding(bottom=10.dp),radius=20) {
            Row(Modifier.padding(14.dp),horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                Glyph(when {q.rule.has(VirtueKind.PROTECTION)->"shield";q.rule.has(VirtueKind.EXPIATION)->"sparkle";else->"star"},c.mint,Modifier.size(20.dp))
                Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                    Text(virtueText[q.rule.id]?.takeIf {it!=0}?.let {stringResource(it)} ?: q.rule.id,color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold,lineHeight=22.sp)
                    Text(Counts.digits(context,q.rule.evidence.joinToString(" · ") {hadithBook(context,it.collection)+" "+it.reference}),color=c.secondary,fontSize=12.sp)
                    if(q.rule.status!=EvidenceStatus.APPROVED)Text(stringResource(R.string.evidence_pending),color=gold.ink,fontSize=11.sp)
                }
                if(q.times>1 && !q.rule.perUnit)Text("×"+Counts.format(context,q.times),color=c.secondary,fontSize=13.sp,fontWeight=FontWeight.Bold)
            }
        }
    }
    Text(stringResource(R.string.companion_review_help),color=c.secondary,fontSize=12.sp,lineHeight=19.sp,modifier=Modifier.padding(top=6.dp))
}

@Composable private fun Source(name: String,glyph: String,a: Tone,value: Long,total: Long,onClick: ()->Unit) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable(role=Role.Button,onClick=onClick).heightIn(min=64.dp).padding(vertical=8.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        SoftBadge(glyph,a.ink,36)
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(7.dp)) {
            Row {Text(name,Modifier.weight(1f),color=c.text,fontSize=14.sp);Text(Counts.format(LocalContext.current,value),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)}
            ProgressLine(if(total>0) value.toFloat()/total else 0f,a.ink,height=6.dp)
        }
        Glyph("chevron",c.secondary,Modifier.size(15.dp))
    }
}
/** The gold of the ring by day: too light for words, right for a wide line. */
private val GOLD=androidx.compose.ui.graphics.Color(0xFFD9A24A)
