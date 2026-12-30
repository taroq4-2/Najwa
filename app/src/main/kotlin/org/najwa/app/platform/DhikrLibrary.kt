package org.najwa.app.platform

import android.content.Context
import org.najwa.app.R
import org.najwa.core.Adhkar
import org.najwa.core.Dhikr
import org.najwa.core.DhikrCategory
import org.najwa.core.guide

/** The doors of the library, in the order a day meets them. */
enum class DhikrDoor(val id: String,val title: Int,val glyph: String) {
    DAILY("daily",R.string.lib_daily_23,"home"),PRAYER("prayer",R.string.lib_prayer_23,"mosque"),QURAN("quran",R.string.lib_quran_23,"mushaf"),GENERAL("general",R.string.lib_general_23,"hands"),REFUGE("refuge",R.string.lib_refuge_23,"shield"),
    RELIEF("relief",R.string.lib_relief_23,"heart"),PRAISE("praise",R.string.lib_praise_23,"beads"),SLEEP("sleep",R.string.lib_sleep_23,"moon"),FOOD("food",R.string.lib_food_23,"leaf"),TRAVEL("travel",R.string.lib_travel_23,"plane"),
    PEOPLE("people",R.string.lib_people_23,"people"),SICK("sick",R.string.lib_sick_23,"drop"),DEAD("dead",R.string.lib_dead_23,"tree"),SKY("sky",R.string.lib_sky_23,"sun"),HAJJ("hajj",R.string.lib_hajj_23,"walk")
}
/** One of the library, with when it is said. */
data class LibraryDhikr(val door: DhikrDoor,val dhikr: Dhikr,val note: String)

/** Every dhikr Najwa has: those of the daily pages, and the rest by its door (assets/adhkar/library.tsv). */
object DhikrLibrary {
    @Volatile private var kept: List<LibraryDhikr>?=null
    fun all(context: Context): List<LibraryDhikr> = kept ?: synchronized(this) {kept ?: runCatching {
        context.assets.open("adhkar/library.tsv").bufferedReader().useLines {lines->lines.filter {it.isNotBlank() && !it.startsWith('#')}.mapNotNull {l->
            val f=l.split('\t');val door=DhikrDoor.entries.firstOrNull {it.id==f[0]};if(f.size!=5 || door==null) null else LibraryDhikr(door,Dhikr(f[4],f[1].toInt(),f[2]),f[3])
        }.toList()}
    }.getOrDefault(emptyList()).also {kept=it}}
    /** The daily pages' and the changing adhkar's own, each once. */
    val daily: List<Dhikr> by lazy {(DhikrCategory.entries.flatMap(Adhkar::items)+Adhkar.quranDuas+Adhkar.sunnahDuas+Adhkar.shortDhikr).filter {it.guide==null}.distinctBy {letters(it.text)}}
    /** How many different adhkar there are in the app. */
    fun count(context: Context)=(daily.map {letters(it.text)}+all(context).map {letters(it.dhikr.text)}).toSet().size
    /** Arabic letters alone, one shape for each: what is typed without marks finds what is written with them. */
    fun letters(text: String)=buildString(text.length) {
        var space=false
        for(ch in text) {
            val c=when(ch) {'أ','إ','آ','ٱ'->'ا';'ى'->'ي';'ة'->'ه';'ؤ'->'و';'ئ'->'ي';else->ch}
            if(c in 'ء'..'ي' && c!='ـ') {if(space && isNotEmpty())append(' ');space=false;append(c)} else if(ch.isWhitespace() || ch=='،' || ch=='.')space=true
        }
    }
    /** A word with «ال» finds the same word joined to another letter: «الاستسقاء» in «للاستسقاء». */
    private fun holds(t: String,w: String)=w in t || w.length>4 && w.startsWith("ال") && w.drop(2) in t
    /** Every word asked for is in its words, its occasion or its source. */
    fun search(context: Context,query: String): List<LibraryDhikr> {
        val words=letters(query).split(' ').filter {it.isNotEmpty()};if(words.isEmpty())return emptyList()
        return all(context).filter {d->val t=letters(d.dhikr.text)+" "+letters(d.note)+" "+letters(d.dhikr.source);words.all {holds(t,it)}}
    }
    /** The same among the daily pages'. */
    fun searchDaily(query: String): List<Dhikr> {val words=letters(query).split(' ').filter {it.isNotEmpty()};return if(words.isEmpty()) emptyList() else daily.filter {d->val t=letters(d.text)+" "+letters(d.source);words.all {holds(t,it)}}}
}
