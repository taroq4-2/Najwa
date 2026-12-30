package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * The rest of a backup beyond the settings: the khatma and reading position, adhkar progress, tasbeeh, the worship
 * records, reading preferences, the prayer log, the zakat page and the mosque profiles. It travels only in the file the person saves
 * with "Back up"; nothing leaves the phone otherwise. Restoring replaces each part that the file contains.
 */
object WorshipBackup {
    /** Private preference files, by name; only these are written back on restore. */
    val PREFERENCES=listOf("quran","adhkar","tasbeeh","worship","worship_settings","reading","plan",ZakatStore.FILE,"quran_hub","tahfiz_view")
    /** The release that wrote a file; one without it was made before 1.13, and does not know what came with 1.13. */
    const val RELEASE=113
    private val SINCE_113=setOf("look_font","look_spacing","look_list","look_next","look_source","look_colors","look_awake","look_haptics","tajweedOff","byVerse","spacing","dwell","fastQada","karat","ownPrice","paid")
    /** Counts and days are never below nothing, nor so large that adding to them turns them over. The two colours use every bit. */
    private const val MOST=1_000_000_000
    private val COLOURS=setOf("custom_page","custom_ink")
    /** Private JSON files, by name. */
    val FILES=listOf("prayer-log.json","mosques.json",FamilyStore.FILE,TahfizStore.FILE,LearnStore.FILE,QuizStore.FILE,CanvasStore.FILE,KidsStore.FILE)

    enum class Health {SOUND,WAS_DAMAGED,UNREADABLE}
    /** A record that cannot be read is not an empty one: a copy made now would be missing it. */
    fun health(context: Context): Health=(FILES+PreferencesStore.FILE).map {JsonFile(context,it).health()}.maxOrNull() ?: Health.SOUND

    /** The day a record was last damaged, for thirty days. */
    fun damagedOn(context: Context): java.time.LocalDate?=(FILES+PreferencesStore.FILE).mapNotNull {JsonFile(context,it).damagedAt()}.maxOrNull()
        ?.let {java.time.Instant.ofEpochMilli(it).atZone(java.time.ZoneId.systemDefault()).toLocalDate()}

    fun export(context: Context): JSONObject {
        learnSettled()
        AyahMarks.settle(context)
        val prefs=JSONObject()
        PREFERENCES.forEach {name->
            val values=JSONObject()
            context.getSharedPreferences(name,Context.MODE_PRIVATE).all.forEach {(key,value)->
                val typed=when(value) {
                    is Boolean -> JSONObject().put("t","b").put("v",value)
                    is Int -> JSONObject().put("t","i").put("v",value)
                    is Long -> JSONObject().put("t","l").put("v",value)
                    is Float -> JSONObject().put("t","f").put("v",value.toDouble())
                    is String -> JSONObject().put("t","s").put("v",value)
                    is Set<*> -> JSONObject().put("t","ss").put("v",JSONArray(value.filterIsInstance<String>()))
                    else -> null
                }
                if(typed!=null)values.put(key,typed)
            }
            prefs.put(name,values)
        }
        val files=JSONObject()
        FILES.forEach {name->runCatching {JsonFile(context,name).read()}.getOrNull()?.let {files.put(name,it)}}
        return JSONObject().put("version",1).put("release",RELEASE).put("preferences",prefs).put("files",files)
    }

