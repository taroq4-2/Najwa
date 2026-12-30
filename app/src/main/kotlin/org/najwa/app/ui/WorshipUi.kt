package org.najwa.app.ui

import android.provider.Settings
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.DaySummary
import org.najwa.app.platform.WorshipSettings
import org.najwa.app.platform.WorshipSettingsStore
import org.najwa.app.platform.WorshipStore
import org.najwa.app.platform.WorshipSummary
import org.najwa.core.DailyGoal
import org.najwa.core.EvidenceStatus
import org.najwa.core.GoalKind
import org.najwa.core.VirtueKind
import org.najwa.core.StepKind
import org.najwa.core.Screen
import org.najwa.core.PrayerStatus
import org.najwa.app.platform.Counts
import kotlinx.coroutines.launch
import androidx.compose.ui.semantics.liveRegion
import java.util.Locale

internal fun num(v: Long)=org.najwa.app.platform.Counts.format(org.najwa.app.platform.Counts.lastArabic,v)

/** The system "remove animations" setting; animations then jump to their end state. */
@Composable fun reducedMotion(): Boolean {
    val context=LocalContext.current
    return remember {runCatching {Settings.Global.getFloat(context.contentResolver,Settings.Global.ANIMATOR_DURATION_SCALE,1f)==0f}.getOrDefault(false)}
}

