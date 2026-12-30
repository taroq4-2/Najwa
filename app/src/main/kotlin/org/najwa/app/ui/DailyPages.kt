package org.najwa.app.ui

import android.app.TimePickerDialog
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.MainActivity
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.appLanguage
import org.najwa.app.platform.*
import org.najwa.app.supportedLanguages
import org.najwa.core.*
import java.time.LocalDate

// The pages of every day in Settings: the times, the reminders, the look, the khatma and the companion.

@Composable private fun signed(minutes: Int)=if(minutes==0) numberText(R.string.minutes_23,0) else stringResource(R.string.minutes_signed,if(minutes>0) "\u200E+$minutes" else "\u200E\u2212${-minutes}")

// ───────────────────────────── The times ─────────────────────────────

@Composable fun CalculationScreen(p: Preferences,onSave: (Preferences)->Unit,onCity: ()->Unit,onBack: ()->Unit,onSecondCity: ()->Unit={},onLocated: (City)->Unit={}) {
    val c=LocalPalette.current
    val locale=LocalConfiguration.current.locales[0];val context=LocalContext.current
    var askOffsets by rememberSaveable {mutableStateOf(false)}
    var failed by remember {mutableStateOf<Int?>(null)}
    val (busy,locate)=rememberCityLocator(onCity={failed=null;onLocated(it)},onError={failed=it})
    fun country(city: City)=(city.countryCode ?: "SA".takeIf {city==Preferences().city})?.let {java.util.Locale("",it).getDisplayCountry(locale)}?.takeIf {it.isNotBlank()}
        ?: java.util.TimeZone.getTimeZone(city.zone).getDisplayName(false,java.util.TimeZone.LONG,locale)
    FormPage(stringResource(R.string.times_page_23),null,stringResource(R.string.settings_back),onBack) {
        FormGroup(uiText("المدينة")) {
            LinkRow(p.city.shown(),country(p.city),glyph="pin",onClick=onCity)
            RowLine();LinkRow(stringResource(if(busy)R.string.locate_busy else R.string.locate_my_location),glyph="target") {if(!busy)locate()}
            failed?.let {NoteRow(stringResource(it))}
        }
        FormGroup(note=stringResource(R.string.second_city_help)) {
            LinkRow(stringResource(R.string.second_city_title),p.secondCity?.let {it.shown()+" · "+country(it)} ?: stringResource(R.string.second_city_none),glyph="globe",onClick=onSecondCity)
            if(p.secondCity!=null) {RowLine();LinkRow(stringResource(R.string.second_city_remove),glyph="trash") {onSave(p.copy(secondCity=null))}}
        }
        FormGroup(uiText("طريقة الحساب")) {
            MenuRow(uiText("طريقة الحساب"),Method.entries.toList(),p.method,{localizedMethodName(it)}) {org.najwa.app.platform.MethodChoice.keep(context);onSave(p.copy(method=it))}
            suggestedMethod(p.city.countryCode)?.takeIf {it!=p.method}?.let {s->
                NoteRow(stringResource(R.string.method_suggested_23,localizedMethodName(s)),stringResource(R.string.method_use),good=true,glyph="sparkle") {onSave(p.copy(method=s))}
            }
            if(p.method==Method.CUSTOM) {
                AngleRow(uiText("زاوية الفجر"),p.customFajr) {onSave(p.copy(customFajr=it))}
                AngleRow(uiText("زاوية العشاء"),p.customIsha) {onSave(p.copy(customIsha=it))}
            }
            val note=when(p.method) {
                Method.UMM_AL_QURA->R.string.method_note_interval
                Method.QATAR->R.string.method_note_ninety_23
                Method.MOONSIGHTING,Method.DUBAI,Method.TURKEY,Method.SINGAPORE,Method.INDONESIA,Method.MOROCCO,Method.TUNISIA,Method.MALAYSIA->R.string.method_note_adjusted
                else->null
            }
            if(note!=null)Text(stringResource(note),Modifier.padding(vertical=6.dp),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            // The person's own minutes are added on top of the method's.
            if(note==R.string.method_note_adjusted && p.offsets.any {it.value!=0})NoteRow(stringResource(R.string.offsets_over_23),stringResource(R.string.offsets_reset)) {askOffsets=true}
            RowLine();MenuRow(uiText("حساب العصر"),listOf(false,true),p.hanafi,{stringResource(if(it)R.string.asr_hanafi_23 else R.string.asr_standard_23)}) {onSave(p.copy(hanafi=it))}
            RowLine();MenuRow(uiText("تقدير الشفق في خطوط العرض العالية"),HighLatitude.entries.toList(),p.highLatitude,{uiText(it.label)}) {onSave(p.copy(highLatitude=it))}
            // Only where the sun may stay up or down for days.
            if(kotlin.math.abs(p.city.latitude)>60 || p.polarEstimate) {
                RowLine();SwitchRow(stringResource(R.string.polar_title_23),p.polarEstimate,stringResource(R.string.polar_help_23)) {onSave(p.copy(polarEstimate=it))}
                if(!p.polarEstimate)Text(uiText("عند غياب الشروق أو الغروب، يعرض نجوى تعذّر الحساب ويوقف جدولة الصمت."),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            }
        }
        MinuteOffsets(p,onSave) {askOffsets=true}
        FormGroup(note=stringResource(R.string.hijri_help)) {
            StepRow(stringResource(R.string.hijri_title),p.hijriOffset,-2..2,help=localizedUiHijriDate(LocalDate.now(p.city.zoneId),p.hijriOffset),
                label={if(it==0) stringResource(R.string.hijri_none) else stringResource(R.string.days_signed,if(it>0) "\u200E+$it" else "\u200E\u2212${-it}")}) {onSave(p.copy(hijriOffset=it))}
        }
        FormGroup(note=stringResource(R.string.elevation_help_23)) {
            SlideRow(stringResource(R.string.elevation_title_23),p.elevation,0..6000,50,listOf(0,250,500,1000,1500,2000),
                label={if(it==0) stringResource(R.string.elevation_none_23) else numberText(R.string.elevation_meters,it)},short={num(it.toLong())}) {onSave(p.copy(elevation=it))}
        }
    }
    if(askOffsets) {
        val changed=Prayer.entries.filter {p.offset(it)!=0}.map {localizedPrayerName(it)+" "+signed(p.offset(it))}.joinToString(" · ")
        AskDialog(stringResource(R.string.offsets_reset),changed,stringResource(R.string.offsets_reset),{askOffsets=false}) {onSave(p.copy(offsets=emptyMap()))}
    }
}

/** A question before something is undone or erased. */
@Composable fun AskDialog(title: String,text: String,action: String,onDismiss: ()->Unit,/** Nothing is lost by a yes. */ calm: Boolean=false,onYes: ()->Unit)=AlertDialog(onDismissRequest=onDismiss,
    title={Text(title)},text={Text(text)},confirmButton={TextButton(onClick={onDismiss();onYes()}) {Text(action,color=if(calm) LocalPalette.current.mint else accent("coral").ink)}},
    dismissButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.action_cancel))}})