    /** Writes back what [data] holds; parts it does not contain are left as they are. Returns false on a malformed file. */
    fun restore(context: Context,data: JSONObject): Boolean = runCatching {
        require(data.optInt("version",0)==1)
        val prefs=data.optJSONObject("preferences") ?: JSONObject()
        val before113=!data.has("release")
        // Validate everything first, so a bad file changes nothing.
        val parsed=PREFERENCES.filter {prefs.optJSONObject(it)?.let {o->it!=ZakatStore.FILE || o.length()>0}==true}.associateWith {name->
            val values=prefs.getJSONObject(name)
            val now=context.getSharedPreferences(name,Context.MODE_PRIVATE).all
            val kept=(if(before113) now.filterKeys {it in SINCE_113 && !values.has(it)} else emptyMap())+
                // The zakat entered and what was given stay when the file has none of its own.
                (if(name==ZakatStore.FILE) now.filterKeys {it=="paid" && !values.holds(it,"[]") || it=="input" && !values.entered()} else emptyMap())
            kept+values.keys().asSequence().mapNotNull {key->
                val typed=values.optJSONObject(key) ?: return@mapNotNull null
                val kind=typed.optString("t");require(kind in listOf("b","i","l","f","s","ss")) {"type"}
                // One value that cannot be read costs itself only.
                runCatching {when(kind) {
                    "b" -> typed.getBoolean("v")
                    "i" -> typed.getInt("v").let {if(key in COLOURS) it else it.coerceIn(0,MOST)}
                    "l" -> typed.getLong("v").coerceAtLeast(0)
                    "f" -> typed.getDouble("v").toFloat().takeIf {it.isFinite()}!!
                    "s" -> typed.getString("v")
                    else -> typed.getJSONArray("v").let {a->(0 until a.length()).map {a.getString(it)}.toSet()}
                }}.getOrNull()?.let {key to it}
            }.filter {(key,v)->key !in kept && v.fits(name,key,now[key])}
        }
        parsed.forEach {(name,values)->
            val editor=context.getSharedPreferences(name,Context.MODE_PRIVATE).edit().clear()
            values.forEach {(key,v)->
                when(v) {
                    is Boolean -> editor.putBoolean(key,v)
                    is Int -> editor.putInt(key,v)
                    is Long -> editor.putLong(key,v)
                    is Float -> editor.putFloat(key,v)
                    is String -> editor.putString(key,v)
                    is Set<*> -> editor.putStringSet(key,v.filterIsInstance<String>().toSet())
                }
            }
            editor.commit()
        }
        val files=data.optJSONObject("files") ?: JSONObject()
        FILES.filter {files.optJSONObject(it)!=null}.forEach {name->
            val o=files.getJSONObject(name)
            // A copy with an empty circle never clears the children on this phone, and children who came are not left out of sight.
            if(name==TahfizStore.FILE) {if((o.optJSONArray("students")?.length() ?: 0)==0)return@forEach;org.najwa.app.ui.TahfizPrefs.setEnabled(context,true)}
            JsonFile(context,name).write(o)
        }
        DayWidget.update(context)
        true
    }.getOrDefault(false)

    private fun JSONObject.holds(key: String,empty: String)=optJSONObject(key)?.optString("v").let {!it.isNullOrBlank() && it!=empty}
    private fun JSONObject.entered()=optJSONObject("input")?.optString("v")?.let {raw->runCatching {ZakatStore.fromJson(JSONObject(raw)).copy(basis=org.najwa.core.NisabBasis.LOWER,currency="")!=org.najwa.core.ZakatInput()}.getOrDefault(false)}==true

    private val TYPES: Map<String,Class<*>> = buildMap {
        val i=Int::class.javaObjectType;val b=Boolean::class.javaObjectType;val s=String::class.java;val l=Long::class.javaObjectType;val f=Float::class.javaObjectType;val ss=Set::class.java
        fun all(name: String,type: Class<*>,vararg keys: String)=keys.forEach {put("$name/$it",type)}
        all("quran",i,"page","goal","khatmas","viewed","planDays","dwell","undoPage","undoKhatmas","undoPlanDays","undoDayStart","mushafRecent");all("quran",s,"days","planEnd","khatmaStart","khatmaLog","dayStart","undoId","undoPlanEnd","undoStart")
        all("quran",b,"autoRecord","undoFinished","undoFull");all("quran",l,"khatmaJustCompleted","mushafAt")
        all("adhkar",f,"textScale","look_spacing");all("adhkar",s,"look_font");all("adhkar",b,"look_list","look_next","look_source","look_colors","look_awake","look_haptics")
        all("tasbeeh",i,"phrase","target","count","total","rounds","step");all("tasbeeh",b,"sequence","haptics","volumeKeys","keepAwake");all("tasbeeh",s,"words","last","days")
        all("worship",l,"seq");all("worship_settings",b,"enabled","summary","focus","preview","widgetReward","widgetExpiation","widgetAdhkar");all("worship_settings",s,"goalKind");all("worship_settings",l,"goal")
        all("reading",ss,"marks_BOOKMARK","marks_HIGHLIGHT","tajweedOff");all("reading",s,"marks_colours","notes","pages","pinned","recent","memo","mode","view");all("reading",i,"custom_page","custom_ink")
        all("reading",f,"largeSize","spacing");all("reading",b,"follow","tajweed","keepAwake","byVerse","spread")
        all("plan",ss,"afterDone","fasts");all("plan",i,"qadaPerDay","fastQada");all("plan",s,"qadaDays","homeCity","manasik")
        all(ZakatStore.FILE,i,"karat");all(ZakatStore.FILE,b,"ownPrice");all(ZakatStore.FILE,s,"input","paid")
        all("quran_hub",b,"tahfiz");all("tahfiz_view",b,"teacher")
    }
    /** A value of another kind than Najwa reads under this name would stop it each time it opens: that one is left out, and the rest is kept. */
    private fun Any.fits(name: String,key: String,now: Any?): Boolean {
        val wanted=TYPES["$name/$key"] ?: when {
            name=="adhkar" && listOf("p_","m_","done_").any(key::startsWith) || name=="worship" && key.startsWith("d_") -> String::class.java
            name=="worship" && key.startsWith("s_") -> Int::class.javaObjectType
            else -> return now==null || now.javaClass==javaClass || now is Set<*> && this is Set<*>
        }
        return wanted.isInstance(this)
    }
}
