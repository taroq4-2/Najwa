package org.najwa.core

// What is earned in the challenge and kept: which results stay, the certificate for all four levels, and how one gets on with time.

/** The number of a document, short enough to read aloud and always the same for the same document, on both platforms. */
object QuizSerial {
    fun of(id: String): String {
        var h = 0xCBF29CE484222325uL
        for(b in id.toByteArray(Charsets.UTF_8)) h = (h xor (b.toInt() and 255).toULong())*0x100000001B3uL
        return "NJ-"+(0 until 8).map {LETTERS[((h shr (it*5)) and 31uL).toInt()]}.joinToString("")
    }
    private const val LETTERS = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
}
/** The templates of a certificate, all in Najwa's own colours. */
enum class QuizLook { WOVEN, NIGHT, SERENE
    ; val id get() = name.lowercase(java.util.Locale.ROOT); companion object { fun of(id: String?) = entries.firstOrNull {it.id==id} ?: WOVEN } }

/** The certificate for having passed all four levels. It keeps its own dates and percentages, so it stays as it was issued. */
data class QuizCompletion(
    val id: String, val date: Long, val name: String,
    /** Whose results these are, as the name was when it was issued: a correction of the name never issues it twice. */
    val owner: String, val steps: List<Step>, val look: String? = null,
) {
    /** One level: the result it rests on, and what its test was about (null in certificates older than this). */
    data class Step(val result: String, val level: QuizLevel, val percent: Int, val date: Long, val subjects: List<QuizTopic>? = null) { val serial get() = QuizSerial.of(result) }
    val serial get() = QuizSerial.of(id)
    /** The mean of the four, for its grade. */
    val percent get() = if(steps.isEmpty()) 0 else Math.round(steps.sumOf {it.percent}/steps.size.toDouble()).toInt()
    val grade get() = QuizGrade.of(percent)
    val isValid get() = steps.map {it.level}==QuizLevel.entries && steps.all {it.percent in 60..100}
    companion object {
        fun of(results: Collection<QuizResult>, name: String, date: Long): QuizCompletion {
            val sorted = results.sortedBy {it.level}
            return QuizCompletion("all-"+sorted.joinToString("+") {it.id},date,name,nameKey(name),sorted.map {Step(it.id,it.level,it.percent,it.date,it.subjects)})
        }
    }
}
/** Names that differ only in spaces, marks or capitals are one person's. */
fun nameKey(name: String): String {
    val plain = java.text.Normalizer.normalize(name,java.text.Normalizer.Form.NFKD).filter {c->
        Character.getType(c).let {it!=Character.NON_SPACING_MARK.toInt() && it!=Character.FORMAT.toInt()}}
    return plain.lowercase(java.util.Locale.ROOT).split(Regex("\\s+")).filter {it.isNotEmpty()}.joinToString(" ")
}

/** The last sixty tests, and before them the certificates: what was earned is not pushed out by practice. */
internal fun kept(all: List<QuizResult>): List<QuizResult> {
    if(all.size<=60) return all
    val recent = all.takeLast(60); val before = all.dropLast(60).filter {it.passed}
    if(before.size<=40) return before+recent
    // The best of each level lights its orbit, and carries the certificate for all four.
    val best = QuizLevel.entries.mapNotNull {bestOf(it,all)?.id}.toSet(); val old = before.filter {it.id in best}.map {it.id}
    val stay = before.filter {it.id !in best}.takeLast(40-old.size).map {it.id}.toSet()+old
    return before.filter {it.id in stay}+recent
}
/** The highest, and the earliest of equals. */
private fun bestOf(level: QuizLevel, list: List<QuizResult>) = list.filter {it.level==level}.maxByOrNull {it.percent}