/** One compact card on the home screen: today's prayers, reading and adhkar, and — when rules are active — the hoped-for reward. */
@Composable fun DaySummaryCard(settings: WorshipSettings,refresh: Int,onPrayers: ()->Unit,onQuran: ()->Unit,onAdhkar: (Int)->Unit,onMushaf: ()->Unit=onQuran,onLogged: ()->Unit={},
    stepShown: Boolean=false,excused: Boolean=false,onHasanat: (()->Unit)?=null,onMemo: ()->Unit={}) {
    val c=LocalPalette.current
    val context=LocalContext.current
    // Built off the main thread from the shared day snapshot; the card appears once it is ready.
    var marked by remember {mutableIntStateOf(0)}
    val loaded by produceState<org.najwa.app.platform.DaySummary?>(null,refresh,marked,settings) {
        value=kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {runCatching {org.najwa.app.platform.DaySnapshot.get(context,settings)}.getOrNull()}
    }
    val s=loaded ?: return
    val scope=rememberCoroutineScope()
    var details by rememberSaveable {mutableStateOf(false)}
    // Two tones only: the brand green for the day's steps, gold for the hoped-for reward.
    val gold=accent("amber");val teal=accent("teal")
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.day_title),Modifier.weight(1f),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold)
            }
            // What now: the one step the day engine picks for this moment.
            if(!stepShown || s.next.kind==StepKind.DONE)NextStepBanner(s,onAdhkar,onMushaf,onPrayers,{scope.launch {madeUp(context);marked++;onLogged()}}) {prayer,status->
                // "I prayed" straight from the card: recorded in the log like the log screen does.
                scope.launch {recordPrayer(context,s.date,prayer,status);marked++;onLogged()}
            }
            // Reward and goal share one block so the same number never appears twice.
            val goal=s.goal
            if(goal!=null || s.virtues.hasanat!=null) Surface(onClick={details=true},shape=RoundedCornerShape(18.dp),color=gold.tint) {
                Column(Modifier.fillMaxWidth().padding(14.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
                    if(goal!=null) {
                        Text(stringResource(R.string.day_goal_title),color=gold.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
                        Text(goalValue(s.goalKind,goal.value),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold)
                        val shown by animateFloatAsState(goal.permille/1000f,tween(400),label="goal")
                        Box(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(c.track)) {
                            Box(Modifier.fillMaxWidth(shown).fillMaxHeight().background(gold.ink,CircleShape))
                        }
                        Text(if(goal.reached)stringResource(R.string.day_goal_reached) else stringResource(R.string.day_goal_left,num(goal.remaining),num(goal.target)),
                            color=c.secondary,fontSize=12.sp)
                    } else {
                        val earned=s.virtues.hasanat ?: 0
                        val target=maxOf(s.hasanatTarget ?: earned,earned)
                        Text(stringResource(R.string.day_hasanat_title),color=gold.ink,fontSize=12.sp,fontWeight=FontWeight.Bold)
                        Text(stringResource(R.string.day_unit_hasanat,Counts.format(context,earned)),color=c.text,fontSize=20.sp,fontWeight=FontWeight.Bold)
                        // Against today's target: the same rules, with the rest of today's Quran portion read.
                        if(target>earned) {
                            val shown by animateFloatAsState(earned.toFloat()/target,tween(400),label="target")
                            Box(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(c.track)) {
                                Box(Modifier.fillMaxWidth(shown).fillMaxHeight().background(gold.ink,CircleShape))
                            }
                            Text(stringResource(R.string.day_goal_remaining,Counts.format(context,target-earned),Counts.format(context,target)),color=c.secondary,fontSize=12.sp)
                        }
                    }
                    // Where it came from; each source opens its own page.
                    if((s.virtues.hasanat ?: 0)>0)Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                        listOf<Triple<Int,Long,()->Unit>>(Triple(R.string.day_src_quran,s.sources.quran,onMushaf),
                            Triple(R.string.day_src_adhkar,s.sources.adhkar) {onAdhkar(if(s.adhkarNow==StepKind.MORNING_ADHKAR)0 else 1)},
                            Triple(R.string.day_src_prayers,s.sources.prayers,onPrayers)).forEach {(name,count,go)->
                            Column(Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).background(c.surface).clickable(onClick=go).padding(horizontal=8.dp,vertical=7.dp),
                                horizontalAlignment=Alignment.CenterHorizontally) {
                                Text(Counts.format(context,count),color=c.text,fontSize=13.sp,fontWeight=FontWeight.Bold,maxLines=1)
                                Text(stringResource(name),color=c.secondary,fontSize=11.sp,maxLines=1)
                            }
                        }
                    }
                    if(s.virtues.hasanat!=null)Text(stringResource(R.string.day_reward_note),color=c.secondary,fontSize=11.sp)
                }
            }
            // Memorised pages whose review is due today.
            val due=remember(refresh,marked) {org.najwa.app.platform.AyahMarks.memoDue(context).size}
            if(due>0)Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).clickable(onClick=onMemo).background(c.selected).padding(horizontal=14.dp,vertical=12.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Glyph("memorise",c.mint,Modifier.size(20.dp))
                Text(stringResource(R.string.memo_reminder_text_23,num(due.toLong())),Modifier.weight(1f),color=c.text,fontSize=13.sp,lineHeight=20.sp)
                Glyph("chevron",c.secondary,Modifier.size(15.dp))
            }
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                if(org.najwa.app.platform.WorshipDay.preferences(context).prayerLog)DayTile(stringResource(R.string.day_prayers_title),if(excused) stringResource(R.string.excuse_day) else "${Counts.format(context,s.prayed.toLong())}/${Counts.format(context,5)}",if(excused) "leaf" else "check",teal,Modifier.weight(1f),onPrayers)
                DayTile(stringResource(R.string.day_wird_title),"${Counts.format(context,s.pages.toLong())}/${Counts.format(context,s.pageGoal.toLong())}","mushaf",teal,Modifier.weight(1f),onMushaf)
                // The adhkar of this moment: morning from Fajr until Asr, evening after.
                val morningFirst=s.adhkarNow==StepKind.MORNING_ADHKAR
                // When the banner already shows that routine, the tile shows the day's adhkar count instead.
                val bannerShows=s.next.kind==StepKind.MORNING_ADHKAR || s.next.kind==StepKind.EVENING_ADHKAR
                val r=if(morningFirst)s.morning else s.evening
                if(bannerShows)DayTile(stringResource(R.string.day_adhkar_today),Counts.adhkar(context,s.adhkarItems),"beads",teal,Modifier.weight(1f)) {onAdhkar(if(morningFirst)0 else 1)}
                else DayTile(stringResource(if(morningFirst)R.string.adhkar_morning else R.string.adhkar_evening),
                    if(r.complete)stringResource(R.string.day_routine_done) else stringResource(R.string.next_left,Counts.adhkar(context,r.left)),
                    if(r.complete)"shield" else if(morningFirst)"sun" else "moon",teal,Modifier.weight(1f)) {onAdhkar(if(morningFirst)0 else 1)}
            }
            if(s.virtues.qualified.isNotEmpty()) Surface(onClick={details=true},shape=RoundedCornerShape(16.dp),color=c.surface,border=BorderStroke(1.dp,c.border)) {
                Row(Modifier.fillMaxWidth().padding(horizontal=14.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                    Glyph("sparkle",c.secondary,Modifier.size(18.dp))
                    Text(numberText(R.string.day_forgiveness_line,s.virtues.expiationActions),Modifier.weight(1f),color=c.text,fontSize=13.sp)
                    Text(stringResource(R.string.day_details),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
                }
            }
        }
    }
    if(details) {if(onHasanat!=null) {details=false;onHasanat()} else EvidenceDialog(s) {details=false}}
}

