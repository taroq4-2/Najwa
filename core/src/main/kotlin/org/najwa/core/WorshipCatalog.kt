package org.najwa.core

import org.najwa.core.VirtueKind.EXPIATION
import org.najwa.core.VirtueKind.HASANAT
import org.najwa.core.VirtueKind.PROTECTION
import org.najwa.core.VirtueKind.VIRTUE

/**
 * Evidence catalog. On 2026-11-27 the app's owner reported that a qualified scholar approved the 17 rules of [first]
 * as written, and on 2026-11-29 the 3 rules of [second] (the reviewer's name is kept by the developer), so release
 * builds count them all. A later change to a rule
 * bumps [VirtueRule.version] and goes back to review; see docs/worship/EVIDENCE.md for the log.
 * Wording shown to people lives in string resources keyed by rule id.
 */
object WorshipCatalog {
    private val first = listOf(
        // «من قرأ حرفًا من كتاب الله فله به حسنة، والحسنة بعشر أمثالها». Counted per confirmed letter (see QuranLetters).
        VirtueRule("quran.letters", 1, WorshipActions.QURAN_LETTER, 1, TimeWindow.ANY_TIME,
            listOf(Outcome(HASANAT, 10)), listOf(Evidence("الترمذي", "2910")), perUnit = true),
        // Each obligatory prayer: the five prayers expiate what is between them, while major sins are avoided.
        VirtueRule("prayer.five", 1, WorshipActions.PRAYER, 1, TimeWindow.ANY_TIME,
            listOf(Outcome(EXPIATION)), listOf(Evidence("مسلم", "233"))),
        // Prayer in congregation: twenty-seven degrees (degrees, not hasanat).
        VirtueRule("prayer.jamaah", 1, WorshipActions.PRAYER_JAMAAH, 1, TimeWindow.ANY_TIME,
            listOf(Outcome(VIRTUE, 27)), listOf(Evidence("البخاري", "645"), Evidence("مسلم", "650"))),
        // سبحان الله وبحمده مائة مرة في يوم: his sins are removed even if like the foam of the sea (no number).
        VirtueRule("dhikr.tasbih_bihamdihi.100", 1, WorshipActions.TASBIH_BIHAMDIHI, 100, TimeWindow.DAY,
            listOf(Outcome(EXPIATION)), listOf(Evidence("البخاري", "6405"), Evidence("مسلم", "2691"))),
        // The full tahlil a hundred times in a day: ten freed slaves, a hundred hasanat written, a hundred sins erased,
        // and a protection from Satan that day until evening. All together (AND).
        VirtueRule("dhikr.tahlil.100", 1, WorshipActions.TAHLIL, 100, TimeWindow.DAY,
            listOf(Outcome(HASANAT, 100), Outcome(EXPIATION, 100), Outcome(PROTECTION), Outcome(VIRTUE)),
            listOf(Evidence("البخاري", "3293"), Evidence("مسلم", "2691"))),
        // The full tahlil ten times: like freeing four souls (no hasanat number).
        VirtueRule("dhikr.tahlil.10", 1, WorshipActions.TAHLIL, 10, TimeWindow.DAY,
            listOf(Outcome(VIRTUE)), listOf(Evidence("مسلم", "2693"))),
        // A hundred tasbihat: a thousand hasanat are written OR a thousand sins removed. "Or": never summed.
        VirtueRule("dhikr.tasbih.100", 1, WorshipActions.TASBIH, 100, TimeWindow.DAY,
            listOf(Outcome(HASANAT, 1000), Outcome(EXPIATION, 1000)), listOf(Evidence("مسلم", "2698")),
            relation = OutcomeRelation.ANY),
        // After each prayer: 33 tasbih, 33 tahmid, 33 takbir, completed to a hundred by the tahlil.
        VirtueRule("routine.after_prayer.100", 1, WorshipActions.AFTER_PRAYER_HUNDRED, 1, TimeWindow.AFTER_PRAYER,
            listOf(Outcome(EXPIATION)), listOf(Evidence("مسلم", "597"))),
        // One blessing upon the Prophet ﷺ: Allah blesses him ten times (blessings, not hasanat).
        VirtueRule("dhikr.salawat", 1, WorshipActions.SALAWAT, 1, TimeWindow.ANY_TIME,
            listOf(Outcome(VIRTUE, 10)), listOf(Evidence("مسلم", "408"))),
        // Ayat al-Kursi on going to bed: a guardian from Allah stays with him until morning.
        VirtueRule("dhikr.kursi.sleep", 1, WorshipActions.KURSI, 1, TimeWindow.BEFORE_SLEEP,
            listOf(Outcome(PROTECTION)), listOf(Evidence("البخاري", "2311"))),
        // Al-Ikhlas and the two Mu'awwidhat three times, morning and evening: they suffice you against everything.
        VirtueRule("dhikr.muawwidhat.morning", 1, WorshipActions.MUAWWIDHAT, 3, TimeWindow.MORNING,
            listOf(Outcome(PROTECTION)), listOf(Evidence("أبو داود", "5082"), Evidence("الترمذي", "3575"))),
        VirtueRule("dhikr.muawwidhat.evening", 1, WorshipActions.MUAWWIDHAT, 3, TimeWindow.EVENING,
            listOf(Outcome(PROTECTION)), listOf(Evidence("أبو داود", "5082"), Evidence("الترمذي", "3575"))),
        // «بسم الله الذي لا يضر مع اسمه شيء ...» three times morning and evening.
        VirtueRule("dhikr.bismillah.morning", 1, WorshipActions.BISMILLAH_SHIELD, 3, TimeWindow.MORNING,
            listOf(Outcome(PROTECTION)), listOf(Evidence("أبو داود", "5088"), Evidence("الترمذي", "3388"))),
        VirtueRule("dhikr.bismillah.evening", 1, WorshipActions.BISMILLAH_SHIELD, 3, TimeWindow.EVENING,
            listOf(Outcome(PROTECTION)), listOf(Evidence("أبو داود", "5088"), Evidence("الترمذي", "3388"))),
        // «أعوذ بكلمات الله التامات من شر ما خلق» in the evening: nothing would have harmed him (no count in this narration).
        VirtueRule("dhikr.kalimat.evening", 1, WorshipActions.KALIMAT, 1, TimeWindow.EVENING,
            listOf(Outcome(PROTECTION)), listOf(Evidence("مسلم", "2709"))),
        // Sayyid al-istighfar with conviction, morning or evening.
        VirtueRule("dhikr.sayyid_istighfar.morning", 1, WorshipActions.SAYYID_ISTIGHFAR, 1, TimeWindow.MORNING,
            listOf(Outcome(VIRTUE)), listOf(Evidence("البخاري", "6306"))),
        VirtueRule("dhikr.sayyid_istighfar.evening", 1, WorshipActions.SAYYID_ISTIGHFAR, 1, TimeWindow.EVENING,
            listOf(Outcome(VIRTUE)), listOf(Evidence("البخاري", "6306"))),
    ).map {it.copy(status = EvidenceStatus.APPROVED)}  // Reported approved as written, 2026-11-27 (docs/worship/EVIDENCE.md).

