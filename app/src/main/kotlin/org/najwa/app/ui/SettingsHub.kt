package org.najwa.app.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import java.time.Instant
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.BuildConfig
import org.najwa.app.MainActivity
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.appLanguage
import org.najwa.app.changeAppLanguage
import org.najwa.app.platform.say
import org.najwa.app.platform.HealthIssue
import org.najwa.app.platform.healthScore
import org.najwa.app.prayerDispatcher
import org.najwa.app.supportedLanguages
import org.najwa.core.*

/** What the settings' home says about the phone and the day; read once, not while drawing. */
data class SettingsFacts(val sound: String="",val mosque: String?=null,val wirdPages: Int=0,val companion: Boolean=true,val adhkarList: Boolean=false,val silence: SilenceState=SilenceState(),val silenceReady: Boolean=true,val silenceFixed: Boolean=false)

/** A tool that lives on the home page, found from here too. */
private data class ToolFound(val title: Int,val glyph: String,val screen: Screen,val words: String)
private val tools=listOf(ToolFound(R.string.qibla_title,"globe",Screen.QIBLA,"قبلة بوصلة كعبة compass kaaba qibla"),ToolFound(R.string.z22_title,"coins",Screen.ZAKAT,"زكاة حول نصاب ذهب hawl nisab gold zakat"),
    ToolFound(R.string.log_title,"list",Screen.PRAYER_LOG,"سجل صلاة قضاء صيام عذر حيض log missed fasting qada excuse period"),ToolFound(R.string.tasbeeh_title,"tap",Screen.TASBEEH,"تسبيح سبحة ذكر dhikr counter"),
    ToolFound(R.string.timetable_title,"timetable",Screen.TIMETABLE,"امساكية تقويم مواقيت calendar"),ToolFound(R.string.r20_title,"home",Screen.RAWATIB,"سنن رواتب نوافل sunnah"),
    ToolFound(R.string.man_title,"mosque",Screen.MANASIK,"حج عمرة مناسك طواف سعي hajj umrah tawaf"),ToolFound(R.string.day_hasanat_title,"sparkle",Screen.HASANAT,"حسنات اجر ثواب reward"),
    ToolFound(R.string.learn_title,"learn",Screen.LEARN,"بصيرة دروس تعلم فقه وضوء صلاة عقيدة سيرة learn lessons fiqh"),ToolFound(R.string.quiz_title,"trophy",Screen.QUIZ,"تحدي الآيات أسئلة مسابقة شهادة quiz challenge questions certificate"))

