package org.najwa.core

import org.junit.Assert.*
import org.junit.Test

class NajwaLinkTest {
    @Test fun everyPageOfTheListOpensItsOwnPlace() {
        val expected=mapOf("home" to Screen.HOME,"mushaf" to Screen.QURAN,"tasbeeh" to Screen.TASBEEH,"log" to Screen.PRAYER_LOG,"qibla" to Screen.QIBLA,"timetable" to Screen.TIMETABLE,
            "hasanat" to Screen.HASANAT,"silence" to Screen.SILENCE,"settings" to Screen.SETTINGS,"rawatib" to Screen.RAWATIB,"zakat" to Screen.ZAKAT,"manasik" to Screen.MANASIK,
            "hifz" to Screen.TAHFIZ,"studio" to Screen.STUDIO,"boards" to Screen.BOARDS,"library" to Screen.LIBRARY,"quiz" to Screen.QUIZ,"learn" to Screen.LEARN,"dhikr" to Screen.DHIKR_PLAN)
        expected.forEach {(host,screen)->assertEquals(host,Door.Page(screen),NajwaLink.parse("najwa://$host"))}
        assertEquals(Door.Reading,NajwaLink.parse("najwa://reading"));assertEquals(Door.Memo,NajwaLink.parse("najwa://memo"));assertEquals(Door.Quiet,NajwaLink.parse("najwa://quiet"))
        assertEquals(Door.DailyQuestion,NajwaLink.parse("najwa://quiz/daily"));assertEquals(Door.Remembrance(null),NajwaLink.parse("najwa://adhkar"))
        DhikrCategory.entries.forEach {assertEquals(Door.Remembrance(it),NajwaLink.parse("najwa://adhkar/${it.key}"))}
    }
    @Test fun aPageOrASurahIsOnlyOneThatExists() {
        assertEquals(Door.MushafPage(1),NajwaLink.parse("najwa://page/1"));assertEquals(Door.MushafPage(604),NajwaLink.parse("najwa://page/604"));assertEquals(Door.Surah(114),NajwaLink.parse("najwa://surah/114"))
        listOf("page/0","page/605","page/-1","page/+7","page/٧","page/7.5","page/","page/99999999999","surah/0","surah/115","surah/x").forEach {assertNull(it,NajwaLink.parse("najwa://$it"))}
    }
    @Test fun whatNajwaDidNotWriteIsRefused() {
        listOf(null,"","   ","http://najwa.example","https://quran.com/1","najwa:","najwa://","najwa://unknown","najwa://adhkar/unknown","najwa://learn/../../x y","najwa://dhikr/<script>","najwa://quiz/other",
            "najwa://"+"a".repeat(200),"najwa://khatma#"+"a".repeat(NajwaLink.MOST)).forEach {assertNull(it?.take(40),NajwaLink.parse(it))}
    }
    @Test fun whatOthersSendIsOnlyHandedOverToBeShown() {
        assertTrue(NajwaLink.parse("najwa://mosque#abc") is Door.SharedMosque);assertTrue(NajwaLink.parse(" najwa://khatma#abc\n") is Door.SharedKhatma);assertTrue(NajwaLink.parse("NAJWA://design#abc") is Door.SharedDesign)
    }
    @Test fun theAdhkarFollowTheMoment() {
        assertEquals(DhikrCategory.MOSQUE,NajwaLink.remembranceNow(CountdownPhase.IQAMA,StepKind.SLEEP_ADHKAR,true))
        assertEquals(DhikrCategory.AFTER,NajwaLink.remembranceNow(null,StepKind.AFTER_PRAYER_ADHKAR,true))
        assertEquals(DhikrCategory.SLEEP,NajwaLink.remembranceNow(null,StepKind.SLEEP_ADHKAR,false))
        assertEquals(DhikrCategory.MORNING,NajwaLink.remembranceNow(null,StepKind.DONE,true));assertEquals(DhikrCategory.EVENING,NajwaLink.remembranceNow(null,StepKind.DONE,false))
    }
}
