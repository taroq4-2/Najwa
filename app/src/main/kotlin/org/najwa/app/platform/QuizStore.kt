package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.*

/** Questions being answered. A test, a review, a practice and a family's challenge each wait on the phone until they are finished or ended. */
data class QuizRun(
    val kind: Kind,val level: QuizLevel,val questions: List<QuizQuestion>,
    /** Seconds for each question; 0 for none. */
    val seconds: Int=0,
    /** The day of a question of the day. */
    val day: String?=null,
    /** Who answers in turn, for a family's challenge. */
    val players: List<String>?=null,
    /** The surah asked about; null in MUSHAF for the pages being memorised. */
    val surah: Int?=null,
    /** The lesson of «بصيرة» asked about. */
    val lesson: String?=null,
    /** The subjects chosen for a test: its certificate names them. */
    val topics: List<QuizTopic>?=null,
    val at: Int=0,val answers: List<QuizAnswer> =emptyList(),
    /** Seconds spent answering; reading a source is never counted. */
    val spent: Double=0.0,
    /** What was left for this question when it was put aside. */
    val left: Double?=null,
) {
    enum class Kind {TEST,REVIEW,DAILY,PRACTICE,FAMILY,MUSHAF,LESSON,CHILDREN,/** A parent's own; its lesson is one of [KidsStore]. */ OWN;val id get()=name.lowercase(java.util.Locale.ROOT)}
    val question get()=questions[at]
    val answer get()=answers.getOrNull(at)
    val isLast get()=at>=questions.lastIndex
    val isValid get()=at in questions.indices && questions.size<=40 && answers.size in at..at+1 && spent.isFinite() && spent>=0 && questions.all {it.isValid} &&
        (kind==Kind.FAMILY)==(players!=null) && (players==null || players.size in QuizFamily.PEOPLE && questions.size%players.size==0)
    /** Whose turn it is, by place. */
    val player get()=players?.let {at%it.size}
}

/** The questions packed in the app, and everything the challenge keeps on the phone. The same words for the same things as on the iPhone. */
object QuizStore {
    const val FILE="quiz.json"
    private const val RUNS="quiz-runs.json"
    private const val ASSET="learn/quiz.json"
    /** Every subject there is was known when this was written: whoever had them all before there were more has them all still. */
    private const val MARK="of9"
    private val FIRST=setOf(QuizTopic.QURAN,QuizTopic.AQEEDAH,QuizTopic.HADITH,QuizTopic.FIQH,QuizTopic.SEERAH,QuizTopic.ADAB)

    fun bank(context: Context)=bank(JSONArray(context.assets.open(ASSET).use {it.readBytes()}.toString(Charsets.UTF_8)))
    fun bank(a: JSONArray)=QuizBank(a.objects().mapNotNull {runCatching {question(it)}.getOrNull()})

    fun load(context: Context)=runCatching {JsonFile(context,FILE).read()}.getOrNull()?.let(::state) ?: QuizState()
    fun save(context: Context,s: QuizState)=JsonFile(context,FILE).write(json(s))
    /** One that cannot be read (from a newer version, say) does not take the others with it. */
    fun runs(context: Context): Map<QuizRun.Kind,QuizRun> =runCatching {JsonFile(context,RUNS).read()}.getOrNull()?.optJSONArray("list")?.objects().orEmpty()
        .mapNotNull {runCatching {run(it)}.getOrNull()?.takeIf(QuizRun::isValid)}.associateBy {it.kind}
    /** The question of the day is the same whenever it is opened: it needs no keeping. */
    fun saveRuns(context: Context,runs: Map<QuizRun.Kind,QuizRun>)=JsonFile(context,RUNS).write(JSONObject().put("list",JSONArray(runs.values.filter {it.kind!=QuizRun.Kind.DAILY}.map(::json))))

