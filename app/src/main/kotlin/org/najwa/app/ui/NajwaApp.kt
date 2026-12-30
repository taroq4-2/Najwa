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

/** Something asked from outside: a link, a notification, a widget, a shortcut or a key. [trusted]: Najwa's own hand asked. */
data class Request(val door: Door,val trusted: Boolean,val number: Int)

/** How long away before the page chosen to begin with is opened again. */
private const val AWAY_MS=30*60_000L

@Composable fun NajwaApp(runtime: NajwaRuntime,resumed: Int,request: Request?=null) {
    var prefs by remember { mutableStateOf(runtime.preferences) }
    var now by remember { mutableStateOf(Instant.now()) }
    var session by remember { mutableStateOf(runtime.displayedSession()) }
    val scope=rememberCoroutineScope()
    var saving by remember {mutableStateOf(false)}
    var waiting by remember {mutableStateOf<Pair<Preferences,()->Unit>?>(null)}
    var saved by rememberSaveable {mutableStateOf(ArrayList(Trails(tab=runtime.preferences.startTab).saved()))}
    val at=remember(saved) {Trails.from(saved)}
    fun move(to: Trails) {saved=ArrayList(to.saved())}
    // A second touch on the open section also brings its page to the top.
    var turns by rememberSaveable {mutableIntStateOf(0)}
    // Counts what came from outside: an open window closes before the page it asks for.
    var arrivals by rememberSaveable {mutableIntStateOf(0)}
    var answered by rememberSaveable {mutableIntStateOf(0)}
    var cityDialog by rememberSaveable {mutableStateOf(false)}
    var customizeHome by rememberSaveable {mutableStateOf(false)}
    // Another app asked Najwa to silence the phone: only on your confirmation.
    var confirmSilence by rememberSaveable {mutableStateOf(false)}
    var secondCityDialog by rememberSaveable {mutableStateOf(false)}
    var adhkarTab by rememberSaveable {mutableIntStateOf(0)}
    // Counts each time a category is asked for by name, so the page moves to it even when already visited.
    // The dhikr asked for in its page, from the page of the dhikr itself.
    var adhkarAt by remember {mutableStateOf<Int?>(null)}
    var adhkarAsk by rememberSaveable {mutableIntStateOf(0)}
    // The mushaf reader opens at a chosen page (0 = where you left off), or on its index.
    var mushafPage by rememberSaveable {mutableIntStateOf(0)}
    var mushafIndex by rememberSaveable {mutableStateOf(false)}
    // A verse to light there (-1 = none), reading by heart, and the shared khatma the reading is for.
    var mushafVerse by rememberSaveable {mutableIntStateOf(-1)}
    var mushafHeart by rememberSaveable {mutableStateOf(false)}
    var mushafFamily by rememberSaveable {mutableStateOf<String?>(null)};var mushafLook by rememberSaveable {mutableStateOf(false)}
    var family by rememberSaveable {mutableStateOf("")}
    var incoming by remember {mutableStateOf<org.najwa.core.FamilyKhatma?>(null)}
    var rite by rememberSaveable {mutableStateOf("")}
    // The door, the lesson, the questions, the subject and the certificate in front of the person; and a verse with its tafsir over them.
    var learnDoor by rememberSaveable {mutableStateOf("")};var lesson by rememberSaveable {mutableStateOf("")}
    var quizKind by rememberSaveable {mutableStateOf(org.najwa.app.platform.QuizRun.Kind.TEST)};var quizTopic by rememberSaveable {mutableStateOf(org.najwa.core.QuizTopic.QURAN)};var quizPaper by rememberSaveable {mutableStateOf("")}
    var quizVerse by remember {mutableStateOf<String?>(null)}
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
    val flow=rememberSaveable(saver=SetupFlow.Saver) {SetupFlow(keptSetupStep(context))}
    LaunchedEffect(flow.step,onboarding) {if(onboarding)setup.edit().putInt("wizard-step",flow.step).apply()}
    fun finishSetup() {forgetSetup(context);setup.edit().putBoolean(setupKey,true).apply();onboarding=false}
    val screen=if(onboarding)Screen.PERMISSIONS else at.screen
    fun navigate(destination: Screen) {move(at.go(destination))}
    fun adhkar(tab: Int) {adhkarAt=null;adhkarTab=tab;adhkarAsk++;navigate(Screen.ADHKAR)}
    fun silenceNow(minutes: Int=org.najwa.app.MANUAL_SILENCE_MINUTES) {
        scope.launch {
            withContext(prayerDispatcher) {runtime.manualSilence(minutes)}
            session=runtime.displayedSession()
        }
    }
    fun back() {at.back(prefs.startTab)?.let(::move)}
    fun read(t: ReaderTarget) {
        mushafPage=t.page;mushafIndex=false;mushafVerse=t.verse ?: -1;mushafHeart=t.memorise;mushafFamily=t.family;mushafLook=t.look
        navigate(Screen.MUSHAF)
    }
    /** The questions just begun, or left on the way. One set is on the page at a time. */
    fun ask(kind: org.najwa.app.platform.QuizRun.Kind,outside: Boolean=false) {quizKind=kind;move(if(outside) at.open(Screen.QUIZ_RUN) else if(screen==Screen.QUIZ_END) at.turn(Screen.QUIZ_RUN) else at.go(Screen.QUIZ_RUN))}
    /** A lesson, with the way back it would have had from its door when it is opened from outside. */
    fun openLesson(id: String,outside: Boolean=false) {scope.launch {
        LearnModel.load(context);val door=LearnModel.library?.door(id)
        if(door==null)move(at.open(Screen.LEARN)) else {learnDoor=door.id;lesson=id;move(if(outside) at.open(Screen.LESSON) else at.go(Screen.LESSON))}
    }}
    fun openDaily(outside: Boolean) {scope.launch {
        QuizModel.load(context)
        // Once answered, the challenge, where its answer stands. A test under way stays waiting there.
        if(QuizModel.openDaily(Instant.now().atZone(prefs.city.zoneId).toLocalDate()))ask(org.najwa.app.platform.QuizRun.Kind.DAILY,outside) else move(at.open(Screen.QUIZ))
    }}
    /** From a card of the day: the mushaf opens where it was left, as «continue reading» does everywhere. */
    fun open(tool: Screen) {
        if(tool==Screen.MUSHAF)read(ReaderTarget(org.najwa.app.platform.QuranStore.lastViewed(context))) else navigate(tool)
    }
    fun chooseCity(city: City) {
        // Until the setup is over every choice is a first one, and brings the usual calculation of its country with it.
        val first=!cityConfirmed || onboarding && !setupRestored(context)
        scope.launch {withContext(prayerDispatcher) {runtime.chooseCity(city,!first)};prefs=runtime.preferences;confirmCity()}
    }
    var said by remember {mutableStateOf<String?>(null)}
    var oneDhikr by remember {mutableStateOf<org.najwa.core.Dhikr?>(null)}
    // A design on its way in: from a link, or made of a dhikr.
    var designLink by remember {mutableStateOf<String?>(null)};var designWords by remember {mutableStateOf<String?>(null)}
    // A prayer to be recorded that was asked for from outside.
    var askPrayed by remember {mutableStateOf<Door.Pray?>(null)}
    fun record(prayer: Prayer?) {scope.launch {said=withContext(prayerDispatcher) {org.najwa.app.platform.PrayerAnswers.mark(context,prayer)};log=runtime.log()}}
    var dhikrNote by remember {mutableStateOf<Pair<Boolean,String>?>(null)}
    var discovered by remember {mutableIntStateOf(0)}
    // The new places count as met once their page opens, from wherever.
    LaunchedEffect(screen) {
        when(screen) {Screen.LEARN->NewFeature.LEARN;Screen.QUIZ->NewFeature.QUIZ;Screen.STUDIO->NewFeature.STUDIO;Screen.DHIKR_PLAN->NewFeature.DHIKR;else->null}?.let {Discover.meet(context,it);discovered++}
        // The phone and the city on the same clock again: the next journey is noticed anew.
        if(screen==Screen.HOME && !onboarding)prefs.settled(java.time.ZoneId.systemDefault(),Instant.now()).let {if(it!=prefs) {withContext(prayerDispatcher) {runtime.update(it)};prefs=runtime.preferences}}
    }
    /** What a link, a notification, a widget or a shortcut asks for. Open windows close first; nothing is changed without a yes. */
    fun enter(door: Door,trusted: Boolean) {
        if(door==Door.Reading && screen==Screen.MUSHAF)return
        arrivals++;oneDhikr=null;quizVerse=null;cityDialog=false;secondCityDialog=false;customizeHome=false;confirmSilence=false;incoming=null;mosqueImport=null;askPrayed=null;said=null
        fun reader(page: Int,verse: Int=-1,heart: Boolean=false) {
            mushafPage=page;mushafIndex=false;mushafVerse=verse;mushafHeart=heart;mushafFamily=null;mushafLook=false;move(at.open(Screen.MUSHAF))
        }
        when(door) {
            is Door.Page -> {
                if(door.screen==Screen.PRAYER_LOG)log=runtime.log()
                move(at.open(door.screen))
            }
            is Door.Section -> {val open=if(screen==Screen.MUSHAF) at.back(prefs.startTab) ?: at else at;move(if(door.tab==open.tab) open else open.touch(door.tab))}
            is Door.MushafPage -> reader(door.page)
            is Door.Surah -> scope.launch {
                val verse=withContext(kotlinx.coroutines.Dispatchers.IO) {org.najwa.app.platform.Mushaf.load(context).surahs[door.number-1].let {it.page to it.start}}
                reader(verse.first,verse.second)
            }
            Door.Reading -> reader(0)
            Door.Memo -> scope.launch {
                val due=withContext(kotlinx.coroutines.Dispatchers.IO) {org.najwa.app.platform.AyahMarks.memoDue(context).firstOrNull()}
                if(due!=null)reader(due,heart=true) else move(at.open(Screen.QURAN))
            }
            is Door.Remembrance -> {adhkarAt=null;adhkarTab=(door.category ?: org.najwa.app.platform.remembranceNow(context,prefs)).ordinal;adhkarAsk++;move(at.open(Screen.ADHKAR))}
            // The dhikr that was touched, whole; one that is no longer known opens the plan it came from.
            is Door.OneDhikr -> prefs.dhikr.linked(door.key,org.najwa.app.platform.adhkarHere(context,prefs))?.let {oneDhikr=it} ?: move(at.open(Screen.DHIKR_PLAN))
            is Door.Lesson -> openLesson(door.id,true)
            Door.DailyQuestion -> openDaily(true)
            Door.Quiet -> {move(at.open(Screen.SILENCE));if(trusted)silenceNow() else confirmSilence=true}
            Door.ChooseCity -> cityDialog=true
            is Door.Pray -> {move(at.open(Screen.PRAYER_LOG));if(trusted)record(door.prayer) else askPrayed=door}
            is Door.WhenIs -> {move(at.open(Screen.TIMETABLE));scope.launch {said=withContext(prayerDispatcher) {org.najwa.app.platform.PrayerAnswers.time(context,door.prayer)}}}
            Door.SomeDhikr -> scope.launch {oneDhikr=withContext(prayerDispatcher) {org.najwa.app.platform.DhikrNow.current(context,prefs)}}
            is Door.SharedMosque -> {mosqueImport=door.link;move(at.open(Screen.MOSQUES))}
            is Door.SharedKhatma -> {move(at.open(Screen.FAMILY));incoming=org.najwa.core.FamilyKhatma.decode(door.link)}
            is Door.SharedDesign -> {designLink=door.link;move(at.open(Screen.STUDIO))}
        }
    }
    LaunchedEffect(request?.number) {if(request!=null && request.number!=answered) {answered=request.number;enter(request.door,request.trusted)}}
    // The page follows the finger on its way back (Android 14+), and returns when the gesture is given up.
    var leaving by remember {mutableFloatStateOf(0f)}
    androidx.activity.compose.PredictiveBackHandler(!cityDialog && !onboarding && at.back(prefs.startTab)!=null) {progress->
        try {progress.collect {leaving=it.progress};leaving=0f;back()} catch(e: kotlinx.coroutines.CancellationException) {leaving=0f;throw e}
    }
    val lifecycle=LocalLifecycleOwner.current.lifecycle
    var visible by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) }
    DisposableEffect(lifecycle) { val observer=LifecycleEventObserver { _,_->visible=lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED) }; lifecycle.addObserver(observer); onDispose { lifecycle.removeObserver(observer) } }
    // Whoever chose the page Najwa opens on finds it again after half an hour away, not only when the app was closed in between.
    var leftAt by rememberSaveable {mutableLongStateOf(0L)}
    LaunchedEffect(visible) {
        if(!visible) {leftAt=System.currentTimeMillis();return@LaunchedEffect}
        val away=System.currentTimeMillis()-leftAt
        if(prefs.startTab!=0 && leftAt>0 && away>AWAY_MS && !onboarding && (request==null || request.number==answered) && screen!=Screen.QUIZ_RUN && screen!=Screen.CONTACT)move(Trails(tab=prefs.startTab))
        leftAt=0
    }
    // The second passes here, for the words that count it. The pages are given the time only when it can change something on
    // them: a new minute, the end of a countdown or of a silence. Every second would have drawn every page again, even in the
    // middle of a scroll.
    val second=remember {mutableStateOf(now)}
    val turning=remember {mutableStateOf(emptyList<Instant>())}
    LaunchedEffect(visible,resumed) { if(visible) { prefs=runtime.preferences; now=Instant.now(); while(true) {
        val at=Instant.now();second.value=at
        val state=runtime.displayedSession();if(state!=session) {session=state;now=at}
        if(at.epochSecond/60!=now.epochSecond/60 || turning.value.any {it>now && it<=at})now=at
        // On the second itself, so that no number is ever skipped or shown twice.
        delay(1000L-Instant.now().toEpochMilli()%1000+4)
    } } }
    // Recorded in the log, by a tile or from an alert: what is shown here follows, however one came back.
    LaunchedEffect(visible,resumed,screen) {if(visible)log=runtime.log()}
    val dark=when(prefs.theme) { ThemeChoice.DARK->true;ThemeChoice.LIGHT->false;else->isSystemInDarkTheme() }
    val activity=androidx.activity.compose.LocalActivity.current
    val light=PageLight.now ?: !dark
    SideEffect {
        activity?.let {androidx.core.view.WindowCompat.getInsetsController(it.window,it.window.decorView).apply {
            isAppearanceLightStatusBars=light
            isAppearanceLightNavigationBars=light
        }}
    }
    val days=remember(prefs,now.atZone(prefs.city.zoneId).toLocalDate()) { runtime.calculator.around(now,prefs) }
    val current=days.first { it.date==now.atZone(prefs.city.zoneId).toLocalDate() }
    val times=timeline(days.flatMap { it.events },now)
    val typing=WindowInsets.ime.getBottom(LocalDensity.current)>0
    // The countdown said everywhere in the app: once the running prayer is recorded, straight to the next adhan.
    val countdown=prayerCountdown(days.flatMap {it.events},now,prefs,includePrayer=true) {e->prefs.prayerLog && log.prayed(prayerDate(e,prefs,runtime.calculator),e.prayer)}
    SideEffect {turning.value=listOfNotNull(countdown?.time,countdown?.time?.plusSeconds(60),countdown?.start?.plusSeconds(60),session?.deadline?.let(Instant::ofEpochMilli))}
    fun save(p: Preferences, onSaved: ()->Unit={}) {
        if(!cityConfirmed && (p.autoSilent || p.adhanNotifications || p.iqamaNotifications || p.fridayReminder)) {
            cityDialog=true
            return
        }
        // Shown at once, so a second change made meanwhile adds to it; only the last of several waits to be written and planned.
        prefs=p;waiting=p to onSaved
        if(saving)return
        saving=true
        scope.launch {
            try {
                while(true) {
                    val (next,done)=waiting ?: break;waiting=null
                    withContext(prayerDispatcher) { runtime.update(next) }
                    if(waiting==null)prefs=runtime.preferences
                    session=runtime.displayedSession()
                    if(runtime.preferences==next.normalized())done()
                }
            } finally { saving=false;waiting=null }
        }
    }
    // What can be done with a dhikr, from any page: the plan is written at once, and what happened is said for a moment.
    val ways=DhikrWays(prefs.dhikr,{org.najwa.app.platform.DhikrArt.fitsAnywhere(context,prefs.dhikr,it)},{d,on->
        val plan=if(on) prefs.dhikr.puttingIn(d.text) else prefs.dhikr.takingOut(d.text)
        save(prefs.copy(dhikr=plan));dhikrNote=on to DhikrTell.shown(context,plan.shows(d.text))
    },{oneDhikr=it},{d->oneDhikr=null;designWords=d.text;if(screen!=Screen.STUDIO)navigate(Screen.STUDIO)})
    LaunchedEffect(dhikrNote) {if(dhikrNote!=null) {delay(2600);dhikrNote=null}}
    NajwaTheme(dark,prefs.dynamicColor,prefs.accent) {
        val colors=LocalPalette.current
        val bars=!onboarding && !typing && screen!=Screen.MUSHAF && screen!=Screen.QUIZ_RUN
        // The prayer whose time it is: the challenge waits for it.
        val praying=if(screen.tab==3 || screen==Screen.HOME) org.najwa.core.PrayerNow.at(now,prefs,days.flatMap {it.events},log,runtime.calculator) else null
        val quizDay=current.date
        val learnWays=LearnWays({learnDoor=it;navigate(Screen.LEARN_DOOR)},{openLesson(it)},{navigate(Screen.LEARN_SAVED)},{navigate(Screen.QUIZ)},{id->scope.launch {
            val kind=if(id==null) org.najwa.app.platform.QuizRun.Kind.CHILDREN else org.najwa.app.platform.QuizRun.Kind.LESSON
            // Questions left on the way are gone on with.
            QuizModel.know(context)
            if(QuizModel.runs[kind]?.takeIf {it.lesson==id}!=null || QuizModel.learn(context,id))ask(kind)
        }},::read,{navigate(Screen.KIDS)},::back)
        val quizWays=QuizWays({ask(it)},::navigate,{quizTopic=it;QuizModel.practised=null;navigate(Screen.QUIZ_TOPIC)},{quizPaper=it;navigate(Screen.QUIZ_PAPER)},{quizVerse=it},{openLesson(it)},::read,{navigate(Screen.QURAN)},::back)
        // Read by the bar alone: it changes in the middle of a scroll.
        val small=rememberSaveable {mutableStateOf(false)}
        val pages=androidx.compose.runtime.saveable.rememberSaveableStateHolder()
        LaunchedEffect(screen,at.tab) {small.value=false}
        // A page that was left behind opens at its top the next time; one still on the way back keeps its place.
        val met=remember {mutableSetOf<Screen>()}
        LaunchedEffect(at) {
            met+=at.trails.flatten()
            val away=(met-at.trails.flatten().toSet()).toMutableSet()
            if(at.tab!=Screen.SETTINGS.tab && at.trails[Screen.SETTINGS.tab].size==1)away+=Screen.SETTINGS
            away.forEach {pages.removeState(it.name)};met-=away
        }
        // Each step of the setup begins at its top.
        LaunchedEffect(flow.step) {if(onboarding)turns++}
        val insets=WindowInsets.safeDrawing.asPaddingValues()
        val over=rememberOverHost()
        val quizDoor=QuizDoor({surah,verse->scope.launch {if(QuizModel.ask(context,surah,verse))ask(org.najwa.app.platform.QuizRun.Kind.MUSHAF)}},{openDaily(false)},{navigate(Screen.QUIZ)},quizDay)
        CompositionLocalProvider(LocalOver provides over,LocalQuizDoor provides quizDoor,LocalSecond provides second) {Box(Modifier.fillMaxSize().brandBackground(colors)) {
            Box(Modifier.fillMaxSize().underOver(over)) {
            // The mushaf reader draws edge to edge and handles the system bars itself, so its page never jumps.
            Column(Modifier.fillMaxSize().then(if(screen==Screen.MUSHAF || screen==Screen.QUIZ_RUN) Modifier else Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)).imePadding())
                .graphicsLayer {if(leaving>0f) {val s=1f-.08f*leaving;scaleX=s;scaleY=s;shape=RoundedCornerShape(28.dp);clip=true;alpha=1f-.25f*leaving}},horizontalAlignment=Alignment.CenterHorizontally) {
                // The mushaf reader takes the whole screen: its pages zoom and turn, so it is not inside the page scroll.
                if(screen==Screen.MUSHAF) Box(Modifier.weight(1f).fillMaxWidth()) {key(arrivals) {MushafScreen(mushafPage.takeIf {it>0},mushafIndex,::back,mushafVerse.takeIf {it>=0},mushafHeart,mushafFamily,mushafLook)}}
                else if(screen==Screen.QUIZ_RUN) Box(Modifier.weight(1f).fillMaxWidth()) {key(arrivals,quizKind) {QuizRunScreen(quizKind,prefs,praying,over.busy || quizVerse!=null,quizWays,::back) {to->
                    if(to==Screen.QUIZ_TOPIC)QuizModel.practised?.answers?.firstOrNull()?.let {quizTopic=it.question.topic}
                    // The question of the day goes back to where it was opened from.
                    if(to==Screen.QUIZ)back() else move(at.turn(to))
                }}}
                // The pages pass under the bars; the room left below keeps their last button clear of the bar.
                else CompositionLocalProvider(LocalBackElsewhere provides (at.trail.size>1 && at.trail[at.trail.size-2]!=screen.parent)) {key(arrivals) {PageScroll(screen,!prefs.simpleMode,top=insets.calculateTopPadding(),bottom=if(bars) BAR_ROOM+(if(at.tab!=0) STRIP_ROOM else 0.dp)+insets.calculateBottomPadding() else if(typing) 0.dp else insets.calculateBottomPadding()+if(onboarding && flow.shown) flow.room else 0.dp,
                    turns=turns,onDown={small.value=it},stateHolder=pages) {
                    runtime.error?.let { Text(it,color=colors.amber,modifier=Modifier.padding(vertical=10.dp)) }
                    runtime.notice?.let {Text(it,color=colors.mint,modifier=Modifier.padding(vertical=10.dp))}
                    when(screen) {
                        Screen.PERMISSIONS -> if(onboarding) SetupWizard(runtime,prefs,flow,now,cityConfirmed,
                            onChooseCity={cityDialog=true},onCity=::chooseCity,onConfirmCity=::confirmCity,onSave={save(it)},
                            onFinish={choice->
                                // Alerts follow the person's choice (Settings flags missing permissions);
                                // the silence too: what it still needs is said on the home page until it is given.
                                save(prefs.copy(
                                    adhanNotifications=choice.adhan,iqamaNotifications=choice.iqama,fridayReminder=choice.friday,adhkarReminders=choice.adhkar,rawatibReminder=choice.rawatib,
                                    // One of the two alone, from a restored file, stays as it was.
                                    timerAdhan=if(choice.timer==(prefs.timerAdhan || prefs.liveIqama)) prefs.timerAdhan else choice.timer,liveIqama=if(choice.timer==(prefs.timerAdhan || prefs.liveIqama)) prefs.liveIqama else choice.timer,
                                    autoSilent=choice.silence,
                                    // Played by Najwa itself from the first day: as a notification's sound, the next message to arrive would cut it short.
                                    enhancedAdhan=prefs.enhancedAdhan || choice.adhan && !setupRestored(context)
                                ))
                                // The second recording is what Najwa comes with; another is set here.
                                choice.voice?.takeIf {it!=2}?.let {v->scope.launch(prayerDispatcher) {runCatching {if(v==0) runtime.notifications.sounds.reset() else runtime.notifications.sounds.builtIn(v)}}}
                                if(choice.plan>0)org.najwa.app.platform.QuranStore.setPlan(context,choice.plan)
                                finishSetup()
                            },
                            onRestored={prefs=runtime.preferences;log=runtime.log();mosques=runtime.mosqueList();confirmCity();scope.launch {LearnModel.reread(context);QuizModel.reread(context)}})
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
                        Screen.NOTIFICATIONS -> NotificationScreen(runtime,prefs,now,{save(it)},::back,resumed) {navigate(it)}
                        Screen.MOSQUES -> {
                            MosqueScreen(runtime,prefs,mosqueImport,{mosqueImport=null},::back) {prefs=runtime.preferences;mosques=runtime.mosqueList()}
                        }
                        Screen.SOUND -> SoundScreen(runtime,prefs,{save(it)},{openSystemIntent(context,it)},::back)
                        Screen.SUNNAH -> SunnahScreen(runtime,prefs,{save(it)},::back)
                        Screen.COMPANION -> CompanionScreen(prefs,{save(it)},::back)
                        Screen.KHATMA_PLAN -> KhatmaPlanScreen(prefs,{save(it)},::back)
                        Screen.ADVANCED -> AdvancedScreen(prefs,{save(it)},{secondCityDialog=true},{navigate(Screen.BACKUP)},::back)
                        Screen.TASBEEH -> TasbeehScreen(::back) {NextStepCard(::adhkar,::open)}
                        Screen.ADHKAR -> AdhkarScreen(adhkarTab,adhkarAsk,ways,adhkarAt,{navigate(Screen.ADHKAR_SETTINGS)},{navigate(Screen.LIBRARY)}) {pick->NextStepCard(pick,::open)}
                        Screen.LIBRARY -> LibraryScreen(ways,{turns++},::adhkar,::back)
                        Screen.ADHKAR_SETTINGS -> AdhkarSettingsScreen(prefs,{save(it)},{navigate(Screen.QURAN_SETTINGS)},{navigate(Screen.SUNNAH)},{navigate(Screen.DHIKR_PLAN)},::back)
                        Screen.DHIKR_PLAN -> DhikrPlanScreen(prefs,now,{save(it)},{oneDhikr=it},{navigate(Screen.ADHKAR)},{navigate(Screen.WIDGET)},{turns++},::back)
                        Screen.TIMETABLE -> TimetableScreen(prefs,::back)
                        Screen.HASANAT -> HasanatScreen(remember(resumed) {org.najwa.app.platform.WorshipSettingsStore.read(context)},resumed,{read(ReaderTarget(org.najwa.app.platform.QuranStore.lastViewed(context)))},::adhkar,{navigate(Screen.PRAYER_LOG)},{navigate(Screen.COMPANION)},::back)
                        Screen.ZAKAT -> ZakatScreen(prefs,{save(it)},::back)
                        Screen.PRAYER_LOG -> PrayerLogScreen(runtime,prefs,now,{save(it)},{adhkar(2)},{navigate(Screen.RAWATIB)},{navigate(Screen.SUNNAH)}) {log=runtime.log();back()}
                        Screen.QURAN -> QuranScreen(::read,onFamily={id->if(id==null) navigate(Screen.FAMILY) else {family=id;navigate(Screen.FAMILY_KHATMA)}},onStats={navigate(Screen.READING_STATS)},onSettings={navigate(Screen.QURAN_SETTINGS)},onTahfiz={navigate(Screen.TAHFIZ)},onTahfizStudent={tahfizStudent=it;navigate(Screen.TAHFIZ_STUDENT)})
                        Screen.READING_STATS -> ReadingStatsScreen(::back)
                        Screen.RAWATIB -> RawatibScreen(runtime,prefs,{save(it)},{navigate(Screen.SUNNAH)},::back)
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
                            val quiet=remember(now.epochSecond/5,session,prefs,resumed) {runtime.silence()}
                            val missed=remember(now.epochSecond/60,prefs,resumed) {!onboarding && runtime.silenceMissed()!=null}
                            val phone=remember(resumed,now.epochSecond/60) {java.time.ZoneId.systemDefault()}
                            val more=HomeNow(countdown,days,log,remember(now.epochSecond/60,prefs) {worshipDay(now,prefs,runtime.calculator)},
                                travel=if(onboarding) null else prefs.travel(phone,now),phoneZone=phone.id,silence=quiet,silenceMissed=missed,
                                silenceReady=runtime.audio.capable() && runtime.alarms.exactAccess,alarmsAllowed=runtime.alarms.exactAccess,
                                discover=remember(now.epochSecond/60,prefs,discovered) {Discover.left(context,prefs,now)},onSave={save(it)},onChooseCity=::chooseCity,
                                onEndExcuse={scope.launch {withContext(prayerDispatcher) {runtime.setExcuse(false,worshipDay(Instant.now(),runtime.preferences,runtime.calculator))};log=runtime.log()}},
                                onStatusOn={date,prayer,status->scope.launch {withContext(prayerDispatcher) {runtime.setStatus(date,prayer,status)};log=runtime.log()}},
                                onDoor={enter(it,true)},onDiscoverClosed={Discover.close(context);discovered++},
                                onAlarmAccess={org.najwa.app.platform.AccessPages.open(context,org.najwa.app.platform.PhoneAccess.EXACT_ALARMS,runtime)},notice={said=it},praying=praying!=null,quizDay=quizDay)
                            LaunchedEffect(more.discover.isNotEmpty()) {if(more.discover.isNotEmpty())Discover.offered(context,now)}
                            HomeScreen(prefs,now,current,times,runtime.error==null && days.all {it.complete} && prefs.enabled.isNotEmpty() && runtime.audio.capable() && runtime.alarms.exactAccess,onCity={cityDialog=true},
                                onSilence={navigate(Screen.SILENCE)},onQibla={navigate(Screen.QIBLA)},
                                tomorrow=days.firstOrNull {it.date==current.date.plusDays(1)},logged=if(prefs.prayerLog)log.days[current.date].orEmpty() else emptySet(),
                                onTogglePrayed=if(prefs.prayerLog) {prayer->scope.launch {withContext(prayerDispatcher) {runtime.setPrayed(current.date,prayer,!log.prayed(current.date,prayer))};log=runtime.log()}} else null,
                                onTool=::open,mosqueName=prefs.activeMosque?.let {id->mosques.firstOrNull {it.id==id}?.name},onAdhkar=::adhkar,onKahf={read(ReaderTarget(it))},
                                statuses=if(prefs.prayerLog) dailyPrayers.mapNotNull {q->log.status(current.date,q)?.let {q to it}}.toMap() else emptyMap(),
                                onStatus=if(prefs.prayerLog) {prayer,status->scope.launch {withContext(prayerDispatcher) {runtime.setStatus(current.date,prayer,status)};log=runtime.log()}} else null,
                                alertsOff=!onboarding && (prefs.adhanNotifications || prefs.iqamaNotifications || prefs.fridayReminder || prefs.adhkarReminders || prefs.rawatibReminder) && !remember(resumed,prefs) {runtime.notifications.granted},
                                onAllow={org.najwa.app.platform.AccessPages.open(context,org.najwa.app.platform.PhoneAccess.NOTIFICATIONS,runtime)},onLogged={log=runtime.log()},
                                onCustomize={customizeHome=true},more=more,ways=ways)
                            if(customizeHome)HomeCustomizeDialog(prefs,{save(it)}) {customizeHome=false}
                        }
                        Screen.SILENCE -> SilenceScreen(runtime,prefs,session,now,onBack=::back,onSave={save(it)},onAccess={navigate(Screen.PERMISSIONS)},onRestore={
                            scope.launch { withContext(prayerDispatcher) {runtime.restore()};session=runtime.displayedSession() }
                        },onSilenceNow={silenceNow(it)},resumed=resumed,onIqama={navigate(Screen.IQAMA)})
                        Screen.QIBLA -> QiblaScreen(prefs,::back,::chooseCity) {cityDialog=true}
                        Screen.BACKUP -> BackupScreen(runtime,::back) {prefs=runtime.preferences;log=runtime.log();mosques=runtime.mosqueList();scope.launch {LearnModel.reread(context);QuizModel.reread(context)}}
                        Screen.SETTINGS -> {
                            val facts=remember(resumed,prefs,session,mosques,now.epochSecond/20) {
                                val worship=org.najwa.app.platform.WorshipSettingsStore.read(context)
                                SettingsFacts(sound="",adhkarList=org.najwa.app.platform.AdhkarLook.read(context).list,mosque=prefs.activeMosque?.let {id->mosques.firstOrNull {it.id==id}?.name},wirdPages=org.najwa.app.platform.QuranStore.read(context).goal,companion=worship.enabled,
                                    silence=runtime.silence(),silenceReady=runtime.audio.capable() && runtime.alarms.exactAccess,silenceFixed=runtime.audio.fixed)
                            }
                            SettingsScreen(prefs,now,facts.copy(sound=soundName(remember(resumed) {runtime.notifications.sounds.selected()})),remember(resumed,prefs,session) {org.najwa.app.platform.healthIssues(context,runtime)},::save,{navigate(it)},
                                onFix={issue->if(issue==org.najwa.app.platform.HealthIssue.LAUNCH) navigate(if(prefs.autoSilent) Screen.SILENCE else Screen.NOTIFICATIONS) else accessFor(issue)?.let {org.najwa.app.platform.AccessPages.open(context,it,runtime)} ?: openSystemIntent(context,fixIntent(context,issue,runtime.notifications.adhanChannel)) ?: navigate(Screen.SOUND)})
                        }
                        Screen.TIMER -> TimerScreen(runtime,prefs,now,{save(it)},::back)
                        Screen.IQAMA -> IqamaScreen(prefs,now,prefs.activeMosque?.let {id->mosques.firstOrNull {it.id==id}?.name},{save(it)},{navigate(Screen.MOSQUES)},::back)
                        Screen.STUDIO -> StudioScreen(prefs,now,designLink,{designLink=null;designWords=null},designWords,{save(it)},{navigate(Screen.NOTIFICATIONS)},{navigate(Screen.COMPANION)},{navigate(Screen.WIDGET)},{navigate(Screen.BOARDS)},::back)
                        Screen.PHONE_LINKS -> PhoneLinksScreen(prefs,{save(it)},{navigate(it)},::back)
                        Screen.HOME_LAYOUT -> HomeLayoutScreen(prefs,{save(it)},::back)
                        Screen.CALCULATION -> CalculationScreen(prefs,::save,{cityDialog=true},::back,{secondCityDialog=true},::chooseCity)
                        Screen.APPEARANCE -> AppearanceScreen(prefs,::save,::back)
                        Screen.WIDGET -> WidgetScreen(prefs,now,::back,{navigate(Screen.BOARDS)},::save)
                        Screen.BOARDS -> BoardsScreen(prefs,now,::back)
                        Screen.LEARN -> LearnScreen(quizDay,learnWays)
                        Screen.LEARN_DOOR -> LearnDoorScreen(learnDoor,learnWays)
                        Screen.LEARN_SAVED -> LearnSavedScreen(learnWays)
                        Screen.LESSON -> key(lesson) {LessonScreen(lesson,quizDay,at.trail.getOrNull(at.trail.size-2)==Screen.LEARN_DOOR,learnWays)}
                        Screen.QUIZ -> QuizScreen(quizDay,prefs,praying,quizWays)
                        Screen.QUIZ_END -> QuizEndScreen(quizWays,praying)
                        Screen.QUIZ_ANSWERS -> QuizAnswersScreen(quizWays)
                        Screen.QUIZ_HISTORY -> QuizHistoryScreen(quizWays)
                        Screen.QUIZ_TOPIC -> QuizTopicScreen(quizTopic,quizWays)
                        Screen.KIDS -> KidsScreen({id->scope.launch {if(QuizModel.own(context,id))ask(org.najwa.app.platform.QuizRun.Kind.OWN)}},::back)
                        Screen.QUIZ_SHELF -> QuizShelfScreen(quizWays)
                        Screen.QUIZ_PAPER -> QuizPaperScreen(quizPaper,quizWays) {quizPaper=it}
                        else -> InformationScreen(screen,::navigate,::back)
                    }
                    Spacer(Modifier.height(16.dp))
                }}}
            }
            if(screen!=Screen.MUSHAF && screen!=Screen.QUIZ_RUN)Box(Modifier.fillMaxWidth().height(insets.calculateTopPadding()+14.dp).background(androidx.compose.ui.graphics.Brush.verticalGradient(0f to colors.bg,.72f to colors.bg.copy(alpha=.94f),1f to colors.bg.copy(alpha=0f))))
            if(bars)Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                .background(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(colors.bg.copy(alpha=0f),colors.bg.copy(alpha=.92f))))
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom+WindowInsetsSides.Horizontal))) {
                BottomBar(at.tab,small,countdown.takeIf {at.tab!=0},now,prefs,roomy=screen==Screen.ADHKAR,onHome={move(at.open(Screen.HOME))}) {i->
                    if(i==at.tab)turns++
                    move(at.touch(i))
                }
            }
            if(onboarding && screen==Screen.PERMISSIONS && flow.shown && !typing)Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth()
                .background(androidx.compose.ui.graphics.Brush.verticalGradient(0f to colors.bg.copy(alpha=0f),.35f to colors.bg.copy(alpha=.94f),1f to colors.bg))
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom+WindowInsetsSides.Horizontal))) {SetupBar(flow)}
            if(cityDialog) CityPage(stringResource(R.string.city_title_23),prefs.city,prefs,onDismiss={cityDialog=false},recent=prefs.recentCities,onSelect={chooseCity(it);cityDialog=false})
            }
            dhikrNote?.takeIf {oneDhikr==null}?.let {(on,text)->Box(Modifier.align(Alignment.TopCenter).padding(top=insets.calculateTopPadding()+6.dp).semantics {liveRegion=androidx.compose.ui.semantics.LiveRegionMode.Polite}) {DhikrNote(on,text)}}
            oneDhikr?.let {d->
                // Counting is done where it is always done, so it is recorded there and once.
                DhikrOnePage(prefs,d,remember(d) {org.najwa.app.platform.adhkarHere(context,prefs)},ways,{to->
                    oneDhikr=null
                    when(to) {
                        is org.najwa.core.DhikrCounter.Page->{adhkarAt=to.place.index;adhkarTab=to.place.category.ordinal;adhkarAsk++;arrivals++;move(at.open(Screen.ADHKAR))}
                        is org.najwa.core.DhikrCounter.Tasbeeh->{org.najwa.app.platform.TasbeehStore.start(context,to.words);org.najwa.app.platform.TasbeehWidget.update(context);arrivals++;move(at.open(Screen.TASBEEH))}
                    }
                },{oneDhikr=null;if(screen!=Screen.DHIKR_PLAN)navigate(Screen.DHIKR_PLAN)}) {oneDhikr=null}
            }
            said?.let {text->AlertDialog(onDismissRequest={said=null},text={Text(text)},confirmButton={TextButton(onClick={said=null}) {Text(stringResource(R.string.close))}})}
            if(secondCityDialog) CityPage(stringResource(R.string.second_city_title),prefs.secondCity ?: prefs.city,prefs,onDismiss={secondCityDialog=false},onSelect={
                save(prefs.copy(secondCity=it)) {secondCityDialog=false}
            })
            LaunchedEffect(onboarding) {
                // Show what's new once after an update (not on a fresh install).
                val seen=whatsNewStore.getInt("seen",0)
                val upgraded=runCatching {context.packageManager.getPackageInfo(context.packageName,0).let {it.firstInstallTime!=it.lastUpdateTime}}.getOrDefault(false)
                if(!onboarding && (seen in 1 until org.najwa.app.BuildConfig.VERSION_CODE || seen==0 && upgraded))whatsNew=true
                if(!onboarding)whatsNewStore.edit().putInt("seen",org.najwa.app.BuildConfig.VERSION_CODE).apply()
            }
            if(whatsNew)WhatsNewPage {whatsNew=false}
            incoming?.let {k->FamilyIncoming(k,{incoming=null}) {id->
                incoming=null;family=id
                // Afresh, so a list already open behind shows what was added.
                move(at.open(Screen.FAMILY_KHATMA))
            }}
            askPrayed?.let {ask->
                val name=remember(ask) {org.najwa.app.platform.PrayerAnswers.asked(context,ask.prayer)}
                AskDialog(stringResource(R.string.intent_mark_title_23),name,stringResource(R.string.action_prayed),{askPrayed=null},calm=true) {askPrayed=null;record(ask.prayer)}
            }
            if(confirmSilence)AlertDialog(onDismissRequest={confirmSilence=false},
                title={Text(stringResource(R.string.silence_confirm_title))},text={Text(stringResource(R.string.silence_confirm_text_23))},
                confirmButton={TextButton(onClick={confirmSilence=false;silenceNow()}) {Text(stringResource(R.string.silence_confirm_yes))}},
                dismissButton={TextButton(onClick={confirmSilence=false}) {Text(stringResource(R.string.action_cancel))}})
            VerseOver(quizVerse,{quizVerse=null},::read)
            OverPages(over)
        }}
    }
}
/**
 * The page's type. The face is Noto Sans Arabic with one thing changed: the height it claims for a line, which was twice its
 * letters and which Android gives it whatever a page asks for, so that every line stood in a gap. Drawn pictures and widgets
 * keep the face as it came.
 */
