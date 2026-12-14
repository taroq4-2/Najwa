package org.najwa.core

const val MUSHAF_PAGES = 604

/** The pages of a juz in the Madinah mushaf, with the page it shares with its neighbour. Needs no text. */
fun juzPages(juz: Int): IntRange {
    val j=juz.coerceIn(1,30)
    fun start(j: Int)=when(j) {1->1;4->62;7->121;11->201;26->502;else->(j-1)*20+2}
    return start(j)..(when(j) {30->MUSHAF_PAGES;3,6,10,25->start(j+1);else->start(j+1)-1})
}

/** Where the mushaf's own signs fall, and how its text is searched. Pure: the text itself is handed in. */
object MushafText {
    /** The 240 quarters of a hizb as sura * 1000 + aya. Each is a ۞ of the mushaf's own text, or the opening of a surah, where none is printed. */
    val quarters=intArrayOf(
        1001,2026,2044,2060,2075,2092,2106,2124,2142,2158,2177,2189,2203,2219,2233,2243,
        2253,2263,2272,2283,3015,3033,3052,3075,3093,3113,3133,3153,3171,3186,4001,4012,
        4024,4036,4058,4074,4088,4100,4114,4135,4148,4163,5001,5012,5027,5041,5051,5067,
        5082,5097,5109,6013,6036,6059,6074,6095,6111,6127,6141,6151,7001,7031,7047,7065,
        7088,7117,7142,7156,7171,7189,8001,8022,8041,8061,9001,9019,9034,9046,9060,9075,
        9093,9111,9122,10011,10026,10053,10071,10090,11006,11024,11041,11061,11084,11108,12007,12030,
        12053,12077,12101,13005,13019,13035,14010,14028,15001,15049,16001,16030,16051,16075,16090,16111,
        17001,17023,17050,17070,17099,18017,18032,18051,18075,18099,19022,19059,20001,20055,20083,20111,
        21001,21029,21051,21083,22001,22019,22038,22060,23001,23036,23075,24001,24021,24035,24053,25001,
        25021,25053,26001,26052,26111,26181,27001,27027,27056,27082,28012,28029,28051,28076,29001,29026,
        29046,30001,30031,30054,31022,32011,33001,33018,33031,33051,33060,34010,34024,34046,35015,35041,
        36028,36060,37022,37083,37145,38021,38052,39008,39032,39053,40001,40021,40041,40066,41009,41025,
        41047,42013,42027,42051,43024,43057,44017,45012,46001,46021,47010,47033,48018,49001,49014,50027,
        51031,52024,53026,54009,55001,56001,56075,57016,58001,58014,59011,60007,62001,63004,65001,66001,
        67001,68001,69001,70019,72001,73020,75001,76019,78001,80001,82001,84001,87001,90001,94001,100009)
    const val SAJDAH='\u06E9'

    sealed interface Jump {
        data class Verse(val sura: Int, val aya: Int): Jump
        data class Surah(val number: Int): Jump
        data class Page(val page: Int): Jump
        data class Juz(val juz: Int): Jump
        data class Hizb(val hizb: Int): Jump
    }

    /** Where typed words lead: "18", "18:10", "الكهف 10", "جزء 5", "hizb 12", "page 300". */
    fun jumps(query: String, versesOf: (Int)->Int, surahsNamed: (String)->List<Int>): List<Jump> {
        val text=query.map {when(it) {in '٠'..'٩'->'0'+(it-'٠');in '۰'..'۹'->'0'+(it-'۰');else->it}}.joinToString("")
        val numbers=Regex("[0-9]+").findAll(text).mapNotNull {it.value.toIntOrNull()}.toList()
        val words=text.filter {it !in '0'..'9' && it !in ":-/,،"}.trim()
        fun verse(s: Int,a: Int)=if(s in 1..114 && a in 1..versesOf(s)) Jump.Verse(s,a) else null
        if(words.isEmpty()) {
            if(numbers.size==2) return listOfNotNull(verse(numbers[0],numbers[1]))
            val n=numbers.singleOrNull() ?: return emptyList()
            return listOfNotNull(if(n in 1..114) Jump.Surah(n) else null,if(n in 1..MUSHAF_PAGES) Jump.Page(n) else null,if(n in 1..30) Jump.Juz(n) else null)
        }
        val n=numbers.singleOrNull() ?: return emptyList()
        val key=key(words).trim();val latin=words.lowercase()
        fun named(vararg names: String)=key in names || latin in names
        return when {
            named("جزء","الجزء","juz","juz'","cüz") -> if(n in 1..30) listOf(Jump.Juz(n)) else emptyList()
            named("حزب","الحزب","hizb","hizip") -> if(n in 1..60) listOf(Jump.Hizb(n)) else emptyList()
            named("صفحه","الصفحه","ص","page","p","sayfa","halaman") -> if(n in 1..MUSHAF_PAGES) listOf(Jump.Page(n)) else emptyList()
            named("سوره","السوره","surah","sura") -> if(n in 1..114) listOf(Jump.Surah(n)) else emptyList()
            else -> surahsNamed(words).take(3).mapNotNull {verse(it,n)}
        }
    }

