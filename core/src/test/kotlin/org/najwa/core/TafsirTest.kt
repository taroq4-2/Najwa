package org.najwa.core

import org.junit.Assert.*
import org.junit.Test

class TafsirTest {
    @Test fun fileLinesBecomeAyahKeys() {
        val m=Tafsir.parseFile(sequenceOf("# credit","1|1|نص أول","2|255|«الله» لا إله غيره","bad line","115|1|x",""))
        assertEquals(2,m.size); assertEquals("نص أول",m[Tafsir.key(1,1)]); assertEquals("«الله» لا إله غيره",m[2255])
    }
    @Test fun eachQuotedPhraseGetsItsMeaning() {
        val g=Tafsir.glosses("«الحمد لله» جملة خبرية قصد بها الثناء، «رب العالمين» أي مالك جميع الخلق.")
        assertEquals(listOf("الحمد لله","رب العالمين"),g.map {it.phrase})
        assertEquals("جملة خبرية قصد بها الثناء",g[0].meaning)
        assertEquals("أي مالك جميع الخلق.",g[1].meaning)
    }
    @Test fun anOpeningRemarkComesFirstWithoutAPhrase() {
        val g=Tafsir.glosses("نزلت في قوم: «قل» يا محمد لهم")
        assertEquals("",g[0].phrase); assertEquals("نزلت في قوم",g[0].meaning); assertEquals("قل",g[1].phrase)
    }
    @Test fun phrasesBackToBackShareTheMeaning() {
        val g=Tafsir.glosses("«الرحمن» «الرحيم» أي ذي الرحمة.")
        assertEquals(2,g.size); assertEquals(g[0].meaning,g[1].meaning); assertEquals("أي ذي الرحمة.",g[1].meaning)
    }
    @Test fun textWithoutQuotesIsOneStepAndBrokenQuotesStop() {
        assertEquals(listOf(Gloss("","الله أعلم بمراده بذلك.")),Tafsir.glosses("الله أعلم بمراده بذلك."))
        assertEquals(1,Tafsir.glosses("«كذا» معنى «ناقص").size)
        assertTrue(Tafsir.glosses("").isEmpty())
    }
    @Test fun quotedRangesCoverTheMarks() {
        val t="«أ» ب «ج»"
        assertEquals(listOf(0..2,6..8),Tafsir.quotedRanges(t))
    }

    @Test fun aVerseBroughtAsEvidenceStaysInTheStepItSupports() {
        val text="«مالك يوم الدين» أي الجزاء وهو يوم القيامة، وخص بالذكر لأنه لا ملك ظاهرًا فيه لأحد إلا الله تعالى بدليل «لمن الملك اليوم؟ لله» ومن قرأ مالك فمعناه الأمر كله في يوم القيامة أو هو موصوف بذلك دائمًا «كغافر الذنب» فصح وقوعه صفة لمعرفة."
        val g=Tafsir.glosses(text,"مَٰلِكِ يَوۡمِ ٱلدِّينِ")
        assertEquals(1,g.size)
        // Shown in the ayah's own writing.
        assertEquals("مَٰلِكِ يَوۡمِ ٱلدِّينِ",g[0].phrase)
        assertTrue(g[0].meaning.contains("بدليل «لمن الملك اليوم؟ لله» ومن قرأ"))
        assertTrue(g[0].meaning.endsWith("«كغافر الذنب» فصح وقوعه صفة لمعرفة."))
        // Without the ayah to compare, every quotation is a step of its own.
        assertEquals(3,Tafsir.glosses(text).size)
    }

    // The cases of the iPhone's own review tests.
    @Test fun wordsOfAnotherAyahAreNotShownAsThisOnes() {
        val g=Tafsir.glosses("«الحمد لله» جملة خبرية «قل هو» كقوله «رب العالمين» مالك","ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ")
        assertEquals(listOf("ٱلۡحَمۡدُ لِلَّهِ","رَبِّ ٱلۡعَٰلَمِينَ"),g.map {it.phrase})
        assertTrue(g[0].meaning.contains("«قل هو» كقوله"))
    }
    @Test fun eachPhraseLightsItsOwnPlace() {
        // The second "قال" is the one explained, not the first; and a word like another is not mistaken for it.
        val ayah="وَإِذۡ قَالَ رَبُّكَ لِلۡمَلَٰٓئِكَةِ قَالَ إِنِّيٓ أَعۡلَمُ"
        val g=Tafsir.glosses("«وإذ» واذكر «ربك للملائكة» خطاب «قال» الله «إني أعلم» علم",ayah)
        assertEquals(4,g.size)
        assertTrue(ayah.substring(0,g[2].place!!.first).contains("لِلۡمَلَٰٓئِكَةِ"))
        assertFalse(g[1].other)
        // Another reading keeps the commentator's own word.
        val r=Tafsir.glosses("«الكافر» المراد به الجنس","وَسَيَعۡلَمُ ٱلۡكُفَّٰرُ لِمَنۡ")
        assertEquals("الكافر",r.first().phrase);assertTrue(r.first().other)
        // Waw read as alif, and the small yeh.
        assertNotNull(Tafsir.find("وَأَقِيمُواْ ٱلصَّلَوٰةَ وَءَاتُواْ ٱلزَّكَوٰةَ","وأقيموا الصلاة وآتوا الزكاة"))
        assertNotNull(Tafsir.find("مِلَّةِ إِبۡرَٰهِـۧمَ حَنِيفٗا","ملة إبراهيم"))
    }
}
