package org.najwa.app.platform

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.najwa.core.*
import java.io.File

class JsonFile(context: Context,name: String) {
    private val file=AtomicFile(File(context.filesDir,name))
    @Synchronized fun read(): JSONObject? = try {
        // openRead must run even when only the API 26–28 backup remains after a crash.
        val bytes=file.openRead().use {it.readBytes()}
        try {JSONObject(bytes.toString(Charsets.UTF_8))} catch(e: JSONException) {keepAside(bytes);throw e}
    } catch(e: java.io.FileNotFoundException) {
        if(file.baseFile.exists() || File(file.baseFile.path+".bak").exists())throw e
        null
    }
    /** A file that cannot be understood is kept beside the new one, never lost under it: the last few, each once. */
    private fun keepAside(bytes: ByteArray) {
        if(bytes.isEmpty())return
        runCatching {
            val copies=(1..DAMAGED_COPIES).map {File(file.baseFile.path+".damaged-$it")}
            if(copies.none {it.exists() && it.readBytes().contentEquals(bytes)})copies.firstOrNull {!it.exists()}?.writeBytes(bytes)
        }
    }
    @Synchronized fun write(value: JSONObject) {
        val stream=file.startWrite()
        try { stream.write(value.toString().toByteArray(Charsets.UTF_8)); file.finishWrite(stream) }
        catch(e: Exception) { file.failWrite(stream); throw e }
    }
    fun health(): WorshipBackup.Health=when {
        runCatching {read()}.isFailure -> WorshipBackup.Health.UNREADABLE
        damagedAt()!=null -> WorshipBackup.Health.WAS_DAMAGED
        else -> WorshipBackup.Health.SOUND
    }
    /** The last time in thirty days that this file could not be understood. */
    fun damagedAt(): Long?=(1..DAMAGED_COPIES).map {File(file.baseFile.path+".damaged-$it")}.filter {it.exists()}.maxOfOrNull {it.lastModified()}?.takeIf {it>System.currentTimeMillis()-DAMAGE_REMEMBERED}
    private companion object {const val DAMAGED_COPIES=3;/** Thirty days, in which the copies made before it stay. */ const val DAMAGE_REMEMBERED=30*86_400_000L}
}
class PreferencesStore(private val context: Context) {
    private val file=JsonFile(context,FILE)
    /** The last file could not be understood: it was kept aside, and these are Najwa's own settings. */
    var damaged=false;private set
    fun read(): Preferences = try {
        damaged=false
        file.read()?.let {PreferencesCodec.decode(it)} ?: if(newInstall()) freshPreferences() else Preferences()
    } catch(e: JSONException) {
        damaged=true
        Preferences()
    }
    /**
     * What a new install begins with is written down at once, so that a later version still knows it. Someone who had Najwa
     * before 1.13 and never changed a setting has no file either: they keep the values they know.
     */
    fun begin() {
        if(file.read()!=null || !newInstall())return
        write(freshPreferences())
        // The mushaf's colours follow the app, and the screen stays lit on what is being read.
        context.getSharedPreferences("reading",Context.MODE_PRIVATE).edit().putBoolean("follow",true).putBoolean("keepAwake",true).apply()
        context.getSharedPreferences("adhkar",Context.MODE_PRIVATE).edit().putBoolean("look_awake",true).apply()
    }
    /** Nothing of Najwa's is here yet: no file of its own and no saved choice. */
    private fun newInstall(): Boolean {
        val saved=context.filesDir.list().orEmpty().any {it.endsWith(".json") || it.endsWith(".json.bak")}
        val chosen=java.io.File(context.dataDir,"shared_prefs").list().orEmpty().any {it.endsWith(".xml")}
        return !saved && !chosen
    }
    /** Settings backup file: the same JSON the app stores, tagged so other files are rejected. */
    fun export(p: Preferences): String = PreferencesCodec.encode(p).put("najwaBackup",1).toString(2)
    fun import(text: String): Preferences {
        val j=JSONObject(text)
        require(j.optInt("najwaBackup",0)==1) {"not_a_backup"}
        val city=j.optString("city");require(city.isNotBlank() && j.opt("lat") is Number && j.opt("lon") is Number) {"not_a_backup"}
        return PreferencesCodec.decode(j)
    }
    /** A file made before this version does not know its designs, its timer or its alarms: what it does not speak of stays as it is here. */
    fun import(text: String,current: Preferences): Preferences {
        val j=JSONObject(text)
        val old=(j.opt("schema") as? Number)?.toInt() ?: 0
        if(old>=PreferencesCodec.SCHEMA)return import(text)
        val whole=PreferencesCodec.encode(current).apply {listOf("cityCountry","cityCatalogId","secondCity").forEach(::remove)}
        // Before the fifth form fifteen minutes everywhere was the default: the file alone answers for what it says.
        whole.put("schema",old);j.keys().forEach {whole.put(it,j.get(it))}
        return import(whole.toString())
    }
    fun write(p: Preferences) { file.write(PreferencesCodec.encode(p)) }
    companion object {const val FILE="preferences.json"}
}
class AndroidJournal(context: Context): JournalStore {
    /** Where it can be read after a restart, before the phone is unlocked: the sound must come back then too. */
    private val file=JsonFile(BeforeUnlock.storage(context),"session.json")
    /** Its place before 1.13. */
    private val old=if(BeforeUnlock.unlocked(context)) JsonFile(context,"session.json") else null
    @Volatile private var displaySnapshot: SessionJournal? = null
    fun snapshot(): SessionJournal = displaySnapshot ?: read()
    fun cachedSnapshot(): SessionJournal? = displaySnapshot
    @Synchronized override fun read(): SessionJournal {
        val j=file.read() ?: old?.read()?.also {file.write(it)} ?: return SessionJournal().also {displaySnapshot=it}
        val a=j.getJSONArray("handled")
        val s=j.optJSONObject("session")
        return SessionJournal(s?.let { Session(it.getString("id"),it.getString("event"),Ringer.valueOf(it.getString("original")),Ringer.valueOf(it.getString("applied")),it.getLong("start"),it.getLong("deadline"),SessionState.valueOf(it.getString("state")),it.optString("detail")) },(0 until a.length()).map { a.getString(it) },
            j.optJSONObject("waiting")?.let {Waiting(it.getString("event"),it.getLong("at"),it.getInt("minutes"))}).also {displaySnapshot=it}
    }
    @Synchronized override fun write(value: SessionJournal) {
        val j=JSONObject().put("handled",JSONArray(value.handled))
        value.session?.let { j.put("session",JSONObject().put("id",it.id).put("event",it.eventId).put("original",it.original.name).put("applied",it.applied.name).put("start",it.startedAt).put("deadline",it.deadline).put("state",it.state.name).put("detail",it.detail)) }
        value.waiting?.let { j.put("waiting",JSONObject().put("event",it.eventId).put("at",it.scheduledAt).put("minutes",it.minutes)) }
        file.write(j)
        displaySnapshot=value
    }
}
