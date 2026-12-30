package org.najwa.core

import java.time.LocalDate

// Najwa's challenge: questions with their sources, picked at random and never the same soon again.

enum class QuizLevel { EASY, MEDIUM, ADVANCED, EXPERT; val number get() = ordinal+1; companion object { fun of(n: Int) = entries.getOrNull(n-1) } }
enum class QuizTopic { QURAN, AQEEDAH, PROPHETS, HADITH, FIQH, SEASONS, SEERAH, SAHABA, ADAB
    ; val id get() = name.lowercase(java.util.Locale.ROOT); companion object { fun of(id: String) = entries.firstOrNull {it.id==id} } }

/** Four answers with the right one's place, and where it comes from. */
data class QuizQuestion(
    val id: String, val topic: QuizTopic, val level: QuizLevel, val text: String, val options: List<String>, val answer: Int, val source: String,
    /** A line that teaches why. */
    val note: String = "",
    /** The verse it rests on, as "sura:aya", to open in the mushaf. */
    val verse: String? = null,
    /** The question's own verse, or its options, are Quran: drawn in the mushaf's script. */
    val quote: String? = null, val scripture: Boolean = false,
    /** The lesson of «بصيرة» it belongs to. */
    val lesson: String? = null,
    /** A question a child can answer. */
    val kid: Boolean = false,
    /** The words of the hadith that settle the answer, and the page of the book it was taken from. */
    val proof: String? = null, val link: String? = null,
) {
    val page get() = securePage(link)
    /** Written by a parent for their children: it may have fewer answers, and need not name a book. It is not counted among Najwa's. */
    val own get() = id.startsWith(OWN)
    val isValid get() = (if(own) options.size in 2..4 else options.size==4 && source.isNotEmpty()) && options.toSet().size==options.size && answer in options.indices && text.isNotEmpty()
    /** The same question with its answers in another order. */
    fun mixed(rng: SeededRandom): QuizQuestion {
        val right = options.getOrNull(answer) ?: return this
        val o = options.shuffledBy(rng)
        return copy(options=o,answer=o.indexOf(right).coerceAtLeast(0))
    }
    /** Its verse is what it asks about, not only the opening of a surah whose place or length is asked for. */
    val restsOnVerse get() = verse!=null && (!id.startsWith("m-") || id.startsWith("m-s") || id.startsWith("m-v"))
    /** The surah of its verse. */
    val sura get() = verse?.substringBefore(':')?.toIntOrNull()
    companion object { const val OWN = "own-" }
}
/** Six quiet colours for the lessons a parent makes. */
object KidsTones { private val all = longArrayOf(0xFF126D53,0xFFB7791F,0xFF6B57C7,0xFF2F78B7,0xFFB4506E,0xFF4E7D3A); fun of(i: Int) = all[((i%6)+6)%6] }
/** A question as it was asked, and what was chosen (null when time ran out). */
data class QuizAnswer(val question: QuizQuestion, val chosen: Int?) { val right get() = chosen==question.answer }

enum class QuizGrade { EXCELLENT, VERY_GOOD, GOOD, PASS, TRY_AGAIN
    ; companion object { fun of(percent: Int) = when {percent>=90->EXCELLENT;percent>=80->VERY_GOOD;percent>=70->GOOD;percent>=60->PASS;else->TRY_AGAIN} } }

private fun percentOf(right: Int, total: Int) = if(total==0) 0 else Math.round(right*100.0/total).toInt()
data class QuizResult(
    val id: String, /** Milliseconds since 1970. */ val date: Long, val level: QuizLevel, val name: String, val answers: List<QuizAnswer>,
    /** Seconds the whole test took. */
    val seconds: Int,
    /** The template of its certificate, once one was chosen for it. */
    val look: String? = null,
    /** The subjects chosen for the test; null in results older than this. */
    val chosen: List<QuizTopic>? = null,
) {
    /** What the test was about, in the order of the subjects: what was chosen, else what its questions were about. */
    val subjects: List<QuizTopic> get() {
        val named = chosen.orEmpty().toSet().ifEmpty {answers.map {it.question.topic}.toSet()}
        return QuizTopic.entries.filter {it in named}
    }
    val right get() = answers.count {it.right}
    val total get() = answers.size
    val percent get() = percentOf(right,total)
    val grade get() = QuizGrade.of(percent)
    val passed get() = percent>=60
    /** Short enough to read aloud, the same for the same result: printed on the certificate. */
    val serial get() = QuizSerial.of(id)
}