    // ── A question, an answer, a result ──
    private fun level(o: JSONObject,key: String)=QuizLevel.of(o.getInt(key))!!
    fun question(o: JSONObject)=QuizQuestion(o.getString("id"),QuizTopic.of(o.getString("t"))!!,level(o,"l"),o.getString("q"),o.getJSONArray("o").strings(),o.getInt("a"),o.getString("s"),
        o.optString("n"),o.text("v"),o.text("u"),o.optBoolean("z"),o.text("k"),o.optInt("kid")==1,o.text("x"),o.text("w"))
    fun json(q: QuizQuestion): JSONObject=JSONObject().put("id",q.id).put("t",q.topic.id).put("l",q.level.number).put("q",q.text).put("o",JSONArray(q.options)).put("a",q.answer).put("s",q.source).put("n",q.note).also {o->
        q.verse?.let {o.put("v",it)};q.quote?.let {o.put("u",it)};if(q.scripture)o.put("z",true);q.lesson?.let {o.put("k",it)};if(q.kid)o.put("kid",1);q.proof?.let {o.put("x",it)};q.link?.let {o.put("w",it)}
    }
    private fun json(a: QuizAnswer): JSONObject=JSONObject().put("question",json(a.question)).also {o->a.chosen?.let {o.put("chosen",it)}}
    private fun answer(o: JSONObject)=QuizAnswer(question(o.getJSONObject("question")),if(o.isNull("chosen")) null else o.getInt("chosen"))
    private fun topics(a: JSONArray)=a.strings().mapNotNull(QuizTopic::of)
    private fun millis(o: JSONObject,key: String)=o.getDouble(key).also {require(it.isFinite())}.let {Math.round(it*1000)}
    private fun json(r: QuizResult): JSONObject=JSONObject().put("id",r.id).put("date",r.date/1000.0).put("level",r.level.number).put("name",r.name).put("answers",JSONArray(r.answers.map(::json))).put("seconds",r.seconds).also {o->
        r.look?.let {o.put("look",it)};r.chosen?.let {o.put("chosen",JSONArray(it.map(QuizTopic::id)))}
    }
    private fun result(o: JSONObject)=QuizResult(o.getString("id"),millis(o,"date"),level(o,"level"),o.optString("name"),o.getJSONArray("answers").objects().map(::answer),o.optInt("seconds"),o.text("look"),o.optJSONArray("chosen")?.let(::topics))
    private fun json(c: QuizCompletion): JSONObject=JSONObject().put("id",c.id).put("date",c.date/1000.0).put("name",c.name).put("owner",c.owner).put("steps",JSONArray(c.steps.map {s->
        JSONObject().put("result",s.result).put("level",s.level.number).put("percent",s.percent).put("date",s.date/1000.0).also {o->s.subjects?.let {o.put("subjects",JSONArray(it.map(QuizTopic::id)))}}
    })).also {o->c.look?.let {o.put("look",it)}}
    private fun completion(o: JSONObject)=QuizCompletion(o.getString("id"),millis(o,"date"),o.optString("name"),o.optString("owner"),o.getJSONArray("steps").objects().map {s->
        QuizCompletion.Step(s.getString("result"),level(s,"level"),s.getInt("percent"),millis(s,"date"),s.optJSONArray("subjects")?.let(::topics))
    },o.text("look"))
    private fun json(r: QuizRun): JSONObject=JSONObject().put("kind",r.kind.id).put("level",r.level.number).put("questions",JSONArray(r.questions.map(::json))).put("seconds",r.seconds).put("at",r.at).put("answers",JSONArray(r.answers.map(::json))).put("spent",r.spent).also {o->
        r.day?.let {o.put("day",it)};r.players?.let {o.put("players",JSONArray(it))};r.surah?.let {o.put("surah",it)};r.lesson?.let {o.put("lesson",it)};r.topics?.let {o.put("topics",JSONArray(it.map(QuizTopic::id)))};r.left?.let {o.put("left",it)}
    }
    private fun run(o: JSONObject)=QuizRun(QuizRun.Kind.entries.first {it.id==o.getString("kind")},level(o,"level"),o.getJSONArray("questions").objects().map(::question),o.optInt("seconds"),o.text("day"),o.optJSONArray("players")?.strings(),
        if(o.has("surah")) o.getInt("surah") else null,o.text("lesson"),o.optJSONArray("topics")?.let(::topics),o.getInt("at"),o.getJSONArray("answers").objects().map(::answer),o.optDouble("spent",0.0),if(o.has("left")) o.getDouble("left") else null)

