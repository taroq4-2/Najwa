package org.najwa.app.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.*
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.activity.compose.BackHandler
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.prayerDispatcher
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant

@Composable fun NajwaApp(runtime: NajwaRuntime,resumed: Int,homeRequest: Int=0,action: String?=null,actionRequest: Int=0,actionData: String?=null) {
    var prefs by remember { mutableStateOf(runtime.preferences) }
    var now by remember { mutableStateOf(Instant.now()) }
    var session by remember { mutableStateOf(runtime.displayedSession()) }
    val scope=rememberCoroutineScope()
    var saving by remember {mutableStateOf(false)}
    var trail by rememberSaveable {mutableStateOf(listOf(Screen.HOME.name))}
    var cityDialog by rememberSaveable {mutableStateOf(false)}
    var customizeHome by rememberSaveable {mutableStateOf(false)}
    // Another app asked Najwa to silence the phone: only on your confirmation.
    var confirmSilence by rememberSaveable {mutableStateOf(false)}
    var secondCityDialog by rememberSaveable {mutableStateOf(false)}
    var adhkarTab by rememberSaveable {mutableIntStateOf(0)}
    // Counts each time a category is asked for by name, so the page moves to it even when already visited.
    var adhkarAsk by rememberSaveable {mutableIntStateOf(0)}
    // The mushaf reader opens at a chosen page (0 = where you left off), or on its index.
    var mushafPage by rememberSaveable {mutableIntStateOf(0)}
    var mushafIndex by rememberSaveable {mutableStateOf(false)}
    // A verse to light there (-1 = none), reading by heart, and the shared khatma the reading is for.
    var mushafVerse by rememberSaveable {mutableIntStateOf(-1)}
    var mushafHeart by rememberSaveable {mutableStateOf(false)}
    var mushafFamily by rememberSaveable {mutableStateOf<String?>(null)}
    var family by rememberSaveable {mutableStateOf("")}
    var incoming by remember {mutableStateOf<org.najwa.core.FamilyKhatma?>(null)}
    var rite by rememberSaveable {mutableStateOf("")}
    var tahfizStudent by rememberSaveable {mutableStateOf("")}
    var tahfizPage by rememberSaveable {mutableIntStateOf(582)}
    var mosqueImport by rememberSaveable {mutableStateOf<String?>(null)}
    var mosques by remember {mutableStateOf(runtime.mosqueList())}
    var log by remember {mutableStateOf(runtime.log())}
    val whatsNewStore=LocalContext.current.let {ctx->remember(ctx) {ctx.getSharedPreferences("whats-new",0)}}
    var whatsNew by remember {mutableStateOf(false)}
    val context=LocalContext.current
    val setup=remember(context) {context.getSharedPreferences("first-run",0)}
    val setupKey="permissions-setup-v2"
    var onboarding by rememberSaveable {mutableStateOf(!setup.getBoolean(setupKey,false) &&
        (!setup.getBoolean("permissions-complete",false) || !runtime.notifications.granted || !runtime.alarms.exactAccess || !runtime.audio.policyAccess))}
    var cityConfirmed by rememberSaveable {mutableStateOf(setup.getBoolean("city-confirmed",false) ||
        setup.getBoolean("permissions-complete",false) || prefs.city!=Preferences().city ||
        prefs.autoSilent || prefs.adhanNotifications || prefs.iqamaNotifications || prefs.fridayReminder)}
    var setupSilence by rememberSaveable {mutableStateOf(prefs.autoSilent)}
    fun confirmCity() {setup.edit().putBoolean("city-confirmed",true).apply();cityConfirmed=true}
    fun finishSetup() {setup.edit().putBoolean(setupKey,true).apply();onboarding=false}
    val screen=if(onboarding)Screen.PERMISSIONS else Screen.fromSaved(trail.last())
    fun navigate(destination: Screen) {trail=navigateScreens(trail,destination)}
    fun adhkar(tab: Int) {adhkarTab=tab;adhkarAsk++;navigate(Screen.ADHKAR)}
    LaunchedEffect(homeRequest) {if(homeRequest>0)trail=navigateScreens(trail,Screen.HOME,true)}
    fun silenceNow() {
        scope.launch {
            withContext(prayerDispatcher) {runtime.manualSilence()}
            session=runtime.displayedSession()
        }
    }
    // Shortcuts, the quick-settings tile and the travel notification open the app with an action.
    LaunchedEffect(actionRequest) {
        when(action) {
            org.najwa.app.platform.ACTION_SILENCE_NOW -> {trail=navigateScreens(trail,Screen.SILENCE,true);if(actionData=="confirm")confirmSilence=true else silenceNow()}
            org.najwa.app.platform.ACTION_QIBLA -> trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.QIBLA)
            org.najwa.app.platform.ACTION_CHOOSE_CITY -> cityDialog=true
            org.najwa.app.platform.ACTION_ADHKAR -> {adhkarTab=actionData?.toIntOrNull() ?: 0;adhkarAsk++;trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.ADHKAR)}
            org.najwa.app.platform.ACTION_HEALTH -> trail=navigateScreens(trail,Screen.SETTINGS,true)
            org.najwa.app.platform.ACTION_PRAYER_LOG -> {log=runtime.log();trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.PRAYER_LOG)}
            org.najwa.app.platform.ACTION_TASBEEH -> trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.TASBEEH)
            org.najwa.app.platform.ACTION_ZAKAT -> trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.ZAKAT)
            org.najwa.app.platform.ACTION_RAWATIB -> trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.RAWATIB)
            org.najwa.app.platform.ACTION_QURAN -> {
                val page=actionData?.toIntOrNull()
                trail=navigateScreens(navigateScreens(trail,Screen.HOME,true),Screen.QURAN)
                if(page!=null) {mushafPage=page;mushafIndex=false;mushafVerse=-1;mushafHeart=false;mushafFamily=null;trail=navigateScreens(trail,Screen.MUSHAF)}
            }
            // A shared khatma that came by link: nothing is kept before a yes.
            ACTION_FAMILY -> {trail=navigateScreens(navigateScreens(trail,Screen.QURAN,true),Screen.FAMILY);incoming=actionData?.let {org.najwa.core.FamilyKhatma.decode(it)}}
            ACTION_MOSQUE -> {mosqueImport=actionData;trail=navigateScreens(navigateScreens(trail,Screen.SETTINGS,true),Screen.MOSQUES)}
        }
    }
    fun back() {trail=backScreens(trail)}
    fun read(t: ReaderTarget) {
        mushafPage=t.page;mushafIndex=false;mushafVerse=t.verse ?: -1;mushafHeart=t.memorise;mushafFamily=t.family
        navigate(Screen.MUSHAF)
    }
    /** From a card of the day: today's portion goes on from the khatma's next page. */
    fun open(tool: Screen) {
        if(tool==Screen.MUSHAF)read(ReaderTarget((org.najwa.app.platform.QuranStore.read(context).page+1).coerceIn(1,org.najwa.app.platform.QuranStore.PAGES))) else navigate(tool)
    }
    BackHandler(!cityDialog && (onboarding || trail.size>1)) {if(onboarding)finishSetup() else back()}
    val lifecycle=LocalLifecycleOwner.current.lifecycle
    var visible by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) }
    DisposableEffect(lifecycle) { val observer=LifecycleEventObserver { _,_->visible=lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED) }; lifecycle.addObserver(observer); onDispose { lifecycle.removeObserver(observer) } }
    LaunchedEffect(visible,resumed) { if(visible) { prefs=runtime.preferences; while(true) { now=Instant.now(); session=runtime.displayedSession(); delay(1000) } } }
    val dark=when(prefs.theme) { ThemeChoice.DARK->true;ThemeChoice.LIGHT->false;else->isSystemInDarkTheme() }
    val activity=androidx.activity.compose.LocalActivity.current
    SideEffect {
        activity?.let {androidx.core.view.WindowCompat.getInsetsController(it.window,it.window.decorView).apply {
            isAppearanceLightStatusBars=!dark
            isAppearanceLightNavigationBars=!dark
        }}
    }
    val colors=if(dark)Dark else Light
    val days=remember(prefs,now.atZone(prefs.city.zoneId).toLocalDate()) { runtime.calculator.around(now,prefs) }
    val current=days.first { it.date==now.atZone(prefs.city.zoneId).toLocalDate() }
    val times=timeline(days.flatMap { it.events },now)
    val editingContact=screen==Screen.CONTACT && WindowInsets.ime.getBottom(LocalDensity.current)>0
    fun save(p: Preferences, onSaved: ()->Unit={}) {
        if(!cityConfirmed && (p.autoSilent || p.adhanNotifications || p.iqamaNotifications || p.fridayReminder)) {
            cityDialog=true
            return
        }
        if(saving)return
        saving=true
        scope.launch {
            try {
                withContext(prayerDispatcher) { runtime.update(p) }
                prefs=runtime.preferences
                session=runtime.displayedSession()
                if(prefs==p)onSaved()
            } finally { saving=false }
        }
    }
    CompositionLocalProvider(LocalPalette provides colors) {
        NajwaTheme(dark,prefs.dynamicColor) {
            // The mushaf reader draws edge to edge and handles the system bars itself, so its page never jumps.
            Column(Modifier.fillMaxSize().background(colors.bg).then(if(screen==Screen.MUSHAF) Modifier else Modifier.safeDrawingPadding()),horizontalAlignment=Alignment.CenterHorizontally) {
                // The mushaf reader takes the whole screen: its pages zoom and turn, so it is not inside the page scroll.
                if(screen==Screen.MUSHAF) Box(Modifier.weight(1f).fillMaxWidth()) {MushafScreen(mushafPage.takeIf {it>0},mushafIndex,::back,mushafVerse.takeIf {it>=0},mushafHeart,mushafFamily)}
                else PageScroll(screen,!prefs.simpleMode) {
                    runtime.error?.let { Text(it,color=colors.amber,modifier=Modifier.padding(vertical=10.dp)) }
                    runtime.notice?.let {Text(it,color=colors.mint,modifier=Modifier.padding(vertical=10.dp))}
                    when(screen) {
                        Screen.PERMISSIONS -> if(onboarding) SetupWizard(runtime,prefs,cityConfirmed,
                            onChooseCity={cityDialog=true},onConfirmCity=::confirmCity,onSave={save(it)},
                            onFinish={choice,advanced->
                                // Alerts follow the person's choice (Settings flags missing permissions);
                                // silence is only switched on when the phone can really change the ringer.
                                save(prefs.copy(
                                    adhanNotifications=prefs.adhanNotifications || choice.adhan,
                                    iqamaNotifications=prefs.iqamaNotifications || choice.iqama,
                                    fridayReminder=prefs.fridayReminder || choice.friday,
                                    adhkarReminders=prefs.adhkarReminders || choice.adhkar,rawatibReminder=prefs.rawatibReminder || choice.rawatib,
                                    autoSilent=prefs.autoSilent || (choice.silence && runtime.audio.capable() && runtime.alarms.exactAccess)
                                ))
                                finishSetup()
                                if(advanced)trail=navigateScreens(trail,Screen.SETTINGS,true)
                            },
                            onSkip={finishSetup()},onRestored={prefs=runtime.preferences;log=runtime.log();mosques=runtime.mosqueList();confirmCity()})
                        else PermissionsScreen(runtime,
                            onDone={
                                if(onboarding && cityConfirmed) {
                                    val alerts=runtime.notifications.granted && runtime.alarms.exactAccess
                                    save(prefs.copy(
                                        adhanNotifications=prefs.adhanNotifications || alerts,
                                        iqamaNotifications=prefs.iqamaNotifications || alerts,
                                        fridayReminder=prefs.fridayReminder || alerts,
                                        autoSilent=prefs.autoSilent || (setupSilence && runtime.audio.capable() && runtime.alarms.exactAccess)
                                    ))
                                    finishSetup()
                                } else if(!onboarding) {if(runtime.audio.capable() && runtime.alarms.exactAccess)save(prefs.copy(autoSilent=true));back()}
                            },
                            onSkip={if(onboarding)finishSetup() else back()},
                            onBack={if(onboarding)finishSetup() else back()},firstRun=onboarding,
                            city=prefs.city,cityConfirmed=cityConfirmed,onChooseCity={cityDialog=true},onConfirmCity=::confirmCity,
                            wantsSilence=setupSilence,onWantsSilence={setupSilence=it})
                        Screen.NOTIFICATIONS -> NotificationScreen(runtime,prefs,::save,::back,resumed) {navigate(Screen.SOUND)}
                        Screen.MOSQUES -> {
                            MosqueScreen(runtime,prefs,mosqueImport,{mosqueImport=null},::back) {prefs=runtime.preferences;mosques=runtime.mosqueList()}
                            IqamaSettings(prefs) {save(it)}
                        }
                        Screen.SOUND -> SoundScreen(runtime,prefs,{save(it)},{openSystemIntent(context,it)},::back)
                        Screen.SUNNAH -> SunnahScreen(prefs,{save(it)},::back)
                        Screen.COMPANION -> CompanionScreen(prefs,{save(it)},::back)
                        Screen.ADVANCED -> AdvancedScreen(prefs,{save(it)},{secondCityDialog=true},{navigate(Screen.BACKUP)},::back)
                        Screen.TASBEEH -> TasbeehScreen(::back) {NextStepCard(::adhkar,::open)}
                        Screen.ADHKAR -> AdhkarScreen(adhkarTab,adhkarAsk) {pick->NextStepCard(pick,::open)}
                        Screen.TIMETABLE -> TimetableScreen(prefs,::back)
                        Screen.ZAKAT -> ZakatScreen(prefs,{save(it)},::back)
                        Screen.PRAYER_LOG -> {PrayerLogScreen(runtime,prefs,{save(it)},{adhkar(2)}) {log=runtime.log();back()};RawatibHomeCard(prefs,log.hashCode().toLong()) {navigate(Screen.RAWATIB)}}
                        Screen.QURAN -> QuranScreen(::read,onFamily={id->if(id==null) navigate(Screen.FAMILY) else {family=id;navigate(Screen.FAMILY_KHATMA)}},onStats={navigate(Screen.READING_STATS)},onSettings={navigate(Screen.QURAN_SETTINGS)},onTahfiz={navigate(Screen.TAHFIZ)},onTahfizStudent={tahfizStudent=it;navigate(Screen.TAHFIZ_STUDENT)})
                        Screen.READING_STATS -> ReadingStatsScreen(::back)
                        Screen.RAWATIB -> RawatibScreen(runtime,prefs,{save(it)},::back)
                        Screen.QURAN_SETTINGS -> QuranSettingsScreen(prefs,{save(it)},{navigate(Screen.TAHFIZ)},::back)
                        Screen.TAHFIZ -> TahfizHome({tahfizStudent=it;navigate(Screen.TAHFIZ_STUDENT)},::back)
                        Screen.TAHFIZ_STUDENT -> TahfizStudentScreen(tahfizStudent,{page->tahfizPage=page;navigate(Screen.TAHFIZ_SESSION)},{read(ReaderTarget(it))},{navigate(Screen.TAHFIZ_LINKS)},::back)
                        Screen.TAHFIZ_LINKS -> TahfizLinksScreen(tahfizStudent,::back)
                        Screen.TAHFIZ_SESSION -> TahfizSessionScreen(tahfizStudent,tahfizPage,::back)
                        Screen.FAMILY -> FamilyListScreen({family=it;navigate(Screen.FAMILY_KHATMA)},{incoming=it},::back)
                        Screen.FAMILY_KHATMA -> FamilyScreen(family,::read,::back)
                        Screen.MANASIK -> ManasikScreen(prefs,{rite=it;navigate(Screen.RITE)},{navigate(Screen.IHRAM_RULES)},::back)
                        Screen.RITE -> RiteScreen(rite,::back)
                        Screen.IHRAM_RULES -> IhramRulesScreen(::back)
                        Screen.HOME -> {
                            // An unconfirmed city: one quiet notice with its action, above the header.
                            if(!cityConfirmed) Surface(onClick={cityDialog=true},color=colors.amber.copy(alpha=.10f),shape=RoundedCornerShape(18.dp),
                                border=BorderStroke(1.dp,colors.amber.copy(alpha=.35f)),modifier=Modifier.fillMaxWidth().padding(top=14.dp)) {
                                Row(Modifier.padding(horizontal=14.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                                    Glyph("pin",colors.amber,Modifier.size(18.dp))
                                    Text(stringResource(R.string.city_unconfirmed),Modifier.weight(1f),color=colors.text,fontSize=12.sp,lineHeight=18.sp)
                                    Text(stringResource(R.string.en_setup_choose_city),color=colors.amber,fontSize=12.sp,fontWeight=FontWeight.Bold)
                                }
                            }
                            HomeScreen(prefs,now,current,times,runtime.error==null && days.all {it.complete} && prefs.enabled.isNotEmpty() && runtime.audio.capable() && runtime.alarms.exactAccess,onCity={cityDialog=true},
                                onSilence={navigate(Screen.SILENCE)},onQibla={navigate(Screen.QIBLA)},activeUntil=session?.takeIf {it.state==SessionState.ACTIVE}?.let {Instant.ofEpochMilli(it.deadline)},
                                tomorrow=days.firstOrNull {it.date==current.date.plusDays(1)},logged=if(prefs.prayerLog)log.days[current.date].orEmpty() else emptySet(),
                                onTogglePrayed=if(prefs.prayerLog) {prayer->scope.launch {withContext(prayerDispatcher) {runtime.setPrayed(current.date,prayer,!log.prayed(current.date,prayer))};log=runtime.log()}} else null,
                                onTool=::open,mosqueName=prefs.activeMosque?.let {id->mosques.firstOrNull {it.id==id}?.name},onAdhkar=::adhkar,onKahf={read(ReaderTarget(it))},
                                statuses=if(prefs.prayerLog) dailyPrayers.mapNotNull {q->log.status(current.date,q)?.let {q to it}}.toMap() else emptyMap(),
                                onStatus=if(prefs.prayerLog) {prayer,status->scope.launch {withContext(prayerDispatcher) {runtime.setStatus(current.date,prayer,status)};log=runtime.log()}} else null,
                                alertsOff=!onboarding && (prefs.adhanNotifications || prefs.iqamaNotifications) && !remember(resumed,prefs) {runtime.notifications.granted},
                                onAllow={org.najwa.app.platform.AccessPages.open(context,org.najwa.app.platform.PhoneAccess.NOTIFICATIONS,runtime)},onLogged={log=runtime.log()},
                                onCustomize={customizeHome=true})
                            if(customizeHome)HomeCustomizeDialog(prefs,{save(it)}) {customizeHome=false}
                        }
                        Screen.SILENCE -> SilenceScreen(runtime,prefs,session,now,onBack=::back,onSave={save(it)},onAccess={navigate(Screen.PERMISSIONS)},onRestore={
                            scope.launch { withContext(prayerDispatcher) {runtime.restore()};session=runtime.displayedSession() }
                        },onSilenceNow=::silenceNow,resumed=resumed)
                        Screen.QIBLA -> QiblaScreen(prefs,::back) {cityDialog=true}
                        Screen.BACKUP -> BackupScreen(runtime,::back) {prefs=runtime.preferences;log=runtime.log();mosques=runtime.mosqueList()}
                        Screen.SETTINGS -> {
                            val status=remember(resumed,prefs) {SettingsStatus(
                                runtime.notifications.granted && runtime.alarms.exactAccess,
                                runtime.audio.capable() && runtime.alarms.exactAccess,
                                runtime.audio.fixed)}
                            SettingsScreen(prefs,onSave=::save,onCity={cityDialog=true},onNotifications={navigate(Screen.NOTIFICATIONS)},onWidget={navigate(Screen.WIDGET)},onInformation={navigate(Screen.INFORMATION)},onCalculation={navigate(Screen.CALCULATION)},onAppearance={navigate(Screen.APPEARANCE)},onSilence={navigate(Screen.SILENCE)},
                                status=status,onSilenceSetup={navigate(Screen.PERMISSIONS)},onBackup={navigate(Screen.BACKUP)},onNavigate={navigate(it)},
                                health=remember(resumed,prefs,session) {org.najwa.app.platform.healthIssues(context,runtime)},
                                onFix={issue->accessFor(issue)?.let {org.najwa.app.platform.AccessPages.open(context,it,runtime)} ?: openSystemIntent(context,fixIntent(context,issue,runtime.notifications.adhanChannel)) ?: navigate(Screen.SOUND)})
                        }
                        Screen.CALCULATION -> CalculationScreen(prefs,::save,{cityDialog=true},::back) {secondCityDialog=true}
                        Screen.APPEARANCE -> AppearanceScreen(prefs,::save,::back) {navigate(Screen.WIDGET)}
                        Screen.WIDGET -> WidgetScreen(prefs,now,::back,::save)
                        else -> InformationScreen(screen,::navigate,::back)
                    }
                    Spacer(Modifier.height(16.dp))
                }
                if(!onboarding && !editingContact && screen!=Screen.MUSHAF)BottomNavigation(screen.tab) {trail=navigateScreens(trail,Screen.forTab(it),true)}
            }
            if(cityDialog) CityDialog(prefs.city,onDismiss={cityDialog=false},onSelect={
                // First choice of city: also use the usual calculation method of its country.
                val method=if(!cityConfirmed) suggestedMethod(it.countryCode) ?: prefs.method else prefs.method
                save(prefs.copy(city=it,method=method)) { confirmCity();cityDialog=false }
            })
            if(secondCityDialog) CityDialog(prefs.secondCity ?: prefs.city,onDismiss={secondCityDialog=false},onSelect={
                save(prefs.copy(secondCity=it)) {secondCityDialog=false}
            })
            LaunchedEffect(onboarding) {
                // Show what's new once after an update (not on a fresh install).
                val seen=whatsNewStore.getInt("seen",0)
                val upgraded=runCatching {context.packageManager.getPackageInfo(context.packageName,0).let {it.firstInstallTime!=it.lastUpdateTime}}.getOrDefault(false)
                if(!onboarding && (seen in 1 until org.najwa.app.BuildConfig.VERSION_CODE || seen==0 && upgraded))whatsNew=true
                if(!onboarding)whatsNewStore.edit().putInt("seen",org.najwa.app.BuildConfig.VERSION_CODE).apply()
            }
            if(whatsNew)WhatsNewDialog {whatsNew=false}
            incoming?.let {k->FamilyIncoming(k,{incoming=null}) {id->
                incoming=null;family=id
                // Afresh, so a list already open behind shows what was added.
                trail=navigateScreens(navigateScreens(navigateScreens(trail,Screen.QURAN,true),Screen.FAMILY),Screen.FAMILY_KHATMA)
            }}
            if(confirmSilence)AlertDialog(onDismissRequest={confirmSilence=false},
                title={Text(stringResource(R.string.silence_confirm_title))},text={Text(stringResource(R.string.silence_confirm_text))},
                confirmButton={TextButton(onClick={confirmSilence=false;silenceNow()}) {Text(stringResource(R.string.silence_confirm_yes))}},
                dismissButton={TextButton(onClick={confirmSilence=false}) {Text(stringResource(R.string.action_cancel))}})
        }
    }
}
/** Keep each scroll node with its own state and content. Never replace only the
 * scroll state of a node that is still attached during a navigation transition. */
