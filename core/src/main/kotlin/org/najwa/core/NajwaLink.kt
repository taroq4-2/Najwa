package org.najwa.core

// The inner links, "najwa://…". A link may come from anywhere: a message, a page, another app. So nothing here changes anything:
// it only says which page is asked for, and refuses whatever Najwa could not have written itself.

/** What a link asks for. */
sealed interface Door {
    data class Page(val screen: Screen): Door
    /** A section of the bar, as it was left. */
    data class Section(val tab: Int): Door
    /** The mushaf at a page, or at the start of a surah. */
    data class MushafPage(val page: Int): Door
    data class Surah(val number: Int): Door
    /** On from the last page read; a reader already open stays as it is. */
    data object Reading: Door
    /** The pages by heart that are due. */
    data object Memo: Door
    /** Null: the adhkar that fit this moment. */
    data class Remembrance(val category: DhikrCategory?): Door
    data class OneDhikr(val key: String): Door
    data class Lesson(val id: String): Door
    data object DailyQuestion: Door
    /** Asks for silence now; always confirmed, unless Najwa's own tile or shortcut asked. */
    data object Quiet: Door
    data object ChooseCity: Door
    /** Records a prayer (null: the one whose time it is); confirmed first, unless Najwa's own shortcut asked. */
    data class Pray(val prayer: Prayer?): Door
    /** Says when a prayer is; null: the next one. */
    data class WhenIs(val prayer: Prayer?): Door
    /** A dhikr with its source, one that suits the hour. */
    data object SomeDhikr: Door
    /** From someone else: shown first, and kept only with a yes. */
    data class SharedMosque(val link: String): Door
    data class SharedKhatma(val link: String): Door
    data class SharedDesign(val link: String): Door
}

object NajwaLink {
    const val SCHEME = "najwa"
    /** Longer than any khatma of a large family. */
    const val MOST = 40_000
    private val pages = mapOf("home" to Screen.HOME,"mushaf" to Screen.QURAN,"tasbeeh" to Screen.TASBEEH,"log" to Screen.PRAYER_LOG,"qibla" to Screen.QIBLA,
        "timetable" to Screen.TIMETABLE,"hasanat" to Screen.HASANAT,"silence" to Screen.SILENCE,"settings" to Screen.SETTINGS,"rawatib" to Screen.RAWATIB,"zakat" to Screen.ZAKAT,
        "manasik" to Screen.MANASIK,"hifz" to Screen.TAHFIZ,"studio" to Screen.STUDIO,"boards" to Screen.BOARDS,"library" to Screen.LIBRARY,"quiz" to Screen.QUIZ,"learn" to Screen.LEARN)

    /** The page behind [text], or null where there is none. */
    fun parse(text: String?): Door? {
        val link = text?.trim() ?: return null
        if(link.length > MOST || !link.startsWith("$SCHEME://",true)) return null
        val rest = link.substring(SCHEME.length+3)
        when {
            rest.startsWith("mosque#") -> return Door.SharedMosque(link)
            rest.startsWith("khatma#") -> return Door.SharedKhatma(link)
            rest.startsWith("design#") -> return Door.SharedDesign(link)
        }
        val path = rest.substringBefore('#').substringBefore('?')
        if(path.length > 80) return null
        val parts = path.split('/').filter {it.isNotEmpty()}
        val detail = parts.getOrNull(1)
        // Only plain digits: "+7", "٧" or "007.5" are not page numbers of ours.
        val number = detail?.takeIf {d->d.length in 1..3 && d.all {it in '0'..'9'}}?.toInt()
        return when(val host = parts.firstOrNull() ?: return null) {
            "page" -> number?.takeIf {it in 1..604}?.let(Door::MushafPage)
            "surah" -> number?.takeIf {it in 1..114}?.let(Door::Surah)
            "reading" -> Door.Reading
            "memo" -> Door.Memo
            "adhkar" -> if(detail == null) Door.Remembrance(null) else DhikrCategory.of(detail)?.let(Door::Remembrance)
            "dhikr" -> if(detail == null) Door.Page(Screen.DHIKR_PLAN) else detail.takeIf {plain(it)}?.let(Door::OneDhikr)
            "learn" -> if(detail == null) Door.Page(Screen.LEARN) else detail.takeIf {plain(it)}?.let(Door::Lesson)
            "quiz" -> when(detail) {null -> Door.Page(Screen.QUIZ); "daily" -> Door.DailyQuestion; else -> null}
            "daily" -> Door.DailyQuestion
            "quiet" -> Door.Quiet
            "pray" -> if(detail == null) Door.Pray(null) else prayer(detail)?.takeIf {it != Prayer.SUNRISE}?.let(Door::Pray)
            "when" -> if(detail == null) Door.WhenIs(null) else prayer(detail)?.let(Door::WhenIs)
            "remind" -> Door.SomeDhikr
            else -> pages[host]?.let(Door::Page)
        }
    }
    private fun prayer(name: String) = Prayer.entries.firstOrNull {it.name.equals(name,true)}
    /** The page of one dhikr. Its key is made from the words and cannot be read back, so the person's own never stand in a link. */
    fun dhikr(key: String) = "$SCHEME://dhikr/$key"
    private fun plain(s: String) = s.length <= 60 && s.first().isLetterOrDigit() && ".." !in s && s.all {it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' || it == '_' || it == '.'}

    /** The adhkar that fit the moment: the mosque's while the iqama is awaited, those after the prayer, before sleep, else of the morning or evening. */
    fun remembranceNow(phase: CountdownPhase?, next: StepKind, morning: Boolean): DhikrCategory = when {
        phase == CountdownPhase.IQAMA -> DhikrCategory.MOSQUE
        next == StepKind.AFTER_PRAYER_ADHKAR -> DhikrCategory.AFTER
        next == StepKind.SLEEP_ADHKAR -> DhikrCategory.SLEEP
        morning -> DhikrCategory.MORNING
        else -> DhikrCategory.EVENING
    }
}
