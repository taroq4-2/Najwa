package org.najwa.app.platform

import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.*
import java.time.Instant
import java.time.LocalDate

/**
 * The settings as text and back. Every value read is brought within its limits, and one that is damaged, missing or of another
 * kind falls back alone: the rest of the file is kept. A value that an older file never had keeps the behaviour of that version
 * ([Preferences]' own defaults), so an update changes nothing under the person's hands.
 */
internal object PreferencesCodec {
    const val SCHEMA=9
    private const val MAX_CITY_NAME=80
    private const val MAX_DESIGNS=LockDesign.MAX_DESIGNS

    // ── Reading one value ──
    private fun JSONObject.number(key: String): Double? = (opt(key) as? Number)?.toDouble()?.takeIf {it.isFinite()}
    private fun JSONObject.int(key: String,default: Int,range: IntRange): Int =
        number(key)?.coerceIn(range.first.toDouble(),range.last.toDouble())?.toInt() ?: default
    private fun JSONObject.double(key: String,default: Double,range: ClosedFloatingPointRange<Double>): Double = number(key)?.coerceIn(range) ?: default
    private fun JSONObject.flag(key: String,default: Boolean): Boolean = opt(key) as? Boolean ?: default
    private fun JSONObject.text(key: String): String? = (opt(key) as? String)?.takeIf {it.isNotBlank()}
    private inline fun <reified E: Enum<E>> named(name: Any?): E? = (name as? String)?.let {n->enumValues<E>().firstOrNull {it.name==n}}
    private inline fun <reified E: Enum<E>> JSONObject.choice(key: String,default: E): E = named<E>(opt(key)) ?: default
    private fun JSONObject.prayer(key: String,default: Prayer,among: Set<Prayer> = dailyPrayers): Prayer = named<Prayer>(opt(key))?.takeIf {it in among} ?: default
    private fun JSONObject.list(key: String): List<Any?>? = optJSONArray(key)?.let {a->(0 until a.length()).map {a.opt(it)}}
    private fun JSONObject.prayers(key: String,default: Set<Prayer>): Set<Prayer> =
        list(key)?.mapNotNull {named<Prayer>(it)}?.toSet()?.let {chosen->dailyPrayers.filterTo(linkedSetOf()) {it in chosen}} ?: default
    private fun JSONObject.minutes(key: String,default: Map<Prayer,Int>,range: IntRange): Map<Prayer,Int> =
        optJSONObject(key).let {o->default.mapValues {(prayer,value)->o?.int(prayer.name,value,range) ?: value}}
    /** Only the prayers that have a value of their own. */
    private fun JSONObject.some(key: String,among: Iterable<Prayer>,range: IntRange): Map<Prayer,Int> =
        optJSONObject(key)?.let {o->among.mapNotNull {p->o.number(p.name)?.let {p to it}}.filter {it.second in range.first.toDouble()..range.last.toDouble()}.associate {it.first to it.second.toInt()}} ?: emptyMap()
    private fun short(s: String,n: Int)=if(s.codePointCount(0,s.length)<=n) s else s.substring(0,s.offsetByCodePoints(0,n))
    private fun city(j: JSONObject?,name: String="name",country: String="country",catalog: String="catalogId"): City? = j?.let {
        runCatching {City(short(it.text(name)!!,MAX_CITY_NAME),it.number("lat")!!,it.number("lon")!!,it.text("zone")!!,it.text(country),it.text(catalog))}.getOrNull()
    }
    private fun blocks(j: JSONObject,key: String)=j.list(key)?.mapNotNull {named<HomeBlock>(it)}?.distinct()
    private fun strings(j: JSONObject,key: String)=j.list(key)?.filterIsInstance<String>().orEmpty()

