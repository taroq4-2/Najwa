package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.QuizLevel
import org.najwa.core.QuizQuestion
import org.najwa.core.QuizTopic
import java.util.UUID

/** One question of a parent's own: two to four answers, and what is said after it. */
data class KidsQuestion(val id: String=UUID.randomUUID().toString(),val text: String="",val options: List<String> = listOf("",""),val answer: Int=0,val note: String="",val source: String="") {
    val filled get()=options.map {it.trim()}.filter {it.isNotEmpty()}
    val isReady get()=text.isNotBlank() && filled.size>=2 && filled.toSet().size==filled.size && options.getOrNull(answer)?.isNotBlank()==true
    fun sanitized()=copy(id=id.take(60).ifEmpty {UUID.randomUUID().toString()},text=text.trim().take(400),options=options.take(MOST).map {it.trim().take(160)},answer=answer.coerceIn(0,MOST-1),note=note.trim().take(600),source=source.trim().take(200))
    /** As the challenge asks it. Its name tells that it is not one of Najwa's: it is never graded or remembered among them. */
    fun asQuestion(): QuizQuestion {
        val kept=options.withIndex().filter {it.value.isNotBlank()}
        return QuizQuestion(QuizQuestion.OWN+id,QuizTopic.ADAB,QuizLevel.EASY,text,kept.map {it.value.trim()},kept.indexOfFirst {it.index==answer}.coerceAtLeast(0),source,note)
    }
    companion object {const val MOST=4}
}
/** A lesson of a parent's own: what the child reads or is told first, then its questions. */
data class KidsLesson(val id: String=UUID.randomUUID().toString(),val title: String="",val text: String="",val sign: String="star",val tone: Int=0,val questions: List<KidsQuestion> = emptyList(),/** The most stars lit in it. */ val stars: Int=0) {
    val ready get()=questions.filter {it.isReady}
    fun sanitized()=copy(id=id.take(60).ifEmpty {UUID.randomUUID().toString()},title=title.trim().take(60),text=text.trim().take(6000),sign=sign.take(30),tone=tone.coerceIn(0,5),questions=questions.take(MOST_QUESTIONS).map {it.sanitized()}.distinctBy {it.id},stars=stars.coerceIn(0,3))
    companion object {const val MOST_QUESTIONS=60}
}

/** The lessons and questions a parent or a teacher made for their children. They stay on the phone, and travel with the backup. */
object KidsStore {
    const val FILE="kids-lessons.json"
    const val MOST=60
    /** Asked in one sitting. */
    const val SITTING=20
    private fun file(context: Context)=JsonFile(context,FILE)
    @Synchronized fun all(context: Context): List<KidsLesson> = runCatching {
        val a=file(context).read()?.optJSONArray("lessons") ?: return emptyList()
        (0 until a.length()).mapNotNull {i->runCatching {lesson(a.getJSONObject(i))}.getOrNull()}.distinctBy {it.id}.take(MOST)
    }.getOrDefault(emptyList())
    fun find(context: Context,id: String?)=all(context).firstOrNull {it.id==id}
    @Synchronized fun save(context: Context,l: KidsLesson) {
        val list=all(context);val n=l.sanitized();write(context,if(list.any {it.id==n.id}) list.map {if(it.id==n.id) n else it} else (list+n).take(MOST))
    }
    @Synchronized fun delete(context: Context,id: String)=write(context,all(context).filterNot {it.id==id})
    @Synchronized fun lit(context: Context,id: String,stars: Int) {find(context,id)?.let {if(stars>it.stars)save(context,it.copy(stars=stars))}}
    private fun write(context: Context,list: List<KidsLesson>)=file(context).write(JSONObject().put("version",1).put("lessons",JSONArray(list.map(::json))))

    fun json(l: KidsLesson): JSONObject=JSONObject().put("id",l.id).put("title",l.title).put("text",l.text).put("sign",l.sign).put("tone",l.tone).put("stars",l.stars).put("questions",JSONArray(l.questions.map {q->
        JSONObject().put("id",q.id).put("q",q.text).put("o",JSONArray(q.options)).put("a",q.answer).put("n",q.note).put("s",q.source)}))
    fun lesson(o: JSONObject): KidsLesson {
        val a=o.optJSONArray("questions") ?: JSONArray()
        return KidsLesson(o.optString("id"),o.optString("title"),o.optString("text"),o.optString("sign","star"),o.optInt("tone"),(0 until minOf(a.length(),KidsLesson.MOST_QUESTIONS)).mapNotNull {i->a.optJSONObject(i)?.let {q->
            val p=q.optJSONArray("o") ?: JSONArray();KidsQuestion(q.optString("id"),q.optString("q"),(0 until minOf(p.length(),KidsQuestion.MOST)).map {p.optString(it)},q.optInt("a"),q.optString("n"),q.optString("s"))}},o.optInt("stars")).sanitized()
    }

    // ── A lesson sent to another family, or to a class: a small file ──
    const val SHARE_KIND="najwa-lesson"
    fun exportText(l: KidsLesson): String=JSONObject().put("kind",SHARE_KIND).put("version",1).put("lesson",json(l.copy(stars=0))).toString()
    /** The lesson in a shared file, as a new one of this phone; null when the file is not one. */
    fun importText(text: String): KidsLesson?=runCatching {
        val j=JSONObject(text);if(j.optString("kind")!=SHARE_KIND) null else lesson(j.getJSONObject("lesson")).let {l->l.copy(id=UUID.randomUUID().toString(),stars=0,questions=l.questions.map {it.copy(id=UUID.randomUUID().toString())})}.takeIf {it.title.isNotEmpty() || it.questions.isNotEmpty()}
    }.getOrNull()
}
