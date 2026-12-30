package org.najwa.app.ui

import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.AccessPages
import org.najwa.app.platform.PhoneAccess
import org.najwa.core.Method
import org.najwa.core.clockIqama
import org.najwa.core.PrayerCalculator
import org.najwa.core.Preferences

/** What the person chose in the wizard; applied once at the end. */
data class SetupChoices(val adhan: Boolean,val iqama: Boolean,val friday: Boolean,val silence: Boolean,val adhkar: Boolean=false,val rawatib: Boolean=false,val timer: Boolean=true,/** 0: no plan for a khatma now. */val plan: Int=0,/** The recording heard at the adhan, 0 for the phone's own tone; null where one was chosen before. */val voice: Int?=null)

/** The greeting, then four steps that are counted: the city, the choices, the phone's permissions, and what came of them. */
private const val STEPS=5
private const val CITY=1
private const val CHOICES=2
private const val ACCESS=3
private const val READY=4

/** Where the wizard stands. Its two buttons are drawn over the page, so the way on is always in sight. */
class SetupFlow(step: Int=0) {
    var step by mutableIntStateOf(step)
    /** The wizard itself is on the page, not the restoring of a copy. */
    var shown by mutableStateOf(false)
    /** What the strong button does now, in its own words. */
    internal var label by mutableStateOf("")
    /** The height of the two buttons, which grow with the text: the page leaves as much under its end. */
    internal var room by mutableStateOf(96.dp)
    internal var next: ()->Unit={}
    internal var back: ()->Unit={}
    companion object {val Saver=androidx.compose.runtime.saveable.Saver<SetupFlow,Int>({it.step},{SetupFlow(it)})}
}

/** Where the first run stands, so that whoever leaves half-way comes back to the same step with the same choices. */
internal fun setupStore(context: android.content.Context)=context.getSharedPreferences("first-run",0)
/** The person has brought their own settings back: a city chosen after that is a move, and takes nothing else with it. */
internal fun setupRestored(context: android.content.Context)=setupStore(context).getBoolean("wizard-restored",false)
internal fun keptSetupStep(context: android.content.Context)=setupStore(context).getInt("wizard-step",0).coerceIn(0,STEPS-1)
/** The setup is over: nothing of it stays but that it was done. */
internal fun forgetSetup(context: android.content.Context) {setupStore(context).let {s->s.edit().apply {s.all.keys.filter {it.startsWith("wizard-")}.forEach(::remove)}.apply()}}
@Composable private fun keptChoice(key: String,first: Boolean): MutableState<Boolean> {
    val context=LocalContext.current
    val store=remember(context) {setupStore(context)}
    val state=rememberSaveable {mutableStateOf(store.getBoolean("wizard-$key",first))}
    LaunchedEffect(state.value) {store.edit().putBoolean("wizard-$key",state.value).apply()}
    return state
}

/** The wizard's own bar: back, and one strong button on. */
@Composable fun SetupBar(flow: SetupFlow) {
    val c=LocalPalette.current;val density=androidx.compose.ui.platform.LocalDensity.current
    Row(Modifier.fillMaxWidth().onSizeChanged {flow.room=with(density) {it.height.toDp()}}.padding(start=16.dp,end=16.dp,top=12.dp,bottom=12.dp),horizontalArrangement=Arrangement.Center) {
        Row(Modifier.widthIn(max=560.dp).fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(10.dp),verticalAlignment=Alignment.CenterVertically) {
            if(flow.step>0) {
                val back=stringResource(R.string.setup_back)
                Surface(onClick={flow.back()},Modifier.size(60.dp).semantics {contentDescription=back},shape=RoundedCornerShape(22.dp),color=c.surface,border=androidx.compose.foundation.BorderStroke(1.dp,c.border)) {
                    Box(contentAlignment=Alignment.Center) {Glyph("back",c.mint,Modifier.size(20.dp))}
                }
            }
            Box(Modifier.weight(1f)) {MainButton(flow.label.ifEmpty {stringResource(R.string.setup_next)}) {flow.next()}}
        }
    }
}