    fun decode(j: JSONObject,now: Instant=Instant.now()): Preferences {
        val old=Preferences()
        // Before schema 5 fifteen minutes everywhere was the default, not a choice.
        val storedIqama=j.minutes("iqamaMinutes",dailyPrayers.associateWith {15},1..120)
        val iqama=if(j.int("schema",0,0..1000)<5 && storedIqama.values.all {it==15})defaultIqamaMinutes() else storedIqama
        // A pause from a file or a wrong clock never lasts for ever.
        fun until(key: String,days: Long)=(j.opt(key) as? Number)?.toLong()?.takeIf {it in now.epochSecond..now.epochSecond+days*86_400} ?: 0L
        val hawl=Zakat.cleanHawl(j.int("zakatHawl",0,0..9999))
        val seen=mutableSetOf<String>()
        return Preferences(
            city=city(j,"city","cityCountry","cityCatalogId") ?: old.city,
            method=j.choice("method",old.method),hanafi=j.flag("hanafi",false),highLatitude=j.choice("high",old.highLatitude),
            customFajr=j.double("fajr",old.customFajr,1.0..30.0),customIsha=j.double("isha",old.customIsha,1.0..30.0),
            theme=j.choice("theme",old.theme),hour24=j.flag("hour24",false),
            autoSilent=j.flag("auto",false),enabled=j.prayers("enabled",dailyPrayers),durationMinutes=j.int("duration",old.durationMinutes,5..120),
            mode=j.choice("mode",old.mode).takeIf {it!=Ringer.NORMAL} ?: old.mode,
            adhanNotifications=j.flag("adhanNotifications",false),iqamaNotifications=j.flag("iqamaNotifications",false),
            iqamaMinutes=iqama,silenceMinutes=j.minutes("silenceMinutes",defaultSilenceMinutes(),5..120),
            showIqamaCountdown=j.flag("showIqamaCountdown",true),
            widgetTheme=j.choice("widgetTheme",WidgetTheme.AUTO),widgetOpacity=j.int("widgetOpacity",85,0..100),
            fridayReminder=j.flag("fridayReminder",false),fridayLeadMinutes=j.int("fridayLeadMinutes",DEFAULT_FRIDAY_LEAD_MINUTES,1..120),
            showLockScreenDetails=j.flag("showLockScreenDetails",false),hideDetails=j.flag("hideDetails",false),
            adhanPrayers=j.prayers("adhanPrayers",dailyPrayers),iqamaPrayers=j.prayers("iqamaPrayers",dailyPrayers),
            offsets=Prayer.entries.associateWith {(j.optJSONObject("offsets")?.int(it.name,0,-MAX_OFFSET_MINUTES..MAX_OFFSET_MINUTES)) ?: 0}.filterValues {it!=0},
            hijriOffset=j.int("hijriOffset",0,-2..2),
            preAdhanReminder=j.flag("preAdhanReminder",false),preAdhanMinutes=j.int("preAdhanMinutes",DEFAULT_PRE_ADHAN_MINUTES,1..60),
            jumuah=j.flag("jumuah",true),fridaySilenceMinutes=j.int("fridaySilenceMinutes",DEFAULT_FRIDAY_SILENCE_MINUTES,5..120),
            dynamicColor=j.flag("dynamicColor",false),elevation=j.int("elevation",0,0..6000),showExtraTimes=j.flag("showExtraTimes",false),
            ramadanMode=j.flag("ramadanMode",true),
            suhoorReminder=j.flag("suhoorReminder",false),suhoorMinutes=j.int("suhoorMinutes",45,10..180),
            taraweehReminder=j.flag("taraweehReminder",false),taraweehMinutes=j.int("taraweehMinutes",20,0..120),
            sunriseReminder=j.flag("sunriseReminder",false),sunriseLeadMinutes=j.int("sunriseLeadMinutes",15,5..60),
            duhaReminder=j.flag("duhaReminder",false),qiyamReminder=j.flag("qiyamReminder",false),rawatibReminder=j.flag("rawatibReminder",false),
            adhkarReminders=j.flag("adhkarReminders",false),kahfReminder=j.flag("kahfReminder",false),fastingReminders=j.flag("fastingReminders",false),
            zakatHawl=hawl,liveIqama=j.flag("liveIqama",true),
            enhancedAdhan=j.flag("enhancedAdhan",false),adhanFadeIn=j.flag("adhanFadeIn",true),flipToStop=j.flag("flipToStop",true),
            headphonesOnly=j.flag("headphonesOnly",false),quietDuringCalls=j.flag("quietDuringCalls",true),
            announceAdhan=j.flag("announceAdhan",false),flashAlert=j.flag("flashAlert",false),
            prayerLog=j.flag("prayerLog",true),largeDisplay=j.flag("largeDisplay",false),dailyDua=j.flag("dailyDua",true),logCheckIn=j.flag("logCheckIn",false),
            secondCity=city(j.optJSONObject("secondCity")),broadcastEvents=j.flag("broadcastEvents",false),activeMosque=j.text("activeMosque"),
            wirdReminder=j.flag("wirdReminder",false),wirdReminderAfter=j.prayer("wirdReminderAfter",Prayer.ISHA,WIRD_PRAYERS.toSet()),
            afterPrayerCard=j.flag("afterPrayerCard",false),digits=j.choice("digits",Digits.AUTO),
            sleepReminder=j.flag("sleepReminder",false),sleepReminderMinutes=j.int("sleepReminderMinutes",90,15..300),weeklySummary=j.flag("weeklySummary",false),
            iqamaClock=j.some("iqamaClock",dailyPrayers,0..1439),
            simpleMode=j.flag("simpleMode",false),
            homeOrder=blocks(j,"homeOrder") ?: HomeBlock.entries,homeHidden=blocks(j,"homeHidden")?.toSet() ?: emptySet(),homeHero=j.choice("homeHero",HeroStyle.FULL),
            homeCity=city(j.optJSONObject("homeCity")),
            recentCities=j.list("recentCities").orEmpty().mapNotNull {city(it as? JSONObject)}.distinct().take(MAX_RECENT_CITIES),
            travelSeen=j.text("travelSeen")?.let {short(it,64)},phoneZone=j.text("phoneZone")?.let {short(it,64)},
            polarEstimate=j.flag("polarEstimate",false),
            placeSetups=j.optJSONObject("placeSetups")?.let(::places) ?: emptyMap(),
            accent=j.choice("accent",Accent.JADE),alertPicture=j.flag("alertPicture",old.alertPicture),
            fastingSuhoor=j.flag("fastingSuhoor",false),fastPlanned=j.text("fastPlanned")?.let {runCatching {LocalDate.parse(it)}.getOrNull()},
            lastTenQiyam=j.flag("lastTenQiyam",false),fitrReminder=j.flag("fitrReminder",false),
            memoReminder=j.flag("memoReminder",false),memoReminderAfter=j.prayer("memoReminderAfter",Prayer.ASR),
            circleReminder=j.flag("circleReminder",false),circleReminderAfter=j.prayer("circleReminderAfter",Prayer.ASR),
            zakatSince=if(hawl==0)0 else j.int("zakatSince",0,0..60_000),
            quizReminder=j.flag("quizReminder",false),quizReminderAt=j.int("quizReminderAt",old.quizReminderAt,0..1439),
            ramadanAsked=j.int("ramadanAsked",0,0..9999),
            timerAdhan=j.flag("timerAdhan",old.timerAdhan),timerAdhanLead=j.int("timerAdhanLead",old.timerAdhanLead,1..30),
            timerIqamaLead=j.int("timerIqamaLead",old.timerIqamaLead,0..60),timerPrayer=j.flag("timerPrayer",old.timerPrayer),
            timerPrayers=j.prayers("timerPrayers",old.timerPrayers),timerContinuous=j.flag("timerContinuous",old.timerContinuous),
            timerLook=j.choice("timerLook",old.timerLook),timerAlert=j.flag("timerAlert",old.timerAlert),
            alarmAdhan=j.flag("alarmAdhan",false),alarmIqama=j.flag("alarmIqama",false),alarmPrayers=j.prayers("alarmPrayers",old.alarmPrayers),
            wakeAlarm=j.flag("wakeAlarm",false),wakeBefore=j.prayer("wakeBefore",Prayer.FAJR,setOf(Prayer.FAJR,Prayer.SUNRISE)),wakeMinutes=j.int("wakeMinutes",old.wakeMinutes,0..180),
            silenceButton=j.flag("silenceButton",false),
            taraweehSilence=j.flag("taraweehSilence",false),taraweehSilenceMinutes=j.int("taraweehSilenceMinutes",old.taraweehSilenceMinutes,30..240),
            silencePausedUntil=until("silencePausedUntil",40),silenceRestsExcused=j.flag("silenceRestsExcused",false),adhanMutedUntil=until("adhanMutedUntil",2),
            lockDesigns=j.list("lockDesigns").orEmpty().mapNotNull {(it as? JSONObject)?.let(::design)}.filter {seen.add(it.id)}.take(MAX_DESIGNS),
            startTab=j.int("startTab",0,0..3),touch=j.choice("touch",TouchStrength.MEDIUM),pinnedSettings=strings(j,"pinnedSettings").filter {it.length in 1..40}.distinct().take(PINNED_SETTINGS),
            dhikr=j.optJSONObject("dhikr")?.let(::dhikr) ?: DhikrPlan(),
        ).normalized()
    }

