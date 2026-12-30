package org.najwa.app.ui

import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.app.prayerDispatcher
import org.najwa.core.*
import java.time.Instant

// Everything that calls: how an alert looks and sounds, the live timer, the real alarms, and the iqama they all follow.

/** The next prayer, or an example of one, for the pictures on these pages. */
@Composable private fun exampleEvent(p: Preferences,now: Instant): PrayerEvent = remember(p,now.epochSecond/60) {
    runCatching {PrayerCalculator().around(now,p).flatMap {it.events}.filter {it.prayer.isPrayer && it.time>now}.minByOrNull {it.time}}.getOrNull() ?: PrayerEvent(Prayer.ASR,now.plusSeconds(600))
}

/** The prayer's alert as it arrives, with the details shown or kept back as they will be. */
@Composable fun AlertPreview(p: Preferences,now: Instant) {
    val c=LocalPalette.current;val context=LocalContext.current
    val e=exampleEvent(p,now)
    Row(Modifier.fillMaxWidth().padding(vertical=8.dp).clip(RoundedCornerShape(22.dp)).background(if(c.dark)c.bg else c.selected.copy(alpha=.6f)).semantics(mergeDescendants=true) {}.padding(14.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(36.dp).clip(CircleShape).background(c.accent.light),contentAlignment=Alignment.Center) {Glyph("bell",Color.White,Modifier.size(19.dp))}
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
            val adhan=stringResource(R.string.system_adhan);val iqama=stringResource(R.string.system_iqama)
            Text(stringResource(R.string.system_adhan_title,localizedPrayerName(e.prayer,e.time,p)),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
            Text("$adhan ${localizedUiTime(e.time,p)}"+if(p.isJumuah(e))"" else " · $iqama ${localizedUiTime(p.iqamaAt(e),p)}",color=c.text,fontSize=13.sp)
            Text(p.city.shown(),color=c.secondary,fontSize=12.sp)
        }
        if(p.alertPicture) {
            val art=remember(e.prayer,p.accent) {AlertArt.bitmap(context,e.prayer,false,p.accent,128).asImageBitmap()}
            Image(art,null,Modifier.size(46.dp).clip(RoundedCornerShape(10.dp)))
        }
    }
}

/** The live timer as it will look, going through its four stages. */
@Composable fun TimerPreview(p: Preferences,now: Instant) {
    val c=LocalPalette.current;val still=rememberStill()
    val step=if(still) 0 else eachSecond(now) {((it.epochSecond/4)%4).toInt()}
    data class Look(val label: Int,val color: Color,val glyph: String,val time: String?,val at: Float)
    val looks=listOf(Look(R.string.timer_to_adhan,if(p.accent==Accent.GOLD||p.accent==Accent.SKY) Color(0xFF3EB28C) else p.accent.shades.dark,"bell","04:47",.12f),Look(R.string.timer_adhan_now,Color(0xFFFF9E6D),"bell",null,.3f),
        Look(R.string.timer_to_iqama,Color(0xFFF0C787),"people","12:30",.55f),Look(R.string.timer_praying,Color(0xFF8FD0E6),"moon",null,.85f))
    val look=looks[if(step==3 && !p.timerPrayer) 2 else step]
    val name=stringResource(R.string.en_prayer_asr)
    val context=LocalContext.current
    Column(Modifier.fillMaxWidth().padding(vertical=8.dp).clip(RoundedCornerShape(24.dp)).background(Color(0xFF0B1A16)).semantics(mergeDescendants=true) {}.padding(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            if(p.timerLook==TimerLook.RING)Ring(look.at,look.color,Modifier.size(42.dp),4.dp) {Glyph(look.glyph,look.color,Modifier.size(18.dp))}
            else Box(Modifier.size(38.dp).clip(CircleShape).background(look.color.copy(alpha=.2f)),contentAlignment=Alignment.Center) {Glyph(look.glyph,look.color,Modifier.size(19.dp))}
            Column(Modifier.weight(1f)) {
                if(p.timerLook!=TimerLook.MINIMAL)Text(name,color=Madar.ivory,fontSize=17.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(look.label),color=look.color,fontSize=13.sp,fontWeight=FontWeight.Medium)
            }
            if(look.time!=null)Text(Counts.digits(context,look.time),color=look.color,fontSize=22.sp,fontWeight=FontWeight.Bold)
        }
        if(p.timerLook!=TimerLook.MINIMAL)StageBar(look.at,look.color,Modifier.fillMaxWidth(),Color.White.copy(alpha=.18f))
    }
}