/** What the challenge keeps on the phone. */
data class QuizState(
    val name: String = "", val level: QuizLevel = QuizLevel.EASY, val count: Int = 10,
    /** Seconds for each question; 0 for none. */
    val seconds: Int = 0,
    val topics: Set<QuizTopic> = QuizTopic.entries.toSet(),
    /** Questions asked, the latest last. */
    val seen: List<String> = emptyList(),
    /** Questions missed and not yet answered right. */
    val missed: List<QuizQuestion> = emptyList(),
    val results: List<QuizResult> = emptyList(),
    /** The template the next certificates begin with. */
    val look: String = QuizLook.WOVEN.id,
    /** The certificates for all four levels, each as it was issued. */
    val completions: List<QuizCompletion> = emptyList(),
    /** The question of the day: the days answered, and whether rightly. */
    val daily: Map<LocalDate,Boolean> = emptyMap(),
    /** Right and asked, by topic. */
    val tally: Map<QuizTopic,Pair<Int,Int>> = emptyMap(),
    /** What is remembered of each question asked, by its id. */
    val memory: Map<String,QuizMemory> = emptyMap(),
    /** Who played together last. */
    val family: QuizFamily = QuizFamily(),
) {
    fun sanitized(): QuizState {
        val seen = seen.takeLast(4_000)
        var memory = memory.filter {(id,m)->id.isNotEmpty() && m.step in QuizMemory.RESTS.indices && m.due in 0..100_000}
        if(memory.size>3_000) {val recent = seen.takeLast(3_000).toSet();memory = memory.filterKeys {it in recent}}
        return copy(
            name=name.takeCodePoints(60),count=if(count in COUNTS) count else 10,seconds=if(seconds in SECONDS) seconds else 0,
            topics=topics.ifEmpty {QuizTopic.entries.toSet()},seen=seen,missed=missed.filter {it.isValid}.takeLast(100),
            results=kept(results.filter {r->r.answers.isNotEmpty() && r.answers.size<=40 && r.answers.all {it.question.isValid}}),
            look=QuizLook.of(look).id,completions=completions.filter {it.isValid}.takeLast(12),
            daily=if(daily.size<=400) daily else daily.entries.sortedBy {it.key}.takeLast(400).associate {it.key to it.value},
            tally=tally.filterValues {(right,asked)->right>=0 && asked in right until 1_000_000_000},memory=memory,family=family.sanitized()).recalled()
    }
    fun record(r: QuizResult, zone: java.time.ZoneId = java.time.ZoneId.systemDefault()): QuizState {
        val day = QuizMemory.day(r.date,zone)
        return r.answers.fold(this) {s,a->s.note(a,day)}.let {it.copy(results=it.results+r.copy(look=r.look ?: look))}.sanitized().withCompletions(r.date)
    }
    fun note(a: QuizAnswer, day: Int = QuizMemory.today()): QuizState {
        val q = a.question; val t = tally[q.topic] ?: (0 to 0)
        return remember(a,day).copy(seen=seen-q.id+q.id,tally=tally+(q.topic to (t.first+(if(a.right) 1 else 0) to t.second+1)),
            missed=missed.filter {it.id!=q.id}.let {if(a.right) it else it+q})
    }
    /** Days in a row with the question of the day answered, up to today or yesterday. */
    fun streak(today: LocalDate): Int {
        var d = if(today in daily) today else today.minusDays(1); var n = 0
        while(d in daily) {n++;d = d.minusDays(1)}
        return n
    }
    fun best(level: QuizLevel) = results.filter {it.level==level}.maxOfOrNull {it.percent}
    companion object { val COUNTS = listOf(10,20); val SECONDS = listOf(0,20,30,45) }
}
/** The first [n] letters, never half of one. */
internal fun String.takeCodePoints(n: Int) = if(codePointCount(0,length)<=n) this else substring(0,offsetByCodePoints(0,n))