@Composable private fun AngleRow(title: String,value: Double,onChange: (Double)->Unit) {
    val context=LocalContext.current
    StepRow(title,(value*2).toInt().coerceIn(2,60),2..60,label={Counts.digits(context,"%.1f°".format(java.util.Locale.US,it/2.0))}) {onChange(it/2.0)}
}

/** Per-prayer minute corrections, to match the local mosque or official calendar. */
@Composable fun MinuteOffsets(p: Preferences,onSave: (Preferences)->Unit,onReset: ()->Unit) {
    val changed=p.offsets.count {it.value!=0}
    ExpandableSettings(stringResource(R.string.offsets_title),if(changed==0)stringResource(R.string.offsets_none) else pluralStringResource(R.plurals.offsets_changed,changed,changed)) {
        Text(stringResource(R.string.offsets_help),color=LocalPalette.current.secondary,fontSize=12.sp,lineHeight=18.sp)
        Prayer.entries.forEachIndexed {i,prayer->
            if(i>0)RowLine()
            StepRow(localizedPrayerName(prayer),p.offset(prayer),-MAX_OFFSET_MINUTES..MAX_OFFSET_MINUTES,label={signed(it)}) {n->
                onSave(p.copy(offsets=(p.offsets+(prayer to n)).filterValues {it!=0}))
            }
        }
        if(changed>0)TextButton(onClick=onReset,modifier=Modifier.heightIn(min=48.dp)) {Text(stringResource(R.string.offsets_reset),color=accent("coral").ink)}
    }
}

// ───────────────────────────── The reminders ─────────────────────────────

