package org.najwa.core

import java.text.Normalizer
import java.time.LocalDate

// The ways between one dhikr, the adhkar pages it is said in, the tasbeeh, and the changing adhkar.

/** A dhikr's place in an adhkar page. */
data class DhikrPlace(val category: DhikrCategory, val index: Int)

/** The one counter a dhikr is counted on, so that what is said once is recorded once. */
sealed interface DhikrCounter {
    data class Page(val place: DhikrPlace): DhikrCounter
    data class Tasbeeh(val words: String): DhikrCounter
}
/** How a dhikr comes in the changing adhkar: not at all; among the others in its turn; every day, chosen by hand; in the morning or evening it belongs to. */
sealed interface DhikrShown {
    data object No: DhikrShown
    data object Turn: DhikrShown
    data object Daily: DhikrShown
    data class Moment(val categories: List<DhikrCategory>): DhikrShown
    val on: Boolean get() = this != No
}

/** Letters as they are read: marks over and under them are not counted. */
fun readLength(text: String): Int = text.count {
    when(Character.getType(it).toByte()) {
        Character.NON_SPACING_MARK, Character.ENCLOSING_MARK, Character.FORMAT -> false
        else -> !Character.isLowSurrogate(it)
    }
}

/** The same words, whatever commas and spaces stand between them: the lists write one dhikr with a comma more or less. */
internal fun plainDhikr(text: String): String =
    Normalizer.normalize(text,Normalizer.Form.NFC).split(Regex("[\\s،,]+")).filter {it.isNotEmpty()}.joinToString(" ")
private fun hashDhikr(text: String): String =
    plainDhikr(text).toByteArray(Charsets.UTF_8).fold(0xCBF29CE484222325uL) {h,b->(h xor b.toUByte().toULong())*0x100000001B3uL}.toString(36)
/** A short name for links, the same on every run. The words themselves, perhaps the person's own, never stand in an address. */
fun dhikrKey(text: String): String = AdhkarBook.keys[text] ?: hashDhikr(text)
val Dhikr.key: String get() = dhikrKey(text)
fun Dhikr.isSame(other: String) = text == other || key == dhikrKey(other)

/** What to do rather than words to say: shown in the reader's own language. The name of its translation. */
val Dhikr.guide: String? get() = when {
    text.startsWith("يقول مثل ما يقول المؤذن") -> "guide_answer_adhan"
    text.startsWith("ثم يدعو لنفسه بما شاء") -> "guide_ask_after_adhan"
    else -> null
}

private val OCCASIONS = listOf(
    "بعد الأذان" to "occasion_after_adhan",
    "الذهاب إلى المسجد" to "occasion_to_mosque",
    "عند دخول المسجد" to "occasion_enter_mosque",
    "عند الخروج من المسجد" to "occasion_leave_mosque",
    "على موضع الألم" to "occasion_hand_pain",
    "عند المريض" to "occasion_at_sick",
    "يجمع كفّيه وينفث" to "occasion_sleep_three",
    "لمن استيقظ من الليل" to "occasion_woke_night")
/** The line that says when a dhikr is said, by the words of its source: read in the person's own language. */
val Dhikr.occasionKey: String? get() = OCCASIONS.firstOrNull {it.first in source}?.second
private val BOOKS = listOf("البخاري","مسلم","داود","الترمذي","النسائي","ماجه","أحمد","حبان","الحاكم","حصن المسلم")
/** When or how it is said, without the books it comes from: shown even to those who hide the sources. */
val Dhikr.occasion: String? get() = source.split(" · ").filter {part->BOOKS.none {it in part} && part.none(Char::isDigit) && part != "صحيح"}.joinToString(" · ").ifEmpty {null}