    fun encode(p: Preferences): JSONObject = JSONObject().put("schema",SCHEMA)
        .put("city",p.city.name).put("lat",p.city.latitude).put("lon",p.city.longitude).put("zone",p.city.zone).put("cityCountry",p.city.countryCode).put("cityCatalogId",p.city.catalogId)
        .put("method",p.method.name).put("hanafi",p.hanafi).put("high",p.highLatitude.name).put("fajr",p.customFajr).put("isha",p.customIsha)
        .put("theme",p.theme.name).put("hour24",p.hour24).put("auto",p.autoSilent).put("enabled",names(p.enabled)).put("duration",p.durationMinutes).put("mode",p.mode.name)
        .put("adhanNotifications",p.adhanNotifications).put("iqamaNotifications",p.iqamaNotifications)
        .put("fridayReminder",p.fridayReminder).put("fridayLeadMinutes",p.fridayLeadMinutes).put("showLockScreenDetails",p.showLockScreenDetails).put("hideDetails",p.hideDetails)
        .put("adhanPrayers",names(p.adhanPrayers)).put("iqamaPrayers",names(p.iqamaPrayers))
        .put("iqamaMinutes",minutes(p.iqamaMinutes)).put("silenceMinutes",minutes(p.silenceMinutes)).put("offsets",minutes(p.offsets)).put("iqamaClock",minutes(p.iqamaClock))
        .put("showIqamaCountdown",p.showIqamaCountdown).put("widgetTheme",p.widgetTheme.name).put("widgetOpacity",p.widgetOpacity)
        .put("hijriOffset",p.hijriOffset).put("preAdhanReminder",p.preAdhanReminder).put("preAdhanMinutes",p.preAdhanMinutes)
        .put("jumuah",p.jumuah).put("fridaySilenceMinutes",p.fridaySilenceMinutes).put("dynamicColor",p.dynamicColor)
        .put("elevation",p.elevation).put("showExtraTimes",p.showExtraTimes).put("ramadanMode",p.ramadanMode)
        .put("suhoorReminder",p.suhoorReminder).put("suhoorMinutes",p.suhoorMinutes).put("taraweehReminder",p.taraweehReminder).put("taraweehMinutes",p.taraweehMinutes)
        .put("sunriseReminder",p.sunriseReminder).put("sunriseLeadMinutes",p.sunriseLeadMinutes)
        .put("duhaReminder",p.duhaReminder).put("qiyamReminder",p.qiyamReminder).put("rawatibReminder",p.rawatibReminder).put("adhkarReminders",p.adhkarReminders)
        .put("kahfReminder",p.kahfReminder).put("fastingReminders",p.fastingReminders).put("zakatHawl",p.zakatHawl).put("liveIqama",p.liveIqama)
        .put("enhancedAdhan",p.enhancedAdhan).put("adhanFadeIn",p.adhanFadeIn).put("flipToStop",p.flipToStop)
        .put("headphonesOnly",p.headphonesOnly).put("quietDuringCalls",p.quietDuringCalls).put("announceAdhan",p.announceAdhan)
        .put("flashAlert",p.flashAlert).put("prayerLog",p.prayerLog).put("largeDisplay",p.largeDisplay).put("dailyDua",p.dailyDua).put("logCheckIn",p.logCheckIn)
        .put("secondCity",p.secondCity?.let(::city)).put("broadcastEvents",p.broadcastEvents).put("activeMosque",p.activeMosque ?: "")
        .put("wirdReminder",p.wirdReminder).put("wirdReminderAfter",p.wirdReminderAfter.name).put("afterPrayerCard",p.afterPrayerCard).put("digits",p.digits.name)
        .put("sleepReminder",p.sleepReminder).put("sleepReminderMinutes",p.sleepReminderMinutes).put("weeklySummary",p.weeklySummary)
        .put("simpleMode",p.simpleMode).put("homeOrder",names(p.homeOrder)).put("homeHidden",names(p.homeHidden)).put("homeHero",p.homeHero.name)
        .put("homeCity",p.homeCity?.let(::city)).put("recentCities",JSONArray(p.recentCities.map(::city))).put("travelSeen",p.travelSeen).put("phoneZone",p.phoneZone)
        .put("polarEstimate",p.polarEstimate).put("placeSetups",JSONObject().apply {p.placeSetups.forEach {(key,s)->put(key,place(s))}})
        .put("accent",p.accent.name).put("alertPicture",p.alertPicture)
        .put("fastingSuhoor",p.fastingSuhoor).put("fastPlanned",p.fastPlanned?.toString()).put("lastTenQiyam",p.lastTenQiyam).put("fitrReminder",p.fitrReminder)
        .put("memoReminder",p.memoReminder).put("memoReminderAfter",p.memoReminderAfter.name).put("circleReminder",p.circleReminder).put("circleReminderAfter",p.circleReminderAfter.name)
        .put("zakatSince",p.zakatSince).put("quizReminder",p.quizReminder).put("quizReminderAt",p.quizReminderAt).put("ramadanAsked",p.ramadanAsked)
        .put("timerAdhan",p.timerAdhan).put("timerAdhanLead",p.timerAdhanLead).put("timerIqamaLead",p.timerIqamaLead).put("timerPrayer",p.timerPrayer)
        .put("timerPrayers",names(p.timerPrayers)).put("timerContinuous",p.timerContinuous).put("timerLook",p.timerLook.name).put("timerAlert",p.timerAlert)
        .put("alarmAdhan",p.alarmAdhan).put("alarmIqama",p.alarmIqama).put("alarmPrayers",names(p.alarmPrayers))
        .put("wakeAlarm",p.wakeAlarm).put("wakeBefore",p.wakeBefore.name).put("wakeMinutes",p.wakeMinutes)
        .put("silenceButton",p.silenceButton).put("taraweehSilence",p.taraweehSilence).put("taraweehSilenceMinutes",p.taraweehSilenceMinutes)
        .put("silencePausedUntil",p.silencePausedUntil).put("silenceRestsExcused",p.silenceRestsExcused).put("adhanMutedUntil",p.adhanMutedUntil)
        .put("lockDesigns",JSONArray(p.lockDesigns.map(::design))).put("dhikr",dhikr(p.dhikr))
        .put("startTab",p.startTab).put("touch",p.touch.name).put("pinnedSettings",JSONArray(p.pinnedSettings))