@Composable fun TimerScreen(runtime: NajwaRuntime,p: Preferences,now: Instant,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current;val scope=rememberCoroutineScope()
    val access=rememberAccess(runtime)
    var tried by remember {mutableStateOf<Boolean?>(null)}
    FormPage(stringResource(R.string.timer_title),stringResource(R.string.timer_page_note),stringResource(R.string.settings_back),onBack) {
        FormGroup {
            TimerPreview(p,now)
            val looks=mapOf(TimerLook.RING to R.string.timer_look_ring,TimerLook.BAR to R.string.timer_look_bar,TimerLook.MINIMAL to R.string.timer_look_minimal)
            Segments(looks.keys.toList(),p.timerLook,{stringResource(looks.getValue(it))}) {onSave(p.copy(timerLook=it))}
            LinkRow(stringResource(R.string.timer_try),glyph="play") {scope.launch {tried=withContext(prayerDispatcher) {PrayerTimers.demo(runtime.notifications,p,Prayer.ASR)}}}
            if(tried==true)NoteRow(stringResource(R.string.timer_try_note),good=true)
            if(tried==false || !access.notifications)NoteRow(stringResource(if(access.notifications)R.string.timer_off_note else R.string.status_needs_23),stringResource(R.string.settings_fix)) {
                if(access.notifications)openSystemIntent(context,Intent(android.provider.Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE,context.packageName).putExtra(android.provider.Settings.EXTRA_CHANNEL_ID,PrayerNotifications.LIVE))
                else AccessPages.open(context,PhoneAccess.NOTIFICATIONS,runtime)
            }
        }
        FormGroup {
            SwitchRow(stringResource(R.string.timer_before_adhan),p.timerAdhan,glyph="bell") {onSave(p.copy(timerAdhan=it))}
            if(p.timerAdhan)SlideRow(stringResource(R.string.timer_lead),p.timerAdhanLead,1..30,presets=listOf(3,5,10,15)) {onSave(p.copy(timerAdhanLead=it))}
        }
        FormGroup(note=if(p.timerAdhan && p.liveIqama)stringResource(if(p.timerContinuous)R.string.timer_one_note else R.string.timer_two_note) else null) {
            SwitchRow(stringResource(R.string.timer_before_iqama),p.liveIqama,glyph="people") {onSave(p.copy(liveIqama=it))}
            if(p.liveIqama) {
                val whole=stringResource(R.string.timer_from_adhan)
                SlideRow(stringResource(R.string.timer_lead),p.timerIqamaLead,0..60,presets=listOf(0,5,10,15),label={if(it==0) whole else minutesText(it)}) {onSave(p.copy(timerIqamaLead=it))}
                if(p.timerAdhan)SwitchRow(stringResource(R.string.timer_continuous),p.timerContinuous) {onSave(p.copy(timerContinuous=it))}
            }
            SwitchRow(stringResource(R.string.timer_prayer_phase),p.timerPrayer) {onSave(p.copy(timerPrayer=it))}
            SwitchRow(stringResource(R.string.timer_sound_23),p.timerAlert) {onSave(p.copy(timerAlert=it))}
        }
        FormGroup(stringResource(R.string.timer_prayers)) {PrayerChips(p.timerPrayers) {onSave(p.copy(timerPrayers=it))}}
        AlarmGroups(runtime,p,now,access.exact,onSave)
    }
}