/**
 * First run: a greeting, then the city, what the person wants, the phone's permissions, and what came of it all. The iqama at the
 * mosque has its own page, opened from the city's and from the last one. Every choice here is also in Settings, with more detail.
 * Nothing is kept until the end but the place, the iqama and the simple mode, which show their effect at once.
 */
@Composable fun SetupWizard(runtime: NajwaRuntime,prefs: Preferences,flow: SetupFlow,now: java.time.Instant,cityConfirmed: Boolean,
    onChooseCity: ()->Unit,onCity: (org.najwa.core.City)->Unit,onConfirmCity: ()->Unit,onSave: (Preferences)->Unit,
    onFinish: (SetupChoices)->Unit,onRestored: ()->Unit={}) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var adhan by keptChoice("adhan",true)
    // The iqama's alert is offered, not on by default: the adhan and the timer already say a lot each day.
    var iqama by keptChoice("iqama",false)
    var friday by keptChoice("friday",true)
    var timer by keptChoice("timer",true)
    var silence by keptChoice("silence",false)
    var adhkar by keptChoice("adhkar",false)
    var rawatib by keptChoice("rawatib",false)
    val kept=remember(context) {setupStore(context)}
    var plan by rememberSaveable {mutableIntStateOf(kept.getInt("wizard-plan",0))}
    LaunchedEffect(plan) {kept.edit().putInt("wizard-plan",plan).apply()}
    // The recording the iPhone app begins with too.
    var voice by rememberSaveable {mutableIntStateOf(kept.getInt("wizard-voice",2))};var voiceOpen by rememberSaveable {mutableStateOf(false)}
    LaunchedEffect(voice) {kept.edit().putInt("wizard-voice",voice).apply()}
    var restoring by rememberSaveable {mutableStateOf(false)}
    var languages by rememberSaveable {mutableStateOf(false)}
    // The usual choices as they are: after the city, straight to the phone's permissions.
    var quick by keptChoice("quick",false)
    var restored by keptChoice("restored",false)
    // A first guess from the phone's own time zone, instead of a city far away.
    LaunchedEffect(Unit) {
        val zone=java.util.TimeZone.getDefault().id
        if(!cityConfirmed && prefs.city==Preferences().city && zone!=prefs.city.zone) {
            val guess=kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {runCatching {org.najwa.app.platform.CityCatalog.guess(context,zone)}.getOrNull()}
            // Whoever was quicker than the guess keeps what they chose.
            val at=runtime.preferences
            if(guess!=null && at.city==Preferences().city && !setupStore(context).getBoolean("city-confirmed",false))
                onSave(at.copy(city=guess,method=if(org.najwa.app.platform.MethodChoice.byHand(context)) at.method else org.najwa.core.suggestedMethod(guess.countryCode) ?: at.method))
        }
    }
    DisposableEffect(restoring) {flow.shown=!restoring;onDispose {flow.shown=false}}
    if(restoring) {
        // From another phone: everything at once; what the file chose is what this setup then shows.
        androidx.activity.compose.BackHandler {restoring=false}
        BackupScreen(runtime,{restoring=false}) {
            val r=runtime.preferences
            adhan=r.adhanNotifications;iqama=r.iqamaNotifications;friday=r.fridayReminder;silence=r.autoSilent;adhkar=r.adhkarReminders;rawatib=r.rawatibReminder;timer=r.timerAdhan || r.liveIqama
            onRestored()
            // The choices were made on the other phone: what is left is this phone's permissions.
            restored=true;flow.step=ACCESS;restoring=false
        }
        return
    }
    fun leave() {flow.step=if(flow.step==ACCESS && quick) CITY else flow.step-1}
    androidx.activity.compose.BackHandler(flow.step>0) {leave()}
    var error by remember {mutableStateOf<String?>(null)}
    // Each permission is asked for once by the strong button; a refusal is an answer, and the way on stays open.
    var asked by rememberSaveable {mutableStateOf(listOf<String>())}
    val request=rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {org.najwa.app.prayerExecutor.execute {runtime.reconcile()}}
    fun open(access: PhoneAccess) {error=if(AccessPages.open(context,access,runtime))null else context.say(R.string.en_setup_system_error)}
    val permission=android.Manifest.permission.POST_NOTIFICATIONS
    fun ask(what: PhoneAccess) {
        val before=what.name in asked;asked=asked+what.name
        if(what==PhoneAccess.NOTIFICATIONS && Build.VERSION.SDK_INT>=33 && context.checkSelfPermission(permission)!=android.content.pm.PackageManager.PERMISSION_GRANTED &&
            (!before || (context as? android.app.Activity)?.shouldShowRequestPermissionRationale(permission)==true))request.launch(permission)
        else open(what)
    }
    // Live: each turns to "granted" as soon as the person is back from its system page.
    val access=rememberAccess(runtime)
    val fixed=runtime.audio.fixed
    val alerts=adhan || iqama || friday || adhkar || rawatib || timer
    val silent=silence && !fixed
    val missing=listOfNotNull(PhoneAccess.NOTIFICATIONS.takeIf {alerts && !access.notifications},PhoneAccess.EXACT_ALARMS.takeIf {(alerts || silent) && !access.exact},PhoneAccess.RINGER.takeIf {silent && !access.ringer})
    val toAsk=missing.firstOrNull {it.name !in asked}
    flow.label=stringResource(when(flow.step) {
        0->R.string.setup_begin_23
        CITY->if(cityConfirmed) R.string.setup_next else R.string.setup_yes_here_23
        ACCESS->when(toAsk) {PhoneAccess.NOTIFICATIONS->R.string.setup_ask_notifications_23;PhoneAccess.EXACT_ALARMS->R.string.setup_ask_exact_23;PhoneAccess.RINGER->R.string.setup_ask_silence_23;else->R.string.setup_next}
        READY->R.string.setup_start
        else->R.string.setup_next
    },prefs.city.shown())
    flow.back=::leave
    flow.next={
        when(flow.step) {
            0->{quick=false;flow.step=CITY}
            CITY->{if(!cityConfirmed)onConfirmCity();flow.step=if(quick) ACCESS else CHOICES}
            CHOICES->flow.step=ACCESS
            ACCESS->if(toAsk!=null)ask(toAsk) else flow.step=READY
            else->onFinish(SetupChoices(adhan,iqama,friday,silent,adhkar,rawatib,timer,plan,voice.takeIf {adhan && !runtime.notifications.sounds.chosen()}))
        }
    }
    val heard=remember(restored) {runtime.notifications.sounds.chosen()}
    var iqamaOpen by rememberSaveable {mutableStateOf(false)}
    // Each step comes in from the side the person is going to.
    val still=rememberStill();val come=remember {androidx.compose.animation.core.Animatable(1f)};var before by remember {mutableIntStateOf(flow.step)}
    val rtl=androidx.compose.ui.platform.LocalLayoutDirection.current==androidx.compose.ui.unit.LayoutDirection.Rtl
    val side=(if(flow.step>=before) 1f else -1f)*(if(rtl) -1f else 1f)
    LaunchedEffect(flow.step) {if(before!=flow.step && !still) {come.snapTo(0f);come.animateTo(1f,androidx.compose.animation.core.spring(dampingRatio=.85f,stiffness=380f))};before=flow.step}
    val methods=Method.entries.associateWith {localizedMethodName(it)}
    val asr=listOf(false,true).associateWith {stringResource(if(it)R.string.asr_hanafi_23 else R.string.asr_standard_23)}
    var pick by rememberSaveable {mutableIntStateOf(0)}
    val iqamaLine=org.najwa.core.dailyPrayers.map {q->localizedPrayerName(q)+" "+(prefs.iqamaClock[q]?.let {m->localizedUiTime(java.time.LocalDate.now(prefs.city.zoneId).atTime(m/60,m%60).atZone(prefs.city.zoneId).toInstant(),prefs)}
        ?: org.najwa.app.platform.Counts.digits(context,prefs.iqamaMinutes.getValue(q).toString()))}.joinToString(stringResource(R.string.list_comma_23)+" ")
    if(flow.step>0)StepHeader(flow.step)
    Column(Modifier.graphicsLayer {alpha=come.value.coerceIn(0f,1f);translationX=side*(1f-come.value)*48.dp.toPx()}) {
    when(flow.step) {
        0 -> Welcome({languages=true},{quick=true;flow.step=CITY}) {restoring=true}
        CITY -> {
            StepTitle("pin",stringResource(R.string.setup_city_title_23),stringResource(R.string.setup_city_help_23))
            var problem by remember {mutableStateOf<Int?>(null)}
            val (locating,locate)=rememberCityLocator({problem=null;onCity(it)}) {problem=it}
            CityNow(prefs.city,prefs,label=stringResource(if(cityConfirmed) R.string.city_now_23 else R.string.setup_guess_label_23))
            problem?.let {Box(Modifier.padding(start=8.dp,end=8.dp,bottom=8.dp)) {NoteRow(stringResource(it))}}
            RowList {
                row(onClick={if(!locating)locate()}) {
                    RowSign("target");RowWords(stringResource(if(locating) R.string.qibla_locating else R.string.locate_my_location),stringResource(R.string.city_here_line_23),most=4)
                    if(locating)CircularProgressIndicator(Modifier.size(22.dp),color=c.mint,strokeWidth=2.5.dp)
                }
                row(onClick=onChooseCity) {RowSign("search");RowWords(stringResource(R.string.setup_other_city_23),stringResource(R.string.setup_other_city_line_23),most=4);Next()}
            }
            // Already right for most countries: said, and opened by whoever wants another.
            RowList(stringResource(R.string.setup_times_yours_23)) {
                row(onClick={pick=1}) {RowSign("clock",Color(0xFFE08A2B));RowWords(uiText("طريقة الحساب"),methods.getValue(prefs.method));Next()}
                row(onClick={pick=2}) {RowSign("sun",Color(0xFFC8893A));RowWords(uiText("حساب العصر"),asr.getValue(prefs.hanafi));Next()}
                row(onClick={iqamaOpen=true}) {RowSign("mosque",Color(0xFF1F9E74));RowWords(stringResource(R.string.s20_iqama_title),iqamaLine,most=4);Next()}
            }
        }
        CHOICES -> {
            StepTitle("sparkle",stringResource(R.string.setup_features_title),stringResource(R.string.setup_features_line_23))
            RowList {
                row(adhan,adhan,onClick={adhan=!adhan}) {RowSign("bell",Color(0xFFD9534A));RowWords(uiText("تنبيه الأذان"),uiText("إشعار مع صوت للصلوات المختارة"),most=4);RowSwitch(adhan)}
                if(adhan && !heard)row(onClick={voiceOpen=true}) {RowSign("speaker",Color(0xFFB0506A));RowWords(stringResource(R.string.setup_voice_23),adhanVoiceName(voice));Next()}
                row(iqama,iqama,onClick={iqama=!iqama}) {RowSign("people",Color(0xFFC8893A));RowWords(uiText("تذكير الإقامة"),uiText("إشعار مرئي دون صوت أو اهتزاز"),most=4);RowSwitch(iqama)}
                row(timer,timer,onClick={timer=!timer}) {RowSign("timer",Color(0xFFE08A2B));RowWords(stringResource(R.string.timer_title),stringResource(R.string.setup_timer_help),most=4);RowSwitch(timer)}
                // The phone's silence at prayer, from the very start: its permission is asked for in the next step.
                if(!fixed)row(silence,silence,onClick={silence=!silence}) {RowSign("moon",Color(0xFF6A5BD0));RowWords(stringResource(R.string.silence_phone_23),stringResource(R.string.setup_silence_onetap_23),most=4);RowSwitch(silence)}
                row(friday,friday,onClick={friday=!friday}) {RowSign("calendar",Color(0xFF2F7BD6));RowWords(uiText("تذكير يوم الجمعة"),stringResource(R.string.alerts_friday_subtitle),most=4);RowSwitch(friday)}
                row(adhkar,adhkar,onClick={adhkar=!adhkar}) {RowSign("sunset",Color(0xFFC8893A));RowWords(stringResource(R.string.adhkar_reminders),stringResource(R.string.adhkar_reminders_help),most=4);RowSwitch(adhkar)}
                row(rawatib,rawatib,onClick={rawatib=!rawatib}) {RowSign("home",Color(0xFF2E8B6E));RowWords(stringResource(R.string.r20_title),stringResource(R.string.r20_setup_help),most=4);RowSwitch(rawatib)}
            }
            if(fixed)NoteRow(stringResource(R.string.en_setup_fixed_volume))
            // A plan that came with a restored copy goes on as it was.
            val planned=remember {org.najwa.app.platform.QuranStore.planDays(context)>0}
            if(!planned) {
                ListTitle(stringResource(R.string.setup_plan_title))
                Text(stringResource(R.string.setup_plan_ask_23),Modifier.padding(horizontal=8.dp),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
                Segments(listOf(0,30,60),plan,{stringResource(when(it) {0->R.string.setup_not_now_23;30->R.string.mushaf_plan_30;else->R.string.mushaf_plan_60})},Modifier.padding(bottom=16.dp)) {plan=it}
            }
            RowList(stringResource(R.string.setup_view_23)) {
                row(prefs.simpleMode,prefs.simpleMode,onClick={onSave(prefs.copy(simpleMode=!prefs.simpleMode))}) {RowSign("sun",Color(0xFF3A9BD6));RowWords(stringResource(R.string.simple_mode),stringResource(R.string.simple_mode_help),most=5);RowSwitch(prefs.simpleMode)}
            }
        }
        ACCESS -> {
            StepTitle("shield",stringResource(R.string.setup_permissions_title),stringResource(R.string.setup_permissions_help))
            if(restored)Box(Modifier.padding(start=8.dp,end=8.dp,bottom=8.dp)) {NoteRow(stringResource(R.string.setup_restored_23),good=true)}
            RowList(note=if(missing.isNotEmpty()) stringResource(R.string.setup_missing_note_23) else null) {
                if(alerts)row(access.notifications,onClick=if(access.notifications) null else ({ask(PhoneAccess.NOTIFICATIONS)})) {Access("bell",0xFFD9534A,R.string.en_setup_notifications,R.string.setup_notifications_line_23,access.notifications)}
                if(alerts || silent)row(access.exact,onClick=if(access.exact) null else ({ask(PhoneAccess.EXACT_ALARMS)})) {Access("clock",0xFFE08A2B,R.string.setup_exact_23,R.string.setup_exact_line_23,access.exact)}
                if(silent)row(access.ringer,onClick=if(access.ringer) null else ({ask(PhoneAccess.RINGER)})) {Access("moon",0xFF6A5BD0,R.string.silence_phone_23,R.string.setup_silence_access_23,access.ringer)}
            }
            if(!alerts && !silent)RowList {row {RowSign("check");RowWords(stringResource(R.string.setup_nothing_needed_23),most=4)}}
            if(alerts || silent)LaunchCard(0)
            error?.let {NoteRow(it)}
            if(toAsk!=null)TextButton(onClick={flow.step=READY},modifier=Modifier.fillMaxWidth().heightIn(min=52.dp)) {Text(stringResource(R.string.setup_later_23),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold)}
        }
        else -> {
            // "Ready" is said only when it is.
            val ready=missing.isEmpty()
            Column(Modifier.fillMaxWidth().padding(bottom=20.dp).semantics(mergeDescendants=true) {},horizontalAlignment=Alignment.CenterHorizontally) {
                Emblem(120.dp,if(ready) "check" else "shield")
                Text(stringResource(if(ready) R.string.setup_done_title else R.string.setup_almost_23),Modifier.padding(top=16.dp).semantics {heading()},color=c.text,fontSize=30.sp,lineHeight=42.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
                Text(stringResource(if(ready) R.string.setup_done_help else R.string.setup_almost_line_23),Modifier.padding(top=4.dp),color=c.secondary,fontSize=15.sp,lineHeight=25.sp,textAlign=TextAlign.Center)
            }
            CityNow(prefs.city,prefs)
            RowList(note=stringResource(R.string.setup_widget_note)) {
                // The city decides every time: one touch corrects it here, before the start.
                row(onClick=onChooseCity) {RowSign("search");RowWords(stringResource(R.string.setup_other_city_23),stringResource(R.string.setup_other_city_line_23),most=3);Next()}
                row(onClick={iqamaOpen=true}) {RowSign("mosque");RowWords(stringResource(R.string.s20_iqama_title),iqamaLine,most=4);Next()}
                fun sum(glyph: String,color: Long,ready: Boolean,name: @Composable ()->String)=row(minHeight=60.dp,onClick=if(ready) null else ({flow.step=ACCESS})) {RowSign(glyph,Color(color));RowWords(name(),if(ready) null else stringResource(R.string.setup_needs_permission),c.amber);Glyph(if(ready) "check" else "warning",if(ready) c.mint else c.amber,Modifier.size(22.dp))}
                val timed=access.notifications && access.exact
                if(adhan)sum("bell",0xFFD9534A,timed) {uiText("تنبيه الأذان")}
                if(iqama)sum("people",0xFFC8893A,timed) {uiText("تذكير الإقامة")}
                if(timer)sum("timer",0xFFE08A2B,access.notifications) {stringResource(R.string.timer_title)}
                if(silent)sum("moon",0xFF6A5BD0,access.ringer && access.exact) {stringResource(R.string.silence_phone_23)}
                if(friday)sum("calendar",0xFF2F7BD6,timed) {uiText("تذكير يوم الجمعة")}
                if(adhkar)sum("sunset",0xFFC8893A,access.notifications) {stringResource(R.string.adhkar_reminders)}
                if(rawatib)sum("home",0xFF2E8B6E,timed) {stringResource(R.string.r20_title)}
            }
        }
    }
    }
    if(pick==1)OptionsDialog(uiText("طريقة الحساب"),Method.entries.toList(),prefs.method,{methods.getValue(it)},{pick=0}) {org.najwa.app.platform.MethodChoice.keep(context);onSave(prefs.copy(method=it))}
    if(pick==2)OptionsDialog(uiText("حساب العصر"),listOf(false,true),prefs.hanafi,{asr.getValue(it)},{pick=0}) {onSave(prefs.copy(hanafi=it))}
    if(voiceOpen)AdhanVoicePage(voice,{voiceOpen=false}) {voice=it}
    if(iqamaOpen)IqamaPage(prefs,now,onSave) {iqamaOpen=false}
    if(languages)(context as? org.najwa.app.MainActivity)?.let {LanguageDialog(it) {languages=false}} ?: run {languages=false}
}
/** The iqama: as many minutes after each adhan as the person's mosque waits, or a fixed hour. */
@Composable private fun IqamaPage(prefs: Preferences,now: java.time.Instant,onSave: (Preferences)->Unit,onClose: ()->Unit)=OverPage(stringResource(R.string.s20_iqama_title),onClose) {
    val c=LocalPalette.current;val daily=org.najwa.core.dailyPrayers
    val presets=listOf(R.string.s20_preset_default to org.najwa.core.freshIqamaMinutes(),R.string.s20_preset_10 to daily.associateWith {10},R.string.s20_preset_15 to daily.associateWith {15},R.string.s20_preset_20 to daily.associateWith {20})
    val on=presets.firstOrNull {(_,m)->prefs.iqamaClock.isEmpty() && daily.all {prefs.iqamaMinutes[it]==m[it]}}
    val events=remember(prefs.city,prefs.method,prefs.hanafi,now.epochSecond/3600) {runCatching {PrayerCalculator().calculate(now.atZone(prefs.city.zoneId).toLocalDate(),prefs).prayers}.getOrDefault(emptyList())}
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=16.dp)) {
        Text(stringResource(R.string.setup_iqama_help_23),Modifier.padding(start=8.dp,end=8.dp,top=4.dp,bottom=14.dp),color=c.secondary,fontSize=15.sp,lineHeight=25.sp)
        Segments(presets,on,{stringResource(it.first)},Modifier.padding(bottom=12.dp),most=2) {onSave(prefs.copy(iqamaMinutes=prefs.iqamaMinutes+it.second,iqamaClock=emptyMap()))}
        RowList(stringResource(R.string.alerts_iqama_times_title),stringResource(R.string.s20_minutes_help)) {daily.forEach {q->row {IqamaStep(q,prefs,events,onSave)}}}
        IqamaClockSettings(prefs,onSave)
        Spacer(Modifier.height(12.dp))
    }
    Box(Modifier.padding(start=16.dp,end=16.dp,top=8.dp,bottom=overBottom()-12.dp)) {MainButton(stringResource(R.string.setup_iqama_done_23),onClick=onClose)}
}

