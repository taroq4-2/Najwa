package org.najwa.app.platform

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.*
import java.time.Instant
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * A backup made by Najwa on the iPhone, put into the words of Android's own file, so that it is previewed, checked and
 * restored the same way. What only an iPhone has is left out; what only this phone has (the silence, the adhan played
 * by Najwa, the sounds chosen here) stays as it is. Nothing empty there clears what is here.
 */
object IphoneBackup {
    private const val DAY_ONE_2001=978_307_200L
    fun isOne(j: JSONObject)=!j.has("najwaBackup") && j.optJSONObject("prefs")!=null && j.optJSONObject("worship")!=null

    /** Android's file with the same contents. Throws when the city is missing or impossible: then it is no backup of Najwa. */
    fun toAndroid(context: Context,j: JSONObject,current: Preferences): JSONObject {
        val p=j.getJSONObject("prefs");val w=j.getJSONObject("worship")
        val city=city(p.getJSONObject("city")) ?: error("city")
        val here=WorshipBackup.export(context).getJSONObject("preferences")
        val out=settings(p,city,current)
        val sets=JSONObject();val files=JSONObject()
        quran(p,w.optJSONObject("quran") ?: JSONObject()).let {sets.put("quran",it)}
        sets.put("reading",reading(p,w.optJSONObject("quran") ?: JSONObject(),here.optJSONObject("reading") ?: JSONObject()))
        sets.put("adhkar",adhkar(p,w));sets.put("worship",records(w))
        tasbeeh(p,w.optJSONObject("tasbeeh") ?: JSONObject(),here.optJSONObject("tasbeeh") ?: JSONObject()).let {sets.put("tasbeeh",it)}
        sets.put("worship_settings",companion(p,here.optJSONObject("worship_settings") ?: JSONObject()))
        sets.put("plan",plan(w))
        zakat(j,here.optJSONObject(ZakatStore.FILE) ?: JSONObject())?.let {sets.put(ZakatStore.FILE,it)}
        files.put("prayer-log.json",log(w))
        files.put("mosques.json",JSONObject().put("mosques",mosques(p)))
        w.optJSONArray("families")?.takeIf {it.length()>0}?.let {files.put(FamilyStore.FILE,JSONObject().put("list",it))}
        j.optJSONObject("tahfiz")?.let(::circle)?.let {files.put(TahfizStore.FILE,it)}
        j.optJSONObject("quiz")?.takeIf {q->listOf("results","seen","missed").any {(q.optJSONArray(it)?.length() ?: 0)>0} || (q.optJSONObject("daily")?.length() ?: 0)>0 || !q.optString("name").isBlank()}?.let {files.put(QuizStore.FILE,it)}
        j.optJSONObject("learn")?.takeIf {l->(l.optJSONObject("done")?.length() ?: 0)>0 || (l.optJSONArray("saved")?.length() ?: 0)>0}?.let {files.put(LearnStore.FILE,it)}
        return out.put("najwaBackup",1).put("data",JSONObject().put("version",1).put("release",WorshipBackup.RELEASE).put("preferences",sets).put("files",files))
    }