class QuizBank(all: List<QuizQuestion>) {
    val questions = all.filter {it.isValid}.distinctBy {it.id}
    private val byID = questions.associateBy {it.id}
    private val lessons = questions.filter {it.lesson!=null}.groupBy {it.lesson!!}
    /** How many questions there are to know in each subject, level by level. The mushaf always gives some of its own. */
    val goals: Map<QuizTopic,List<Int>> = QuizTopic.entries.associateWith {t->
        QuizLevel.entries.map {l->questions.count {it.topic==t && it.level==l}.let {if(t==QuizTopic.QURAN) maxOf(it,15) else it}}}

    /**
     * A test of so many questions: up to a third made from the mushaf itself, as long as every chosen subject keeps its place, the rest
     * from the bank, the unseen first, in a new order each time. A few that were missed come back among them ([again] at most), and
     * what is known rests longer each time. Surahs in [favour] (those being memorised) come up a little more often: at most one question
     * in five of the bank's, and half of the mushaf's.
     */
    fun pick(s: QuizState, level: QuizLevel, mushaf: QuranText?, rng: SeededRandom, day: Int = QuizMemory.today(), again: Int? = null, favour: Set<Int> = emptySet()): List<QuizQuestion> {
        val topics = s.topics.ifEmpty {QuizTopic.entries.toSet()}; val count = s.count
        val age = s.ages()
        val waiting = returning(s,level,topics,age,day)
        val back = waiting.take(minOf(again ?: if(waiting.size>count) count*3/10 else maxOf(1,count/5),count)); val taken = back.map {it.id}.toSet()
        val list = ranked(questions.filter {it.level==level && it.topic in topics && it.id !in taken},s,age,day,rng)
        var ready = list.first
        if(favour.isNotEmpty()) {
            val near = ready.filter {it.id !in age && it.sura in favour}.take(count/5).map {it.id}.toSet()
            ready = ready.filter {it.id in near}+ready.filter {it.id !in near}
        }
        var made = emptyList<QuizQuestion>()
        if(QuizTopic.QURAN in topics && mushaf!=null) {
            // Those made from the mushaf that come back are part of its share, so that the Quran does not take half of every test.
            val left = count-back.size
            val share = (if(topics.size==1) count/2 else minOf(count*3/10,maxOf(count-topics.size,1)))-back.count {it.id.startsWith("m-")}
            made = QuizMaker.make(minOf(left,maxOf(share,0,left-ready.size-list.second.size)),level,mushaf,age,favour,rng)
        }
        // Every chosen subject is asked about, in turn: those with nothing coming back go first.
        val mixed = topics.sortedBy {it.ordinal}.shuffledBy(rng); val heard = back.filter {!it.id.startsWith("m-")}.map {it.topic}.toSet()
        val out = (back+made).toMutableList()
        deal(out,ready,mixed.filter {it !in heard}+mixed.filter {it in heard},count)
        out += list.second.take(maxOf(count-out.size,0))
        return out.shuffledBy(rng).map {it.mixed(rng)}
    }
    /** From each subject in turn, until there are enough or nothing is left. */
    private fun deal(out: MutableList<QuizQuestion>, from: List<QuizQuestion>, subjects: List<QuizTopic>, count: Int) {
        val piles = from.groupBy {it.topic}.mapValues {ArrayDeque(it.value)}; val order = subjects.toMutableList()
        while(out.size<count && order.isNotEmpty()) for(t in order.toList()) if(out.size<count) piles[t]?.removeFirstOrNull()?.let {out += it} ?: order.remove(t)
    }
    /** What there is to ask about a lesson. */
    fun about(lesson: String): List<QuizQuestion> = lessons[lesson].orEmpty()
    /** Questions about a lesson just read: the unseen first, then the longest unasked. */
    fun ask(lesson: String, s: QuizState, rng: SeededRandom, count: Int = 10, day: Int = QuizMemory.today()): List<QuizQuestion> =
        ranked(about(lesson),s,s.ages(),day,rng).let {it.first+it.second}.take(count).map {it.mixed(rng)}
    /** Questions a child can answer, from every subject in turn, the unseen first and the easiest at the start. */
    fun forChildren(s: QuizState, rng: SeededRandom, count: Int = 10, day: Int = QuizMemory.today()): List<QuizQuestion> {
        val list = ranked(questions.filter {it.kid},s,s.ages(),day,rng); val out = ArrayList<QuizQuestion>()
        deal(out,list.first,list.first.map {it.topic}.distinct().sortedBy {it.ordinal}.shuffledBy(rng),count)
        out += list.second.take(maxOf(count-out.size,0))
        return out.sortedBy {it.level}.map {it.mixed(rng)}
    }
    /** One question for everyone on this day. */
    fun daily(day: LocalDate): QuizQuestion? {
        val list = questions.filter {it.level<=QuizLevel.ADVANCED}.sortedBy {it.id}
        if(list.isEmpty()) return null
        val turn = maxOf(day.toEpochDay().toInt(),0)
        return list.shuffledBy(SeededRandom((turn/list.size).toULong()+77uL))[turn%list.size].mixed(SeededRandom(turn.toULong()))
    }
    /** A question as the bank holds it now, so a correction reaches what was missed before it; null when it was taken out. */
    fun current(q: QuizQuestion) = if(q.id.startsWith("m-")) q else byID[q.id]