    private fun names(values: Collection<Enum<*>>)=JSONArray(values.map {it.name})
    private fun minutes(values: Map<Prayer,Int>)=JSONObject().apply {values.forEach {(prayer,minutes)->put(prayer.name,minutes)}}
    private fun city(c: City)=JSONObject().put("name",c.name).put("lat",c.latitude).put("lon",c.longitude).put("zone",c.zone).put("country",c.countryCode ?: "").put("catalogId",c.catalogId ?: "")

    private fun places(j: JSONObject): Map<String,PlaceSetup> = j.keys().asSequence().toList().mapNotNull {key->
        val o=j.optJSONObject(key) ?: return@mapNotNull null
        val at=key.split(",").mapNotNull {it.toDoubleOrNull()}
        if(at.size!=2 || at[0] !in -90.0..90.0 || at[1] !in -180.0..180.0)return@mapNotNull null
        key to PlaceSetup(o.text("mosque"),o.some("clock",dailyPrayers,0..1439),o.some("offsets",Prayer.entries,-MAX_OFFSET_MINUTES..MAX_OFFSET_MINUTES).filterValues {it!=0},
            o.int("elevation",0,0..6000),if(o.has("minutes"))o.some("minutes",dailyPrayers,1..120) else null,o.number("friday")?.coerceIn(5.0,120.0)?.toInt())
    }.takeLast(MAX_PLACES).toMap()
    private fun place(s: PlaceSetup)=JSONObject().put("mosque",s.mosque).put("clock",minutes(s.clock)).put("offsets",minutes(s.offsets)).put("elevation",s.elevation)
        .put("minutes",s.minutes?.let(::minutes)).put("friday",s.friday)