    // ── Reading Swift's forms ──
    /** Minutes by prayer: a list of name and number in turn, or an object. */
    private fun byPrayer(v: Any?): JSONObject=JSONObject().also {o->when(v) {
        is JSONArray->for(i in 0 until v.length()-1 step 2)(v.opt(i) as? String)?.let {k->(v.opt(i+1) as? Number)?.let {o.put(k,it.toInt())}}
        is JSONObject->v.keys().forEach {k->(v.opt(k) as? Number)?.let {o.put(k,it.toInt())}}
    }}
    private fun day(v: Any?): String?=when(v) {
        is String->v.takeIf {LearnStore.day(it)!=null}
        is JSONObject->runCatching {LocalDate.of(v.getInt("year"),v.getInt("month"),v.getInt("day")).toString()}.getOrNull()
        else->null
    }
    private fun city(c: JSONObject?): JSONObject?=c?.let {runCatching {
        City(it.getString("name"),it.getDouble("latitude"),it.getDouble("longitude"),it.getString("zone"),it.text("countryCode"),it.text("catalogId"))
        JSONObject().put("name",it.getString("name")).put("lat",it.getDouble("latitude")).put("lon",it.getDouble("longitude")).put("zone",it.getString("zone")).put("country",it.text("countryCode")).put("catalogId",it.text("catalogId"))
    }.getOrNull()}
    private fun JSONObject.count(key: String,top: Int=1_000_000_000)=(opt(key) as? Number)?.toDouble()?.takeIf {it.isFinite()}?.coerceIn(0.0,top.toDouble())?.toInt() ?: 0
    private fun JSONObject.keep(type: String,key: String,v: Any?)=apply {if(v!=null)put(key,JSONObject().put("t",type).put("v",v))}
    private fun JSONObject.flag(p: JSONObject,from: String,to: String)=keep("b",to,p.opt(from) as? Boolean)
    private fun JSONObject.real(p: JSONObject,from: String,to: String,times: Double=1.0)=keep("f",to,(p.opt(from) as? Number)?.toDouble()?.takeIf {it.isFinite()}?.times(times))
    private fun days(o: JSONObject?)=o?.keys()?.asSequence()?.filter {day(it)!=null}?.map {"$it=${o.count(it,1_000_000)}"}?.joinToString(";").orEmpty()
    private fun plain(s: String)=s.none {it==',' || it==';' || it=='|'}
    private fun ints(a: JSONArray?)=if(a==null) emptyList() else (0 until a.length()).mapNotNull {(a.opt(it) as? Number)?.toInt()}

    // ── The settings ──
    private val APART=setOf("city","secondCity","homeCity","recentCities","travelSeen","phoneZone","fastPlanned","highLatitude","customFajr","customIsha","offsets","iqamaMinutes","iqamaClock","prayerMinutes","mosques","activeMosque",
        "placeSetups","silencePrayers","timerIqama","silenceButton","silencePausedUntil","silenceRestsExcused")
    private fun settings(p: JSONObject,city: JSONObject,current: Preferences): JSONObject {
        val out=PreferencesCodec.encode(current)
        p.keys().forEach {k->if(k !in APART && p.opt(k)!=JSONObject.NULL)out.put(k,p.get(k))}
        out.put("city",city.get("name"));listOf("lat","lon","zone").forEach {out.put(it,city.get(it))}
        out.put("cityCountry",city.opt("country")).put("cityCatalogId",city.opt("catalogId"))
        out.put("secondCity",city(p.optJSONObject("secondCity"))).put("homeCity",city(p.optJSONObject("homeCity"))).put("fastPlanned",p.text("fastPlanned")).put("activeMosque",p.text("activeMosque") ?: "")
        out.put("recentCities",JSONArray(p.optJSONArray("recentCities")?.objects().orEmpty().mapNotNull(::city)))
        out.put("high",p.opt("highLatitude")).put("fajr",p.opt("customFajr")).put("isha",p.opt("customIsha"))
        for((from,to) in listOf("offsets" to "offsets","iqamaMinutes" to "iqamaMinutes","iqamaClock" to "iqamaClock","prayerMinutes" to "silenceMinutes"))if(p.has(from))out.put(to,byPrayer(p.opt(from)))
        p.optJSONArray("silencePrayers")?.let {out.put("enabled",it)}
        (p.opt("timerIqama") as? Boolean)?.let {out.put("liveIqama",it)}
        p.optJSONObject("placeSetups")?.let {all->out.put("placeSetups",JSONObject().also {o->all.keys().forEach {k->all.optJSONObject(k)?.let {s->
            o.put(k,JSONObject().put("mosque",s.text("mosque")).put("clock",byPrayer(s.opt("clock"))).put("offsets",byPrayer(s.opt("offsets"))).put("elevation",s.opt("elevation")).put("friday",s.opt("friday")).also {if(s.has("minutes"))it.put("minutes",byPrayer(s.opt("minutes")))})
        }}})}
        return out
    }
    private fun mosques(p: JSONObject)=JSONArray(p.optJSONArray("mosques")?.objects().orEmpty().mapNotNull {m->
        val name=m.text("name") ?: return@mapNotNull null;val given=byPrayer(m.opt("iqama"))
        // A time it does not hold is the iPhone's own usual one.
        val minutes=JSONObject().put("FAJR",25).put("DHUHR",20).put("ASR",20).put("MAGHRIB",10).put("ISHA",20);given.keys().forEach {minutes.put(it,given.getInt(it).coerceIn(1,120))}
        JSONObject().put("id",m.text("id") ?: return@mapNotNull null).put("name",name).put("jumuahSilence",m.count("jumuah",120)).put("iqama",minutes)
    })
    private fun companion(p: JSONObject,base: JSONObject)=base.apply {
        flag(p,"companion","enabled");flag(p,"companionSummary","summary");flag(p,"companionFocus","focus")
        flag(p,"widgetReward","widgetReward");flag(p,"widgetExpiation","widgetExpiation");flag(p,"widgetAdhkar","widgetAdhkar")
        val kind=p.text("goalKind");val known=GoalKind.entries.any {it.name==kind}
        if(known)keep("s","goalKind",kind)
        if(kind!=null)keep("l","goal",if(known) p.count("goalValue").toLong() else 0L)
        // The iPhone's older versions kept only a number of hasanat, which still counts there.
        val hasanat=p.count("hasanatGoal").toLong()
        if(hasanat>0 && (!known || p.count("goalValue")==0)) {keep("s","goalKind",GoalKind.HASANAT.name);keep("l","goal",hasanat)}
    }