/** Every dhikr Najwa holds, once, by its key. */
object AdhkarBook {
    /** Worked out once: a widget asks for them hundreds of times. */
    internal val keys: Map<String,String> by lazy {
        (Adhkar.quranDuas+Adhkar.sunnahDuas+Adhkar.shortDhikr+DhikrCategory.entries.flatMap(Adhkar::items)).associate {it.text to hashDhikr(it.text)}
    }
    private class Known(var dhikr: Dhikr, var placed: Dhikr, val listed: Boolean) {
        /** As the duas and the short adhkar write it, else as its first page does; and as it stands in the changing adhkar. */
        val texts = mutableSetOf<String>()
        val places = mutableListOf<DhikrPlace>()
        /** Said only in the morning or the evening: never shown at another time of day. */
        val timed get() = !listed && places.isNotEmpty() && places.all {it.category==DhikrCategory.MORNING || it.category==DhikrCategory.EVENING}
    }
    private val book: Map<String,Known> by lazy {
        val out = linkedMapOf<String,Known>()
        fun add(d: Dhikr, at: DhikrPlace?) {
            // What to do rather than words to say is no dhikr to repeat.
            if(d.guide != null) return
            val k = out.getOrPut(d.key) {Known(d,d,at == null)}
            if(at != null) {
                // Away from its page, whose name no longer stands over it, the source says when it is said.
                if(!k.listed && (k.timed || k.places.isEmpty())) k.placed = away(d,at.category)
                k.places += at
            }
            k.texts += d.text
        }
        (Adhkar.quranDuas+Adhkar.sunnahDuas+Adhkar.shortDhikr).forEach {add(it,null)}
        DhikrCategory.entries.forEach {c->Adhkar.items(c).forEachIndexed {i,d->add(d,DhikrPlace(c,i))}}
        out
    }
    private fun away(d: Dhikr, c: DhikrCategory): Dhikr = when(c) {
        DhikrCategory.AFTER -> if("صلاة" in d.source) null else "بعد الصلاة"
        DhikrCategory.SLEEP -> "عند النوم"
        DhikrCategory.WAKING -> "عند الاستيقاظ"
        DhikrCategory.RUQYAH -> "الرقية"
        else -> null
    }?.let {d.copy(source = "$it · ${d.source}")} ?: d

    /** As Najwa writes it, with its source; null for words of the person's own. */
    fun entry(text: String): Dhikr? = byKey(dhikrKey(text))
    fun byKey(key: String): Dhikr? = book[key]?.dhikr
    fun placed(text: String): Dhikr? = book[dhikrKey(text)]?.placed
    fun isTimed(text: String): Boolean = book[dhikrKey(text)]?.timed ?: false
    /** The pages it is said in, in the order of the pages. */
    fun places(text: String): List<DhikrPlace> = book[dhikrKey(text)]?.places.orEmpty()
    /** Each way Najwa's lists write these words. */
    fun spellings(text: String): Set<String> = book[dhikrKey(text)]?.texts.orEmpty()+text
    /** The words as the tasbeeh counts them: its own phrases and the short adhkar. A dua is said, not counted by the hundred. */
    fun tasbeehWords(text: String): String? = Adhkar.tasbeeh.firstOrNull {dhikrKey(it)==dhikrKey(text)}
        // The long salawat belongs to its page; the tasbeeh has a short one that its ring and widget hold whole.
        ?: Adhkar.shortDhikr.firstOrNull {it.isSame(text) && readLength(it.text) < 80}?.text

    /** Every dhikr by its very words. */
    val known: Map<String,Dhikr> by lazy {
        val out = linkedMapOf<String,Dhikr>()
        (Adhkar.quranDuas+Adhkar.sunnahDuas+Adhkar.shortDhikr+DhikrCategory.entries.flatMap(Adhkar::items)).filter {it.guide==null}.forEach {out.putIfAbsent(it.text,it)}
        out
    }
    /** The hour that the words themselves belong to («أصبحنا» is not said at night); null for what is said at any time. */
    fun hour(text: String): DhikrCategory? = hours[text]
    private val hours: Map<String,DhikrCategory> by lazy {
        val free = (Adhkar.quranDuas+Adhkar.sunnahDuas+Adhkar.shortDhikr+Adhkar.afterPrayer+Adhkar.mosque+Adhkar.adhan+Adhkar.ruqyah).map {it.text}.toSet()
        val out = mutableMapOf<String,DhikrCategory>(); val twice = mutableSetOf<String>()
        listOf(DhikrCategory.MORNING to Adhkar.morning+Adhkar.waking,DhikrCategory.EVENING to Adhkar.evening,DhikrCategory.SLEEP to Adhkar.sleep).forEach {(c,list)->
            list.filter {it.text !in free}.forEach {d->if(d.text in out) twice += d.text else out[d.text] = c}
        }
        out.filterKeys {it !in twice}
    }
}

// ───────────────────────────── What the plan shows, and why ─────────────────────────────