    /** What was missed and has waited long enough: a night, or forty other questions. The longest waiting first. */
    internal fun returning(s: QuizState, level: QuizLevel, topics: Set<QuizTopic>, age: Map<String,Int>, day: Int) =
        s.missed.filter {q->q.level==level && q.topic in topics && ((s.memory[q.id]?.due ?: day)<=day || s.seen.size-(age[q.id] ?: 0)>40)}.mapNotNull(::current)
    /**
     * What was never asked; then what is known and has rested; then the rest, the longest unasked first but never in the very same order.
     * The second list holds those among the forty asked last: only for when nothing else is left.
     */
    internal fun ranked(list: List<QuizQuestion>, s: QuizState, age: Map<String,Int>, day: Int, rng: SeededRandom): Pair<List<QuizQuestion>,List<QuizQuestion>> {
        val new = ArrayList<QuizQuestion>(); val due = ArrayList<QuizQuestion>(); val rest = ArrayList<QuizQuestion>(); val late = ArrayList<QuizQuestion>()
        for(q in list.shuffledBy(rng)) {
            val at = age[q.id]; val m = s.memory[q.id]
            (if(at==null) new else if(s.seen.size-at<=40) late else if(m!=null && m.step>0 && m.due<=day) due else rest) += q
        }
        due.sortBy {s.memory[it.id]?.due ?: 0}; rest.sortBy {age[it.id] ?: 0}; late.sortBy {age[it.id] ?: 0}
        val play = maxOf(rest.size/3,1)
        val loose = rest.mapIndexed {i,q->i*1_000+rng.below(play*1_000) to q}.sortedBy {it.first}.map {it.second}
        return new+due+loose to late
    }