/** The next step by itself, where one act of worship has just ended; nothing once the day is complete. */
@Composable fun NextStepCard(onAdhkar: (Int)->Unit,onTool: (Screen)->Unit,refresh: Long=0,onLogged: ()->Unit={}) {
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var marked by remember {mutableIntStateOf(0)}
    val s by produceState<DaySummary?>(null,marked,refresh) {
        value=kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {runCatching {org.najwa.app.platform.DaySnapshot.get(context)}.getOrNull()}
    }
    s?.takeIf {it.next.kind!=StepKind.DONE}?.let {day->
        Column {NextStepBanner(day,onAdhkar,{onTool(Screen.MUSHAF)},{onTool(Screen.PRAYER_LOG)},{
            scope.launch {madeUp(context);marked++;onLogged()}
        }) {prayer,status->
            scope.launch {recordPrayer(context,day.date,prayer,status);marked++;onLogged()}
        }}
    }
}

/** One owed prayer made up: it leaves the total and counts for today's share. */
private suspend fun madeUp(context: android.content.Context) =
    kotlinx.coroutines.withContext(org.najwa.app.prayerDispatcher) {(context.applicationContext as org.najwa.app.NajwaApplication).runtime.let {r->r.log().qada.let {if(it>0)r.setQada(it-1)}}}

private suspend fun recordPrayer(context: android.content.Context,date: java.time.LocalDate,prayer: org.najwa.core.Prayer,status: PrayerStatus) =
    kotlinx.coroutines.withContext(org.najwa.app.prayerDispatcher) {(context.applicationContext as org.najwa.app.NajwaApplication).runtime.setStatus(date,prayer,status)}

