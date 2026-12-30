package org.najwa.app.ui

import android.content.Intent
import android.content.ClipData
import android.content.ClipboardManager
import android.provider.Settings
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.*
import org.najwa.app.NajwaRuntime
import org.najwa.app.platform.say
import org.najwa.app.platform.PrayerNotifications
import org.najwa.app.platform.AccessPages
import org.najwa.app.platform.PhoneAccess
import org.najwa.app.platform.openSystemSettings
import org.najwa.core.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.text.style.TextAlign
import org.najwa.app.R
import org.najwa.app.prayerDispatcher
import java.time.Instant

/** The alerts: how they arrive, for which prayers, and whether the phone lets them through. */
@Composable fun NotificationScreen(runtime: NajwaRuntime,p: Preferences,now: Instant,onSave: (Preferences)->Unit,onBack: ()->Unit,resumed: Int=0,onOpen: (Screen)->Unit={}) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val cannotOpen=uiText("تعذّر فتح الإعدادات. افتح إعدادات نجوى من إعدادات الهاتف.")
    var error by remember {mutableStateOf<String?>(null)}
    fun openAccess(access: PhoneAccess) {if(!AccessPages.open(context,access,runtime))error=cannotOpen}
    fun channel(id: String) {
        if(!openSystemSettings(context,Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,context.packageName).putExtra(Settings.EXTRA_CHANNEL_ID,id)))error=cannotOpen
    }
    val access=rememberAccess(runtime)
    val any=p.adhanNotifications || p.iqamaNotifications || p.fridayReminder || p.preAdhanReminder
    // Turning an alert on asks for the permission it needs.
    val ask=rememberNotificationAsk()
    fun save(next: Preferences,on: Boolean=false) {onSave(next);if(on)ask()}
    var scheduled by remember(resumed,p) {mutableStateOf(runtime.nextNotification)}
    LaunchedEffect(runtime,resumed,p) {while(true) {scheduled=runtime.nextNotification;delay(15_000)}}
    val scope=rememberCoroutineScope()
    var result by remember {mutableStateOf<Int?>(null)}
    var testing by remember {mutableStateOf(false)}
    fun test(run: ()->Boolean,said: Int) {
        if(testing)return
        testing=true
        scope.launch {result=if(withContext(prayerDispatcher) {run()})said else R.string.alerts_test_blocked;testing=false}
    }
    FormPage(stringResource(R.string.alerts_title_23),null,stringResource(R.string.settings_back),onBack) {
        if(any && !access.notifications)FormGroup {NoteRow(stringResource(R.string.health_notifications),stringResource(R.string.settings_fix)) {openAccess(PhoneAccess.NOTIFICATIONS)}}
        if(any && access.notifications && !access.exact)FormGroup {NoteRow(stringResource(R.string.exact_alarm_approximate),stringResource(R.string.settings_fix)) {openAccess(PhoneAccess.EXACT_ALARMS)}}
        if(any)LaunchCard(resumed)
        val blocked=remember(resumed,p,access) {
            if(!access.notifications)emptyList() else listOfNotNull(
                if(p.adhanNotifications && p.adhanPrayers.isNotEmpty()) Triple(PrayerNotifications.ADHAN,context.say(R.string.system_adhan),runtime.notifications.adhanChannel) else null,
                if(p.iqamaNotifications && p.iqamaPrayers.isNotEmpty()) Triple(PrayerNotifications.IQAMA,context.say(R.string.system_iqama),PrayerNotifications.IQAMA) else null,
                if(p.fridayReminder) Triple(PrayerNotifications.FRIDAY,context.say(R.string.prayer_jumuah),PrayerNotifications.FRIDAY) else null,
                if(p.preAdhanReminder && p.adhanPrayers.isNotEmpty()) Triple(PrayerNotifications.PRE_ADHAN,context.say(R.string.pre_adhan_title),PrayerNotifications.PRE_ADHAN) else null
            ).filterNot {runtime.notifications.enabled(it.first)}
        }
        if(blocked.isNotEmpty())FormGroup {blocked.forEach {(_,label,id)->NoteRow(label+" · "+stringResource(R.string.health_channels),stringResource(R.string.settings_fix)) {channel(id)}}}
        FormGroup(stringResource(R.string.widget_preview_23),stringResource(R.string.alert_card_note)) {
            AlertPreview(p,now)
            SwitchRow(stringResource(R.string.alert_picture_23),p.alertPicture) {onSave(p.copy(alertPicture=it))}
        }
        FormGroup(stringResource(R.string.system_adhan),stringResource(R.string.row_hint_23)) {
            SwitchRow(uiText("تنبيه الأذان"),p.adhanNotifications,glyph="bell") {save(p.copy(adhanNotifications=it),it)}
            if(p.adhanNotifications)PrayerChips(p.adhanPrayers) {onSave(p.copy(adhanPrayers=it))}
            RowLine();LinkRow(stringResource(R.string.sounds_page_23),soundName(remember(resumed) {runtime.notifications.sounds.selected()}),glyph="speaker") {onOpen(Screen.SOUND)}
            if(p.adhanNotifications) {
                RowLine()
                if(p.adhanMuted(now))NoteRow(stringResource(R.string.adhan_muted_23,localizedUiTime(Instant.ofEpochSecond(p.adhanMutedUntil),p)),stringResource(R.string.adhan_unmute_23)) {onSave(p.copy(adhanMutedUntil=0))}
                else {
                    val choices=listOf(R.string.adhan_mute_no,R.string.adhan_mute_next_23,R.string.adhan_mute_day_23)
                    MenuRow(stringResource(R.string.adhan_mute_23),choices,R.string.adhan_mute_no,{stringResource(it)},glyph="belloff") {
                        if(it==R.string.adhan_mute_day_23)onSave(p.copy(adhanMutedUntil=now.epochSecond+86_400))
                        else if(it==R.string.adhan_mute_next_23)onSave(p.mutingNext(runtime.calculator.around(now,p).flatMap {d->d.events},now))
                    }
                }
            }
        }
        FormGroup(note=stringResource(R.string.pre_adhan_subtitle)) {
            SwitchRow(stringResource(R.string.pre_adhan_title),p.preAdhanReminder,glyph="clock") {save(p.copy(preAdhanReminder=it),it)}
            if(p.preAdhanReminder)SlideRow(stringResource(R.string.timer_lead),p.preAdhanMinutes,1..60,presets=listOf(5,10,15,30)) {onSave(p.copy(preAdhanMinutes=it))}
        }
        FormGroup(stringResource(R.string.system_iqama)) {
            SwitchRow(uiText("تذكير الإقامة"),p.iqamaNotifications,glyph="people") {save(p.copy(iqamaNotifications=it),it)}
            if(p.iqamaNotifications)PrayerChips(p.iqamaPrayers) {onSave(p.copy(iqamaPrayers=it))}
            RowLine();LinkRow(stringResource(R.string.system_iqama)) {onOpen(Screen.IQAMA)}
        }
        FormGroup(stringResource(R.string.prayer_jumuah),uiText("وقت الظهر تقديري، وقد يختلف موعد الخطبة والصلاة حسب المسجد.")) {
            SwitchRow(uiText("تذكير يوم الجمعة"),p.fridayReminder,glyph="mosque") {save(p.copy(fridayReminder=it),it)}
            if(p.fridayReminder)SlideRow(uiText("وقت التذكير قبل الظهر"),p.fridayLeadMinutes,1..120,presets=listOf(15,30,45,60)) {onSave(p.copy(fridayLeadMinutes=it))}
        }
        FormGroup {
            SwitchRow(stringResource(R.string.hide_details_23),p.hideDetails,stringResource(R.string.hide_details_note),glyph="eyeoff") {onSave(p.copy(hideDetails=it))}
            if(!p.hideDetails) {RowLine();SwitchRow(uiText("تفاصيل شاشة القفل"),p.showLockScreenDetails,uiText("يتيح عرض اسم المدينة وتفاصيل الصلاة عند سماح الهاتف"),glyph="lock") {onSave(p.copy(showLockScreenDetails=it))}}
        }
        val next=scheduled?.takeIf {it.at>now && access.notifications}
        FormGroup(stringResource(R.string.alerts_status_title),stringResource(R.string.alerts_test_stop_hint)) {
            LinkRow(uiText("التنبيه القادم"),help=next?.let {
                val label=when(it.action) {
                    PrayerAction.ADHAN -> uiText("تنبيه الأذان")
                    PrayerAction.IQAMA -> uiText("تذكير الإقامة")
                    PrayerAction.FRIDAY -> uiText("تذكير يوم الجمعة")
                    PrayerAction.PRE_ADHAN -> stringResource(R.string.pre_adhan_title)
                    PrayerAction.LIVE -> stringResource(R.string.timer_title)
                    PrayerAction.REMINDER,PrayerAction.RENEW -> stringResource(R.string.diag_reminder)
                    PrayerAction.SILENCE -> uiText("الصمت التلقائي")
                }
                "$label · ${localizedPrayerName(it.event.prayer,it.event.time,p)} · ${localizedUiTime(it.at,p)}"
            } ?: uiText("لا يوجد تنبيه جاهز حاليًا"))
            RowLine();LinkRow(stringResource(R.string.alerts_test_adhan),glyph="play") {test({runtime.testNotification(true)},R.string.alerts_test_sent)}
            RowLine();LinkRow(stringResource(R.string.alerts_test_iqama),glyph="play") {test({runtime.testNotification(false)},R.string.alerts_test_sent)}
            RowLine();LinkRow(stringResource(R.string.trial_start),help=stringResource(R.string.trial_description),glyph="timer") {scope.launch {withContext(prayerDispatcher) {runtime.scheduledTrial()}}}
            result?.let {NoteRow(stringResource(it),good=it!=R.string.alerts_test_blocked)}
        }
        if(any)BackgroundReadiness(resumed)
        ExpandableSettings(stringResource(R.string.alerts_support),stringResource(R.string.alerts_support_note)) {
            var copied by remember {mutableStateOf(false)}
            val report=listOf(
                "Najwa ${org.najwa.app.BuildConfig.VERSION_NAME} · Android ${android.os.Build.VERSION.RELEASE}",
                "${uiText("إذن الإشعارات")} · ${uiText(if(access.notifications)"متاح" else "محجوب")}",
                "${uiText("المنبّهات الدقيقة")} · ${uiText(if(access.exact)"متاح" else "محجوب")}",
                "${uiText("إذن التحكم في الرنين")} · ${uiText(if(runtime.audio.policyAccess)"متاح" else "محجوب")}",
                runtime.lastDispatch() ?: uiText("لا يوجد سجل حديث")
            ).joinToString("\n")
            Text(report,color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
            Action("نسخ تقرير الحالة",Modifier.fillMaxWidth()) {
                context.getSystemService(ClipboardManager::class.java)?.let {it.setPrimaryClip(ClipData.newPlainText("Najwa diagnostics",report));copied=true}
            }
            if(copied)Text(uiText("تم نسخ التقرير"),color=c.mint)
            Action("إعدادات إشعار الإقامة",Modifier.fillMaxWidth()) {channel(PrayerNotifications.IQAMA)}
            Action("إعدادات إشعار الجمعة",Modifier.fillMaxWidth()) {channel(PrayerNotifications.FRIDAY)}
        }
        error?.let {Text(it,color=c.amber)}
    }
}

