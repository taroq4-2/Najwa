package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.*
import java.time.LocalDate
import java.util.concurrent.Executors

/** What is kept of the lessons and the challenge is written one after another, away from the page. */
internal val learnExecutor=Executors.newSingleThreadExecutor {Thread(it,"najwa-learn").apply {isDaemon=true}}

internal fun JSONArray.objects()=(0 until length()).mapNotNull(::optJSONObject)
internal fun JSONArray.strings()=(0 until length()).mapNotNull {i->opt(i) as? String}
internal fun JSONObject.text(key: String)=(opt(key) as? String)

/** The lessons of «بصيرة» as they are packed in the app, and what has been read of them. */
/** Waits until what was asked to be kept is on the phone: a backup holds the last answer too. */
fun learnSettled() {runCatching {learnExecutor.submit {}.get(3,java.util.concurrent.TimeUnit.SECONDS)}}

object LearnStore {
    const val FILE="learn.json"
    private const val ASSET="learn/learn.json"

    fun library(context: Context)=parse(JSONObject(context.assets.open(ASSET).use {it.readBytes()}.toString(Charsets.UTF_8)))
    fun parse(o: JSONObject): LearnLibrary {
        val doors=o.getJSONArray("doors").objects().map {d->
            LearnDoor(d.getString("id"),d.getString("title"),d.optString("line"),d.optString("symbol"),d.getJSONArray("branches").objects().map {b->
                LearnBranch(b.getString("id"),b.getString("title"),b.optString("line"),b.getJSONArray("lessons").objects().mapNotNull {runCatching {lesson(it)}.getOrNull()})
            })
        }
        val grades=o.optJSONObject("grades")
        return LearnLibrary(doors,grades?.keys()?.asSequence()?.associateWith {grades.getString(it)}.orEmpty())
    }
    private fun lesson(o: JSONObject)=Lesson(o.getString("id"),o.getString("title"),o.optString("kid"),
        o.getJSONArray("body").objects().map {b->LearnBlock(b.text("p"),b.optJSONArray("l")?.strings().orEmpty(),b.optJSONArray("r")?.strings().orEmpty(),b.text("v"),b.text("w"),b.text("h"),b.text("x"),b.text("by"),b.text("q"))},
        o.optString("do"),o.optJSONArray("src")?.objects().orEmpty().map {s->LearnBook(s.optString("b"),s.optString("a"),s.optString("w"),s.text("u"))})

    fun load(context: Context)=runCatching {JsonFile(context,FILE).read()}.getOrNull()?.let(::state) ?: LearnState()
    fun save(context: Context,s: LearnState)=JsonFile(context,FILE).write(json(s))
    fun json(s: LearnState): JSONObject=JSONObject().put("done",JSONObject(s.done.mapValues {it.value.toString()})).put("saved",JSONArray(s.saved)).put("kids",s.kids).also {o->s.last?.let {o.put("last",it)}}
    /** Something wrong in one part costs that part only. */
    fun state(o: JSONObject): LearnState {
        val done=o.optJSONObject("done")
        return LearnState(done?.keys()?.asSequence()?.mapNotNull {id->day(done.text(id))?.let {id to it}}?.toMap().orEmpty(),
            o.optJSONArray("saved")?.strings().orEmpty(),o.text("last"),o.optBoolean("kids")).sanitized()
    }
    internal fun day(text: String?)=text?.let {runCatching {LocalDate.parse(it)}.getOrNull()}
}
