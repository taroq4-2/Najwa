package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.FamilyKhatma
import org.najwa.core.Manasik
import org.najwa.core.ManasikState
import java.time.LocalDate

/** Khatmas shared with family or friends, apart from the person's own. Kept on the phone; they travel only in links people send. */
object FamilyStore {
    const val FILE="families.json"
    const val MOST=20

    @Synchronized fun all(context: Context): List<FamilyKhatma> = runCatching {JsonFile(context,FILE).read()}.getOrNull()?.let(::parse).orEmpty()
    fun find(context: Context,id: String)=all(context).firstOrNull {it.id==id}
    /** Adds the khatma, or puts it in the place of the one with the same id. */
    @Synchronized fun put(context: Context,k: FamilyKhatma) {
        val now=all(context)
        write(context,if(now.any {it.id==k.id}) now.map {if(it.id==k.id) k else it} else (listOf(k)+now).take(MOST))
    }
    @Synchronized fun change(context: Context,id: String,edit: (FamilyKhatma)->FamilyKhatma) {
        val now=all(context)
        if(now.any {it.id==id})write(context,now.map {if(it.id==id) edit(it) else it})
    }
    @Synchronized fun remove(context: Context,id: String)=write(context,all(context).filterNot {it.id==id})

    private fun ints(a: JSONArray?)=if(a==null) emptyList() else (0 until a.length()).map {a.optInt(it,-1)}
    /** Only what could have been made here is kept, so a damaged or foreign file never stops the app. */
    private fun parse(j: JSONObject): List<FamilyKhatma> = (j.optJSONArray("list") ?: JSONArray()).let {a->(0 until minOf(a.length(),MOST)).mapNotNull {i->runCatching {
        val o=a.getJSONObject(i);val people=o.getJSONArray("shares")
        FamilyKhatma(o.getString("id"),o.getString("name"),
            (0 until minOf(people.length(),30)).map {people.getJSONObject(it)}.map {FamilyKhatma.Share(it.getString("name"),ints(it.getJSONArray("juz")))},
            runCatching {LocalDate.parse(o.optString("end"))}.getOrNull(),ints(o.optJSONArray("done")).toSet(),
            o.optInt("mine",-1).takeIf {it>=0},ints(o.optJSONArray("read")).toSet()).sanitized()
    }.getOrNull()}}.distinctBy {it.id}
    private fun write(context: Context,list: List<FamilyKhatma>)=JsonFile(context,FILE).write(JSONObject().put("list",JSONArray(list.map {k->
        JSONObject().put("id",k.id).put("name",k.name).put("end",k.end?.toString() ?: "").put("mine",k.mine ?: -1)
            .put("done",JSONArray(k.done.sorted())).put("read",JSONArray(k.read.sorted()))
            .put("shares",JSONArray(k.shares.map {JSONObject().put("name",it.name).put("juz",JSONArray(it.juz))}))
    })))
}

/** Days fasted, as the person marked them. */
object FastStore {
    private fun prefs(context: Context)=context.getSharedPreferences("plan",Context.MODE_PRIVATE)
    fun days(context: Context): Set<LocalDate> =
        prefs(context).getStringSet("fasts",emptySet()).orEmpty().mapNotNull {runCatching {LocalDate.parse(it)}.getOrNull()}.toSet()
    fun fasted(context: Context,day: LocalDate)=day in days(context)
    /** Days of fasting to make up. */
    fun owed(context: Context)=prefs(context).getInt("fastQada",0).coerceIn(0,2_000)
    fun setOwed(context: Context,n: Int)=prefs(context).edit().putInt("fastQada",n.coerceIn(0,2_000)).apply()
    fun set(context: Context,day: LocalDate,done: Boolean) {
        val next=(if(done) days(context)+day else days(context)-day).filter {it>day.minusDays(800)}
        prefs(context).edit().putStringSet("fasts",next.map {it.toString()}.toSet()).apply()
    }
}

/** The journey of Umrah or Hajj: what was done and counted. */
object ManasikStore {
    private fun prefs(context: Context)=context.getSharedPreferences("plan",Context.MODE_PRIVATE)
    fun read(context: Context): ManasikState = prefs(context).getString("manasik",null)?.let {raw->runCatching {
        val j=JSONObject(raw);val counts=j.optJSONObject("counts") ?: JSONObject();val done=j.optJSONArray("done") ?: JSONArray()
        ManasikState(j.optBoolean("hajj"),Manasik.Kind.entries.firstOrNull {it.name==j.optString("kind")} ?: Manasik.Kind.TAMATTU,j.optBoolean("late"),
            (0 until done.length()).map {done.optString(it)}.toSet(),counts.keys().asSequence().associateWith {counts.optInt(it)},j.optBoolean("saiLater")).sanitized()
    }.getOrNull()} ?: ManasikState()
    fun write(context: Context,s: ManasikState)=prefs(context).edit().putString("manasik",JSONObject().put("hajj",s.hajj).put("kind",s.kind.name).put("late",s.late)
        .put("done",JSONArray(s.done.toList())).put("counts",JSONObject(s.counts)).put("saiLater",s.saiLater).toString()).apply()
}