@Composable fun ColumnScope.PageScroll(screen: Screen,wideHome: Boolean=true,content: @Composable ColumnScope.()->Unit) {
    val stateHolder=rememberSaveableStateHolder()
    LaunchedEffect(screen) {
        // Preserve a draft during configuration recreation, but clear it on leaving.
        if(screen!=Screen.CONTACT)stateHolder.removeState(Screen.CONTACT.name)
    }
    stateHolder.SaveableStateProvider(screen.name) {
        val scroll=rememberScrollState()
        val entrance=remember {Animatable(1f)}
        LaunchedEffect(screen) {entrance.snapTo(.92f);entrance.animateTo(1f,tween(180))}
        // Home and the mushaf lie in two columns on a tablet or a wide window; the rest stays a comfortable width.
        val two=(screen==Screen.HOME && wideHome || screen==Screen.QURAN) && LocalConfiguration.current.screenWidthDp>=900
        Column(Modifier.weight(1f).widthIn(max=if(two)1120.dp else 600.dp).fillMaxWidth()
            .graphicsLayer {alpha=entrance.value;translationY=(1f-entrance.value)*80f}
            .verticalScroll(scroll).padding(horizontal=if(screen==Screen.HOME)17.dp else 20.dp),content=content)
    }
}
/**
 * The bottom bar: a floating rounded bar of four tabs (home, mushaf, adhkar, settings). The chosen tab widens into a
 * tinted pill with its name; the others keep their icon and a small name, so every tab stays recognisable.
 */