    // ── The state ──
    fun json(s: QuizState): JSONObject=JSONObject().put("name",s.name).put("level",s.level.number).put("count",s.count).put("seconds",s.seconds).put("topics",JSONArray(s.topics.map(QuizTopic::id).sorted()+MARK))
        .put("seen",JSONArray(s.seen)).put("missed",JSONArray(s.missed.map(::json))).put("results",JSONArray(s.results.map(::json))).put("look",s.look).put("completions",JSONArray(s.completions.map(::json)))
        .put("daily",JSONObject(s.daily.mapKeys {it.key.toString()})).put("tally",JSONObject().also {o->s.tally.forEach {(t,n)->o.put(t.id,JSONArray(listOf(n.first,n.second)))}})
        .put("memory",JSONObject().also {o->s.memory.forEach {(id,m)->o.put(id,JSONObject().put("t",m.topic.id).put("l",m.level.number).put("s",m.step).put("d",m.due))}})
        .put("family",JSONObject().put("names",JSONArray(s.family.names)).put("level",s.family.level.number).put("each",s.family.each))
    /** Reads what it can and leaves the rest: one thing that is wrong, or from a newer version, never costs the others. */
    fun state(o: JSONObject): QuizState {
        val none=QuizState()
        fun <T> part(other: T,read: ()->T): T=runCatching(read).getOrDefault(other)
        fun <T> list(key: String,one: (JSONObject)->T)=o.optJSONArray(key)?.objects().orEmpty().mapNotNull {runCatching {one(it)}.getOrNull()}
        val names=o.optJSONArray("topics")?.strings();val known=names.orEmpty().mapNotNull(QuizTopic::of).toSet()
        val memory=o.optJSONObject("memory");val tally=o.optJSONObject("tally");val daily=o.optJSONObject("daily");val family=o.optJSONObject("family")
        return QuizState(
            name=o.text("name").orEmpty(),level=part(none.level) {level(o,"level")},count=o.optInt("count",none.count),seconds=o.optInt("seconds"),
            topics=if(names==null || MARK !in names && known==FIRST) none.topics else known,
            seen=o.optJSONArray("seen")?.strings().orEmpty(),missed=list("missed",::question),results=list("results",::result),look=o.text("look") ?: none.look,completions=list("completions",::completion),
            daily=daily?.keys()?.asSequence()?.mapNotNull {k->LearnStore.day(k)?.let {d->(daily.opt(k) as? Boolean)?.let {d to it}}}?.toMap().orEmpty(),
            tally=tally?.keys()?.asSequence()?.mapNotNull {k->QuizTopic.of(k)?.let {t->runCatching {tally.getJSONArray(k).let {it.getInt(0) to it.getInt(1)}}.getOrNull()?.let {t to it}}}?.toMap().orEmpty(),
            memory=memory?.keys()?.asSequence()?.mapNotNull {k->runCatching {memory.getJSONObject(k).let {m->QuizMemory(QuizTopic.of(m.getString("t"))!!,level(m,"l"),m.getInt("s"),m.getInt("d"))}}.getOrNull()?.let {k to it}}?.toMap().orEmpty(),
            family=if(family==null) none.family else QuizFamily(family.optJSONArray("names")?.strings() ?: none.family.names,part(none.family.level) {level(family,"level")},family.optInt("each",none.family.each)),
        ).sanitized()
    }
}

/** The question of the day in an alert. */
object QuizReminder {
    /** The alert's words; null when that day's question is already answered. */
    fun words(context: Context,day: java.time.LocalDate,p: Preferences): String? {
        if(day in QuizStore.load(context).daily)return null
        // A question about a verse needs its verse in the mushaf's script, which an alert cannot draw.
        return runCatching {QuizStore.bank(context).daily(day)}.getOrNull()?.takeIf {it.quote==null && !it.scripture}?.let {Phrases.render(it.text,p.digits,"ar")} ?: context.prayerLanguage().say(org.najwa.app.R.string.quiz_reminder_text)
    }
    /** Answered, wherever it was opened from: its alert goes at once. */
    fun answered(context: Context) {runCatching {context.getSystemService(android.app.NotificationManager::class.java).cancel(reminderId(Reminder.QUIZ))}}
}
