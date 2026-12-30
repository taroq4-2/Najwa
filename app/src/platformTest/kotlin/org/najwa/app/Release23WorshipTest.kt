package org.najwa.app

import android.content.Context
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.app.ui.ReadingPrefs
import org.najwa.app.ui.parseAmount
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File
import java.time.LocalDate

/** Najwa 1.13: what is kept of the reading, the prayer log, zakat, the mosques, the rites and the family hifz circle. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class Release23WorshipTest {
    private lateinit var app: NajwaApplication
    /** The real day: a plan is weighed against it. */
    private val day: LocalDate by lazy {WorshipDay.today(app)}
    @Before fun prepare() {
        app=RuntimeEnvironment.getApplication() as NajwaApplication
        listOf("quran","worship","plan","reading","adhkar","mushaf",ZakatStore.FILE).forEach {app.getSharedPreferences(it,Context.MODE_PRIVATE).edit().clear().commit()}
    }
    private fun read(vararg pages: Int) {pages.forEach {QuranStore.readPage(app,it,day)}}

    /** The portion of a plan is reckoned from where the day began: reading it does not shrink it, and pages read apart do not grow it. */
    @Test fun thePlanCountsFromTheDaysBeginning() {
        QuranStore.moveTo(app,304,day);QuranStore.setPlan(app,30,day)
        assertEquals(10,QuranStore.read(app).goal.let {QuranStore.wird(app,day).goal})
        read(305,306,307)
        assertEquals(3,QuranStore.wird(app,day).read)
        val home=FamilyKhatma(FamilyKhatma.newId(),"العائلة",FamilyKhatma.split(listOf("أ","ب")),mine=0);FamilyStore.put(app,home)
        QuranStore.readShared(app,20,home.id,day)
        assertEquals(setOf(305,306,307),QuranStore.ownPages(app,day));assertTrue(20 in QuranStore.readToday(app,day))
        assertEquals(307,QuranStore.read(app).page)
    }
    @Test fun aPageTakenBackLeavesThePlanAsItWas() {
        QuranStore.moveTo(app,100,day);read(101,102)
        QuranStore.setPlan(app,60,day)
        assertEquals(101,QuranStore.undoPage(app,102,day)?.page);assertEquals(60,QuranStore.planDays(app))
        assertEquals(setOf(101),QuranStore.ownPages(app,day))
        // The shared page and the person's own are taken back each from its own reader.
        val home=FamilyKhatma(FamilyKhatma.newId(),"العائلة",FamilyKhatma.split(listOf("أ","ب")),mine=0);FamilyStore.put(app,home)
        QuranStore.readShared(app,101,home.id,day);QuranStore.undoPage(app,101,day)
        assertEquals(100,QuranStore.read(app).page);assertTrue(QuranStore.ownPages(app,day).isEmpty());assertEquals(setOf(101),QuranStore.readToday(app,day))
    }
    /** A khatma finished by mistake is taken back whole: its count, its day and its plan. */
    @Test fun aFinishedKhatmaIsTakenBackWhole() {
        QuranStore.moveTo(app,603,day);QuranStore.setPlan(app,3,day)
        read(604)
        assertEquals(1,QuranStore.read(app).khatmas);assertEquals(1,QuranStore.khatmaLog(app).size)
        QuranStore.undoPage(app,604,day)
        assertEquals(0,QuranStore.read(app).khatmas);assertEquals(603,QuranStore.read(app).page);assertTrue(QuranStore.khatmaLog(app).isEmpty());assertEquals(3,QuranStore.planDays(app))
    }
    @Test fun readingChoicesAreKeptWithinBounds() {
        QuranStore.setDwell(app,1);assertEquals(3,QuranStore.dwell(app));QuranStore.setDwell(app,999);assertEquals(300,QuranStore.dwell(app))
        ReadingPrefs.setTajweedOff(app,setOf(Tajweed.Rule.entries.first()));assertEquals(setOf(Tajweed.Rule.entries.first()),ReadingPrefs.tajweedOff(app))
        QuranStore.moveTo(app,21,day);assertEquals(20,QuranStore.wholeJuz(app))
        QuranStore.moveTo(app,30,day);assertEquals(20,QuranStore.wholeJuz(app))
    }
    @Test fun aReviewIsTakenBack() {
        val before=mapOf(5 to AyahMarks.memo(app)[5]);AyahMarks.reviewed(app,5,true,day)
        assertTrue(5 in AyahMarks.memo(app));AyahMarks.restoreMemo(app,before);assertFalse(5 in AyahMarks.memo(app))
        val m=AyahMarks.reviewed(app,7,true,day);AyahMarks.reviewed(app,7,false,day);AyahMarks.restoreMemo(app,mapOf(7 to m));assertEquals(m,AyahMarks.memo(app)[7])
    }
    /** A prayer made up counts for today; taking it back, or correcting the number owed, tells the truth. */
    @Test fun whatIsOwedIsCorrectedWithoutPretending() {
        QadaPlan.setPerDay(app,3);QadaPlan.onTotalChanged(app,10,9,day);assertEquals(1,QadaPlan.doneToday(app,day))
        assertTrue(QadaPlan.undo(app,day));assertEquals(0,QadaPlan.doneToday(app,day));assertFalse(QadaPlan.undo(app,day))
        app.runtime.correctQada(40);assertEquals(40,app.runtime.prayerLog.read().qada);assertEquals(0,QadaPlan.doneToday(app))
        app.runtime.correctQada(-5);assertEquals(0,app.runtime.prayerLog.read().qada)
        FastStore.setOwed(app,6);assertEquals(6,FastStore.owed(app));FastStore.setOwed(app,-1);assertEquals(0,FastStore.owed(app))
    }
    /** Amounts as they are typed in seven languages. */
    @Test fun amountsAreReadAsTheyAreTyped() {
        mapOf("1,250.50" to 1250.5,"١٬٢٥٠٫٥" to 1250.5,"1.250,50" to 1250.5,"12,5" to 12.5,"1,000" to 1000.0,"1,000,000" to 1e6,"0,125" to .125,"" to 0.0,"ريال" to 0.0,"5000" to 5000.0,"۱۲۵" to 125.0)
            .forEach {(text,v)->assertEquals(text,v,parseAmount(text),1e-9)}
        assertEquals(1000.0,parseAmount("1.000",true),1e-9);assertEquals(1.0,parseAmount("1.000"),1e-9)
    }
    @Test fun whatWasPaidIsKeptAndGoesIntoTheBackup() {
        ZakatStore.setPaid(app,(1..250).map {ZakatStore.Paid(it*1000L,it.toDouble(),"SAR")});ZakatStore.setKarat(app,18)
        assertEquals(200,ZakatStore.paid(app).size);assertEquals(250.0,ZakatStore.paid(app).last().amount,0.0)
        val copy=WorshipBackup.export(app)
        app.getSharedPreferences(ZakatStore.FILE,Context.MODE_PRIVATE).edit().clear().commit()
        assertTrue(WorshipBackup.restore(app,copy));assertEquals(200,ZakatStore.paid(app).size);assertEquals(18,ZakatStore.karat(app))
        ZakatStore.setKarat(app,3);assertEquals(21,ZakatStore.karat(app))
    }
    @Test fun theMosquesKeepTheirOrderAndTheirLimit() {
        fun mosque(i: Int,name: String="مسجد $i")=Mosque("m$i",name,dailyPrayers.associateWith {20})
        val store=MosqueStore(app);store.all().forEach {store.delete(it.id)}
        repeat(55) {store.upsert(mosque(it))}
        assertEquals(50,store.all().size);store.upsert(mosque(3,"الحي"));assertEquals("الحي",store.all()[3].name);assertEquals(50,store.all().size)
        store.all().forEach {store.delete(it.id)}
    }
    @Test fun theSaiLeftForLaterIsRemembered() {
        ManasikStore.write(app,ManasikState(hajj=true,kind=Manasik.Kind.QIRAN,saiLater=true))
        assertTrue(ManasikStore.read(app).saiLater)
    }
    /** A code of the parent typed in Arabic digits before 1.13 opens with the same digits in any writing. */
    @Test fun theParentsCodeOpensInAnyDigits() {
        TahfizStore.setCode(app,"٢٤٦٨");assertTrue(TahfizStore.checkCode(app,"2468"));assertFalse(TahfizStore.checkCode(app,"2469"))
        TahfizStore.setCode(app,"1357");assertTrue(TahfizStore.checkCode(app,"1357"));TahfizStore.setCode(app,null);assertTrue(TahfizStore.checkCode(app,""))
    }
    @Test fun theHifzCertificateIsAPicture() {
        val f=HifzCertificate.file(app,"شهادة إتمام\n\nبحمد الله أتمّ عبد الله حفظ سورة الملك");assertTrue(f.length()>0)
    }
    /** What a new install begins with is not given to whoever already has Najwa. */
    @Test fun onlyANewInstallGetsTheNewDefaults() {
        fun reading()=app.getSharedPreferences("reading",Context.MODE_PRIVATE).let {it.getBoolean("follow",false) to it.getBoolean("keepAwake",false)}
        File(app.filesDir,"prayer_log.json").writeText("{}");File(app.filesDir,"preferences.json").delete()
        PreferencesStore(app).begin();assertEquals(false to false,reading());assertFalse(AdhkarLook.read(app).awake)
        app.filesDir.listFiles().orEmpty().filter {it.isFile}.forEach {it.delete()};File(app.dataDir,"shared_prefs").listFiles().orEmpty().forEach {it.delete()}
        PreferencesStore(app).begin();assertEquals(true to true,reading());assertTrue(AdhkarLook.read(app).awake)
    }
    /** A number written out in its own digits may stand where a text expects a number. */
    @Test fun aWrittenNumberFillsANumbersPlace() {
        assertEquals(app.say(R.string.color_n_23,3),app.say(R.string.color_n_23,"3"))
    }
}