/** The day engine's next step, with a button that opens it (or records the prayer). */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable private fun NextStepBanner(s: DaySummary,onAdhkar: (Int)->Unit,onMushaf: ()->Unit,onPrayers: ()->Unit,onMade: ()->Unit,onPrayed: (org.najwa.core.Prayer,PrayerStatus)->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val n=s.next
    val (glyph,tone)=when(n.kind) {
        StepKind.PRAYER -> "mosque" to "teal"
        StepKind.AFTER_PRAYER_ADHKAR -> "beads" to "teal"
        StepKind.MORNING_ADHKAR -> "sun" to "teal"
        StepKind.EVENING_ADHKAR -> "moon" to "teal"
        StepKind.WIRD -> "mushaf" to "teal"
        // Only what needs your attention takes the warm tone.
        StepKind.QADA -> "restore" to "amber"
        StepKind.SLEEP_ADHKAR -> "bed" to "teal"
        StepKind.LOG_PRAYERS -> "check" to "amber"
        StepKind.DONE -> "check" to "teal"
    }
    val a=accent(tone)
    val prayerName=n.prayer?.let {org.najwa.app.platform.StepText.prayer(context,it)}.orEmpty()
    val title=org.najwa.app.platform.StepText.title(context,n)
    val detail=org.najwa.app.platform.StepText.detail(context,n)
    var made by remember {mutableStateOf(false)}
    val open: (()->Unit)?=when(n.kind) {
        StepKind.PRAYER -> {{onPrayed(n.prayer!!,PrayerStatus.ON_TIME)}}
        StepKind.AFTER_PRAYER_ADHKAR -> {{onAdhkar(2)}}
        StepKind.MORNING_ADHKAR -> {{onAdhkar(0)}}
        StepKind.EVENING_ADHKAR -> {{onAdhkar(1)}}
        StepKind.SLEEP_ADHKAR -> {{onAdhkar(3)}}
        StepKind.WIRD -> onMushaf
        StepKind.QADA -> {{made=true}}
        StepKind.LOG_PRAYERS -> onPrayers
        StepKind.DONE -> null
    }
    // "Continue" once a routine is under way; "I prayed" records the prayer directly.
    val started=when(n.kind) {
        StepKind.MORNING_ADHKAR -> s.morning.done>0
        StepKind.EVENING_ADHKAR -> s.evening.done>0
        StepKind.SLEEP_ADHKAR -> s.sleep.done>0
        StepKind.WIRD -> s.pages>0
        else -> false
    }
    val action=when(n.kind) {
        StepKind.PRAYER -> stringResource(R.string.action_prayed)
        StepKind.LOG_PRAYERS -> stringResource(R.string.next_record)
        StepKind.QADA -> stringResource(R.string.qada_made_23)
        else -> stringResource(if(started) R.string.next_continue else R.string.next_open)
    }
    var ways by remember(n.prayer) {mutableStateOf(false)}
    val how=if(n.kind==StepKind.PRAYER) stringResource(R.string.log_how,prayerName) else null
    // A tap opens the step, or records the prayer on time; holding offers how it was prayed.
    Surface(shape=RoundedCornerShape(24.dp),color=a.tint,border=BorderStroke(1.dp,a.ink.copy(alpha=.14f)),
        modifier=Modifier.semantics {liveRegion=androidx.compose.ui.semantics.LiveRegionMode.Polite}.clip(RoundedCornerShape(24.dp))
            .combinedClickable(enabled=open!=null,role=androidx.compose.ui.semantics.Role.Button,onClickLabel=action,onLongClickLabel=how,
                onLongClick=if(how!=null) {{ways=true}} else null) {open?.invoke()}) {
        Row(Modifier.fillMaxWidth().padding(horizontal=14.dp,vertical=12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            SoftBadge(glyph,a.ink,42)
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.next_title),Modifier.snug(16.sp),color=a.ink,fontSize=11.sp,lineHeight=16.sp,fontWeight=FontWeight.Bold,style=tight())
                Text(title,Modifier.snug(24.sp),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold,style=tight())
                detail?.let {Text(it,Modifier.snug(18.sp),color=c.secondary,fontSize=12.sp,lineHeight=18.sp,style=tight())}
                // Beside large words the button would leave them no room.
                if(open!=null && largeType())Text(action,color=a.ink,fontSize=14.sp,fontWeight=FontWeight.Bold,
                    modifier=Modifier.padding(top=8.dp).background(c.surface,CircleShape).padding(horizontal=14.dp,vertical=6.dp))
            }
            if(open!=null && !largeType())Text(action,color=androidx.compose.ui.graphics.Color.White,fontSize=14.sp,lineHeight=20.sp,fontWeight=FontWeight.Bold,style=tight(),
                modifier=Modifier.background(c.solid,CircleShape).padding(horizontal=16.dp,vertical=8.dp))
        }
    }
    if(made)AlertDialog(onDismissRequest={made=false},title={Text(stringResource(R.string.qada_made_23))},text={Text(detail.orEmpty())},
        confirmButton={TextButton(onClick={made=false;onMade()}) {Text(stringResource(R.string.qada_made_23))}},
        dismissButton={Row {TextButton(onClick={made=false;onPrayers()}) {Text(stringResource(R.string.log_title))};TextButton(onClick={made=false}) {Text(stringResource(R.string.action_cancel))}}})
    if(ways && n.prayer!=null)StatusDialog(n.prayer!!,null,{ways=false},prayerName) {ways=false;if(it!=null)onPrayed(n.prayer!!,it)}
    // A prayer can also be recorded as in congregation, late or missed.
    // A quiet line close under its card: the finger still finds it, for Android widens the touch of what is small.
    if(n.kind==StepKind.PRAYER)Text(stringResource(R.string.next_prayer_ways),Modifier.padding(top=4.dp).clip(RoundedCornerShape(10.dp)).clickable(role=androidx.compose.ui.semantics.Role.Button) {ways=true}.padding(horizontal=12.dp,vertical=5.dp),color=c.secondary,fontSize=12.sp)
}

@Composable private fun goalValue(kind: GoalKind,value: Long)=when(kind) {
    GoalKind.HASANAT->stringResource(R.string.day_unit_hasanat,num(value))
    GoalKind.QURAN_PAGES->stringResource(R.string.day_unit_pages,num(value))
    GoalKind.ADHKAR_ITEMS->stringResource(R.string.day_unit_adhkar,num(value))
}

@Composable private fun DayTile(label: String,value: String,glyph: String,a: Tone,modifier: Modifier,onClick: ()->Unit) {
    val c=LocalPalette.current
    Surface(onClick=onClick,shape=RoundedCornerShape(18.dp),color=c.surface,border=BorderStroke(1.dp,c.border),modifier=modifier.fillMaxHeight()) {
        Column(Modifier.padding(12.dp),verticalArrangement=Arrangement.spacedBy(6.dp)) {
            IconBadge(glyph,a,34)
            FitText(value,color=c.text,size=15f,bold=true,least=.8f)
            FitText(label,color=c.secondary,size=11f,least=.9f)
        }
    }
}