/** Ramadan, and every gentle reminder under the worship it belongs to. */
@Composable fun SunnahScreen(runtime: NajwaRuntime,p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val access=rememberAccess(runtime)
    val fast=stringResource(R.string.fast_confirm)
    val ask=rememberNotificationAsk()
    @Composable fun Item(title: Int,help: Int?,on: Boolean,first: Boolean=false,change: (Boolean)->Unit) {
        if(!first)RowLine()
        SwitchRow(stringResource(title),on,help?.let {stringResource(it)}) {change(it);if(it)ask()}
    }
    @Composable fun Lead(value: Int,range: IntRange,step: Int,presets: List<Int>,title: Int=R.string.timer_lead,zero: Int?=null,change: (Int)->Unit)=
        SlideRow(stringResource(title),value,range,step,presets,label={if(it==0 && zero!=null) stringResource(zero) else minutesText(it)},onChange=change)
    @Composable fun After(value: Prayer,options: List<Prayer> = dailyPrayers.toList(),change: (Prayer)->Unit)=
        MenuRow(stringResource(R.string.reminder_after_23),options,value,{localizedPrayerName(it)},onChange=change)
    FormPage(stringResource(R.string.sunnah_title),stringResource(R.string.sunnah_intro),stringResource(R.string.settings_back),onBack) {
        if(!access.notifications && p.anyOn)FormGroup {
            NoteRow(stringResource(R.string.status_needs_23),stringResource(R.string.settings_fix)) {AccessPages.open(context,PhoneAccess.NOTIFICATIONS,runtime)}
        }
        FormGroup(stringResource(R.string.ramadan_title),stringResource(R.string.ramadan_confirm_23)+"\n"+stringResource(R.string.suhoor_note_23)) {
            Item(R.string.ramadan_mode,R.string.ramadan_mode_help,p.ramadanMode,true) {onSave(p.copy(ramadanMode=it))}
            if(p.ramadanMode) {
                Item(R.string.suhoor_title,R.string.suhoor_help,p.suhoorReminder) {onSave(p.copy(suhoorReminder=it))}
                if(p.suhoorReminder)Lead(p.suhoorMinutes,10..180,5,listOf(30,45,60,90)) {onSave(p.copy(suhoorMinutes=it))}
                Item(R.string.taraweeh_title,R.string.taraweeh_help,p.taraweehReminder) {onSave(p.copy(taraweehReminder=it))}
                if(p.taraweehReminder)Lead(p.taraweehMinutes,0..120,5,listOf(0,15,20,30,45),R.string.taraweeh_lead_23,R.string.at_isha) {onSave(p.copy(taraweehMinutes=it))}
                if(!p.qiyamReminder)Item(R.string.last_ten_23,R.string.last_ten_help_23,p.lastTenQiyam) {onSave(p.copy(lastTenQiyam=it))}
            }
        }
        FormGroup(stringResource(R.string.reminders_prayer_23)) {
            Item(R.string.sunrise_reminder,R.string.sunrise_reminder_help,p.sunriseReminder,true) {onSave(p.copy(sunriseReminder=it))}
            if(p.sunriseReminder)Lead(p.sunriseLeadMinutes,5..60,5,listOf(10,15,20,30)) {onSave(p.copy(sunriseLeadMinutes=it))}
            Item(R.string.duha_reminder,R.string.duha_reminder_help,p.duhaReminder) {onSave(p.copy(duhaReminder=it))}
            Item(R.string.r20_reminders_switch,R.string.r20_reminders_switch_help,p.rawatibReminder) {onSave(p.copy(rawatibReminder=it))}
            Item(R.string.qiyam_reminder,R.string.qiyam_reminder_help,p.qiyamReminder) {onSave(p.copy(qiyamReminder=it))}
            Item(R.string.sleep_reminder_title,R.string.sleep_reminder_help,p.sleepReminder) {onSave(p.copy(sleepReminder=it))}
            if(p.sleepReminder)Lead(p.sleepReminderMinutes,15..300,15,listOf(60,90,120,180),R.string.taraweeh_lead_23) {onSave(p.copy(sleepReminderMinutes=it))}
        }
        FormGroup(stringResource(R.string.reminders_fast_23),if(p.fastingReminders) fast else null) {
            Item(R.string.fasting_reminders,R.string.fasting_reminders_help,p.fastingReminders,true) {onSave(p.copy(fastingReminders=it))}
            if(p.fastingReminders) {
                Item(R.string.fasting_suhoor_23,R.string.fasting_suhoor_help_23,p.fastingSuhoor) {onSave(p.copy(fastingSuhoor=it))}
                if(p.fastingSuhoor && !(p.ramadanMode && p.suhoorReminder))Lead(p.suhoorMinutes,10..180,5,listOf(30,45,60,90)) {onSave(p.copy(suhoorMinutes=it))}
            }
            Item(R.string.fitr_reminder_23,R.string.fitr_reminder_help_23,p.fitrReminder) {onSave(p.copy(fitrReminder=it))}
        }
        FormGroup(stringResource(R.string.reminders_quran_23)) {
            Item(R.string.adhkar_reminders,R.string.adhkar_reminders_help,p.adhkarReminders,true) {onSave(p.copy(adhkarReminders=it))}
            Item(R.string.kahf_reminder,R.string.kahf_reminder_help,p.kahfReminder) {onSave(p.copy(kahfReminder=it))}
            Item(R.string.wird_reminder_title,R.string.wird_reminder_help,p.wirdReminder) {onSave(p.copy(wirdReminder=it))}
            if(p.wirdReminder)After(p.wirdReminderAfter,WIRD_PRAYERS.toList()) {onSave(p.copy(wirdReminderAfter=it))}
            Item(R.string.memo_reminder_23,R.string.memo_reminder_help_23,p.memoReminder) {onSave(p.copy(memoReminder=it))}
            if(p.memoReminder)After(p.memoReminderAfter) {onSave(p.copy(memoReminderAfter=it))}
            if(TahfizPrefs.enabled(context) || p.circleReminder) {
                Item(R.string.circle_reminder_23,R.string.circle_reminder_help_23,p.circleReminder) {onSave(p.copy(circleReminder=it))}
                if(p.circleReminder)After(p.circleReminderAfter) {onSave(p.copy(circleReminderAfter=it))}
            }
        }
        FormGroup(stringResource(R.string.tab_quiz)) {QuizReminderRows(p,onSave)}
        FormGroup(stringResource(R.string.log_title),stringResource(R.string.sunnah_note)) {
            SwitchRow(stringResource(R.string.after_prayer_card_title),p.prayerLog && p.afterPrayerCard,
                stringResource(if(p.prayerLog)R.string.after_prayer_card_help_23 else R.string.after_prayer_card_needs_log_23),enabled=p.prayerLog) {onSave(p.copy(afterPrayerCard=it))}
            if(p.prayerLog)Item(R.string.log_check_setting,R.string.log_check_setting_help,p.logCheckIn) {onSave(p.copy(logCheckIn=it))}
            Item(R.string.weekly_setting_title,R.string.weekly_setting_help,p.weeklySummary) {onSave(p.copy(weeklySummary=it))}
        }
    }
}

