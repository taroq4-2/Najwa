package org.najwa.core

import java.time.Instant
import java.time.ZoneId
import java.util.Locale

/** What belongs to one place rather than to the person. */
data class PlaceSetup(val mosque: String? = null, val clock: Map<Prayer,Int> = emptyMap(), val offsets: Map<Prayer,Int> = emptyMap(), val elevation: Int = 0,
                      /** The iqama minutes and the Friday quiet time as they were there. */
                      val minutes: Map<Prayer,Int>? = null, val friday: Int? = null)

const val MAX_PLACES = 20
const val MAX_RECENT_CITIES = 4
/** "Locate me" may name a neighbouring town: within this many kilometres it is the same place. */
private const val SAME_PLACE_KM = 50.0

private fun placeKey(c: City) = String.format(Locale.US,"%.1f,%.1f",c.latitude,c.longitude)
private fun Preferences.setupKey(near: City): String? = placeSetups.keys.mapNotNull {k->
    val p = k.split(",").mapNotNull {it.toDoubleOrNull()}
    if(p.size != 2) return@mapNotNull null
    val d = distanceKm(near.latitude,near.longitude,p[0],p[1])
    if(d <= SAME_PLACE_KM) k to d else null
}.minWithOrNull(compareBy({it.second},{it.first}))?.first

/** Remembers a city left or chosen, four at most and each once. */
fun Preferences.remembering(c: City): Preferences = copy(recentCities = (listOf(c)+recentCities.filter {
    it.name != c.name || kotlin.math.abs(it.latitude-c.latitude) > 0.2 || kotlin.math.abs(it.longitude-c.longitude) > 0.2}).take(MAX_RECENT_CITIES))

/**
 * Another city. What was set for the place left behind (its mosque, fixed iqama hours, corrections, height) is put away and
 * comes back on return; nearby, nothing changes. [mosques]: the ids still saved, so a deleted mosque is never followed.
 */
fun Preferences.movedTo(new: City, mosques: Set<String>, phone: ZoneId? = null): Preferences {
    val old = city
    var p = remembering(old).let {q->q.copy(city = new, recentCities = q.recentCities.filter {it != new}, phoneZone = phone?.id ?: phoneZone, travelSeen = null)}
    if(distanceKm(old.latitude,old.longitude,new.latitude,new.longitude) <= SAME_PLACE_KM) return p
    val key = setupKey(old) ?: placeKey(old)
    // The place just left goes last, so the oldest one gives way first.
    val setups = placeSetups-key+(key to PlaceSetup(activeMosque,iqamaClock,offsets,elevation,iqamaMinutes,fridaySilenceMinutes))
    p = p.copy(placeSetups = setups.entries.toList().takeLast(MAX_PLACES).associate {it.key to it.value})
    val there = p.setupKey(new)?.let {p.placeSetups[it]} ?: PlaceSetup()
    // Another mosque's minutes, taken while away, do not follow the person home.
    return p.copy(iqamaMinutes = p.iqamaMinutes+there.minutes.orEmpty().filterKeys {it.isPrayer}, fridaySilenceMinutes = there.friday ?: p.fridaySilenceMinutes,
        activeMosque = there.mosque?.takeIf {it in mosques}, iqamaClock = there.clock, offsets = there.offsets, elevation = there.elevation).normalized()
}

enum class Travel { AWAY, HOME }
/** The phone is in another zone than the city: travelling, or back home. */
fun Preferences.travel(phone: ZoneId, now: Instant): Travel? {
    val clock = phone.rules.getOffset(now)
    val differs = city.zoneId.rules.getOffset(now) != clock
    // The same clock in another country (Istanbul and Makkah): the phone's own zone has changed since the city was chosen.
    val moved = !differs && phoneZone != null && phone.id != phoneZone && phone.id != city.zone
    homeCity?.let {home->if(differs && home.zoneId.rules.getOffset(now) == clock || moved && home.zone == phone.id) return Travel.HOME}
    return if((differs || moved) && travelSeen != phone.id) Travel.AWAY else null
}
/** Phone and city share the same clock again: the next journey to that zone is noticed anew. */
fun Preferences.settled(phone: ZoneId, now: Instant): Preferences {
    if(city.zoneId.rules.getOffset(now) != phone.rules.getOffset(now)) return this
    val zone = if(phoneZone == null || phone.id == city.zone) phone.id else phoneZone
    return if(zone == phoneZone && (travelSeen == null || phone.id != zone)) this
        else copy(phoneZone = zone, travelSeen = if(phone.id == zone) null else travelSeen)
}