/** The real alarms: at the adhan, at the iqama, and to wake up. Each rings and stops on its own. */
@Composable fun AlarmGroups(runtime: NajwaRuntime,p: Preferences,now: Instant,exact: Boolean,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    val any=p.alarmAdhan || p.alarmIqama || p.wakeAlarm
    @Composable fun Allow() {if(any && !exact)NoteRow(stringResource(R.string.health_exact),stringResource(R.string.settings_fix)) {AccessPages.open(context,PhoneAccess.EXACT_ALARMS,runtime)}}
    val waiting=remember(p,now.epochSecond/30) {PrayerAlarms.wanted(p,now,runtime.calculator,PrayerLog())}
    FormGroup(stringResource(R.string.alarm_group),stringResource(R.string.alarm_group_note)) {
        SwitchRow(stringResource(R.string.alarm_at_adhan),p.alarmAdhan,glyph="alarm") {onSave(p.copy(alarmAdhan=it))}
        SwitchRow(stringResource(R.string.alarm_at_iqama),p.alarmIqama,glyph="people") {onSave(p.copy(alarmIqama=it))}
        if(p.alarmAdhan || p.alarmIqama)PrayerChips(p.alarmPrayers) {onSave(p.copy(alarmPrayers=it))}
        if(p.alarmAdhan || p.alarmIqama)Allow()
    }
    FormGroup(note=stringResource(R.string.wake_note)) {
        SwitchRow(stringResource(R.string.wake_alarm_23),p.wakeAlarm,glyph="dawn") {onSave(p.copy(wakeAlarm=it))}
        if(p.wakeAlarm) {
            Segments(listOf(Prayer.FAJR,Prayer.SUNRISE),p.wakeBefore,{stringResource(R.string.wake_before_23)+" "+localizedPrayerName(it)}) {onSave(p.copy(wakeBefore=it))}
            SlideRow(stringResource(R.string.wake_lead_23),p.wakeMinutes,0..180,5,listOf(15,30,45,60)) {onSave(p.copy(wakeMinutes=it))}
            waiting.firstOrNull {it.kind==AlarmKind.WAKE}?.let {LinkRow(stringResource(R.string.wake_next_23),localizedUiTime(it.at,p))}
            Allow()
            LinkRow(stringResource(R.string.alarm_try),glyph="play") {PrayerAlarms.demo(context,p,runtime.notifications)}
        }
    }
}

/** When each iqama is, how long each prayer takes, and Friday: one page the counter, the alerts, the silence and the widgets all follow. */
/** The minutes from each adhan to its iqama, with today's hour of it. */
@Composable internal fun IqamaTimes(p: Preferences,events: List<PrayerEvent>,onSave: (Preferences)->Unit) {
    dailyPrayers.forEachIndexed {i,prayer->
        if(i>0)RowLine()
        val e=events.firstOrNull {it.prayer==prayer}
        val at=e?.let {stringResource(R.string.system_iqama)+" "+localizedUiTime(it.time.plusSeconds(60L*(p.clockIqama(it) ?: p.iqamaMinutes.getValue(prayer))),p)}
        StepRow(localizedPrayerName(prayer),p.iqamaMinutes.getValue(prayer),1..120,1,at,enabled=p.iqamaClock[prayer]==null) {onSave(p.copy(iqamaMinutes=p.iqamaMinutes+(prayer to it),activeMosque=null))}
    }
}

@Composable fun IqamaScreen(p: Preferences,now: Instant,mosque: String?,onSave: (Preferences)->Unit,onMosques: ()->Unit,onBack: ()->Unit) {
    val events=remember(p,now.epochSecond/60) {runCatching {PrayerCalculator().calculate(now.atZone(p.city.zoneId).toLocalDate(),p).prayers}.getOrDefault(emptyList())}
    var usual by remember {mutableStateOf(false)}
    if(usual)AskDialog(stringResource(R.string.defaults_23),stringResource(R.string.iqama_usual_ask_23),stringResource(R.string.defaults_23),{usual=false}) {onSave(p.copy(iqamaMinutes=freshIqamaMinutes(),iqamaClock=emptyMap(),activeMosque=null))}
    FormPage(stringResource(R.string.system_iqama),stringResource(R.string.iqama_page_note_23),stringResource(R.string.settings_back),onBack) {
        FormGroup(stringResource(R.string.alerts_iqama_times_title),stringResource(R.string.iqama_mosque_note)) {
            IqamaTimes(p,events,onSave)
            RowLine();LinkRow(stringResource(R.string.mosque_title),mosque,glyph="mosque",onClick=onMosques)
            RowLine();LinkRow(stringResource(R.string.defaults_23),glyph="restore") {usual=true}
        }
        IqamaClockSettings(p) {onSave(it.copy(activeMosque=null))}
        FormGroup {
            SwitchRow(uiText("عداد الإقامة"),p.showIqamaCountdown,uiText("بعد الأذان، يعرض المتبقي على الإقامة في الرئيسية والويدجت")) {onSave(p.copy(showIqamaCountdown=it))}
        }
        FormGroup(stringResource(R.string.prayer_jumuah)) {
            SwitchRow(stringResource(R.string.jumuah_title),p.jumuah,stringResource(R.string.jumuah_subtitle)) {onSave(p.copy(jumuah=it))}
        }
    }
}