    private fun slots(j: JSONObject,key: String,default: List<LockSlot>)=j.list(key)?.map {named<LockSlot>(it) ?: LockSlot.NONE} ?: default
    fun design(j: JSONObject): LockDesign = LockDesign().let {d->LockDesign(j.text("id") ?: d.id,j.opt("name") as? String ?: "",
        j.choice("rect",d.rect),slots(j,"slots",d.slots),j.choice("round",d.round),slots(j,"roundSlots",d.roundSlots),slots(j,"inline",d.inline),
        j.choice("font",d.font),j.choice("weight",d.weight),j.choice("align",d.align),j.double("scale",1.0,0.8..1.3),
        j.flag("mark",true),j.flag("bar",true),j.flag("ground",false),j.opt("text") as? String ?: "",
        j.list("moments").orEmpty().mapNotNull {named<LockMoment>(it)}.toSet()).sanitized()}
    fun design(d: LockDesign)=JSONObject().put("id",d.id).put("name",d.name).put("rect",d.rect.name).put("slots",names(d.slots)).put("round",d.round.name)
        .put("roundSlots",names(d.roundSlots)).put("inline",names(d.inline)).put("font",d.font.name).put("weight",d.weight.name).put("align",d.align.name).put("scale",d.scale)
        .put("mark",d.mark).put("bar",d.bar).put("ground",d.ground).put("text",d.text).put("moments",names(d.moments))

