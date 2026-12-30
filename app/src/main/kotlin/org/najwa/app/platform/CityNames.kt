package org.najwa.app.platform

import android.content.Context
import org.najwa.core.City
import org.najwa.core.Cities
import org.najwa.core.citySearchKey
import java.util.concurrent.ConcurrentHashMap

/**
 * The name of a city as its reader writes it: the lists of the Arab countries are in Arabic and carry the Latin name
 * beside it. What is stored stays as it was chosen, so a change of language changes the name and nothing else.
 */
internal object CityNames {
    /** The cities Najwa begins with are not from the lists. */
    private val first=listOf("Jeddah","Makkah","Madinah","Riyadh","Dammam","Taif","Abha","Tabuk","Buraydah","Hail","Jazan","Najran",
        "Cairo","Dubai","Kuwait City","Doha","Istanbul","Karachi","Jakarta","Kuala Lumpur","London","Paris","New York","Sydney")
    private val found=ConcurrentHashMap<String,String>()

    /** Arabic and Urdu readers read the Arabic name. */
    fun arabicRead(context: Context)=Counts.language(context) in setOf("ar","ur")
    /** The first name in Latin letters among the names a place is searched by. */
    fun latin(terms: String)=terms.split('|').firstOrNull {t->t.any {it in 'A'..'Z'}}

    /** The larger Arab places the lists write in Latin letters only, by their Arabic names. */
    fun arabicOf(context: Context,code: String): Map<String,String> {
        val all=arabic ?: runCatching {
            context.assets.open("cities-ar.tsv").bufferedReader().useLines {l->l.map {it.split('\t')}.filter {it.size==3}.groupBy({it[0]},{it[1] to it[2]}).mapValues {it.value.toMap()}}
        }.getOrDefault(emptyMap()).also {arabic=it}
        return all[code].orEmpty()
    }
    @Volatile private var arabic: Map<String,Map<String,String>>?=null
    private val arabicWord=Regex("[\\u0621-\\u064A\\u064B-\\u0652 \\-]+")
    /** A far city as the person wrote it: who looks for «أنقرة» is shown «أنقرة», where the list says Ankara and spells it in several tongues. */
    fun written(name: String,names: String,asked: String): String {
        if(asked.none {it in '\u0600'..'\u06FF'} || name.any {it in '\u0600'..'\u06FF'})return name
        val term=citySearchKey(asked);val said=asked.trim()
        return names.split('|').filter {arabicWord.matches(it) && citySearchKey(it).startsWith(term)}.sortedWith(compareBy({-it.commonPrefixWith(said).length},{it.length})).firstOrNull() ?: name
    }

    fun shown(context: Context,city: City): String {
        if(arabicRead(context) && city.catalogId!=null && city.name.none {it in '\u0600'..'\u06FF'})
            return arabicOf(context,city.countryCode.orEmpty())[city.catalogId] ?: city.name
        if(city.name.none {it in '\u0600'..'\u06FF'} || arabicRead(context)) return city.name
        val id=city.catalogId
        if(id==null) return Cities.all.indexOfFirst {it.name==city.name && it.latitude==city.latitude}.let {first.getOrNull(it)} ?: city.name
        val key="${city.countryCode}:$id"
        found[key]?.let {return it}
        val kept=context.getSharedPreferences("city_names",Context.MODE_PRIVATE)
        val name=kept.getString(key,null) ?: runCatching {CityCatalog.latinName(context,city.countryCode.orEmpty(),id)}.getOrNull()?.also {kept.edit().putString(key,it).apply()} ?: city.name
        found[key]=name
        return name
    }
}
/** The city as the language of Najwa writes it. */
internal fun City.shown(context: Context)=CityNames.shown(context,this)
