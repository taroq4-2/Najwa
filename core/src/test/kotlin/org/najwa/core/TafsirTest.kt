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
        val g=Tafsir.glosses(text) {it.contains("مالك")}
        assertEquals(1,g.size)
        assertEquals("مالك يوم الدين",g[0].phrase)
        assertTrue(g[0].meaning.contains("بدليل «لمن الملك اليوم؟ لله» ومن قرأ"))
        assertTrue(g[0].meaning.endsWith("«كغافر الذنب» فصح وقوعه صفة لمعرفة."))
        // Without the ayah to compare, only the evidence is kept inside.
        assertEquals(2,Tafsir.glosses(text).size)
    }
}