    /** Added in 1.7.2 so that prayers and more adhkar feed the counter; reported approved separately. */
    private val second = listOf(
        // Al-Fatihah in every rak'ah of a recorded obligatory prayer: each letter is tenfold, and no prayer is without it.
        VirtueRule("prayer.fatihah", 1, WorshipActions.PRAYER_FATIHAH, 1, TimeWindow.ANY_TIME,
            listOf(Outcome(HASANAT, 10)), listOf(Evidence("الترمذي", "2910"), Evidence("البخاري", "756")), perUnit = true),
        // A hundred on going to bed (33, 33, 34): a hundred on the tongue and a thousand in the scale.
        VirtueRule("dhikr.sleep.hundred", 1, WorshipActions.SLEEP_HUNDRED, 1, TimeWindow.BEFORE_SLEEP,
            listOf(Outcome(HASANAT, 1000)), listOf(Evidence("أبو داود", "5065"), Evidence("الترمذي", "3410"))),
        // The full tahlil in the morning: ten hasanat written, ten sins removed, ten degrees, a protection until evening.
        VirtueRule("dhikr.tahlil.morning", 1, WorshipActions.TAHLIL, 1, TimeWindow.MORNING,
            listOf(Outcome(HASANAT, 10), Outcome(EXPIATION, 10), Outcome(PROTECTION), Outcome(VIRTUE)),
            listOf(Evidence("أبو داود", "5077"))),
    ).map {it.copy(status = EvidenceStatus.APPROVED)}  // Reported approved, 2026-11-29.

    val rules = first + second

    fun rule(id: String) = rules.firstOrNull {it.id == id}
}

/**
 * Quran letter counting, method version [METHOD_VERSION] (docs/worship/QURAN_LETTERS.md). Pending qualified review.
 * Counts the letters written in the Uthmani text: every Arabic letter code point, each hamza form as one letter
 * (including a hamza written above a tatweel, U+0654), alif wasla as alif. Not counted: harakat, shadda (the doubled letter is written once), sukun, tanwin,
 * the dagger alif and other small superscript letters, tatweel, Quranic pause and annotation marks,
 * verse-end ornaments and numbers, spaces. Disjoined letters (الم) count as written (three letters).
 * Whether a surah's opening basmalah is part of a page total is decided by the page table, not here.
 * The constants are the letters of the passages recited in adhkar and prayer, counted the same way from the bundled
 * mushaf text (a test checks them), without the basmalah headings.
 */
object QuranLetters {
    const val METHOD_VERSION = 1
    const val FATIHAH = 139
    const val KURSI = 185
    const val BAQARAH_END = 314
    const val IKHLAS = 47
    const val FALAQ = 71
    const val NAS = 80

    /** Rak'ahs of an obligatory prayer; Friday's noon prayer counts as the two of Jumu'ah, for those who pray it. */
    fun rakahs(prayer: Prayer, date: java.time.LocalDate, jumuah: Boolean = true) = when(prayer) {
        Prayer.FAJR -> 2
        Prayer.DHUHR -> if(jumuah && date.dayOfWeek == java.time.DayOfWeek.FRIDAY) 2 else 4
        Prayer.MAGHRIB -> 3
        Prayer.ASR, Prayer.ISHA -> 4
        else -> 0
    }

    fun isLetter(c: Char) = c in 'ء'..'غ' || c in 'ف'..'ي' || c == 'ٱ' || c == 'ٔ'

    fun count(text: String): Int = text.count(::isLetter)
}