    /** Questions for people who answer in turn: in each round everyone is asked about the same subject at the same level, so that nobody's share is harder. */
    fun family(s: QuizState, players: Int, each: Int, level: QuizLevel, mushaf: QuranText?, rng: SeededRandom, day: Int = QuizMemory.today()): List<QuizQuestion> {
        val n = players.coerceIn(QuizFamily.PEOPLE); val rounds = minOf(maxOf(each,1),40/n)
        val age = s.ages().toMutableMap()
        val piles = ranked(questions.filter {it.level==level},s,age,day,rng).let {it.first+it.second}.groupBy {it.topic}.toMutableMap()
        val out = ArrayList<QuizQuestion>(); var order = emptyList<QuizTopic>(); var passed = 0
        while(out.size<n*rounds && passed<QuizTopic.entries.size) {
            if(order.isEmpty()) order = QuizTopic.entries.shuffledBy(rng)
            val t = order.first(); order = order.drop(1)
            val pile = piles[t].orEmpty(); var round = emptyList<QuizQuestion>()
            if(t==QuizTopic.QURAN && mushaf!=null && (rng.below(2)==0 || pile.size<n)) round = QuizMaker.make(n,level,mushaf,age,emptySet(),rng)
            if(round.size<n && pile.size>=n) {round = pile.take(n);piles[t] = pile.drop(n)}
            if(round.size!=n) {passed++;continue}
            passed = 0
            for(q in round) age[q.id] = age.size+s.seen.size
            out += round.shuffledBy(rng).map {it.mixed(rng)}
        }
        return out
    }
}
/** The place of each question among those asked; the latest is the highest. */
internal fun QuizState.ages(): Map<String,Int> = HashMap<String,Int>().also {m->seen.forEachIndexed {i,id->m[id]=i}}

/** Questions made from the mushaf that Najwa carries: thousands of them, each with its verse for a source, and no verse ever altered. */
object QuizMaker {
    enum class Kind { SURAH_OF, NEXT_SURAH, NEXT_VERSE, VERSE_COUNT, JUZ_OF, PLACE }
    private fun kinds(l: QuizLevel) = when(l) {
        QuizLevel.EASY->listOf(Kind.SURAH_OF,Kind.NEXT_SURAH); QuizLevel.MEDIUM->listOf(Kind.SURAH_OF,Kind.NEXT_SURAH,Kind.PLACE)
        QuizLevel.ADVANCED->listOf(Kind.SURAH_OF,Kind.JUZ_OF,Kind.PLACE,Kind.NEXT_VERSE); QuizLevel.EXPERT->listOf(Kind.NEXT_VERSE,Kind.VERSE_COUNT,Kind.SURAH_OF,Kind.JUZ_OF)
    }
    private val known = listOf(2,12,18,19,20,24,31,36,44,48,49,55,56,57,59,61,62,63,66,67,68,71,72,73,74,75,76,77)
    private fun surahs(l: QuizLevel) = when(l) {QuizLevel.EASY->(78..114).toList();QuizLevel.MEDIUM->known;else->(1..114).toList()}
    private fun ar(n: Int) = QuranText.ayaNumber(n)

