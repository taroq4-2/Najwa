package org.najwa.core

import java.time.LocalDate

// «بصيرة»: learning one's religion by doors, branches and short lessons. Every statement carries where it comes from.

/** Where a statement comes from: a verse, a hadith by its number, or a book. */
sealed interface LearnRef {
    data class Verse(val sura: Int, val from: Int, val to: Int): LearnRef
    data class Hadith(val book: String, val number: Int): LearnRef
    /** An item of the lesson's own list of books. */
    data class Source(val index: Int): LearnRef
    companion object {
        private val VERSE = Regex("(\\d{1,3}):(\\d{1,3})(?:-(\\d{1,3}))?(?:/[\\d-]+)?")
        private val HADITH = Regex("([a-z]+):(\\d{1,6})")
        /** "4:103", "4:103-105", "4:103/14-20" (a part of it), "muslim:8", "s0". */
        fun of(text: String): LearnRef? {
            Regex("s(\\d{1,4})").matchEntire(text)?.let {return Source(it.groupValues[1].toInt())}
            VERSE.matchEntire(text)?.let {m->
                val s = m.groupValues[1].toInt(); val a = m.groupValues[2].toInt(); val b = m.groupValues[3].toIntOrNull() ?: a
                return if(s in 1..114 && a>=1 && b>=a) Verse(s,a,b) else null
            }
            return HADITH.matchEntire(text)?.let {m->
                val n = m.groupValues[2].toInt()
                if(m.groupValues[1] in HADITH_BOOKS && n>0) Hadith(m.groupValues[1],n) else null
            }
        }
    }
}
/** The six books, as they are cited. */
val HADITH_BOOKS = setOf("bukhari","muslim","abudawud","tirmidhi","nasai","ibnmajah")

/** Only a secure page is ever opened. */
fun securePage(url: String?): String? = url?.takeIf {
    runCatching {java.net.URI(it)}.getOrNull()?.let {u->u.scheme=="https" && !u.host.isNullOrEmpty()}==true
}
/** A book a lesson was learnt from: opened and read, with the page. */
data class LearnBook(val book: String, val author: String, val place: String, val url: String? = null) { val page get() = securePage(url) }

/** One piece of a lesson: words, points, a verse, or a hadith. */
data class LearnBlock(
    val text: String? = null, val points: List<String> = emptyList(), val refs: List<String> = emptyList(),
    /** "sura:aya" or "sura:aya-aya", and which of its words ("14-20"). */
    val verse: String? = null, val words: String? = null,
    val hadith: String? = null, val quote: String? = null, val narrator: String? = null,
    /** Words of a Companion or an imam, exactly as their book prints them; [narrator] says whose they are. */
    val saying: String? = null,
) {
    val isValid: Boolean get() {
        if(verse!=null) return LearnRef.of(verse) is LearnRef.Verse
        if(hadith!=null) return LearnRef.of(hadith) is LearnRef.Hadith && !quote.isNullOrEmpty()
        if(!saying.isNullOrEmpty() && narrator.isNullOrEmpty()) return false
        return (!text.isNullOrEmpty() || points.isNotEmpty() || !saying.isNullOrEmpty()) && refs.isNotEmpty() && refs.all {LearnRef.of(it)!=null}
    }
}
data class Lesson(
    val id: String, val title: String,
    /** Said to a child, in a line or two. */
    val kid: String,
    val body: List<LearnBlock>,
    /** One small thing to do today. */
    val act: String,
    val books: List<LearnBook> = emptyList(),
) {
    val isValid get() = id.isNotEmpty() && title.isNotEmpty() && body.isNotEmpty() && body.all {it.isValid}
    /** Minutes to read it, calmly. */
    val minutes: Int get() {
        fun n(s: String) = s.split(' ').count {it.isNotEmpty()}
        val words = body.sumOf {b->n(b.text ?: b.quote ?: b.saying ?: b.points.joinToString(" "))+(if(b.verse==null) 0 else 18)}+n(kid)+n(act)
        return maxOf(1,Math.round(words/130.0).toInt())
    }
    /** Every reference of the lesson, once, in the order it is met. */
    val allRefs: List<String> get() {
        val seen = HashSet<String>(); val out = ArrayList<String>()
        for(b in body) for(r in listOfNotNull(b.verse,b.hadith)+b.refs) if(seen.add(r.substringBefore('/'))) out += r
        for(i in books.indices) if(seen.add("s$i")) out += "s$i"
        return out
    }
}
data class LearnBranch(val id: String, val title: String, val line: String, val lessons: List<Lesson>)
data class LearnDoor(val id: String, val title: String, val line: String, val symbol: String, val branches: List<LearnBranch>) {
    val lessons get() = branches.flatMap {it.lessons}
}
/** The doors that belong together stand together under one heading; one that no heading names stands with the last. */
data class LearnShelf(val id: String, val doors: List<LearnDoor>) {
    companion object {
        val ALL = listOf(
            "faith" to listOf("asma","islam","tawhid","iman","anbiya"), "word" to listOf("quran","suwar","hadith","nawawi"), "prophet" to listOf("seerah","shamail","sahaba"),
            "worship" to listOf("tahara","salah","sawm","hajj","muamalat"), "heart" to listOf("adab","qulub","dhikr"), "people" to listOf("walidayn","usra","ikhwa","suhba","mara"),
            "after" to listOf("akhira","qabr","janna","nar"))
        fun of(doors: List<LearnDoor>): List<LearnShelf> {
            val named = ALL.flatMap {it.second}.toSet()
            return ALL.mapIndexed {i,(id,ids)->LearnShelf(id,doors.filter {it.id in ids || i==ALL.lastIndex && it.id !in named})}.filter {it.doors.isNotEmpty()}
        }
    }
}