@Composable fun BottomNavigation(tab: Int,onTab: (Int)->Unit) {
    val c=LocalPalette.current
    val items=listOf(stringResource(R.string.en_tab_home) to "home",stringResource(R.string.tab_mushaf) to "mushaf",
        stringResource(R.string.tab_adhkar) to "beads",stringResource(R.string.en_tab_settings) to "settings")
    val shape=RoundedCornerShape(26.dp)
    Box(Modifier.fillMaxWidth().background(c.bg).padding(start=14.dp,end=14.dp,top=6.dp,bottom=10.dp)) {
        Row(Modifier.fillMaxWidth().shadow(if(c.dark)0.dp else 10.dp,shape,ambientColor=c.mint.copy(alpha=.25f),spotColor=c.mint.copy(alpha=.25f))
            .clip(shape).background(c.surface).border(1.dp,c.border,shape).padding(6.dp),
            horizontalArrangement=Arrangement.spacedBy(4.dp),verticalAlignment=Alignment.CenterVertically) {
            items.forEachIndexed {i,(label,glyph)->
                val selected=i==tab
                val weight by androidx.compose.animation.core.animateFloatAsState(if(selected)1.6f else 1f,tween(260),label="tab")
                val fill by androidx.compose.animation.animateColorAsState(if(selected)c.selected else Color.Transparent,tween(260),label="tabFill")
                Row(Modifier.weight(weight).height(54.dp).clip(RoundedCornerShape(21.dp)).background(fill)
                    .selectable(selected=selected,role=androidx.compose.ui.semantics.Role.Tab) {onTab(i)},
                    horizontalArrangement=Arrangement.Center,verticalAlignment=Alignment.CenterVertically) {
                    if(selected) {
                        Glyph(glyph,c.mint,Modifier.size(22.dp))
                        Text(label,Modifier.padding(start=8.dp),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold,maxLines=1)
                    } else Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(3.dp)) {
                        Glyph(glyph,c.secondary,Modifier.size(21.dp))
                        Text(label,color=c.secondary,fontSize=11.sp,maxLines=1)
                    }
                }
            }
        }
    }
}
@Composable fun najwaTypography(): Typography {
    val font=FontFamily(Font(R.font.noto_sans_arabic_regular),Font(R.font.noto_sans_arabic_bold,FontWeight.Bold))
    val t=Typography()
    return t.copy(bodyLarge=t.bodyLarge.copy(fontFamily=font),bodyMedium=t.bodyMedium.copy(fontFamily=font),bodySmall=t.bodySmall.copy(fontFamily=font),titleLarge=t.titleLarge.copy(fontFamily=font),titleMedium=t.titleMedium.copy(fontFamily=font),titleSmall=t.titleSmall.copy(fontFamily=font),labelLarge=t.labelLarge.copy(fontFamily=font),labelMedium=t.labelMedium.copy(fontFamily=font),labelSmall=t.labelSmall.copy(fontFamily=font),headlineLarge=t.headlineLarge.copy(fontFamily=font),headlineMedium=t.headlineMedium.copy(fontFamily=font),headlineSmall=t.headlineSmall.copy(fontFamily=font),displayLarge=t.displayLarge.copy(fontFamily=font),displayMedium=t.displayMedium.copy(fontFamily=font),displaySmall=t.displaySmall.copy(fontFamily=font))
}