/** Settings home: the phone's state, what is turned on and off most, the silence, then the pages by what they are for. */
@Composable fun SettingsScreen(p: Preferences,now: Instant,facts: SettingsFacts,health: List<HealthIssue>?,onSave: (Preferences)->Unit,onOpen: (Screen)->Unit,onFix: (HealthIssue)->Unit,onSilence: ()->Unit={onOpen(Screen.SILENCE)}) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val activity=androidx.activity.compose.LocalActivity.current as? MainActivity
    var languageDialog by rememberSaveable {mutableStateOf(false)}
    var share by rememberSaveable {mutableStateOf(false)}
    var query by rememberSaveable {mutableStateOf("")}
    var pinning by rememberSaveable {mutableStateOf(false)}
    fun open(page: SettingsPage) {when(page) {SettingsPage.LANGUAGE->languageDialog=true;SettingsPage.SHARE->share=true;else->page.screen?.let(onOpen)}}
    Row(Modifier.fillMaxWidth().padding(top=6.dp,bottom=8.dp),verticalAlignment=Alignment.CenterVertically) {
        Text(stringResource(R.string.settings_title),Modifier.weight(1f).padding(start=4.dp).semantics {heading()},color=c.text,fontSize=32.sp,lineHeight=44.sp,fontWeight=FontWeight.Bold)
        RoundButton(stringResource(R.string.settings_pin_23),{pinning=true},plain=true) {Glyph("pushpin",c.mint)}
    }
    SearchField(query,stringResource(R.string.settings_search),Modifier.padding(bottom=16.dp)) {query=it}
    if(query.isNotBlank()) {
        val index=remember(context) {SettingsIndex(context)}
        val pages=remember(query,index) {index.find(query)}
        val terms=SettingsSearch.terms(query);val whole=citySearchKey(query)
        val more=tools.filter {t->citySearchKey(context.say(t.title)+" "+t.words).let {SettingsSearch.matches(terms,it) || it.contains(whole)}}
        if(pages.isEmpty() && more.isEmpty())Text(stringResource(R.string.settings_search_none),color=c.secondary,modifier=Modifier.padding(8.dp))
        RowList {
            pages.forEach {page->pageRow(page,{index.hit(it,query) ?: summary(it,p,now,facts)},index.hit(page,query)!=null) {open(page)}}
            more.forEach {t->row(onClick={onOpen(t.screen)}) {RowSign(t.glyph);RowWords(stringResource(t.title))}}
        }
    } else {
        StatusList(p,health,onFix) {onOpen(Screen.CALCULATION)}
        // What this person opens most, by their own choice. It leaves its own group while it is here, so that no page is written twice.
        val top=SettingsPage.pinned(p)
        RowList(stringResource(R.string.settings_pinned_23)) {top.forEach {page->pageRow(page,{summary(it,p,now,facts)}) {open(page)}}}
        SettingsPage.groups.forEach {(title,pages)->
            RowList(stringResource(title)) {pages.filter {it !in top}.forEach {page->pageRow(page,{summary(it,p,now,facts)},page==SettingsPage.SILENCE && p.autoSilent && !facts.silenceReady) {if(page==SettingsPage.SILENCE)onSilence() else open(page)}}}
        }
    }
    Text("${stringResource(R.string.system_brand)} · ${org.najwa.app.platform.Counts.digits(context,BuildConfig.VERSION_NAME)}"+(if(context.resources.configuration.locales[0].language=="ar") " · اللهم ارحم أبي" else ""),
        color=c.secondary,fontSize=12.sp,modifier=Modifier.fillMaxWidth().padding(vertical=24.dp),textAlign=androidx.compose.ui.text.style.TextAlign.Center)
    if(pinning)PinnedDialog(p,onSave) {pinning=false}
    if(languageDialog && activity!=null)LanguageDialog(activity) {languageDialog=false}
    if(share)QrDialog(stringResource(R.string.share_app_title),SHARE_LINK,stringResource(R.string.share_app_text)) {share=false}
}

/** One page of the settings in its list: its sign in its own colour, its name, and how it stands now. [loud]: what the line says asks to be read. */
private fun RowListScope.pageRow(page: SettingsPage,line: @Composable (SettingsPage)->String?,loud: Boolean=false,onOpen: ()->Unit)=row(onClick=onOpen) {
    val c=LocalPalette.current
    RowSign(page.glyph,androidx.compose.ui.graphics.Color(page.color));RowWords(stringResource(page.title),line(page),if(!loud) c.secondary else if(page==SettingsPage.SILENCE) c.amber else c.mint)
}
/** Which pages stand at the top: three at most, a fourth waits until one is taken out. */
@Composable private fun PinnedDialog(p: Preferences,onSave: (Preferences)->Unit,onDismiss: ()->Unit) {
    val c=LocalPalette.current;var chosen by remember {mutableStateOf(SettingsPage.pinned(p))}
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(R.string.settings_pinned_23))},text={
        Column(Modifier.verticalScroll(rememberScrollState())) {
            Text(stringResource(R.string.settings_pinned_help_23),color=c.secondary,fontSize=13.sp,lineHeight=20.sp,modifier=Modifier.padding(bottom=8.dp))
            SettingsPage.entries.forEach {page->val on=page in chosen;val can=on || chosen.size<PINNED_SETTINGS
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).toggleable(on,enabled=can,role=androidx.compose.ui.semantics.Role.Checkbox) {chosen=if(it) chosen+page else chosen-page}.heightIn(min=48.dp).padding(horizontal=4.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                    Glyph(page.glyph,if(can)c.mint else c.secondary.copy(alpha=.5f),Modifier.size(20.dp))
                    Text(stringResource(page.title),Modifier.weight(1f),color=if(can)c.text else c.secondary.copy(alpha=.6f),fontSize=15.sp)
                    if(on)Glyph("check",c.mint,Modifier.size(18.dp))
                }
            }
        }
    },confirmButton={TextButton(onClick={onSave(p.copy(pinnedSettings=chosen.map {it.name}));onDismiss()}) {Text(stringResource(R.string.action_save))}},
        dismissButton={TextButton(onClick=onDismiss) {Text(uiText("إلغاء"))}})
}