/** Those chosen one by one from the adhkar pages, with their sources, for any time of day. */
val DhikrPlan.picks: List<Dhikr> get() = picked.filter {it !in hidden && !AdhkarBook.isTimed(it)}.mapNotNull(AdhkarBook::placed)
/** The adhkar of the morning or evening that come between the day's. */
internal fun DhikrPlan.timed(c: DhikrCategory): List<Dhikr> {
    // Those before sleep only when they were asked for; a hundred of one dhikr only where it can be counted.
    val whole = moment && (c != DhikrCategory.SLEEP || momentAlone)
    val most = if(tap == DhikrTap.COUNT) 100 else 32
    if(!whole && picked.isEmpty()) return emptyList()
    return Adhkar.items(c).filter {d->
        d.guide == null && d.text !in hidden && (whole && readLength(d.text) < 260 && d.count <= most || picked.any {d.isSame(it)} && AdhkarBook.isTimed(d.text))
    }
}
/** How these words come now, by the very lists the widget reads. */
fun DhikrPlan.shows(text: String): DhikrShown {
    if(picks.any {it.isSame(text)}) return DhikrShown.Daily
    if(DhikrDeck.listed(this).any {it.isSame(text)}) return DhikrShown.Turn
    val at = listOf(DhikrCategory.MORNING,DhikrCategory.EVENING).filter {c->timed(c).any {it.isSame(text)}}
    return if(at.isEmpty()) DhikrShown.No else DhikrShown.Moment(at)
}
/** Only words Najwa holds, once each. */
private fun cleanPicked(list: List<String>) = list.filter {AdhkarBook.entry(it) != null}.distinctBy(::dhikrKey)
/** Lets these words come: shown again when they were left out, and chosen by hand when no list brings them. */
fun DhikrPlan.puttingIn(text: String): DhikrPlan {
    val p = copy(hidden = hidden-AdhkarBook.spellings(text))
    if(p.shows(text).on) return p
    return AdhkarBook.entry(text)?.let {p.copy(picked = cleanPicked(p.picked+it.text))} ?: p
}
fun DhikrPlan.takingOut(text: String): DhikrPlan {
    val p = copy(picked = picked.filter {dhikrKey(it) != dhikrKey(text)})
    // One the lists bring is left out of them, in each way they write it.
    return if(p.shows(text).on) p.copy(hidden = p.hidden+AdhkarBook.spellings(text)) else p
}
/** The words behind a link: the person's own, or Najwa's as the page of this hour writes them. */
fun DhikrPlan.linked(key: String, now: List<DhikrCategory> = emptyList()): Dhikr? =
    now.firstNotNullOfOrNull {c->Adhkar.items(c).firstOrNull {it.key == key && it.guide == null}}
        ?: AdhkarBook.byKey(key) ?: own.firstOrNull {dhikrKey(it) == key}?.let {Dhikr(it,1,"")}
/** The loved ones with their sources; the person's own words have none. */
val DhikrPlan.lovedAdhkar: List<Dhikr> get() = loved.mapNotNull {t->AdhkarBook.placed(t) ?: if(t in own) Dhikr(t,1,"") else null}
fun DhikrPlan.loves(d: Dhikr) = loved.any {d.isSame(it)}
/** Keeps it, or lets it go. What is loved is shown again if it had been left out. */
fun DhikrPlan.loving(text: String, on: Boolean): DhikrPlan {
    val rest = loved.filter {dhikrKey(it) != dhikrKey(text)}
    if(on) return copy(loved = (listOf(text)+rest).take(DhikrPlan.MAX_LOVED), hidden = hidden-text)
    // A plan of loved ones alone goes back to the short adhkar when the last of them is let go.
    return copy(loved = rest, sources = if(rest.isEmpty() && DhikrSource.LOVED in sources) (sources-DhikrSource.LOVED).ifEmpty {setOf(DhikrSource.SHORT)} else sources)
}
/** The dhikr with these words, wherever this plan could have taken it from. */
fun DhikrPlan.find(text: String): Dhikr? = AdhkarBook.known[text] ?: if(text in own) Dhikr(text,1,"") else null

/** What the counter of a dhikr is, on [day]: see [counterFor]. */
fun interface AdhkarLeft { fun left(place: DhikrPlace, day: LocalDate): Int }
/**
 * Where these words are counted now: in the page of this hour while something is left of them there, else on the tasbeeh,
 * else in the page they belong to. Never in two places.
 */
fun counterFor(text: String, now: List<DhikrCategory>, day: LocalDate, left: AdhkarLeft): DhikrCounter? {
    val all = AdhkarBook.places(text)
    now.forEach {c->all.firstOrNull {it.category == c}?.takeIf {left.left(it,day) > 0}?.let {return DhikrCounter.Page(it)}}
    AdhkarBook.tasbeehWords(text)?.let {return DhikrCounter.Tasbeeh(it)}
    return (all.firstOrNull {it.category in now} ?: all.firstOrNull())?.let {DhikrCounter.Page(it)}
}