@Composable fun najwaTypography(): Typography {
    val font=FontFamily(Font(R.font.najwa_page_regular),Font(R.font.najwa_page_bold,FontWeight.Bold))
    val t=Typography()
    return t.copy(bodyLarge=t.bodyLarge.copy(fontFamily=font),bodyMedium=t.bodyMedium.copy(fontFamily=font),bodySmall=t.bodySmall.copy(fontFamily=font),titleLarge=t.titleLarge.copy(fontFamily=font),titleMedium=t.titleMedium.copy(fontFamily=font),titleSmall=t.titleSmall.copy(fontFamily=font),labelLarge=t.labelLarge.copy(fontFamily=font),labelMedium=t.labelMedium.copy(fontFamily=font),labelSmall=t.labelSmall.copy(fontFamily=font),headlineLarge=t.headlineLarge.copy(fontFamily=font),headlineMedium=t.headlineMedium.copy(fontFamily=font),headlineSmall=t.headlineSmall.copy(fontFamily=font),displayLarge=t.displayLarge.copy(fontFamily=font),displayMedium=t.displayMedium.copy(fontFamily=font),displaySmall=t.displaySmall.copy(fontFamily=font))
}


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
        org.najwa.app.platform.HealthIssue.SOUND,org.najwa.app.platform.HealthIssue.LAUNCH -> null
    }
}