/** What was passed, the latest first. */
val QuizState.certificates get() = results.filter {it.passed}.reversed()
/** The best passed result of each level for one person. A result without a name is counted for whoever holds the phone. */
fun QuizState.passedBy(name: String): Map<QuizLevel,QuizResult> {
    val k = nameKey(name); val mine = results.filter {it.passed && (nameKey(it.name)==k || it.name.isEmpty())}
    return QuizLevel.entries.mapNotNull {l->bestOf(l,mine)?.let {l to it}}.toMap()
}
/** Issues the certificate for all four levels to each person who has passed them and holds none yet. */
fun QuizState.withCompletions(date: Long): QuizState {
    val names = results.reversed().filter {it.passed && it.name.isNotEmpty()}.map {it.name}.distinctBy(::nameKey).reversed().ifEmpty {listOf("")}
    val out = completions.toMutableList()
    for(n in names) {
        val set = passedBy(n)
        if(set.size<QuizLevel.entries.size) continue
        val c = QuizCompletion.of(set.values,n,date).copy(look=look)
        if(out.none {it.owner==c.owner || it.id==c.id}) out += c
    }
    return copy(completions=out.takeLast(12))
}
/** A name for one result. The certificate for all four levels that waited for a name takes it too, and this may be what another one was waiting for. */
fun QuizState.sign(id: String, name: String, date: Long): QuizState {
    if(results.none {it.id==id}) return this
    val waiting = completions.indexOfFirst {c->c.name.isEmpty() && c.steps.any {it.result==id}}
    return copy(results=results.map {if(it.id==id) it.copy(name=name) else it},
        completions=completions.mapIndexed {i,c->if(i==waiting) c.copy(name=name,owner=nameKey(name)) else c}).withCompletions(date)
}
/** Better results since: what a newer certificate would hold. Null when there is nothing to gain. */
fun QuizState.better(c: QuizCompletion, date: Long): QuizCompletion? {
    val set = passedBy(if(results.any {nameKey(it.name)==c.owner}) c.owner else c.name)
    if(set.size<QuizLevel.entries.size || QuizLevel.entries.any {l->set.getValue(l).percent<(c.steps.firstOrNull {it.level==l}?.percent ?: 0)}) return null
    val n = QuizCompletion.of(set.values,c.name,date).copy(owner=c.owner,look=c.look)
    return n.takeIf {it.percent>c.percent && completions.none {o->o.id==it.id}}
}

/** How one gets on with time, told only when there is enough to tell. */
class QuizProgress(results: List<QuizResult>, level: QuizLevel) {
    data class Point(val id: String, val turn: Int, val percent: Int, val date: Long)
    /** One subject, before and lately, in hundredths. */
    data class Topic(val topic: QuizTopic, val before: Int, val lately: Int, val asked: Int)
    val points = results.filter {it.level==level}.takeLast(20).mapIndexed {i,r->Point(r.id,i+1,r.percent,r.date)}
    val isLine get() = points.size>=ENOUGH
    /** The mean of the first three and of the last three, once they are different tests. */
    val change: Pair<Int,Int>? get() = if(points.size<6) null else mean(points.take(3)) to mean(points.takeLast(3))
    private fun mean(p: List<Point>) = Math.round(p.sumOf {it.percent}/p.size.toDouble()).toInt()
    companion object {
        /** A line is drawn from this many tests on. */
        const val ENOUGH = 3
        /** Questions needed in each half of a subject before the two are compared. */
        const val HALF = 6
        /** The levels that were tried, in their order. */
        fun levels(results: List<QuizResult>) = QuizLevel.entries.filter {l->results.any {it.level==l}}
        /** Each subject's older half of questions beside its newer one, at one level so that harder questions are never read as a loss. */
        fun topics(results: List<QuizResult>, level: QuizLevel): List<Topic> {
            val asked = results.filter {it.level==level}.flatMap {it.answers}
            return QuizTopic.entries.mapNotNull {t->
                val a = asked.filter {it.question.topic==t}; val cut = a.size/2
                fun share(l: List<QuizAnswer>) = Math.round(l.count {it.right}*100.0/l.size).toInt()
                if(cut<HALF) null else Topic(t,share(a.take(cut)),share(a.drop(cut)),a.size)
            }
        }
    }
}