/** What a page is set to now, in a few words. */
@Composable private fun summary(page: SettingsPage,p: Preferences,now: Instant,f: SettingsFacts): String? {
    val context=LocalContext.current
    fun number(n: Int)=org.najwa.app.platform.Counts.format(context,n.toLong())
    val off=stringResource(R.string.settings_off);val on=stringResource(R.string.settings_on)
    return when(page) {
        SettingsPage.TIMES->p.city.shown()+" · "+localizedMethodName(p.method)
        SettingsPage.IQAMA->{val today=now.atZone(p.city.zoneId).toLocalDate();dailyPrayers.map {q->p.iqamaClock[q]?.let {m->localizedUiTime(today.atTime(m/60,m%60).atZone(p.city.zoneId).toInstant(),p)} ?: number(p.iqamaMinutes.getValue(q))}.joinToString(stringResource(R.string.list_comma_23)+" ")}
        SettingsPage.ALERTS->listOfNotNull(stringResource(R.string.system_adhan).takeIf {p.adhanNotifications},stringResource(R.string.system_iqama).takeIf {p.iqamaNotifications},stringResource(R.string.prayer_jumuah).takeIf {p.fridayReminder}).joinToString(" · ").ifEmpty {off}
        SettingsPage.TIMER->when {
            p.timerAdhan->numberText(R.string.timer_summary,p.timerAdhanLead)
            p.liveIqama->if(p.timerIqamaLead==0)on else numberText(R.string.timer_summary,p.timerIqamaLead)
            p.wakeAlarm->stringResource(R.string.wake_alarm_23)
            p.alarmAdhan || p.alarmIqama->stringResource(R.string.alarm_group)
            else->off
        }
        SettingsPage.SOUNDS->f.sound
        SettingsPage.MOSQUES->f.mosque
        SettingsPage.REMINDERS->if(p.ramadanMode || p.suhoorReminder || p.taraweehReminder || p.sunriseReminder || p.duhaReminder || p.qiyamReminder || p.rawatibReminder || p.adhkarReminders || p.kahfReminder || p.fastingReminders || p.sleepReminder || p.wirdReminder ||
            p.lastTenQiyam || p.fitrReminder || p.memoReminder || p.circleReminder || p.quizReminder || p.prayerLog && (p.logCheckIn || p.afterPrayerCard) || p.weeklySummary)on else off
        SettingsPage.READING->stringResource(R.string.reading_colors_title)+" · "+stringResource(R.string.tajweed_title)
        SettingsPage.KHATMA->if(f.wirdPages>0)numberText(R.string.mushaf_plan_pages,f.wirdPages) else null
        SettingsPage.ADHKAR->stringResource(if(f.adhkarList)R.string.adhkar_view_list else R.string.adhkar_view_cards)
        SettingsPage.COMPANION->if(f.companion)on else off
        SettingsPage.APPEARANCE->uiText(p.theme.label)
        SettingsPage.HOME->number(HomeBlock.entries.count {it !in p.homeHidden && (it!=HomeBlock.EXTRAS || p.showExtraTimes) && (it!=HomeBlock.DUA || p.dailyDua)})+" / "+number(HomeBlock.entries.size)
        SettingsPage.WIDGETS->numberText(R.string.widget_transparency_display,100-p.widgetOpacity)
        SettingsPage.LOCK->if(p.lockDesigns.isEmpty())stringResource(R.string.studio_row_23) else numberText(R.string.studio_mine_count_23,p.lockDesigns.size)
        SettingsPage.DHIKR->numberText(R.string.dhikr_row_23,minOf(p.dhikr.perDay,remember(p.dhikr) {DhikrDeck.pool(p.dhikr).size}))
        SettingsPage.CONNECTIONS->stringResource(R.string.phone_links_row)
        SettingsPage.DATA->stringResource(R.string.data_row_23)
        SettingsPage.LANGUAGE->(androidx.activity.compose.LocalActivity.current as? MainActivity)?.let {supportedLanguages[appLanguage(it)]}
        SettingsPage.ABOUT->stringResource(R.string.whats_new_summary,BuildConfig.VERSION_NAME)
        SettingsPage.SILENCE->silenceSummary(p,now,f)
        SettingsPage.SHARE->stringResource(R.string.settings_share_line_23)
        SettingsPage.CONTACT->stringResource(R.string.settings_contact_line_23)
        SettingsPage.PRIVACY->stringResource(R.string.settings_privacy_line_23)
    }
}

