package org.najwa.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.Adhkar
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.LocalDate

/** Files that come back to Najwa: from an iPhone, from an older version, and damaged on purpose. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class BackupTest {
    private lateinit var app: NajwaApplication
    private val today=LocalDate.now()
    @Before fun prepare() {app=RuntimeEnvironment.getApplication() as NajwaApplication}

    /** As Swift writes it: minutes by prayer as a list of name and number in turn, a date as its three numbers, days of 2001. */
    private fun iphone(): JSONObject {
        val yesterday=today.minusDays(1);fun parts(d: LocalDate)="""{"year":${d.year},"month":${d.monthValue},"day":${d.dayOfMonth}}"""
        val question="""{"id":"q1","t":"quran","l":1,"q":"س","o":["أ","ب","ج","د"],"a":1,"s":"م","n":""}"""
        return JSONObject("""{"version":2,"prefs":{"city":{"name":"مكة المكرمة","latitude":21.4225,"longitude":39.8262,"zone":"Asia/Riyadh","countryCode":"SA"},
            "method":"MWL","customFajr":17.5,"offsets":["FAJR",2,"ISHA",-3],"iqamaMinutes":["FAJR",30,"DHUHR",21,"ASR",22,"MAGHRIB",11,"ISHA",23],"iqamaClock":["ISHA",1230],"prayerMinutes":["FAJR",45],
            "accent":"GOLD","theme":"DARK","hour24":true,"timerIqama":false,"silencePrayers":["FAJR","ISHA"],"goalKind":"QURAN_PAGES","goalValue":7,"readingMode":"CUSTOM","readingBackground":16183516,"readingText":1776411,"mushafFlow":true,"mushafScale":1.5,
            "tajweed":true,"tajweedOff":["madd"],"arabicFont":"DAMASCUS","adhkarScale":1.2,"readDwell":33,"quizReminder":true,"hideDetails":false,
            "mosques":[{"id":"m1","name":"مسجد الحي","iqama":{"FAJR":28,"DHUHR":18,"ASR":19,"MAGHRIB":9,"ISHA":17},"jumuah":70}],"activeMosque":"m1",
            "lockDesigns":[{"id":"d1","name":"ليلي","rect":"SOLO","slots":["COUNTDOWN","PRAYER"],"round":"MOON","roundSlots":["ADHAN","PRAYER"],"inline":["PRAYER","ADHAN"],"font":"NASKH","weight":"BOLD","align":"CENTER","scale":1.1,"mark":true,"bar":false,"ground":true,"text":"","moments":[]}],
            "dhikr":{"perDay":12,"minutes":5,"own":["ذكري"],"seed":77}},
          "worship":{"log":{"detail":{"$yesterday":{"FAJR":"JAMAAH","DHUHR":"MISSED"}},"sunnah":{"$yesterday":["WITR"]},"qada":4,"excused":["${today.minusDays(9)}"],"rawatib":{"$yesterday":["FAJR_BEFORE"]}},
            "records":{"$today":[{"id":"q:1","action":"quran.range","count":1,"window":"ANY_TIME","from":50}]},"sequence":9,"qadaFrom":{"$yesterday:DHUHR":true},
            "adhkar":{"morning":{"date":"$today","remaining":[${Adhkar.morning.map {0}.joinToString(",")}],"session":0}},"adhkarDone":{"morning":["$today","$yesterday"]},
            "tasbeeh":{"phrase":1,"target":100,"count":8,"total":508,"rounds":5,"step":0,"sequence":false,"days":{"$today":58}},
            "quran":{"page":50,"goal":4,"khatmas":2,"viewed":61,"days":{"$today":3},"planEnd":"${today.plusDays(29)}","bookmarks":[{"page":12,"date":757382400},{"page":40,"date":788918400}],"highlights":{"5":2},"verses":[7,255],
              "memo":{"604":{"step":2,"due":"$today","last":"$yesterday"}},"khatmaLog":[{"date":"$yesterday","days":30}],"notes":{"7":"خاطرة"},"pinned":[18,67],"recent":[2]},
            "afterDone":[],"fastQada":3,"qadaPerDay":2,"qadaDays":{},"fasts":["$yesterday"],"manasik":{"hajj":false,"kind":"qiran","late":false,"done":["day8.hajjIhram","x"],"counts":{"arrival.tawaf":4}},
            "families":[{"id":"f1a2b3c4d5e6","name":"العائلة","shares":[{"name":"أحمد","juz":[${(1..15).joinToString(",")}]},{"name":"سارة","juz":[${(16..30).joinToString(",")}]}],"done":[1],"mine":0,"read":[]}]},
          "tahfiz":{"students":[{"id":"s1","name":"عمر","color":1,"direction":"FROM_NAS","newPerWeek":3,"pages":{"604":{"rung":2,"due":${parts(today)},"sessions":3,"lastScore":90}},"slips":{"6200":1},"sessions":[{"date":${parts(yesterday)},"page":604,"kind":"NEW","score":90,"ayat":15,"slips":1,"prompts":0,"seconds":60}],"promise":"","promiseAt":0,"started":${parts(yesterday)}}],
            "salt":"ملح","hash":"${java.security.MessageDigest.getInstance("SHA-256").digest("ملح1234".toByteArray()).joinToString("") {"%02x".format(it)}}"},
          "zakat":{"cash":1000,"basis":"SILVER","currency":"SAR"},"karat":18,"zakatPaid":[{"id":"z","date":757382400,"amount":25,"currency":"SAR"}],
          "quiz":{"name":"طارق","level":2,"count":20,"seconds":0,"topics":["quran","of9"],"seen":["q1"],"missed":[$question],"results":[{"id":"r1","date":1700000000.5,"level":1,"name":"طارق","answers":[{"question":$question,"chosen":1}],"seconds":9}],"daily":{"$today":true},"memory":{"q1":{"t":"quran","l":1,"s":1,"d":20000}}},
          "learn":{"done":{"l1":"$today"},"saved":["l2"],"kids":false}}""")
    }

    @Test fun aBackupFromTheIphoneBringsEverythingRecorded() {
        app.runtime.update(app.runtime.preferences.copy(autoSilent=false,announceAdhan=true))
        val text=iphone().toString()
        val seen=BackupPreview.of(app.runtime.readable(text)!!)!!;assertEquals("مكة المكرمة",seen.city);assertEquals(50,seen.page);assertEquals(1,seen.mosques);assertEquals(1,seen.logDays)
        assertTrue(app.runtime.importSettings(text))
        val p=app.runtime.preferences
        assertEquals("مكة المكرمة",p.city.name);assertEquals(Method.MWL,p.method);assertEquals(17.5,p.customFajr,0.0);assertEquals(mapOf(Prayer.FAJR to 2,Prayer.ISHA to -3),p.offsets)
        assertEquals(30,p.iqamaMinutes[Prayer.FAJR]);assertEquals(1230,p.iqamaClock[Prayer.ISHA]);assertEquals(45,p.silenceMinutes[Prayer.FAJR]);assertEquals(setOf(Prayer.FAJR,Prayer.ISHA),p.enabled)
        assertEquals(Accent.GOLD,p.accent);assertFalse(p.liveIqama);assertEquals("m1",p.activeMosque);assertEquals("ليلي",p.lockDesigns.single().name);assertEquals(LockRect.SOLO,p.lockDesigns.single().rect);assertEquals(listOf("ذكري"),p.dhikr.own)
        assertTrue("What only Android has stays",p.announceAdhan)
        val log=app.runtime.log();val y=today.minusDays(1)
        assertEquals(PrayerStatus.JAMAAH,log.status(y,Prayer.FAJR));assertTrue(log.prayed(y,Prayer.FAJR));assertFalse(log.prayed(y,Prayer.DHUHR));assertEquals(PrayerStatus.MISSED,log.status(y,Prayer.DHUHR));assertEquals(4,log.qada);assertTrue(log.isOwed(y,Prayer.DHUHR));assertTrue(log.excusedNow(today.minusDays(9)))
        assertEquals(50,QuranStore.read(app).page);assertEquals(2,QuranStore.read(app).khatmas);assertEquals(today.plusDays(29),QuranStore.planEnd(app));assertEquals(30,QuranStore.planDays(app));assertEquals(33,QuranStore.dwell(app));assertEquals(y to 30,QuranStore.khatmaLog(app).single())
        assertEquals(setOf(7,255),AyahMarks.bookmarks(app));assertEquals(mapOf(5 to 2),AyahMarks.colours(app));assertEquals(listOf(40,12),AyahMarks.pages(app));assertEquals("خاطرة",AyahMarks.notes(app)[7]);assertEquals(listOf(18,67),AyahMarks.pinned(app));assertEquals(2,AyahMarks.memo(app).getValue(604).step)
        assertEquals(setOf(today,y),AdhkarProgressStore.doneDays(app,"morning"));assertEquals(508,TasbeehStore.read(app).total);assertEquals(58,TasbeehStore.today(app,today));assertEquals(LockFont.DAMASCUS,AdhkarLook.read(app).font)
        assertEquals(1,WorshipStore.entries(app,today).size);assertEquals(3,FastStore.owed(app));assertTrue(FastStore.fasted(app,y));assertEquals("العائلة",FamilyStore.all(app).single().name)
        val child=TahfizStore.students(app).single();assertEquals(2,child.pages.getValue(604).rung);assertEquals(y,child.started);assertEquals(1,child.sessions.size);assertTrue(TahfizStore.checkCode(app,"1234"));assertFalse(TahfizStore.checkCode(app,"1235"))
        assertEquals(1000.0,ZakatStore.load(app).cash,0.0);assertEquals(18,ZakatStore.karat(app));assertEquals(757382400L+978307200L,ZakatStore.paid(app).single().at/1000)
        val quiz=QuizStore.load(app);assertEquals("طارق",quiz.name);assertEquals(1,quiz.results.size);assertTrue(today in quiz.daily);assertEquals(setOf("l1"),LearnStore.load(app).done.keys)
        assertEquals("مسجد الحي",app.runtime.mosqueList().single().name);ManasikStore.read(app).let {assertEquals(Manasik.Kind.QIRAN,it.kind);assertEquals(setOf("DAY8.HAJJ_IHRAM"),it.done);assertEquals(4,it.counts["ARRIVAL.TAWAF"])}
        // Its settings alone, nothing recorded: what is here stays.
        val bare=iphone().apply {listOf("quiz","learn","tahfiz","zakat","zakatPaid").forEach(::remove)}
        assertTrue(app.runtime.importSettings(bare.toString()));assertEquals(1,TahfizStore.students(app).size);assertEquals(1,QuizStore.load(app).results.size);assertEquals(1,ZakatStore.paid(app).size)
    }

    @Test fun anOlderCopyTakesNothingAwayThatItDoesNotKnow() {
        val old=JSONObject(app.runtime.exportSettings()).apply {
            listOf("lockDesigns","dhikr","accent","timerAdhanLead","alarmAdhan","wakeAlarm","quizReminderAt").forEach(::remove);put("schema",8)
            getJSONObject("data").apply {remove("release");getJSONObject("preferences").remove(ZakatStore.FILE);getJSONObject("files").apply {remove(QuizStore.FILE);remove(LearnStore.FILE)}}
        }.toString()
        app.runtime.update(app.runtime.preferences.copy(lockDesigns=listOf(LockDesign(name="لي")),dhikr=DhikrPlan(own=listOf("ذكري")),accent=Accent.ROSE,timerAdhanLead=9,wakeAlarm=true))
        ZakatStore.setPaid(app,listOf(ZakatStore.Paid(5,10.0,"SAR")));AdhkarLook.write(app,AdhkarLook(scale=1.4f,list=true));QuranStore.setDwell(app,44)
        QuizStore.save(app,QuizState(name="ليلى"))
        assertTrue(app.runtime.importSettings(old))
        val p=app.runtime.preferences;assertEquals("لي",p.lockDesigns.single().name);assertEquals(listOf("ذكري"),p.dhikr.own);assertEquals(Accent.ROSE,p.accent);assertEquals(9,p.timerAdhanLead);assertTrue(p.wakeAlarm)
        assertEquals(1,ZakatStore.paid(app).size);assertTrue(AdhkarLook.read(app).list);assertEquals(44,QuranStore.dwell(app));assertEquals("ليلى",QuizStore.load(app).name)
    }

    /** Everything that is read when Najwa opens, and what its widgets draw. */
    private fun readAll() {
        val p=app.runtime.preferences;DaySnapshot.invalidate()
        app.runtime.log().let {it.expected(today,30);it.qada};app.runtime.mosqueList()
        QuranStore.read(app);QuranStore.wird(app);QuranStore.finishDate(app);QuranStore.khatmaLog(app);QuranStore.lastViewed(app);QuranStore.dwell(app);QuranStore.recentMushafPages(app);QuranStore.takeKhatmaMoment(app)
        TasbeehStore.read(app).let {it.currentWords;it.currentTarget};TasbeehStore.week(app);TasbeehStore.tap(app);TasbeehStore.undo(app)
        for(c in DhikrCategory.entries) {val items=Adhkar.items(c);AdhkarProgressStore.remaining(app,c.key,items.size);AdhkarProgressStore.doneItems(app,c.key,items.size);AdhkarProgressStore.streak(app,c.key)};AdhkarLook.read(app)
        AyahMarks.bookmarks(app);AyahMarks.colours(app);AyahMarks.notes(app);AyahMarks.memoDue(app);AyahMarks.pages(app);AyahMarks.pinned(app);AyahMarks.recent(app)
        org.najwa.app.ui.ReadingPrefs.apply {resolve(app,true);tajweed(app);tajweedOff(app);keepAwake(app);byVerse(app)};org.najwa.app.ui.MushafViewPrefs.apply {view(app);spread(app);spacing(app);largeSize(app)}
        WorshipSettingsStore.read(app);WorshipStore.entries(app,today);WorshipStore.newId(app,"t:");QadaPlan.perDay(app);QadaPlan.doneToday(app);FastStore.days(app);FastStore.owed(app);ManasikStore.read(app).next;TravelHome.read(app);FamilyStore.all(app).forEach {it.left}
        TahfizStore.students(app).forEach {TahfizCircle.merge(it,it)};TahfizStore.checkCode(app,"1");TahfizStore.teacherMode(app);org.najwa.app.ui.TahfizPrefs.enabled(app)
        Zakat.of(ZakatStore.load(app));ZakatStore.paid(app);ZakatStore.karat(app);ZakatStore.ownPrice(app);QuizStore.load(app).let {it.sanitized()};LearnStore.load(app);WeeklySummary.build(app)
        DayWidget.render(app,p,java.time.Instant.now(),440).apply(app,android.widget.FrameLayout(app))
    }
    /** Each field in turn: below nothing, far too large, and of another kind. */
    private fun damaged(o: Any?,path: List<Any>,out: MutableList<Pair<List<Any>,Any>>) {
        when(o) {
            is JSONObject->{o.keys().asSequence().toList().forEach {damaged(o.get(it),path+it,out)};if(path.isNotEmpty())out+=path to "x"}
            is JSONArray->{if(o.length()>0)damaged(o.get(0),path+0,out);out+=path to 5}
            is Number->{out+=path to -7;out+=path to 9_000_000_000_000_000L;out+=path to "x"}
            is Boolean->out+=path to 3
            else->{out+=path to -1;out+=path to "\u0000,;|=\u202e".repeat(40);out+=path to JSONArray(listOf(1))}
        }
    }
    private fun put(root: JSONObject,path: List<Any>,v: Any) {
        var at: Any=root;path.dropLast(1).forEach {k->at=if(k is Int) (at as JSONArray).get(k) else (at as JSONObject).get(k as String)}
        path.last().let {k->if(k is Int)(at as JSONArray).put(k,v) else (at as JSONObject).put(k as String,v)}
    }
    private fun tryAll(source: String,part: Int,of: Int) {
        val spots=mutableListOf<Pair<List<Any>,Any>>().also {damaged(JSONObject(source),emptyList(),it)}.filterIndexed {i,_->i%of==part}
        assertTrue(spots.size>40);var taken=0
        for((path,v) in spots) {
            val bad=JSONObject(source).also {put(it,path,v)}.toString()
            try {if(app.runtime.importSettings(bad))taken++;readAll()} catch(e: Throwable) {throw AssertionError("$path = ${v.toString().take(20)}",e)}
        }
        // One wrong value costs itself, not the file.
        assertTrue("$taken of ${spots.size}",taken>spots.size*3/4)
    }
    private fun full(): String {assertTrue(app.runtime.importSettings(iphone().toString()));return app.runtime.exportSettings()}
    @Test fun aDamagedCopyNeverStopsNajwa1() = tryAll(full(),0,24)
    @Test fun aDamagedCopyNeverStopsNajwa2() = tryAll(full(),11,24)
    @Test fun aDamagedIphoneCopyNeverStopsNajwa1() = tryAll(iphone().toString(),0,9)
    @Test fun aDamagedIphoneCopyNeverStopsNajwa2() = tryAll(iphone().toString(),4,9)
}