/** The question of the day and its hour, here and on the quiz's own page. */
@Composable fun QuizReminderRows(p: Preferences,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    SwitchRow(stringResource(R.string.quiz_reminder_title),p.quizReminder,stringResource(R.string.quiz_reminder_help)) {onSave(p.copy(quizReminder=it))}
    if(p.quizReminder)LinkRow(stringResource(R.string.quiz_reminder_time_23),localizedUiTime(p.city.zoneId.let {z->LocalDate.now(z).atStartOfDay(z).plusMinutes(p.quizReminderAt.toLong()).toInstant()},p),glyph="clock") {
        TimePickerDialog(context,{_,h,m->onSave(p.copy(quizReminderAt=h*60+m))},p.quizReminderAt/60,p.quizReminderAt%60,p.hour24).show()
    }
    // A prayer moves it: today's own time is told.
    if(p.quizReminder) {
        val moved=remember(p) {val z=p.city.zoneId;val day=LocalDate.now(z);val times=org.najwa.core.PrayerCalculator()
            org.najwa.core.quizMoment(day,(-1L..1L).flatMap {times.calculate(day.plusDays(it),p).prayers},p)?.takeIf {kotlin.math.abs(java.time.Duration.between(day.atStartOfDay(z).plusMinutes(p.quizReminderAt.toLong()).toInstant(),it).seconds)>60}}
        moved?.let {Text(stringResource(R.string.quiz_reminder_moved,localizedUiTime(it,p)),color=LocalPalette.current.amber,fontSize=12.5.sp,lineHeight=19.sp,modifier=Modifier.fillMaxWidth().padding(horizontal=18.dp,vertical=8.dp))}
    }
}

// ───────────────────────────── The khatma ─────────────────────────────