/** A book of hadith by its name in the page's language: the rules keep it in Arabic. */
internal fun hadithBook(context: android.content.Context,name: String): String {
    val known=when {"البخاري" in name->R.string.hadith_book_bukhari;"مسلم" in name->R.string.hadith_book_muslim;"داود" in name->R.string.hadith_book_abudawud;"الترمذي" in name->R.string.hadith_book_tirmidhi;"النسائي" in name->R.string.hadith_book_nasai;"ماجه" in name->R.string.hadith_book_ibnmajah;else->null}
    return if(known==null || org.najwa.app.platform.Counts.language(context)=="ar") name else context.say(known)
}
/** Localized one-line summary of each rule (pending review with the rule itself). */
internal val virtueText=mapOf(
    "quran.letters" to R.string.virtue_quran_letters,
    "prayer.five" to R.string.virtue_prayer_five,
    "prayer.fatihah" to R.string.virtue_prayer_fatihah,
    "dhikr.sleep.hundred" to R.string.virtue_dhikr_sleep_hundred,
    "dhikr.tahlil.morning" to R.string.virtue_dhikr_tahlil_morning,
    "prayer.jamaah" to R.string.virtue_prayer_jamaah,
    "dhikr.tasbih_bihamdihi.100" to R.string.virtue_dhikr_tasbih_bihamdihi_100,
    "dhikr.tahlil.100" to R.string.virtue_dhikr_tahlil_100,
    "dhikr.tahlil.10" to R.string.virtue_dhikr_tahlil_10,
    "dhikr.tasbih.100" to R.string.virtue_dhikr_tasbih_100,
    "routine.after_prayer.100" to R.string.virtue_routine_after_prayer_100,
    "dhikr.salawat" to R.string.virtue_dhikr_salawat,
    "dhikr.kursi.sleep" to R.string.virtue_dhikr_kursi_sleep,
    "dhikr.muawwidhat.morning" to R.string.virtue_dhikr_muawwidhat_morning,
    "dhikr.muawwidhat.evening" to R.string.virtue_dhikr_muawwidhat_evening,
    "dhikr.bismillah.morning" to R.string.virtue_dhikr_bismillah_morning,
    "dhikr.bismillah.evening" to R.string.virtue_dhikr_bismillah_evening,
    "dhikr.kalimat.evening" to R.string.virtue_dhikr_kalimat_evening,
    "dhikr.sayyid_istighfar.morning" to R.string.virtue_dhikr_sayyid_istighfar_morning,
    "dhikr.sayyid_istighfar.evening" to R.string.virtue_dhikr_sayyid_istighfar_evening)

/** What today's records relate to, with the evidence and its review state. Never a count of erased sins. */
@Composable fun EvidenceDialog(s: DaySummary,onDismiss: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(R.string.evidence_title))},text={
        Column(Modifier.heightIn(max=460.dp).verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.reward_disclaimer),color=c.secondary,fontSize=12.sp)
            if(s.virtues.qualified.isEmpty())Text(stringResource(R.string.evidence_none),color=c.text,fontSize=14.sp)
            s.virtues.qualified.forEach {q->
                val rule=q.rule
                val res=virtueText[rule.id] ?: 0
                Column(verticalArrangement=Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Glyph(when {rule.has(VirtueKind.PROTECTION)->"shield";rule.has(VirtueKind.EXPIATION)->"sparkle";else->"star"},c.mint,Modifier.size(16.dp))
                        Text(if(res!=0)stringResource(res) else rule.id,Modifier.weight(1f),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                        if(q.times>1 && !rule.perUnit)Text("×${q.times}",color=c.secondary,fontSize=12.sp)
                    }
                    Text(rule.evidence.joinToString(" · ") {hadithBook(context,it.collection)+" "+it.reference},color=c.secondary,fontSize=12.sp)
                    Text(stringResource(if(rule.status==EvidenceStatus.APPROVED)R.string.evidence_approved else R.string.evidence_pending),
                        color=if(rule.status==EvidenceStatus.APPROVED)c.mint else accent("amber").ink,fontSize=11.sp)
                }
            }
        }
    },confirmButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.close))}})
}


