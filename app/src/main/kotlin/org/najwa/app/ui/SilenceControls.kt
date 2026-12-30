package org.najwa.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.NajwaRuntime
import org.najwa.app.platform.say
import org.najwa.app.platform.AccessPages
import org.najwa.app.platform.PhoneAccess
import org.najwa.app.platform.SilenceLog
import org.najwa.app.prayerDispatcher
import org.najwa.core.*
import java.time.Instant

/**
 * The phone's silence at prayer. Its state is read from the phone, not assumed; one button asks for what is missing and turns it on;
 * and a trial of a minute says "it worked" only when the phone was seen silent, and then seen as it was before.
 */
@Composable fun SilenceScreen(runtime: NajwaRuntime,p: Preferences,s: Session?,now: Instant,onBack: ()->Unit,onSave: (Preferences)->Unit,onAccess: ()->Unit,onRestore: ()->Unit,
    onSilenceNow: (Int)->Unit={},resumed: Int=0,onIqama: ()->Unit={}) {
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    val access=rememberAccess(runtime)
    val fixed=runtime.audio.fixed
    val ready=access.ringer && access.exact && !fixed
    var turning by remember {mutableIntStateOf(0)}
    // The second matters here only while the phone is silent or a trial is running; otherwise the page rests, and scrolls freely.
    var busy by remember {mutableStateOf(true)}
    val moment=if(busy) eachSecond(now) {it} else now
    val state=remember(moment.epochSecond,s,p,resumed,turning) {runtime.silence()}
    val missed=remember(now.epochSecond/20,p,resumed) {runtime.silenceMissed()!=null}
    val trial=remember(moment.epochSecond,s,resumed,turning) {SilenceLog.trial(context,if(busy) moment else Instant.now())}
    val running=state.until!=null || trial.state==SilenceLog.Trial.WAITING || trial.state==SilenceLog.Trial.SILENT
    LaunchedEffect(running) {busy=running}
    // One button: what is missing is asked for, one page after the other, and the silence is turned on when nothing is.
    var enabling by rememberSaveable {mutableStateOf(false)}
    var asked by rememberSaveable {mutableIntStateOf(0)}
    fun openNext() {
        when {
            !access.ringer -> {asked=1;if(!AccessPages.open(context,PhoneAccess.RINGER,runtime)) {enabling=false;onAccess()}}
            !access.exact -> {asked=2;if(!AccessPages.open(context,PhoneAccess.EXACT_ALARMS,runtime)) {enabling=false;onAccess()}}
        }
    }
    LaunchedEffect(enabling,access.ringer,access.exact) {
        if(!enabling)return@LaunchedEffect
        if(ready) {enabling=false;asked=0;onSave(p.copy(autoSilent=true,enabled=p.enabled.ifEmpty {dailyPrayers}))}
        // Only the page after one that was just granted: whoever comes back without granting is not sent there again.
        else if(asked==1 && access.ringer)openNext()
    }
    fun run(block: ()->Unit) {scope.launch {withContext(prayerDispatcher) {block()};turning++}}
    SilenceContent(p,s,moment,state,missed,trial,ready,fixed,access.ringer,access.exact,{localizedMode(context,it)},
        onSave=onSave,onBack=onBack,onEnable={if(ready)onSave(p.copy(autoSilent=true,enabled=p.enabled.ifEmpty {dailyPrayers})) else {enabling=true;openNext()}},
        onRestore=onRestore,onMore={run {runtime.extendSilence(10)}},onSilenceNow={if(ready)onSilenceNow(it) else {enabling=false;openNext()}},onTrial={if(ready)run {runtime.silenceTrial()} else {enabling=false;openNext()}},onIqama=onIqama,launch={LaunchCard(resumed)}) {
        // One run of the whole chain (adhan, silence, iqama, sound back), so it can be trusted before the next prayer.
        if(ready) {
            RowLine()
            Text(stringResource(R.string.trial_title),color=LocalPalette.current.text,fontSize=15.sp,fontWeight=FontWeight.Medium,modifier=Modifier.padding(top=12.dp))
            Text(stringResource(R.string.trial_description),color=LocalPalette.current.secondary,fontSize=12.sp,lineHeight=18.sp)
            Action(stringResource(R.string.trial_start),Modifier.fillMaxWidth().padding(vertical=8.dp),onClick={run {runtime.scheduledTrial()}})
        }
    }
    if(p.autoSilent)BackgroundReadiness(resumed)
}