@Composable fun KhatmaPlanScreen(p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    var goal by remember {mutableIntStateOf(QuranStore.read(context).goal)}
    var auto by remember {mutableStateOf(QuranStore.autoRecord(context))}
    FormPage(stringResource(R.string.mushaf_plan_title),null,stringResource(R.string.settings_back),onBack) {
        FormGroup {Column(Modifier.padding(vertical=8.dp)) {KhatmaPlanPicker(goal,appPlanColors()) {goal=it;DayWidget.update(context)}}}
        FormGroup {
            SwitchRow(stringResource(R.string.mushaf_auto_title),auto,stringResource(R.string.mushaf_auto_text)) {auto=it;QuranStore.setAutoRecord(context,it)}
        }
    }
}

// ───────────────────────────── The companion ─────────────────────────────

/** The log, the day's goal and what is written of the person's worship. */
@Composable fun CompanionScreen(p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    var w by remember {mutableStateOf(WorshipSettingsStore.read(context))}
    fun save(next: WorshipSettings) {w=next;WorshipSettingsStore.write(context,next);DayWidget.update(context)}
    var qada by remember {mutableIntStateOf(QadaPlan.perDay(context))}
    var confirm by rememberSaveable {mutableStateOf(false)}
    var custom by rememberSaveable {mutableStateOf(false)}
    FormPage(stringResource(R.string.companion_title),stringResource(R.string.companion_help),stringResource(R.string.settings_back),onBack) {
        FormGroup {
            SwitchRow(stringResource(R.string.companion_enable),w.enabled,stringResource(R.string.companion_enable_help)) {save(w.copy(enabled=it))}
            if(w.enabled) {
                RowLine();SwitchRow(stringResource(R.string.companion_summary),w.summary,stringResource(R.string.companion_summary_help)) {save(w.copy(summary=it))}
            }
            RowLine();SwitchRow(stringResource(R.string.log_setting),p.prayerLog,stringResource(R.string.log_setting_help)) {onSave(p.copy(prayerLog=it))}
        }
        if(w.enabled)FormGroup(stringResource(R.string.goal_title),stringResource(R.string.goal_help)+"\n"+stringResource(R.string.goal_note)) {
            MenuRow(stringResource(R.string.goal_kind_23),GoalKind.entries.toList(),w.goalKind,{stringResource(when(it) {
                GoalKind.HASANAT->R.string.goal_kind_hasanat;GoalKind.QURAN_PAGES->R.string.goal_kind_pages;GoalKind.ADHKAR_ITEMS->R.string.goal_kind_adhkar})}) {save(w.copy(goalKind=it,goal=0))}
            val presets=when(w.goalKind) {GoalKind.HASANAT->DailyGoal.PRESETS;GoalKind.QURAN_PAGES->listOf(2L,5L,10L,20L);GoalKind.ADHKAR_ITEMS->listOf(10L,20L,30L,50L)}
            RowLine();MenuRow(stringResource(R.string.goal_amount_23),(listOf(0L)+presets+w.goal).distinct().sorted(),w.goal,{if(it==0L) stringResource(R.string.goal_off) else num(it)}) {save(w.copy(goal=it))}
            RowLine();LinkRow(stringResource(R.string.goal_custom),glyph="pencil") {custom=true}
        }
        FormGroup(note=stringResource(R.string.qada_plan_help)) {
            StepRow(stringResource(R.string.qada_plan_title),qada.coerceIn(0,20),0..20,label={if(it==0) stringResource(R.string.qada_off) else num(it.toLong())}) {qada=it;QadaPlan.setPerDay(context,it);DayWidget.update(context)}
        }
        if(w.enabled)FormGroup(stringResource(R.string.widget_day_settings),stringResource(R.string.widget_day_settings_help)) {
            SwitchRow(stringResource(R.string.widget_day_goal),w.widgetReward) {save(w.copy(widgetReward=it))}
            RowLine();SwitchRow(stringResource(R.string.widget_day_forgiveness),w.widgetExpiation) {save(w.copy(widgetExpiation=it))}
            RowLine();SwitchRow(stringResource(R.string.widget_day_adhkar),w.widgetAdhkar) {save(w.copy(widgetAdhkar=it))}
        }
        FormGroup(stringResource(R.string.companion_review_title),stringResource(R.string.companion_review_help)) {
            Text(stringResource(R.string.reward_disclaimer),Modifier.padding(vertical=8.dp),color=c.text,fontSize=13.sp,lineHeight=21.sp)
        }
        FormGroup {LinkRow(stringResource(R.string.companion_delete),glyph="trash",warn=true) {confirm=true}}
    }
    if(confirm)AskDialog(stringResource(R.string.companion_delete),stringResource(R.string.companion_delete_help),stringResource(R.string.companion_delete_confirm),{confirm=false}) {
        WorshipStore.clear(context);DayWidget.update(context)
    }
    if(custom) {
        var text by rememberSaveable {mutableStateOf(if(w.goal>0)w.goal.toString() else "")}
        val value=normalizedNumber(text).toLongOrNull()
        val valid=value!=null && DailyGoal.valid(value)
        AlertDialog(onDismissRequest={custom=false},title={Text(stringResource(R.string.goal_custom))},text={
            OutlinedTextField(text,{text=it.filter(Char::isDigit).take(10)},singleLine=true,isError=text.isNotEmpty() && !valid,
                keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Number),modifier=Modifier.fillMaxWidth())
        },confirmButton={TextButton(enabled=valid,onClick={save(w.copy(goal=value ?: 0));custom=false}) {Text(stringResource(R.string.action_save))}},
            dismissButton={TextButton(onClick={custom=false}) {Text(stringResource(R.string.action_cancel))}})
    }
}

