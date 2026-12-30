package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.*
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.LocalDate

/**
 * The children followed in memorization, kept only on this phone (and in a backup the person makes).
 * An optional parent code guards the marking, so a child can see their path but not grade themselves.
 */
object TahfizStore {
    const val FILE="tahfiz.json"
    private fun file(context: Context)=JsonFile(context,FILE)

    @Synchronized fun students(context: Context): List<Student> = runCatching {
        val a=file(context).read()?.optJSONArray("students") ?: return emptyList()
        (0 until a.length()).mapNotNull {runCatching {student(a.getJSONObject(it))}.getOrNull()}
    }.getOrDefault(emptyList())
    fun find(context: Context,id: String)=students(context).firstOrNull {it.id==id}

    @Synchronized fun save(context: Context,s: Student) = write(context,students(context).filterNot {it.id==s.id}.plus(s).sortedBy {it.started ?: LocalDate.MAX},code(context))
    @Synchronized fun delete(context: Context,id: String) = write(context,students(context).filterNot {it.id==id},code(context))

    // ── Parent code: a salted hash, never the digits themselves ──
    private fun code(context: Context): JSONObject?=runCatching {file(context).read()?.optJSONObject("code")}.getOrNull()
    fun hasCode(context: Context)=code(context)!=null
    @Synchronized fun setCode(context: Context,digits: String?) {
        val code=digits?.let {
            val salt=ByteArray(16).also {b->SecureRandom().nextBytes(b)}.joinToString("") {"%02x".format(it)}
            JSONObject().put("salt",salt).put("hash",hash(salt,it))
        }
        write(context,students(context),code)
        gate(context).edit().clear().apply()
    }
    // ── Guessing: after five wrong codes in a row each next one waits longer ──
    private fun gate(context: Context)=context.getSharedPreferences("tahfiz_gate",Context.MODE_PRIVATE)
    private val waits=longArrayOf(30_000,60_000,300_000,900_000,3_600_000)
    private const val FREE=5
    private fun boot(context: Context)=runCatching {android.provider.Settings.Global.getInt(context.contentResolver,android.provider.Settings.Global.BOOT_COUNT)}.getOrDefault(0)
    /** How long, in milliseconds, before a code may be tried again. Counted by the phone's running time, so moving its clock does not help; only after a restart by the clock. */
    fun codeWait(context: Context): Long {
        val g=gate(context);val length=g.getLong("length",0);if(length<=0)return 0
        val gone=if(g.getInt("boot",-1)==boot(context)) android.os.SystemClock.elapsedRealtime()-g.getLong("elapsed",0) else System.currentTimeMillis()-g.getLong("clock",0)
        return (length-gone.coerceAtLeast(0)).coerceAtLeast(0)
    }
    /** One try at the code. While a wait lasts nothing is tried, not even the right one. */
    @Synchronized fun tryCode(context: Context,digits: String): Boolean {
        if(codeWait(context)>0)return false
        if(checkCode(context,digits)) {gate(context).edit().clear().apply();return true}
        val wrong=gate(context).getInt("wrong",0)+1
        gate(context).edit().putInt("wrong",wrong).apply {
            if(wrong>=FREE)putLong("length",waits[(wrong-FREE).coerceAtMost(waits.lastIndex)]).putLong("elapsed",android.os.SystemClock.elapsedRealtime())
                .putLong("clock",System.currentTimeMillis()).putInt("boot",boot(context))
        }.commit()
        return false
    }
    fun checkCode(context: Context,digits: String): Boolean {
        val c=code(context) ?: return true
        val salt=c.optString("salt");val kept=c.optString("hash").toByteArray()
        // A code that came with an iPhone's backup is kept in the iPhone's way.
        if(c.optBoolean("iphone"))return MessageDigest.isEqual(sha(salt+digits).toByteArray(),kept)
        // A code set before 1.13 on an Arabic, Urdu, Hindi or Bengali keyboard was kept in that keyboard's own digits.
        return listOf('0','٠','۰','०','০').any {zero->MessageDigest.isEqual(hash(salt,digits.map {d->if(d in '0'..'9') zero+(d-'0') else d}.joinToString("")).toByteArray(),kept)}
    }
    private fun hash(salt: String,digits: String)=sha(salt+":"+digits)
    private fun sha(text: String)=MessageDigest.getInstance("SHA-256").digest(text.toByteArray())
        .joinToString("") {"%02x".format(it)}