const val ACTION_MOSQUE="org.najwa.action.MOSQUE"
const val ACTION_FAMILY="org.najwa.action.FAMILY"

/** Opens a system settings page; returns null when it could not be opened. */
internal fun openSystemIntent(context: android.content.Context,intent: android.content.Intent?): Unit? =
    intent?.let {if(org.najwa.app.platform.openSystemSettings(context,it)) Unit else null}

/** The phone permission behind a health issue, if it is one. */
internal fun accessFor(issue: org.najwa.app.platform.HealthIssue)=when(issue) {
    org.najwa.app.platform.HealthIssue.EXACT_ALARMS -> org.najwa.app.platform.PhoneAccess.EXACT_ALARMS
    org.najwa.app.platform.HealthIssue.RINGER_ACCESS -> org.najwa.app.platform.PhoneAccess.RINGER
    else -> null
}

/** The settings page that fixes a health issue (null: handled inside Najwa). */
internal fun fixIntent(context: android.content.Context,issue: org.najwa.app.platform.HealthIssue,adhanChannel: String): android.content.Intent? {
    val pkg=context.packageName
    return when(issue) {
        org.najwa.app.platform.HealthIssue.NOTIFICATIONS,org.najwa.app.platform.HealthIssue.CHANNELS ->
            android.content.Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(android.provider.Settings.EXTRA_APP_PACKAGE,pkg)
        org.najwa.app.platform.HealthIssue.EXACT_ALARMS,org.najwa.app.platform.HealthIssue.RINGER_ACCESS -> null  // accessFor
        org.najwa.app.platform.HealthIssue.BATTERY -> android.content.Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
        org.najwa.app.platform.HealthIssue.SOUND -> null
    }
}
