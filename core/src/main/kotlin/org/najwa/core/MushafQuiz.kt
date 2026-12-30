package org.najwa.core

/**
 * The challenge and the mushaf as one: what can be asked about a surah, or about the pages a person memorises. Every question is one
 * Najwa already holds with its source, or is made from the mushaf's own text; none is offered where too few exist.
 */
object MushafQuiz {
    /** Fewer than this about the verses themselves, and nothing is offered. */
    const val LEAST = 5
    const val MOST = 10
    private class Join(val cue: Int, /** The other verses near it that can stand beside the right one. */ val near: List<Int>)

    /** The written questions about a surah; never one whose answer is its name, which the title gives away. */
    internal fun written(s: QuranSurah, bank: QuizBank): List<QuizQuestion> {
        val name = MushafText.key(s.name)
        return bank.questions.filter {it.sura==s.number && it.restsOnVerse && MushafText.key(it.options[it.answer])!=name}
    }
    private fun plain(t: String) = t.replace("\u06DE","").trim()
    /** Verses of a surah after which the next one can be asked for: both short enough to read among four, both said once in it. */
    private fun joins(s: QuranSurah, m: QuranText): List<Join> {
        val texts = (s.start until s.start+s.verses).map {plain(m.verses[it].text)}
        val said = texts.groupingBy {it}.eachCount()
        val fits = texts.map {t->said[t]==1 && t.split(' ').count {it.isNotEmpty()} in 2..13}
        return (0 until texts.size-1).mapNotNull {i->
            if(!fits[i] || !fits[i+1]) return@mapNotNull null
            val near = (maxOf(0,i-8) until minOf(texts.size,i+10)).filter {it!=i && it!=i+1 && fits[it]}
            if(near.size>=3) Join(s.start+i,near.map {s.start+it}) else null
        }
    }
    private fun memorised(pages: Set<Int>, m: QuranText): List<Join> {
        val held = pages.filter {it in 1..m.pages}.flatMap {m.range(it)}.toSet()
        return held.map {m.verses[it].sura}.distinct().sorted().flatMap {n->joins(m.surahs[n-1],m).filter {it.cue in held && it.cue+1 in held}}
    }
    /** The surahs with enough to ask about. */
    fun surahs(bank: QuizBank, m: QuranText): Set<Int> = m.surahs.filter {s->written(s,bank).size.let {it>=LEAST || it+joins(s,m).size>=LEAST}}.map {it.number}.toSet()
    /** The surahs these pages hold verses of. */
    fun surahsOn(pages: Set<Int>, m: QuranText): Set<Int> = pages.filter {it in 1..m.pages}.flatMap {m.range(it)}.map {m.verses[it].sura}.toSet()
    /** Whether the pages being memorised hold enough verses to go on from. */
    fun enough(pages: Set<Int>, m: QuranText) = pages.isNotEmpty() && memorised(pages,m).size>=LEAST

    /**
     * Up to ten questions about one surah: the written ones first, a fact or two about its place, and which verse comes next.
     * The unseen come before the seen. Empty when there is too little to ask.
     */
    fun ask(surah: Int, bank: QuizBank, m: QuranText, seen: List<String>, rng: SeededRandom, count: Int = MOST): List<QuizQuestion> {
        val s = m.surahs.getOrNull(surah-1) ?: return emptyList(); val age = ages(seen)
        val text = ranked(written(s,bank).shuffledBy(rng),age) {it.id}; val next = ranked(joins(s,m).shuffledBy(rng),age) {id(it.cue,m)}
        if(text.size+next.size<LEAST) return emptyList()
        val facts = listOf(QuizMaker.Kind.PLACE,QuizMaker.Kind.JUZ_OF,QuizMaker.Kind.VERSE_COUNT,QuizMaker.Kind.NEXT_SURAH).shuffledBy(rng).mapNotNull {kind->
            val level = when(kind) {QuizMaker.Kind.NEXT_SURAH->QuizLevel.EASY;QuizMaker.Kind.PLACE->QuizLevel.MEDIUM;QuizMaker.Kind.JUZ_OF->QuizLevel.ADVANCED;else->QuizLevel.EXPERT}
            QuizMaker.one(kind,level,m,rng,surah)?.takeIf {it.isValid}
        }.take(2)
        // What the verses mean comes before how they follow one another, and neither pushes the other out.
        val first = text.take(maxOf(count*6/10,count-facts.size-next.size))+facts
        return finish(first+next.take(maxOf(count-first.size,0)).map {join(it,m,rng)},count,rng)
    }
    /** Up to ten questions on the pages being memorised: which verse comes next. */
    fun ask(pages: Set<Int>, m: QuranText, seen: List<String>, rng: SeededRandom, count: Int = MOST): List<QuizQuestion> {
        val next = ranked(memorised(pages,m).shuffledBy(rng),ages(seen)) {id(it.cue,m)}
        return if(next.size<LEAST) emptyList() else finish(next.take(count).map {join(it,m,rng)},count,rng)
    }
    private fun finish(list: List<QuizQuestion>, count: Int, rng: SeededRandom) = list.filter {it.isValid}.distinctBy {it.id}.take(count).shuffledBy(rng).map {it.mixed(rng)}
    private fun id(cue: Int, m: QuranText) = m.verses[cue].let {"m-v${it.sura}:${it.aya}"}
    private fun join(j: Join, m: QuranText, rng: SeededRandom) =
        QuizMaker.next(m.verses[j.cue],m.verses[j.cue+1],j.near.shuffledBy(rng).take(3).map {m.verses[it].text},m.surahs[m.verses[j.cue].sura-1],QuizLevel.ADVANCED)
    private fun ages(seen: List<String>) = HashMap<String,Int>().also {a->seen.forEachIndexed {i,id->a[id]=i}}
    /** What was never asked, then what was asked longest ago. */
    private fun <V> ranked(list: List<V>, age: Map<String,Int>, id: (V)->String) = list.sortedBy {age[id(it)] ?: -1}
}