@Composable private fun Next()=Glyph("chevron",LocalPalette.current.secondary,Modifier.size(16.dp))
/** Najwa's sign in its petals, opening once as it comes. */
@Composable private fun Emblem(size: androidx.compose.ui.unit.Dp,glyph: String?=null) {
    val c=LocalPalette.current;val still=rememberStill();val open=remember {androidx.compose.animation.core.Animatable(if(still) 1f else .7f)}
    LaunchedEffect(Unit) {open.animateTo(1f,androidx.compose.animation.core.spring(dampingRatio=.5f,stiffness=140f))}
    Box(Modifier.size(size).graphicsLayer {scaleX=open.value;scaleY=open.value},contentAlignment=Alignment.Center) {
        Box(Modifier.fillMaxSize().graphicsLayer {rotationZ=(1f-open.value)*120f}.background(c.mint.copy(alpha=.12f),PetalShape(10,.08f)))
        Box(Modifier.size(size*.76f).graphicsLayer {rotationZ=(1f-open.value)*-60f}.background(androidx.compose.ui.graphics.Brush.linearGradient(listOf(c.accent.light,c.accent.nightStart)),PetalShape(10,.08f)))
        if(glyph!=null)Glyph(glyph,Color.White,Modifier.size(size*.36f)) else Image(painterResource(R.drawable.ic_najwa_mark),null,Modifier.size(size*.43f),colorFilter=androidx.compose.ui.graphics.ColorFilter.tint(Color.White))
    }
}
/** The first thing anyone sees of Najwa: one thought and one way on. The language is at the top, for who cannot read the rest. */
@Composable private fun Welcome(onLanguage: ()->Unit,onQuick: ()->Unit,onRestore: ()->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current;val screen=androidx.compose.ui.platform.LocalConfiguration.current
    val tight=screen.screenHeightDp<640 || androidx.compose.ui.platform.LocalDensity.current.fontScale>1.3f
    Column(Modifier.fillMaxWidth().heightIn(min=(screen.screenHeightDp-150).coerceAtLeast(0).dp).padding(top=14.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.SpaceBetween) {
        Row(Modifier.align(Alignment.End).heightIn(min=48.dp).clip(androidx.compose.foundation.shape.CircleShape).background(c.surface).clickable(role=androidx.compose.ui.semantics.Role.Button,onClick=onLanguage).padding(horizontal=18.dp,vertical=10.dp),
            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Glyph("language",c.mint,Modifier.size(20.dp));Text(org.najwa.app.supportedLanguages[org.najwa.app.appLanguage(context)].orEmpty(),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Medium)
        }
        Column(Modifier.fillMaxWidth().padding(vertical=20.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            Emblem(if(tight) 148.dp else 212.dp)
            Text(stringResource(R.string.en_setup_welcome),Modifier.padding(top=26.dp).semantics {heading()},color=c.text,fontSize=36.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center,lineHeight=50.sp)
            Text(stringResource(R.string.setup_welcome_line_23),Modifier.padding(top=8.dp),color=c.secondary,fontSize=17.sp,lineHeight=29.sp,textAlign=TextAlign.Center)
        }
        Column(Modifier.fillMaxWidth()) {
            TextButton(onQuick,Modifier.fillMaxWidth().heightIn(min=52.dp)) {Glyph("bolt",c.mint,Modifier.size(18.dp));Spacer(Modifier.width(8.dp));Text(stringResource(R.string.setup_quick_23),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)}
            TextButton(onRestore,Modifier.fillMaxWidth().heightIn(min=48.dp)) {Text(stringResource(R.string.setup_restore_ask_23),color=c.secondary,fontSize=14.sp,textAlign=TextAlign.Center)}
        }
    }
}
@Composable private fun RowScope.IqamaStep(prayer: org.najwa.core.Prayer,p: Preferences,events: List<org.najwa.core.PrayerEvent>,onSave: (Preferences)->Unit) {
    val e=events.firstOrNull {it.prayer==prayer}
    val at=e?.let {stringResource(R.string.system_iqama)+" "+localizedUiTime(it.time.plusSeconds(60L*(p.clockIqama(it) ?: p.iqamaMinutes.getValue(prayer))),p)}
    StepRow(localizedPrayerName(prayer),p.iqamaMinutes.getValue(prayer),1..120,1,at,enabled=p.iqamaClock[prayer]==null) {onSave(p.copy(iqamaMinutes=p.iqamaMinutes+(prayer to it),activeMosque=null))}
}
@Composable private fun StepTitle(glyph: String,title: String,help: String) {
    val c=LocalPalette.current;val large=androidx.compose.ui.platform.LocalDensity.current.fontScale>1.3f
    val sign: @Composable ()->Unit={Box(Modifier.size(60.dp).background(c.mint.copy(alpha=.16f),PetalShape(10,.08f)),contentAlignment=Alignment.Center) {Glyph(glyph,c.mint,Modifier.size(29.dp))}}
    val name: @Composable (Modifier)->Unit={Text(title,it.semantics {heading()},color=c.text,fontSize=28.sp,lineHeight=39.sp,fontWeight=FontWeight.Bold)}
    if(large) {sign();name(Modifier.padding(top=12.dp))} else Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {sign();name(Modifier.weight(1f))}
    Text(help,Modifier.padding(top=8.dp,bottom=20.dp),color=c.secondary,fontSize=15.sp,lineHeight=25.sp)
}

@Composable private fun StepHeader(step: Int) {
    val c=LocalPalette.current
    val said=stringResource(R.string.setup_step,step,STEPS-1)
    Row(Modifier.fillMaxWidth().padding(top=22.dp,bottom=22.dp).semantics(mergeDescendants=true) {contentDescription=said;liveRegion=LiveRegionMode.Polite},verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
        WaveProgress(step/(STEPS-1f),Modifier.weight(1f))
        Text(org.najwa.app.platform.Counts.digits(LocalContext.current,"$step / ${STEPS-1}"),color=c.secondary,fontSize=14.sp,fontWeight=FontWeight.Bold)
    }
}

/** One thing the phone must allow: what for, and whether it is allowed. With large text the button stands under the words. */
@Composable private fun RowScope.Access(glyph: String,color: Long,title: Int,help: Int,granted: Boolean) {
    val c=LocalPalette.current;val large=androidx.compose.ui.platform.LocalDensity.current.fontScale>1.3f
    val state: @Composable ()->Unit={
        if(granted)Text(stringResource(R.string.en_setup_granted),Modifier.semantics {liveRegion=LiveRegionMode.Polite},color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
        else Box(Modifier.background(c.accent.light,androidx.compose.foundation.shape.CircleShape).padding(horizontal=18.dp,vertical=10.dp)) {Text(stringResource(R.string.setup_allow_23),color=Color.White,fontSize=14.sp,fontWeight=FontWeight.Bold)}
    }
    RowSign(glyph,Color(color))
    if(large)Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(10.dp)) {Row {RowWords(stringResource(title),stringResource(help),most=12)};state()}
    else {RowWords(stringResource(title),stringResource(help),most=8);state()}
}
