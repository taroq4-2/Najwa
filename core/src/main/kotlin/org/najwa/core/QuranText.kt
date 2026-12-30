package org.najwa.core

interface QuranVerse { val sura: Int; val aya: Int; val text: String }
interface QuranSurah { val number: Int; val start: Int; val verses: Int; val name: String }

/** The mushaf as the lessons and the challenge need it: its own words, never copied and never altered. */
class QuranText(val verses: List<QuranVerse>, val surahs: List<QuranSurah>, private val pageStarts: IntArray, private val juzStarts: IntArray) {
    val pages get() = pageStarts.size
    fun firstIndex(page: Int) = pageStarts[page.coerceIn(1,pages)-1]
    fun range(page: Int) = firstIndex(page) until (if(page>=pages) verses.size else firstIndex(page+1))
    fun pageOf(index: Int) = pageStarts.indexOfLast {it<=index}+1
    fun juzOf(page: Int) = juzStarts.indexOfLast {it<=firstIndex(page)}+1
    fun verseOfJuz(juz: Int) = juzStarts[juz.coerceIn(1,30)-1]

    /**
     * The words of a verse, or of a few verses together, exactly as the mushaf writes them. [words] ("14-20") takes a part of one verse.
     * The marks of pause that stand alone are not words: they stay beside the word they follow. The sign of a quarter is no part of the verse.
     */
    fun passage(place: String, words: String? = null): String? {
        val r = LearnRef.of(place) as? LearnRef.Verse ?: return null
        val s = surahs.getOrNull(r.sura-1)?.takeIf {r.to<=it.verses} ?: return null
        val lines = (r.from..r.to).map {verses[s.start+it-1].text.replace("\u06DE ","")}
        if(words==null) return if(lines.size==1) lines[0] else lines.mapIndexed {i,t->"$t \uFD3F${ayaNumber(r.from+i)}\uFD3E"}.joinToString(" ")
        val part = words.split('-').mapNotNull {it.toIntOrNull()}
        val all = words(lines[0])
        if(lines.size!=1 || part.size!=2 || part[0]<1 || part[0]>part[1] || part[1]>all.size) return null
        return all.subList(part[0]-1,part[1]).joinToString(" ")
    }
    /** The whole mushaf as one run, a verse on each line, so that a verse is looked for in it in a moment. */
    private val run by lazy {verses.joinToString("\n") {it.text}+"\n"}
    /** The verse stands once in the Quran, and is no part of another. */
    fun once(text: String): Boolean {
        val clean = text.replace("\u06DE","").trim()
        if(clean.isEmpty()) return false
        val first = run.indexOf(clean)
        return first>=0 && run.indexOf(clean,run.indexOf('\n',first))<0
    }
    companion object {
        fun ayaNumber(n: Int) = n.toString().map {'٠'+(it-'0')}.joinToString("")
        private fun hasLetter(w: String) = w.any {Character.getType(it)==Character.OTHER_LETTER.toInt()}
        internal fun words(verse: String): List<String> {
            val out = ArrayList<String>()
            for(w in verse.split(' ').filter {it.isNotEmpty()}) {
                if(out.isNotEmpty() && (!hasLetter(w) || !hasLetter(out.last()))) out[out.lastIndex] = out.last()+" "+w else out += w
            }
            return out
        }
    }
}