/** An iqama at the same hour whatever the adhan: chosen per prayer, with a note on a day it cannot apply. */
@Composable internal fun IqamaClockSettings(p: Preferences,onSave: (Preferences)->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val today=remember(p) {runCatching {PrayerCalculator().calculate(java.time.LocalDate.now(p.city.zoneId),p).events.filter {it.prayer.isPrayer}}.getOrDefault(emptyList())}
    fun suggested(prayer: Prayer)=(today.firstOrNull {it.prayer==prayer}?.time?.atZone(p.city.zoneId)?.let {it.hour*60+it.minute} ?: 720)
        .let {(it+p.iqamaMinutes.getValue(prayer)+4)/5*5%1440}
    fun set(prayer: Prayer,minutes: Int?)=onSave(p.copy(iqamaClock=if(minutes==null) p.iqamaClock-prayer else p.iqamaClock+(prayer to minutes)))
    ExpandableSettings(stringResource(R.string.iqama_clock_title),stringResource(if(p.iqamaClock.isEmpty())R.string.settings_off else R.string.settings_on),initiallyExpanded=p.iqamaClock.isNotEmpty()) {
        Text(stringResource(R.string.iqama_clock_help),color=c.secondary,fontSize=13.sp)
        dailyPrayers.forEach {prayer->
            val name=localizedPrayerName(prayer)
            val minutes=p.iqamaClock[prayer]
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Switch(minutes!=null,{set(prayer,if(it)suggested(prayer) else null)},colors=silenceSwitchColors(),modifier=Modifier.semantics {contentDescription=name})
                Text(name,Modifier.weight(1f),color=c.text)
                if(minutes!=null) {
                    val at=java.time.LocalDate.now(p.city.zoneId).atTime(minutes/60,minutes%60).atZone(p.city.zoneId).toInstant()
                    OutlinedButton(onClick={android.app.TimePickerDialog(context,{_,h,m->set(prayer,h*60+m)},minutes/60,minutes%60,p.hour24).show()}) {Text(localizedUiTime(at,p))}
                }
            }
            if(minutes!=null && today.firstOrNull {it.prayer==prayer}?.let {p.clockIqama(it)==null}==true)
                Text(stringResource(R.string.iqama_clock_far),color=c.amber,fontSize=12.sp)
        }
    }
}