// ───────────────────────────── The look ─────────────────────────────

@Composable fun AppearanceScreen(p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    FormPage(stringResource(R.string.settings_appearance),stringResource(R.string.display_intro),stringResource(R.string.settings_back),onBack) {
        FormGroup(stringResource(R.string.accent_23),stringResource(R.string.accent_help_23)) {
            Row(Modifier.fillMaxWidth().padding(vertical=8.dp)) {Accent.entries.forEach {a->AccentDot(a,p.accent==a && !p.dynamicColor,Modifier.weight(1f)) {onSave(p.copy(accent=a,dynamicColor=false))}}}
            if(android.os.Build.VERSION.SDK_INT>=31) {
                RowLine();SwitchRow(stringResource(R.string.dynamic_color_switch),p.dynamicColor,stringResource(R.string.dynamic_color_help)) {onSave(p.copy(dynamicColor=it))}
            }
        }
        FormGroup(uiText("مظهر التطبيق")) {
            Segments(ThemeChoice.entries.toList(),p.theme,{uiText(it.label)}) {onSave(p.copy(theme=it))}
        }
        FormGroup {
            SwitchRow(stringResource(R.string.simple_mode),p.simpleMode,stringResource(R.string.simple_mode_help)) {onSave(p.copy(simpleMode=it))}
            RowLine();SwitchRow(stringResource(R.string.large_display),p.largeDisplay,stringResource(R.string.large_display_help)) {onSave(p.copy(largeDisplay=it))}
        }
        FormGroup(stringResource(R.string.start_tab_23),stringResource(R.string.start_tab_help_23)) {
            val tabs=listOf(R.string.en_tab_home,R.string.tab_mushaf,R.string.tab_adhkar,R.string.tab_learn)
            Segments(tabs.indices.toList(),p.startTab,{stringResource(tabs[it])},most=2) {onSave(p.copy(startTab=it))}
        }
        FormGroup(note=stringResource(R.string.digits_help)) {
            MenuRow(uiText("صيغة الوقت"),listOf(false,true),p.hour24,{Counts.digits(context,uiText(if(it)"24 ساعة" else "12 ساعة"))}) {onSave(p.copy(hour24=it))}
            RowLine();MenuRow(stringResource(R.string.digits_title),Digits.entries.toList(),p.digits,{when(it) {
                Digits.AUTO->stringResource(R.string.digits_auto);Digits.ARABIC->"١٢٣";Digits.LATIN->"123"}}) {onSave(p.copy(digits=it))}
        }
    }
}

@Composable internal fun AccentDot(a: Accent,on: Boolean,modifier: Modifier,onClick: ()->Unit) {
    val c=LocalPalette.current
    val names=mapOf(Accent.JADE to R.string.accent_jade,Accent.SKY to R.string.accent_sky,Accent.GOLD to R.string.accent_gold,Accent.VIOLET to R.string.accent_violet,Accent.ROSE to R.string.accent_rose)
    Column(modifier.clip(RoundedCornerShape(16.dp)).clickable(role=Role.RadioButton,onClick=onClick).semantics(mergeDescendants=true) {selected=on}.padding(vertical=6.dp),
        horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(42.dp).clip(CircleShape).background(Brush.linearGradient(listOf(a.shades.dark,a.shades.fill,a.shades.nightStart))),contentAlignment=Alignment.Center) {
            if(on)Glyph("check",Color.White,Modifier.size(20.dp))
        }
        FitText(stringResource(names.getValue(a)),Modifier.padding(horizontal=3.dp),color=if(on)c.text else c.secondary,size=12f,bold=on)
    }
}