    private fun write(context: Context,list: List<Student>,code: JSONObject?) {
        file(context).write(JSONObject().put("version",1).put("students",JSONArray(list.map(::json))).apply {if(code!=null)put("code",code)})
    }

    // ── A child's record carried to another phone: a small JSON file, merged on arrival ──
    const val SHARE_KIND="najwa-hifz"
    fun exportText(s: Student): String=JSONObject().put("kind",SHARE_KIND).put("version",1).put("student",json(s)).toString()
    /** The child in a shared file, or null when the file is not one. */
    fun importText(text: String): Student?=runCatching {
        val j=JSONObject(text)
        if(j.optString("kind")!=SHARE_KIND) null else student(j.getJSONObject("student"))
    }.getOrNull()
    /** Adds the child, or joins the record with the one already here. True when it was joined. */
    @Synchronized fun receive(context: Context,incoming: Student): Boolean {
        val here=find(context,incoming.id)
        save(context,if(here==null) incoming else TahfizCircle.merge(here,incoming))
        return here!=null
    }
    /** The teacher's view: compact rows ordered by what is waiting. */
    fun teacherMode(context: Context)=context.getSharedPreferences("tahfiz_view",Context.MODE_PRIVATE).getBoolean("teacher",false)
    fun setTeacherMode(context: Context,on: Boolean)=context.getSharedPreferences("tahfiz_view",Context.MODE_PRIVATE).edit().putBoolean("teacher",on).apply()

    private fun json(s: Student)=JSONObject().put("id",s.id).put("name",s.name).put("color",s.color).put("direction",s.direction.name)
        .put("newPerWeek",s.newPerWeek).put("promise",s.promise).put("promiseAt",s.promiseAt).put("started",s.started?.toString() ?: "")
        .put("pages",JSONObject().apply {s.pages.forEach {(page,p)->put(page.toString(),JSONArray(listOf(p.rung,p.due.toString(),p.sessions,p.lastScore)))}})
        .put("slips",JSONObject().apply {s.slips.forEach {(verse,n)->put(verse.toString(),n)}})
        .put("sessions",JSONArray(s.sessions.map {JSONArray(listOf(it.date.toString(),it.page,it.kind.name,it.score,it.ayat,it.slips,it.prompts,it.seconds))}))

    private fun student(j: JSONObject): Student {
        val pages=j.optJSONObject("pages") ?: JSONObject()
        val slips=j.optJSONObject("slips") ?: JSONObject()
        val sessions=j.optJSONArray("sessions") ?: JSONArray()
        return Student(j.getString("id"),j.getString("name"),j.optInt("color",0).coerceIn(0,7),
            runCatching {TahfizDirection.valueOf(j.optString("direction"))}.getOrDefault(TahfizDirection.FROM_NAS),
            j.optInt("newPerWeek",3).coerceIn(1,7),
            pages.keys().asSequence().mapNotNull {k->runCatching {
                val a=pages.getJSONArray(k)
                k.toInt() to PageProgress(a.getInt(0).coerceIn(0,Tahfiz.TOP),LocalDate.parse(a.getString(1)),a.getInt(2),a.getInt(3))
            }.getOrNull()}.filter {it.first in 1..Tahfiz.PAGES}.toMap(),
            slips.keys().asSequence().mapNotNull {k->runCatching {k.toInt() to slips.getInt(k)}.getOrNull()}.toMap(),
            (0 until sessions.length()).mapNotNull {i->runCatching {
                val a=sessions.getJSONArray(i)
                TahfizSession(LocalDate.parse(a.getString(0)),a.getInt(1),SessionKind.valueOf(a.getString(2)),a.getInt(3),a.getInt(4),a.getInt(5),a.getInt(6),a.getInt(7))
            }.getOrNull()},
            j.optString("promise").take(80),j.optInt("promiseAt",0).coerceIn(0,Tahfiz.PAGES),
            runCatching {LocalDate.parse(j.optString("started"))}.getOrNull()).sanitized()
    }
}