/** The sounds: one for all the prayers, one of its own for any of them, the iqama, and how the adhan is played. */
@Composable fun SoundScreen(runtime: NajwaRuntime,p: Preferences,onSave: (Preferences)->Unit,open: (Intent)->Unit,onBack: ()->Unit) {
    var one by remember {mutableStateOf<Prayer?>(null)}
    var iqama by remember {mutableStateOf(false)}
    FormPage(stringResource(R.string.sounds_page_23),stringResource(R.string.sound_screen_intro),stringResource(R.string.settings_back),onBack) {
        AdhanSoundSettings(runtime,open)
        FormGroup(stringResource(R.string.sound_each_23)) {
            dailyPrayers.forEachIndexed {i,prayer->
                if(i>0)RowLine()
                val sounds=runtime.notifications.soundsFor(prayer)
                val name=remember(one) {if(sounds.hasOwn()) sounds.selected() else null}
                LinkRow(localizedPrayerName(prayer),if(name==null) stringResource(R.string.sound_same_23) else soundName(name),glyph=prayerGlyph(prayer)) {one=prayer}
            }
            RowLine()
            val own=remember(iqama) {if(runtime.notifications.iqamaSounds.hasOwn()) runtime.notifications.iqamaSounds.selected() else null}
            LinkRow(stringResource(R.string.iqama_sound_23),if(own==null) stringResource(R.string.sound_none_23) else soundName(own),glyph="people") {iqama=true}
        }
        FormGroup {FlipRow(p,onSave)}
        FormGroup(stringResource(R.string.enhanced_title),stringResource(R.string.enhanced_help_23)) {
            SwitchRow(stringResource(R.string.enhanced_switch),p.enhancedAdhan,stringResource(R.string.enhanced_switch_help)) {onSave(p.copy(enhancedAdhan=it))}
            if(p.enhancedAdhan) {
                SwitchRow(stringResource(R.string.enhanced_fade),p.adhanFadeIn,stringResource(R.string.enhanced_fade_help)) {onSave(p.copy(adhanFadeIn=it))}
                SwitchRow(stringResource(R.string.enhanced_calls),p.quietDuringCalls,stringResource(R.string.enhanced_calls_help)) {onSave(p.copy(quietDuringCalls=it))}
                SwitchRow(stringResource(R.string.enhanced_headphones),p.headphonesOnly,stringResource(R.string.enhanced_headphones_help)) {onSave(p.copy(headphonesOnly=it))}
                Text(stringResource(R.string.enhanced_volume_key),color=LocalPalette.current.secondary,fontSize=12.sp,lineHeight=18.sp,modifier=Modifier.padding(vertical=8.dp))
            }
        }
        FormGroup(stringResource(R.string.access_title),stringResource(R.string.access_note)) {
            SwitchRow(stringResource(R.string.access_announce),p.announceAdhan,stringResource(R.string.access_announce_help)) {onSave(p.copy(announceAdhan=it,enhancedAdhan=p.enhancedAdhan || it))}
            SwitchRow(stringResource(R.string.access_flash),p.flashAlert,stringResource(R.string.access_flash_help)) {onSave(p.copy(flashAlert=it,enhancedAdhan=p.enhancedAdhan || it))}
        }
    }
    one?.let {PrayerSoundDialog(it) {one=null}}
    if(iqama)OwnSoundDialog(runtime,runtime.notifications.iqamaSounds,stringResource(R.string.iqama_sound_23),stringResource(R.string.sound_none_23)) {iqama=false}
}
/** Turning the phone on its face stops what is sounding. Only a sound that Najwa plays itself can be stopped so, and the switch sees to that. */
@Composable fun FlipRow(p: Preferences,onSave: (Preferences)->Unit)=SwitchRow(stringResource(R.string.flip_title_23),p.flipToStop && p.enhancedAdhan,stringResource(R.string.flip_help_23),glyph="phone") {onSave(if(it) p.copy(flipToStop=true,enhancedAdhan=true) else p.copy(flipToStop=false))}
@Composable fun soundName(s: AdhanSound): String = when {
    s.error!=null -> stringResource(R.string.sound_unavailable_title)
    AdhanSounds.builtInIndex(s.uri)!=null -> stringResource(if(AdhanSounds.builtInIndex(s.uri)==1)R.string.sound_adhan_1 else R.string.sound_adhan_2)
    s.fileName!=null -> s.name
    else -> stringResource(R.string.sound_alarm_default)
}