    private fun dhikr(j: JSONObject): DhikrPlan = DhikrPlan().let {d->DhikrPlan(
        j.list("sources")?.mapNotNull {named<DhikrSource>(it)}?.toSet() ?: d.sources,strings(j,"own"),strings(j,"loved"),strings(j,"hidden").toSet(),strings(j,"picked"),
        j.int("perDay",d.perDay,1..DhikrPlan.MAX_PER_DAY),j.choice("cycle",d.cycle),j.int("customDays",d.customDays,2..365),j.int("minutes",d.minutes,0..1440),
        j.flag("moment",d.moment),j.opt("around") as? Boolean,j.flag("momentAlone",false),j.choice("tap",d.tap),j.int("target",d.target,1..1000),
        j.int("start",0,0..60_000),(j.opt("seed") as? Number)?.toLong() ?: d.seed,j.choice("font",d.font),j.double("scale",1.0,0.8..1.4),j.choice("align",d.align),
        named<Accent>(j.opt("accent")),j.choice("paper",d.paper),j.flag("showSource",true),j.flag("showMark",true)).sanitized()}
    private fun dhikr(d: DhikrPlan)=JSONObject().put("sources",names(d.sources)).put("own",JSONArray(d.own)).put("loved",JSONArray(d.loved)).put("hidden",JSONArray(d.hidden.toList()))
        .put("picked",JSONArray(d.picked)).put("perDay",d.perDay).put("cycle",d.cycle.name).put("customDays",d.customDays).put("minutes",d.minutes).put("moment",d.moment)
        .put("around",d.around).put("momentAlone",d.momentAlone).put("tap",d.tap.name).put("target",d.target).put("start",d.start).put("seed",d.seed).put("font",d.font.name)
        .put("scale",d.scale).put("align",d.align.name).put("accent",d.accent?.name).put("paper",d.paper.name).put("showSource",d.showSource).put("showMark",d.showMark)
}