    /** A surah typed as in Arabic, or in Latin letters without marks, hyphens or the article: "kahf", "al kahf", "ya sin". */
    fun surahMatches(name: String, latin: String, query: String): Boolean {
        var q=query.trim()
        listOf("سورة ","سوره ","surah ","sura ").forEach {if(q.lowercase().startsWith(it)) q=q.drop(it.length)}
        if(q.any {it.isDigit()}) return false
        val arabic=key(q).trim()
        if(arabic.isNotEmpty()) return key(name).contains(arabic)
        fun plain(s: String)=java.text.Normalizer.normalize(s,java.text.Normalizer.Form.NFD).lowercase().filter {it in 'a'..'z'}
        val k=plain(q)
        return k.length>=2 && plain(latin).contains(k)
    }

    private fun letter(c: Char): Char? = when(c) {
        'آ','أ','إ','ٱ' -> 'ا'
        'ؤ' -> 'و'
        'ى','ئ' -> 'ي'
        'ة' -> 'ه'
        in '\u0621'..'\u063A',in '\u0641'..'\u064A',' ' -> c
        else -> null
    }
    /** Plain letters for search: marks removed, hamza and alif forms unified. */
    fun key(text: String): String=buildString(text.length) {text.forEach {c->letter(c)?.let {append(it)}}}

    /** The letters of a verse as today's spelling and the Uthmani one share them: without alif and hamza, and, with [waw],
     * without the waw that stands for an alif (ٱلصَّلَوٰة, ٱلزَّكَوٰة, ٱلۡحَيَوٰة). Each with its place in the text. */
    private fun looseLetters(text: String, waw: Boolean, add: (Char,Int)->Unit) {
        for(i in text.indices) {
            val c=text[i]
            // The small high yeh of إِبۡرَٰهِـۧم and ٱلنَّبِيِّـۧن is a letter too.
            val k=if(c=='\u06E7') 'ي' else letter(c)
            val stands=waw && c=='و' && text.getOrNull(i+1)=='\u0670'
            if(k!=null && k!='ا' && k!='\u0621' && !stands) add(k,i)
        }
    }
    fun loose(text: String, waw: Boolean=false)=buildString {looseLetters(text,waw) {c,_->append(c)}}
    /** The query in the same letters: "يا أيها" is one word in the mushaf, and الليل has one lam. */
    fun looseQuery(query: String)=loose((" "+key(query).trim()).replace(" يا "," يا").replace("لليل","ليل").trim())

    /** One verse ready for searching: its plain letters, and the two spellings shared with everyday writing. */
    class Entry(text: String) {
        private val exact=key(text)
        private val bare=loose(text)
        private val noWaw=loose(text,true).takeIf {it!=bare}
        fun matches(key: String, loose: String?)=exact.contains(key) || loose!=null && (bare.contains(loose) || noWaw?.contains(loose)==true)
    }

    /** The part of a verse that the search found, to show it. */
    fun match(query: String, text: String): IntRange? {
        val key=key(query).trim()
        if(key.length<2) return null
        fun find(key: String,letters: List<Pair<Char,Int>>): IntRange? {
            if(key.isEmpty() || letters.size<key.length) return null
            for(s in 0..letters.size-key.length) if(key.indices.all {letters[s+it].first==key[it]})
                // With the marks of its last letter, and the alif that opens its first word.
                return letters[s].second.let {if(it>0 && letter(text[it-1])=='ا') it-1 else it} until (letters.getOrNull(s+key.length)?.second ?: text.length)
            return null
        }
        val exact=ArrayList<Pair<Char,Int>>();text.forEachIndexed {i,c->letter(c)?.let {exact+=it to i}}
        find(key,exact)?.let {return it}
        val bare=looseQuery(query)
        if(bare.length<3) return null
        fun letters(waw: Boolean)=ArrayList<Pair<Char,Int>>().also {out->looseLetters(text,waw) {c,i->out+=c to i}}
        return find(bare,letters(false)) ?: find(bare,letters(true))
    }
}

/** Days until a memorised page is reviewed again: wider each time it is recited well, and from the start when it is not. */
object MemoPlan {
    val gaps=listOf(1,3,7,14,30,60,120)
    data class Memo(val step: Int, val due: java.time.LocalDate, val last: java.time.LocalDate)
    fun reviewed(old: Memo?, today: java.time.LocalDate, well: Boolean): Memo {
        // Twice in one day is one review.
        val step=if(!well) 0 else (if(old==null) 0 else if(old.last==today) old.step else old.step+1).coerceIn(0,gaps.lastIndex)
        return Memo(step,today.plusDays(gaps[step].toLong()),today)
    }
}

/** The khatma's mark moves only with pages in a row: a turn or two beyond it, not a jump. */
object KhatmaRule {
    const val STEP=3
    /** [fresh]: the very first khatma starts where the reading starts; one after another starts from its first pages. */
    fun advances(mark: Int, page: Int, fresh: Boolean)=fresh && page<MUSHAF_PAGES || page>mark && page<=mark+STEP
}