    // ── What was recorded ──
    private fun quran(p: JSONObject,q: JSONObject)=JSONObject().apply {
        for((k,top) in listOf("page" to 603,"khatmas" to 10_000,"viewed" to 604))keep("i",k,q.count(k,top))
        keep("i","goal",q.count("goal",120).coerceAtLeast(1));keep("s","days",days(q.optJSONObject("days")))
        keep("s","khatmaStart",day(q.opt("khatmaStart")))
        day(q.opt("planEnd"))?.let {end->keep("s","planEnd",end);keep("i","planDays",(ChronoUnit.DAYS.between(LocalDate.now(),LocalDate.parse(end))+1).coerceIn(1,365).toInt())}
        q.optJSONObject("dayStart")?.let {d->day(d.opt("date"))?.let {keep("s","dayStart","$it|${d.count("page",604)}")}}
        keep("s","khatmaLog",q.optJSONArray("khatmaLog")?.objects().orEmpty().mapNotNull {k->day(k.opt("date"))?.let {"$it|${k.count("days",100_000).takeIf {n->n>0} ?: ""}"}}.take(100).joinToString(";"))
        flag(p,"autoRecord","autoRecord");if(p.has("readDwell"))keep("i","dwell",p.count("readDwell",300).coerceAtLeast(3))
    }
    private fun reading(p: JSONObject,q: JSONObject,base: JSONObject)=base.apply {
        keep("ss","marks_BOOKMARK",JSONArray(ints(q.optJSONArray("verses")).map {it.toString()}))
        val shades=byPrayer(q.opt("highlights"));keep("ss","marks_HIGHLIGHT",JSONArray(shades.keys().asSequence().map {"$it:${shades.getInt(it)}"}.toList()))
        q.optJSONObject("notes")?.let {n->keep("s","notes",JSONObject().also {o->n.keys().forEach {k->n.text(k)?.let {o.put(k,it)}}}.toString())}
        keep("s","pages",q.optJSONArray("bookmarks")?.objects().orEmpty().sortedByDescending {it.optDouble("date",0.0)}.map {it.count("page",604)}.filter {it>0}.joinToString(","))
        for(k in listOf("pinned","recent"))keep("s",k,ints(q.optJSONArray(k)).joinToString(","))
        q.optJSONObject("memo")?.let {m->keep("s","memo",m.keys().asSequence().mapNotNull {k->m.optJSONObject(k)?.let {v->day(v.opt("due"))?.let {due->day(v.opt("last"))?.let {last->"$k=${v.count("step",MemoPlan.gaps.lastIndex)},$due,$last"}}}}.joinToString(";"))}
        flag(p,"tajweed","tajweed");flag(p,"mushafSpread","spread");flag(p,"mushafAwake","keepAwake");flag(p,"memoriseByVerse","byVerse")
        p.optJSONArray("tajweedOff")?.let {keep("ss","tajweedOff",JSONArray(it.strings().map {r->r.uppercase(java.util.Locale.ROOT)}))}
        (p.opt("mushafFlow") as? Boolean)?.let {keep("s","view",if(it) "LARGE" else "PAGE")}
        real(p,"mushafScale","largeSize",24.0);real(p,"mushafSpacing","spacing")
        p.text("readingMode")?.let {m->keep("b","follow",m=="SYSTEM");if(m!="SYSTEM")keep("s","mode",m)}
        for((from,to) in listOf("readingBackground" to "custom_page","readingText" to "custom_ink"))(p.opt(from) as? Number)?.let {keep("i",to,((it.toLong() and 0xFFFFFFL) or 0xFF000000L).toInt())}
    }
    private fun adhkar(p: JSONObject,w: JSONObject)=JSONObject().apply {
        w.optJSONObject("adhkarDone")?.let {d->d.keys().forEach {k->keep("s","done_$k",d.optJSONArray(k)?.strings().orEmpty().filter {day(it)!=null}.sorted().joinToString(","))}}
        w.optJSONObject("adhkar")?.let {a->a.keys().forEach {k->a.optJSONObject(k)?.let {s->day(s.opt("date"))?.let {d->
            keep("s","p_$k","$d|${ints(s.optJSONArray("remaining")).joinToString(",") {it.coerceIn(0,10_000).toString()}}")
            keep("s","m_$k","$d|${s.text("prayer").orEmpty()}|${s.count("carried",100_000)}|${if(s.optBoolean("doneBefore"))1 else 0}")
        }}}}
        p.text("arabicFont")?.let {keep("s","look_font",if(it=="SYSTEM") "PLAIN" else it)}
        real(p,"adhkarScale","textScale");real(p,"adhkarSpacing","look_spacing")
        for((from,to) in listOf("adhkarList" to "look_list","adhkarAutoNext" to "look_next","adhkarSource" to "look_source","adhkarColors" to "look_colors","adhkarAwake" to "look_awake","haptics" to "look_haptics"))flag(p,from,to)
    }
    private fun records(w: JSONObject)=JSONObject().apply {
        w.optJSONObject("records")?.let {all->all.keys().asSequence().filter {day(it)!=null}.forEach {d->
            keep("s","d_$d",all.optJSONArray(d)?.objects().orEmpty().take(500).mapNotNull {r->
                val id=r.text("id")?.takeIf(::plain);val action=r.text("action")?.takeIf(::plain);val window=r.text("window")?.takeIf {n->TimeWindow.entries.any {it.name==n}}
                if(id==null || action==null || window==null) null else listOf(id,action,r.count("count",1_000_000),window,r.count("from",604)).joinToString(",")
            }.joinToString(";"))
        }}
        w.optJSONObject("adhkar")?.let {a->a.keys().forEach {k->a.optJSONObject(k)?.let {s->day(s.opt("date"))?.let {keep("i","s_${k}_$it",s.count("session",100_000))}}}}
        // Numbers given from here on never meet those of the iPhone.
        keep("l","seq",w.count("sequence").toLong()+1)
    }
    private fun tasbeeh(p: JSONObject,t: JSONObject,base: JSONObject)=base.apply {
        for(k in listOf("phrase","target","count","total","rounds","step"))keep("i",k,t.count(k))
        keep("b","sequence",t.optBoolean("sequence"));keep("s","words",t.text("words").orEmpty());keep("s","days",days(t.optJSONObject("days")));remove("last");flag(p,"tasbeehHaptics","haptics")
    }
    private fun plan(w: JSONObject)=JSONObject().apply {
        keep("ss","afterDone",JSONArray(w.optJSONArray("afterDone")?.strings().orEmpty()));keep("i","qadaPerDay",w.count("qadaPerDay",20));keep("s","qadaDays",days(w.optJSONObject("qadaDays")))
        keep("ss","fasts",JSONArray(w.optJSONArray("fasts")?.strings().orEmpty().filter {day(it)!=null}));keep("i","fastQada",w.count("fastQada",2_000))
        w.optJSONObject("manasik")?.let {m->
            // «hajjIhram» there is HAJJ_IHRAM here.
            fun name(s: String)=s.replace(Regex("([a-z])([A-Z])"),"$1_$2").uppercase(java.util.Locale.ROOT)
            m.text("kind")?.let {m.put("kind",name(it))};m.optJSONArray("done")?.let {m.put("done",JSONArray(it.strings().map(::name)))}
            m.optJSONObject("counts")?.let {c->m.put("counts",JSONObject().also {o->c.keys().forEach {k->o.put(name(k),c.count(k,21))}})}
            keep("s","manasik",m.toString())
        }
    }
    private fun log(w: JSONObject)=JSONObject().also {o->
        val l=w.optJSONObject("log") ?: JSONObject();val detail=l.optJSONObject("detail") ?: JSONObject()
        // Android also keeps, apart from how it was prayed, that it was.
        val prayed=JSONObject();detail.keys().forEach {d->detail.optJSONObject(d)?.let {m->prayed.put(d,JSONArray(m.keys().asSequence().filter {m.text(it)!=PrayerStatus.MISSED.name}.toList()))}}
        o.put("qada",l.count("qada",100_000)).put("days",prayed).put("detail",detail);for(k in listOf("sunnah","rawatib","excused"))l.opt(k)?.let {o.put(k,it)}
        o.put("excusedSince",day(l.opt("excusedSince")) ?: "").put("resumed",day(l.opt("resumed")) ?: "").put("owed",w.optJSONObject("qadaFrom") ?: JSONObject())
    }
    private fun zakat(j: JSONObject,base: JSONObject): JSONObject? {
        val z=j.optJSONObject("zakat")?.takeIf {ZakatStore.fromJson(it)!=ZakatInput()};val paid=j.optJSONArray("zakatPaid")?.objects().orEmpty().filter {(it.opt("amount") as? Number)!=null}
        if(z==null && paid.isEmpty())return null
        return base.apply {
            if(z!=null) {keep("s","input",z.toString());(j.opt("karat") as? Number)?.toInt()?.takeIf {it in ZakatStore.KARATS}?.let {keep("i","karat",it)}}
            if(paid.isNotEmpty())keep("s","paid",JSONArray(paid.takeLast(200).map {x->
                val at=x.optDouble("date",0.0).takeIf {it.isFinite()} ?: 0.0
                JSONObject().put("at",((if(at<1_200_000_000) at+DAY_ONE_2001 else at)*1000).toLong()).put("amount",x.getDouble("amount")).put("currency",x.text("currency").orEmpty())
            }).toString())
        }
    }
    private fun circle(c: JSONObject): JSONObject? {
        val children=c.optJSONArray("students")?.objects().orEmpty().mapNotNull {s->
            val id=s.text("id") ?: return@mapNotNull null;val name=s.text("name") ?: return@mapNotNull null
            JSONObject().put("id",id).put("name",name).put("started",day(s.opt("started")) ?: "").also {o->
                for(k in listOf("color","direction","newPerWeek","promise","promiseAt"))s.opt(k)?.let {o.put(k,it)}
                o.put("pages",JSONObject().also {pages->s.optJSONObject("pages")?.let {all->all.keys().forEach {k->all.optJSONObject(k)?.let {x->day(x.opt("due"))?.let {pages.put(k,JSONArray(listOf(x.count("rung",7),it,x.count("sessions",100_000),x.count("lastScore",100))))}}}}})
                o.put("slips",byPrayer(s.opt("slips")))
                o.put("sessions",JSONArray(s.optJSONArray("sessions")?.objects().orEmpty().mapNotNull {x->day(x.opt("date"))?.let {JSONArray(listOf(it,x.count("page",604),x.text("kind").orEmpty(),x.count("score",100),x.count("ayat",10_000),x.count("slips",10_000),x.count("prompts",10_000),x.count("seconds",1_000_000)))}}))
            }
        }
        if(children.isEmpty())return null
        val salt=c.text("salt");val hash=c.text("hash")
        return JSONObject().put("version",1).put("students",JSONArray(children)).also {if(salt!=null && hash!=null)it.put("code",JSONObject().put("salt",salt).put("hash",hash).put("iphone",true))}
    }
}
