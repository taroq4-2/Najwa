package org.najwa.core

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/** What this computer accepts and Android 8 does not. */
class OldPhonesTest {
    /** A script named as Java names it closes the app on Android 8, where it is first used. */
    @Test fun noPatternNamesAScriptAsOnlyJavaDoes() {
        val found=listOf(File("src/main"),File("../app/src/main/kotlin")).flatMap {d->d.walkTopDown().filter {it.extension=="kt"}.filter {"p{Is" in it.readText()}.toList()}
        assertEquals(emptyList<File>(),found)
    }
    @Test fun namesAreStillComparedWithoutTheirMarks() {
        assertEquals("مكه المكرمه",citySearchKey("مَكَّةُ المُكَرَّمة"));assertEquals("istanbul",citySearchKey("İstanbul"));assertEquals("sao paulo",citySearchKey("São Paulo"));assertEquals("انقره",citySearchKey("أنقرة"));assertEquals("at ta’if",citySearchKey("Aţ Ţā’if"))
    }
}
