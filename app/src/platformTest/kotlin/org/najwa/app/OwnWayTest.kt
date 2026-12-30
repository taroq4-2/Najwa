package org.najwa.app

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.PreferencesCodec
import org.najwa.app.ui.SettingsPage
import org.najwa.app.ui.SourceBooks
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The person's own way through Najwa, and the page that says where its texts come from. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class OwnWayTest {
    @Test fun theNewChoicesAreKeptAndTheOldRemainAsTheyWere() {
        val p=Preferences(startTab=2,touch=TouchStrength.STRONG,pinnedSettings=listOf("WIDGETS","LOCK"))
        val q=PreferencesCodec.decode(PreferencesCodec.encode(p));assertEquals(Triple(2,TouchStrength.STRONG,listOf("WIDGETS","LOCK")),Triple(q.startTab,q.touch,q.pinnedSettings))
        // Settings kept before these were there: home first, the vibration as it was, the usual three at the top.
        val old=PreferencesCodec.encode(Preferences()).apply {listOf("startTab","touch","pinnedSettings").forEach(::remove)}
        val r=PreferencesCodec.decode(old);assertEquals(Triple(0,TouchStrength.MEDIUM,emptyList<String>()),Triple(r.startTab,r.touch,r.pinnedSettings))
        assertEquals(emptyList<SettingsPage>(),SettingsPage.pinned(r))
        assertEquals(listOf(SettingsPage.WIDGETS,SettingsPage.LOCK),SettingsPage.pinned(q))
    }
    @Test fun spoiltChoicesNeverStopNajwa() {
        val j=PreferencesCodec.encode(Preferences()).put("startTab",99).put("touch","EARTHQUAKE").put("pinnedSettings",org.json.JSONArray(listOf("NOPE",7,"","WIDGETS","WIDGETS","LOCK","HOME","DHIKR","x".repeat(900))))
        val p=PreferencesCodec.decode(j);assertTrue(p.startTab in 0..3);assertEquals(TouchStrength.MEDIUM,p.touch);assertTrue(p.pinnedSettings.size<=PINNED_SETTINGS)
        assertTrue(SettingsPage.pinned(Preferences(pinnedSettings=listOf("GONE"))).isEmpty())
    }
    @Test fun everyPageOfTheSettingsStandsInOneGroupOnly() {
        val all=SettingsPage.groups.flatMap {it.second};assertEquals(all.size,all.toSet().size)
        assertEquals(SettingsPage.entries.toSet(),all.toSet())
    }
    @Test fun aBookIsFoundByAnyOfItsNames() {
        fun found(q: String)=SourceBooks.all.count {SourceBooks.answers(it,q)}
        listOf("ابن القيم","ابن باز","ابن عثيمين","سنن الترمذي","تفسير ابن كثير","موطأ مالك","مسند أحمد","Bukhari","nawawi","صحيح","الأذكار").forEach {assertTrue(it,found(it)>0)}
        assertEquals(8,found("ابن القيم"));assertEquals(0,found("zzz"));assertEquals(0,found("كتاب لا وجود له"));assertTrue(SourceBooks.says("تفسير الجلالين جلال الدين السيوطي","السيوطي"))
    }
    /** What the app cites is on its page, and its page is the document's list. */
    @Test fun thePageAndTheDocumentNameTheSameBooks() {
        val doc=java.io.File("../docs/SOURCES.md").readText();val rows=Regex("""^\| (?:\[([^\]|]+)\]\([^)|]+\)|([^|]+)) \| ([^|]+) \|""",RegexOption.MULTILINE).findAll(doc).map {(it.groupValues[1]+it.groupValues[2]).trim() to it.groupValues[3].trim()}.toSet()
        SourceBooks.all.forEach {assertTrue(it.title,(it.title to it.author) in rows)}
        assertTrue("Books (${SourceBooks.all.size})" in doc);assertEquals(SourceBooks.all.size,SourceBooks.all.toSet().size)
    }
    @Test fun everyLicenceNamedOnThePageIsInTheApp() {
        val page=java.io.File("src/main/kotlin/org/najwa/app/ui/SourcesScreen.kt").readText();val named=Regex(""" to "([A-Za-z0-9_.-]+\.(txt|md))"""").findAll(page).map {it.groupValues[1]}.toSet();assertEquals(8,named.size)
        val here=java.io.File("src/main/assets/licenses").list()!!.toSet();assertEquals(here,named)
    }
}