    fun make(n: Int, level: QuizLevel, m: QuranText, seen: Map<String,Int>, favour: Set<Int>, rng: SeededRandom): List<QuizQuestion> {
        if(n<=0) return emptyList()
        val out = ArrayList<QuizQuestion>(); val ids = HashSet<String>(); var tries = 0; val newest = seen.values.maxOrNull() ?: 0
        // Only surahs this level asks about, and only for the first half.
        val near = surahs(level).filter {it in favour}
        while(out.size<n && tries<700) {
            tries++
            val q = one(kinds(level).pickBy(rng)!!,level,m,rng,if(out.size<n/2 && tries<100) near.pickBy(rng) else null) ?: continue
            // Never asked, if one is found; then one that is not among the forty asked last; and any at all only when there is no other.
            val fits = seen[q.id]?.let {tries>500 || tries>200 && newest-it>=40} ?: true
            if(q.isValid && fits && ids.add(q.id)) out += q
        }
        return out
    }
    /** The verse that follows another in its surah. */
    internal fun next(v: QuranVerse, next: QuranVerse, wrong: List<String>, s: QuranSurah, level: QuizLevel) =
        QuizQuestion("m-v${v.sura}:${v.aya}",QuizTopic.QURAN,level,"ما الآية التي تلي هذه الآية من سورة ${s.name}؟",listOf(next.text)+wrong,0,
            "سورة ${s.name}، الآية ${ar(next.aya)} · مصحف المدينة",verse="${next.sura}:${next.aya}",quote=v.text,scripture=true)
    private fun size(t: String) = t.split(' ').count {it.isNotEmpty()}
    /** One question of this kind, about a surah of the level or the one asked for. */
    internal fun one(kind: Kind, level: QuizLevel, m: QuranText, rng: SeededRandom, surah: Int? = null): QuizQuestion? {
        val list = surahs(level); val n = surah ?: list.pickBy(rng) ?: return null
        val s = m.surahs[n-1]
        fun q(id: String, text: String, right: String, wrong: List<String>, source: String, note: String = "", verse: String? = null, quote: String? = null) =
            QuizQuestion("m-$id",QuizTopic.QURAN,level,text,listOf(right)+wrong,0,source,note,verse,quote)
        return when(kind) {
            Kind.SURAH_OF -> {
                val v = m.verses[s.start+rng.below(s.verses)]
                // Long enough to know, short enough to read, and in one surah only; never the letters that open a surah, nor its name in it.
                if(size(v.text) !in (if(level==QuizLevel.EASY) 2 else 5)..22 || n==1 || !m.once(v.text) || MushafText.key(s.name) in MushafText.key(v.text)) null
                else q("s${v.sura}:${v.aya}","في أي سورة وردت هذه الآية؟",s.name,list.filter {it!=n}.shuffledBy(rng).take(3).map {m.surahs[it-1].name},"سورة ${s.name}، الآية ${ar(v.aya)} · مصحف المدينة",verse="${v.sura}:${v.aya}",quote=v.text)
            }
            Kind.NEXT_SURAH -> if(n>=114) null else {
                val next = m.surahs[n]; val pool = (maxOf(1,n-5)..minOf(114,n+7)).filter {it!=n && it!=n+1}.shuffledBy(rng).take(3)
                q("n$n","ما السورة التي تلي سورة ${s.name} في ترتيب المصحف؟",next.name,pool.map {m.surahs[it-1].name},"ترتيب السور في مصحف المدينة","سورة ${s.name} هي السورة ${ar(n)}، وسورة ${next.name} هي السورة ${ar(n+1)}.",verse="${n+1}:1")
            }
            Kind.PLACE -> q("p$n","ما رقم سورة ${s.name} في ترتيب المصحف؟",ar(n),near(n,1..114,rng).map(::ar),"ترتيب السور في مصحف المدينة",verse="$n:1")
            Kind.VERSE_COUNT -> q("c$n","كم عدد آيات سورة ${s.name} في مصحف المدينة؟",ar(s.verses),near(s.verses,3..286,rng).map(::ar),"مصحف المدينة (العدّ الكوفي)",verse="$n:1")
            Kind.JUZ_OF -> {
                val exact = (1..30).last {m.verseOfJuz(it)<=s.start}
                q("j$n","في أي جزء تبدأ سورة ${s.name}؟",ar(exact),near(exact,1..30,rng).map(::ar),"تجزئة مصحف المدينة",verse="$n:1")
            }
            Kind.NEXT_VERSE -> {
                if(s.verses<8) return null
                val i = s.start+rng.below(s.verses-1); val v = m.verses[i]; val next = m.verses[i+1]
                fun fits(t: String) = size(t) in 3..13 && m.once(t)
                if(!fits(v.text) || !fits(next.text)) return null
                val near = (maxOf(s.start,i-8) until minOf(s.start+s.verses,i+10)).filter {it!=i && it!=i+1 && fits(m.verses[it].text)}.shuffledBy(rng).take(3)
                if(near.size<3) null else next(v,next,near.map {m.verses[it].text},s,level)
            }
        }
    }
    private fun near(n: Int, range: IntRange, rng: SeededRandom): List<Int> {
        val step = maxOf(1,n/25)
        return ((n-6*step)..(n+6*step)).filter {it!=n && it in range && (it-n)%step==0}.shuffledBy(rng).take(3)
    }
}