/** The phone's silence at prayer: its state in plain words. */
@Composable private fun silenceSummary(p: Preferences,now: Instant,f: SettingsFacts): String {
    val on=p.autoSilent && p.enabled.isNotEmpty();val until=f.silence.until?.takeIf {it>now}
    return when {
        f.silenceFixed->stringResource(R.string.en_silent_fixed)
        until!=null->stringResource(R.string.silent_until_23,localizedUiTime(until,p))
        on && !f.silenceReady->stringResource(R.string.en_home_silent_needs_setup)
        on && p.silencePaused(now)->stringResource(R.string.silence_paused_until_23,localizedUiDate(Instant.ofEpochSecond(p.silencePausedUntil).atZone(p.city.zoneId).toLocalDate()))
        on && f.silence.rests->stringResource(R.string.silence_rests_excused_23)
        on->stringResource(R.string.silence_on_note)
        else->stringResource(R.string.settings_off)
    }
}

/** The city and whether the alerts will come; what stands in their way has its own row, and is put right from it. */
@Composable private fun StatusList(p: Preferences,issues: List<HealthIssue>?,onFix: (HealthIssue)->Unit,onCity: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    // With adhan, iqama and silence all off there is nothing to be "ready" for: say so instead of a perfect score.
    val allOff=!p.adhanNotifications && !p.iqamaNotifications && !p.autoSilent
    val ok=issues.isNullOrEmpty() && !allOff
    RowList {
        row(chosen=ok,minHeight=80.dp,onClick=onCity) {
            Box(Modifier.size(52.dp).background(if(ok)c.accent.light else c.amber.copy(alpha=.2f),Petals),contentAlignment=Alignment.Center) {
                if(issues==null || allOff)Glyph(if(allOff)"bell" else "pin",if(allOff)c.amber else androidx.compose.ui.graphics.Color.White)
                else Text(org.najwa.app.platform.Counts.format(context,healthScore(issues).toLong()),color=if(ok)androidx.compose.ui.graphics.Color.White else c.amber,fontWeight=FontWeight.Bold,fontSize=16.sp)
            }
            Column(Modifier.weight(1f)) {
                Text(p.city.shown(),color=c.text,fontWeight=FontWeight.Bold,fontSize=19.sp,lineHeight=27.sp)
                Text(when {allOff->stringResource(R.string.health_all_off);issues==null->localizedMethodName(p.method);else->stringResource(if(ok)R.string.health_ok else R.string.health_needs)},
                    color=if(ok)c.secondary else c.amber,fontSize=13.sp,lineHeight=19.sp)
            }
        }
        issues?.forEach {issue->row(minHeight=60.dp,onClick={onFix(issue)}) {
            Glyph("warning",c.amber,Modifier.size(22.dp));Text(stringResource(healthText(issue)),Modifier.weight(1f),color=c.text,fontSize=14.sp,lineHeight=21.sp)
            Text(stringResource(R.string.settings_fix),color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
        }}
    }
}

@Composable fun LanguageDialog(activity: MainActivity,onDismiss: ()->Unit)=
    OptionsDialog(stringResource(R.string.app_language_label),supportedLanguages.keys.toList(),appLanguage(activity),{supportedLanguages.getValue(it)},onDismiss) {changeAppLanguage(activity,it)}

const val SHARE_LINK="https://taroq4-2.github.io/Najwa/app.html"

private fun healthText(issue: HealthIssue)=when(issue) {
    HealthIssue.NOTIFICATIONS->R.string.health_notifications
    HealthIssue.CHANNELS->R.string.health_channels
    HealthIssue.EXACT_ALARMS->R.string.health_exact
    HealthIssue.RINGER_ACCESS->R.string.health_ringer
    HealthIssue.BATTERY->R.string.health_battery
    HealthIssue.SOUND->R.string.health_sound_23
    HealthIssue.LAUNCH->R.string.health_launch_23
}

/** What came with this version, each with its sign, then what came before it. */
@Composable fun WhatsNewPage(onDismiss: ()->Unit)=OverPage(stringResource(R.string.whats_new_title),onDismiss) {
    val c=LocalPalette.current
    val now=listOf(Triple(R.string.new22_9_23,"pencil",0xFFB0698A),Triple(R.string.new22_10_23,"beads",0xFF7C6BD6),Triple(R.string.new22_0_23,"learn",0xFF1F9E74),Triple(R.string.new22_1_23,"trophy",0xFFC8893A),Triple(R.string.new22_2_23,"lockscreen",0xFF4F7FB8),Triple(R.string.new22_3_23,"repeat",0xFF7C6BD6),Triple(R.string.new22_4_23,"search",0xFF2F7BD6),Triple(R.string.new22_5_23,"restore",0xFF1F9E74),Triple(R.string.new22_6_23,"widget",0xFF3A9BD6),Triple(R.string.new22_7_23,"settings",0xFF7A7F87),Triple(R.string.new22_8_23,"pin",0xFFD9534A))
    val before=listOf(R.string.new21_0,R.string.new21_1,R.string.new21_2,R.string.new21_3,R.string.new20_0,R.string.new20_1,R.string.new20_2,R.string.new20_3,R.string.new19_0,R.string.new19_1,R.string.new19_2,R.string.new19_3,R.string.new19_4,R.string.new18_0_23,R.string.new18_1,R.string.new18_2,R.string.new18_3,R.string.new18_4_23,R.string.new18_5,R.string.new18_6,R.string.new171_0,R.string.new172_0,R.string.new172_1,R.string.new17_0,R.string.new17_1,R.string.new17_2,R.string.new17_3,R.string.new16_1,R.string.new16_2,R.string.new16_3,R.string.new16_4,R.string.new16_5,R.string.new16_6,R.string.new_1,R.string.new_2,R.string.new_3,R.string.new_5)
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=16.dp)) {
        Text(stringResource(R.string.whats_new_heading,BuildConfig.VERSION_NAME),Modifier.padding(start=8.dp,end=8.dp,top=4.dp,bottom=14.dp),color=c.text,fontSize=26.sp,lineHeight=38.sp,fontWeight=FontWeight.Bold)
        RowList {now.forEach {(text,glyph,color)->row {RowSign(glyph,androidx.compose.ui.graphics.Color(color));Text(stringResource(text),Modifier.weight(1f),color=c.text,fontSize=15.sp,lineHeight=25.sp)}}}
        RowList(stringResource(R.string.whats_new_before_23)) {before.forEach {text->row(minHeight=52.dp) {Text(stringResource(text),color=c.secondary,fontSize=14.sp,lineHeight=23.sp)}}}
    }
    Box(Modifier.padding(start=16.dp,end=16.dp,top=8.dp,bottom=overBottom()-12.dp)) {MainButton(stringResource(R.string.whats_new_ok),onClick=onDismiss)}
}

// ───────────────────────────── Advanced tools ─────────────────────────────

/** Backup and automation: the data side of Najwa. */
@Composable fun AdvancedScreen(p: Preferences,onSave: (Preferences)->Unit,onSecondCity: ()->Unit,onBackup: ()->Unit,onBack: ()->Unit) {
    val c=LocalPalette.current
    BackLink(stringResource(R.string.settings_back),onBack)
    PageHeading(stringResource(R.string.data_title),stringResource(R.string.data_intro))
    SettingsCard(stringResource(R.string.backup_title),stringResource(R.string.backup_summary)) {
        Action(stringResource(R.string.backup_open),Modifier.fillMaxWidth(),true,onClick=onBackup)
    }
    Text(stringResource(R.string.watch_note),color=c.secondary,fontSize=12.sp)
}