/** All the doors, read once from the app's own file. A lesson that does not say where it comes from is left out. */
class LearnLibrary(all: List<LearnDoor>, /** How scholars graded the hadiths outside the two Sahihs: "tirmidhi:2516" → «صحيح». */ val grades: Map<String,String> = emptyMap()) {
    val doors: List<LearnDoor>
    private class Place(val door: LearnDoor, val branch: LearnBranch, val lesson: Lesson)
    private val places = HashMap<String,Place>()
    /** Lesson ids, in the order of the doors. */
    val order: List<String>
    init {
        val seen = HashSet<String>()
        doors = all.mapNotNull {d->
            val branches = d.branches.mapNotNull {b->b.copy(lessons=b.lessons.filter {it.isValid && seen.add(it.id)}).takeIf {it.lessons.isNotEmpty()}}
            if(branches.isEmpty()) null else d.copy(branches=branches)
        }
        val ids = ArrayList<String>()
        for(d in doors) for(b in d.branches) for(l in b.lessons) {places[l.id] = Place(d,b,l);ids += l.id}
        order = ids
    }
    fun lesson(id: String) = places[id]?.lesson
    fun door(id: String) = places[id]?.door
    fun branch(id: String) = places[id]?.branch
    /** The lesson after this one, through the branches and then the doors. */
    fun after(id: String) = order.indexOf(id).takeIf {it>=0}?.let {order.getOrNull(it+1)}?.let(::lesson)
    /** What to read next: one opened and not finished, else the first not read after the last one read, else the first not read at all. */
    fun next(s: LearnState): Lesson? {
        val i = s.last?.let(order::indexOf) ?: -1
        if(i<0) return order.firstOrNull {it !in s.done}?.let(::lesson)
        val last = order[i]
        if(last !in s.done) return lesson(last)
        // Within its own door first: a door begun is finished.
        val rest = order.drop(i+1)+order.take(i); val own = door(last)?.id
        return (rest.firstOrNull {it !in s.done && door(it)?.id==own} ?: rest.firstOrNull {it !in s.done})?.let(::lesson)
    }
    fun progress(d: LearnDoor, s: LearnState) = d.lessons.let {l->l.count {it.id in s.done} to l.size}

    /** Every lesson's words as they are searched, made at the first search: the page asks again at each letter typed. */
    private val keys by lazy {
        order.map {id->
            val p = places.getValue(id); val l = p.lesson
            val words = listOf(l.title,p.branch.title,p.door.title,l.kid)+l.body.map {b->listOfNotNull(b.text,b.points.joinToString(" "),b.quote,b.saying,b.saying?.let {b.narrator}).joinToString(" ")}
            Triple(id,MushafText.key(l.title),MushafText.key(words.joinToString(" ")))
        }
    }
    /** Lessons that hold every word asked for, those with it in their title first. */
    fun search(query: String, limit: Int = 60): List<Lesson> {
        val words = MushafText.key(query).split(' ').filter {it.isNotEmpty()}
        if(words.isEmpty()) return emptyList()
        val (first,rest) = keys.filter {k->words.all {it in k.third}}.partition {k->words.all {it in k.second}}
        return (first+rest).take(limit).mapNotNull {lesson(it.first)}
    }
}

/** What the person has read in «بصيرة», kept on the phone. */
data class LearnState(
    /** Lessons finished, and the day of each. */
    val done: Map<String,LocalDate> = emptyMap(),
    /** Lessons kept to come back to, the latest last. */
    val saved: List<String> = emptyList(),
    /** The lesson last opened. */
    val last: String? = null,
    /** Told to a child: the short words first. */
    val kids: Boolean = false,
) {
    fun sanitized(): LearnState {
        fun ok(id: String) = id.length in 1..40
        return copy(done=done.filterKeys(::ok).let {d->if(d.size<=2_000) d else d.entries.sortedWith(compareBy({it.value},{it.key})).takeLast(2_000).associate {it.key to it.value}},
            saved=saved.filter(::ok).distinct().takeLast(500),last=last?.takeIf(::ok))
    }
    fun finish(id: String, day: LocalDate) = copy(done=if(id in done) done else done+(id to day),last=id)
    fun toggleSaved(id: String) = copy(saved=if(id in saved) saved-id else saved+id)
    fun today(day: LocalDate) = done.values.count {it==day}
}