/** What the page says, for any state of the phone: drawn the same in the app and in its pictures. */
@Composable fun SilenceContent(p: Preferences,s: Session?,now: Instant,state: SilenceState,missed: Boolean,trial: SilenceLog.TrialState,ready: Boolean,fixed: Boolean,ringer: Boolean,exact: Boolean,mode: (Ringer)->String,
    onSave: (Preferences)->Unit,onBack: ()->Unit={},onEnable: ()->Unit={},onRestore: ()->Unit={},onMore: ()->Unit={},onSilenceNow: (Int)->Unit={},onTrial: ()->Unit={},onIqama: ()->Unit={},launch: @Composable ()->Unit={},advanced: @Composable ColumnScope.()->Unit={}) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val today=remember(p,now.epochSecond/60) {PrayerCalculator().around(now,p).flatMap {it.events}.filter {it.prayer.isPrayer}}
    val until=state.until?.takeIf {it>now}
    val paused=p.silencePaused(now)
    val on=p.autoSilent && p.enabled.isNotEmpty()
    val next=today.filter {it.time>now && it.prayer in p.enabled}.minByOrNull {it.time}
    FormPage(stringResource(R.string.silence_phone_23),stringResource(R.string.silence_enable_help),stringResource(R.string.settings_back),onBack) {
        val good=until!=null || on && ready && !paused && !state.rests && !missed
        Panel(Modifier.fillMaxWidth().padding(bottom=20.dp),radius=28,selected=good) {
            Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                    Box(Modifier.size(58.dp).clip(CircleShape).background(Brush.verticalGradient(if(good)listOf(Color(0xFF3EB28C),Color(0xFF126D53)) else listOf(Color(0xFF8F7BE8),Color(0xFF4B3DA6)))),contentAlignment=Alignment.Center) {
                        Glyph(when {until!=null->"moon";paused||state.rests->"pause";good->"check";else->"moon"},Color.White,Modifier.size(28.dp))
                    }
                    Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(3.dp)) {
                        Text(when {
                            fixed -> stringResource(R.string.en_silent_fixed)
                            until!=null -> stringResource(R.string.silent_until_23,localizedUiTime(until,p))
                            !on -> stringResource(R.string.en_home_silent_off)
                            !ready -> stringResource(R.string.en_home_silent_needs_setup)
                            paused -> stringResource(R.string.silence_paused_until_23,localizedUiDate(Instant.ofEpochSecond(p.silencePausedUntil).atZone(p.city.zoneId).toLocalDate()))
                            state.rests -> stringResource(R.string.silence_rests_excused_23)
                            missed -> stringResource(R.string.silence_missed_23)
                            next!=null -> stringResource(R.string.silence_next_at,localizedPrayerName(next.prayer,next.time,p),localizedUiTime(next.time,p))
                            else -> stringResource(R.string.silence_auto_on_23)
                        },color=if(on && missed && until==null)c.amber else c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,lineHeight=25.sp)
                        val help=when {
                            fixed || until!=null -> null
                            on && !ready -> null
                            on && paused -> stringResource(R.string.silence_pause_note)
                            on && state.rests -> stringResource(R.string.silence_rests_note)
                            on && missed -> stringResource(R.string.silence_missed_note)
                            on -> stringResource(R.string.silence_on_note)
                            else -> null
                        }
                        if(help!=null)Text(help,color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
                        // When it last silenced by itself, for whoever wonders whether it still does.
                        if(on)state.answered?.let {Text(stringResource(R.string.silence_last_23,localizedUiDate(it.atZone(p.city.zoneId).toLocalDate())+" · "+localizedUiTime(it,p)),color=c.secondary,fontSize=12.sp)}
                    }
                }
                if(on && !ready && !fixed) {
                    if(!ringer)NoteRow(stringResource(R.string.health_ringer))
                    if(!exact)NoteRow(stringResource(R.string.health_exact))
                }
                if(until!=null) {
                    Countdown(until,now,c.mint)
                    MainButton(stringResource(R.string.silence_end_now_23),"sound",onClick=onRestore)
                    Action(stringResource(R.string.silence_ten_more_23),Modifier.fillMaxWidth(),onClick=onMore)
                } else if(s!=null && s.state !in listOf(SessionState.RESTORED,SessionState.USER_OVERRIDE,SessionState.IDLE,SessionState.ACTIVE)) {
                    // The sound could not be given back: said plainly, with the way to do it.
                    NoteRow(stringResource(R.string.en_silent_check_phone))
                    Text(stringResource(R.string.en_silent_restore_info,localizedUiTime(Instant.ofEpochMilli(s.deadline),p),mode(s.original)),color=c.secondary,fontSize=13.sp)
                    MainButton(stringResource(R.string.silence_end_now_23),"sound",onClick=onRestore)
                }
                if(!fixed && (!on || !ready))MainButton(stringResource(R.string.silence_one_tap_23),"moon",onClick=onEnable)
                if(on)SwitchRow(stringResource(R.string.en_silent_title),true) {onSave(p.copy(autoSilent=false))}
            }
        }
        // Without it nothing on this page comes true once Najwa is closed, so it comes first.
        if(on && !fixed)launch()
        if(!fixed) {
            FormGroup(stringResource(R.string.silence_stage3_23),stringResource(R.string.silence_try_note)) {
                val state=trial.state
                if(state!=SilenceLog.Trial.NONE) {
                    val ok=state==SilenceLog.Trial.WORKED
                    NoteRow(if(state==SilenceLog.Trial.WAITING)stringResource(R.string.silence_try_waiting,java.time.Duration.between(now,trial.at).seconds.coerceIn(1,30)) else stringResource(when(state) {
                        SilenceLog.Trial.SILENT->R.string.silence_try_silent;SilenceLog.Trial.WORKED->R.string.silence_try_worked
                        SilenceLog.Trial.NOT_SILENT->R.string.silence_try_not_silent;SilenceLog.Trial.NOT_BACK->R.string.silence_try_not_back;SilenceLog.Trial.LATE->R.string.silence_try_late
                        else->R.string.silence_try_already
                    }),good=ok,glyph=when(state) {SilenceLog.Trial.WAITING,SilenceLog.Trial.SILENT->"clock";SilenceLog.Trial.WORKED->"check";else->"warning"})
                }
                val busy=state==SilenceLog.Trial.WAITING || state==SilenceLog.Trial.SILENT
                Button(onTrial,Modifier.fillMaxWidth().padding(vertical=6.dp).heightIn(min=52.dp),enabled=!busy && until==null,colors=solidColors()) {
                    Text(stringResource(if(state==SilenceLog.Trial.NONE) R.string.silence_try_button else R.string.silence_try_again_23),fontWeight=FontWeight.Bold)
                }
            }
            FormGroup(stringResource(R.string.silence_now_23),stringResource(R.string.silence_now_tile_hint)) {
                val lengths=mapOf(15 to minutesText(15),30 to minutesText(30),60 to minutesText(60))
                Segments(lengths.keys.toList(),null,{lengths.getValue(it)}) {onSilenceNow(it)}
            }
        }
        FormGroup(stringResource(R.string.silence_prayers_23),stringResource(R.string.silence_follows_adhan_23)) {
            PrayerChips(p.enabled) {onSave(p.copy(enabled=it))}
            if(p.enabled.isEmpty())NoteRow(stringResource(R.string.en_silent_choose_prayer))
            val date=now.atZone(p.city.zoneId).toLocalDate()
            // Each with today's own hours, and its length a tap away.
            val events=today.filter {it.time.atZone(p.city.zoneId).toLocalDate()==date && it.prayer in p.enabled}.distinctBy {it.prayer}
            events.forEach {e->
                RowLine()
                val friday=p.isJumuah(e)
                val hours=stringResource(R.string.silence_from_to,localizedUiTime(e.time,p),localizedUiTime(e.time.plusSeconds(p.silenceFor(e)*60L),p))
                val least=if(friday) 5 else maxOf(p.minimumSilence(e.prayer),(p.clockIqama(e) ?: 0)+SILENCE_AFTER_IQAMA_MINUTES)
                StepRow(localizedPrayerName(e.prayer,e.time,p),p.windowFor(e),least.coerceAtMost(120)..120,5,hours) {m->onSave(if(friday)p.copy(fridaySilenceMinutes=m) else p.copy(silenceMinutes=p.silenceMinutes+(e.prayer to m)))}
            }
            if(p.jumuah && Prayer.DHUHR in p.enabled && events.none {p.isJumuah(it)}) {
                RowLine();StepRow(stringResource(R.string.prayer_jumuah),p.fridaySilenceMinutes,5..120,5,stringResource(R.string.jumuah_silence_title)) {onSave(p.copy(fridaySilenceMinutes=it))}
            }
            RowLine();LinkRow(stringResource(R.string.system_iqama),glyph="mosque",onClick=onIqama)
        }
        if(p.ramadanMode && Prayer.ISHA in p.enabled)FormGroup(stringResource(R.string.ramadan_title)) {
            SwitchRow(stringResource(R.string.silence_taraweeh_23),p.taraweehSilence,stringResource(R.string.silence_taraweeh_help_23)) {onSave(p.copy(taraweehSilence=it))}
            if(p.taraweehSilence)StepRow(stringResource(R.string.silence_taraweeh_length_23),p.taraweehSilenceMinutes,30..240,10) {onSave(p.copy(taraweehSilenceMinutes=it))}
        }
        FormGroup(note=stringResource(R.string.silence_pause_note)) {
            if(paused)LinkRow(stringResource(R.string.silence_resume_23),localizedUiDate(Instant.ofEpochSecond(p.silencePausedUntil).atZone(p.city.zoneId).toLocalDate()),glyph="play") {onSave(p.copy(silencePausedUntil=0))}
            else {
                val days=listOf(0,1,3,7,30)
                MenuRow(stringResource(R.string.silence_pause_23),days,0,{if(it==0) stringResource(R.string.silence_pause_none) else if(it==1) stringResource(R.string.silence_pause_day_23) else numberText(R.string.silence_pause_days_23,it)},glyph="pause") {d->if(d>0)onSave(p.copy(silencePausedUntil=now.epochSecond+d*86_400L))}
            }
            if(p.prayerLog) {RowLine();SwitchRow(stringResource(R.string.silence_rests_excused_23),p.silenceRestsExcused,stringResource(R.string.silence_rests_note)) {onSave(p.copy(silenceRestsExcused=it))}}
        }
        FormGroup {SwitchRow(stringResource(R.string.silence_by_button_23),p.silenceButton,stringResource(R.string.silence_by_button_help_23)) {onSave(p.copy(silenceButton=it))}}
        ExpandableSettings(stringResource(R.string.silence_more_23),stringResource(R.string.silence_more_note)) {
            Text(stringResource(R.string.en_silent_phone_mode),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Medium)
            Segments(listOf(Ringer.SILENT,Ringer.VIBRATE),p.mode,{mode(it)}) {onSave(p.copy(mode=it))}
            Text(stringResource(R.string.en_silent_no_audio_change)+" "+stringResource(R.string.en_silent_timing),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            Text(stringResource(R.string.en_silent_alarm_icon),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            // Where a phone refuses Najwa a rule of its own, its silence cannot be told apart from the person's own quiet once both are on.
            Text(stringResource(R.string.silence_dnd_note_23)+" "+stringResource(if(org.najwa.app.platform.AndroidAudio.apart(LocalContext.current)) R.string.silence_dnd_after_23 else R.string.silence_dnd_ends_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            advanced()
        }
    }
}
private fun localizedMode(context: android.content.Context,mode: Ringer)=context.say(when(mode) {Ringer.SILENT->R.string.en_silent_mode_silent;Ringer.VIBRATE->R.string.en_silent_mode_vibrate;Ringer.NORMAL->R.string.en_silent_mode_normal})
/** The switch of the whole app: the off state stays visible on every theme. */
@Composable internal fun silenceSwitchColors() = LocalPalette.current.let { c -> SwitchDefaults.colors(checkedThumbColor=c.bg,checkedTrackColor=c.green,uncheckedThumbColor=c.secondary,uncheckedTrackColor=c.track,uncheckedBorderColor=c.border) }
