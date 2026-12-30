package org.najwa.app.platform

import android.content.Context
import org.json.JSONObject
import org.najwa.core.MemoPlan
import org.najwa.core.MushafText
import java.time.LocalDate

/** What the person leaves in the mushaf: ribbons, colours, notes, surahs at hand and pages being memorised (private, included in the backup). */
object AyahMarks {
    enum class Kind {BOOKMARK,HIGHLIGHT}
    private const val VERSES=6236
    const val NOTE_LIMIT=2_000
    private fun prefs(context: Context)=context.getSharedPreferences("reading",Context.MODE_PRIVATE)
    private fun raw(context: Context,kind: Kind)=prefs(context).getStringSet("marks_${kind.name}",emptySet()).orEmpty()
    private fun write(context: Context,kind: Kind,values: Collection<String>)=prefs(context).edit().putStringSet("marks_${kind.name}",values.toSet()).apply()
    fun bookmarks(context: Context)=raw(context,Kind.BOOKMARK).mapNotNull {it.toIntOrNull()}.filter {it in 0 until VERSES}.toSet()
    /** Verse → colour (0 gold, 1 green, 2 blue, 3 rose); marks of earlier versions are gold. */
    fun colours(context: Context): Map<Int,Int> = (raw(context,Kind.HIGHLIGHT)+prefs(context).getString("marks_colours",null).orEmpty().split(';').let {c->val on=raw(context,Kind.HIGHLIGHT);c.filter {it.substringBefore(':') in on}}).mapNotNull {
        val v=it.substringBefore(':').toIntOrNull()?.takeIf {n->n in 0 until VERSES} ?: return@mapNotNull null
        v to (it.substringAfter(':',"0").toIntOrNull() ?: 0).coerceIn(0,3)
    }.toMap()
    /** Marks of earlier versions, with the colour in the number itself, take today's form: the iPhone reads that one only. */
    fun settle(context: Context) {if(raw(context,Kind.HIGHLIGHT).any {':' in it})keepColours(context,colours(context))}
    fun highlights(context: Context)=colours(context).keys
    fun toggle(context: Context,kind: Kind,verse: Int) {
        if(kind==Kind.HIGHLIGHT) {colour(context,verse,if(verse in highlights(context)) null else 0);return}
        val now=bookmarks(context)
        write(context,kind,(if(verse in now) now-verse else now+verse).map {it.toString()})
    }
    fun colour(context: Context,verse: Int,colour: Int?) {
        val next=if(colour==null) colours(context)-verse else colours(context)+(verse to colour)
        keepColours(context,next)
    }
    private fun keepColours(context: Context,next: Map<Int,Int>) {
        // The verses by number alone, which every version and the iPhone read; their colours beside them.
        write(context,Kind.HIGHLIGHT,next.keys.map {it.toString()})
        prefs(context).edit().putString("marks_colours",next.filterValues {it>0}.entries.joinToString(";") {(v,c)->"$v:$c"}).apply()
    }

    /** The person's own words about a verse. */
    fun notes(context: Context): Map<Int,String> = prefs(context).getString("notes",null)?.let {raw->runCatching {
        val j=JSONObject(raw)
        j.keys().asSequence().mapNotNull {k->k.toIntOrNull()?.takeIf {it in 0 until VERSES}?.let {it to j.optString(k).take(NOTE_LIMIT)}}.filter {it.second.isNotBlank()}.toMap()
    }.getOrNull()}.orEmpty()
    fun note(context: Context,verse: Int,text: String) {
        val t=text.trim().take(NOTE_LIMIT)
        val next=if(t.isEmpty()) notes(context)-verse else notes(context)+(verse to t)
        prefs(context).edit().putString("notes",JSONObject().apply {next.forEach {(v,s)->put(v.toString(),s)}}.toString()).apply()
    }

    /** Pages kept with a ribbon, newest first. */
    fun pages(context: Context): List<Int> = numbers(context,"pages",1..Mushaf.PAGES)
    fun togglePage(context: Context,page: Int)=keep(context,"pages",pages(context).let {if(page in it) it-page else listOf(page)+it}.take(100))
    /** Surahs kept at hand, and those opened last. */
    fun pinned(context: Context)=numbers(context,"pinned",1..114)
    fun togglePin(context: Context,surah: Int)=keep(context,"pinned",pinned(context).let {if(surah in it) it-surah else it+surah})
    fun recent(context: Context)=numbers(context,"recent",1..114)
    fun opened(context: Context,surah: Int)=keep(context,"recent",(listOf(surah)+recent(context).filter {it!=surah}).take(8))
    private fun numbers(context: Context,key: String,range: IntRange)=
        prefs(context).getString(key,null).orEmpty().split(',').mapNotNull {it.toIntOrNull()?.takeIf {n->n in range}}.distinct()
    private fun keep(context: Context,key: String,list: List<Int>)=prefs(context).edit().putString(key,list.joinToString(",")).apply()

    /** Pages being memorised, each with the day of its next review. */
    fun memo(context: Context): Map<Int,MemoPlan.Memo> = prefs(context).getString("memo",null).orEmpty().split(';').mapNotNull {raw->runCatching {
        val page=raw.substringBefore('=').toInt();val f=raw.substringAfter('=').split(',')
        page.takeIf {it in 1..Mushaf.PAGES}?.let {it to MemoPlan.Memo(f[0].toInt().coerceIn(0,MemoPlan.gaps.lastIndex),LocalDate.parse(f[1]),LocalDate.parse(f[2]))}
    }.getOrNull()}.toMap()
    private fun keepMemo(context: Context,m: Map<Int,MemoPlan.Memo>)=
        prefs(context).edit().putString("memo",m.entries.joinToString(";") {(p,v)->"$p=${v.step},${v.due},${v.last}"}).apply()
    /** A page recited from memory: well, its next review is further away; not well, it comes back tomorrow. */
    fun reviewed(context: Context,page: Int,well: Boolean,today: LocalDate=WorshipDay.today(context)): MemoPlan.Memo {
        val m=memo(context);val next=MemoPlan.reviewed(m[page],today,well)
        keepMemo(context,m+(page to next))
        return next
    }
    /** Takes a review back: each page as it was, or gone if it was not being memorised. */
    fun restoreMemo(context: Context,before: Map<Int,MemoPlan.Memo?>)=keepMemo(context,(memo(context)-before.keys)+before.mapNotNull {(p,m)->m?.let {p to it}})
    fun dropMemo(context: Context,page: Int)=keepMemo(context,memo(context)-page)
    /** The pages whose review has come, the longest waiting first. */
    fun memoDue(context: Context,today: LocalDate=WorshipDay.today(context))=
        memo(context).filterValues {!it.due.isAfter(today)}.entries.sortedWith(compareBy({it.value.due},{it.key})).map {it.key}
}

/**
 * Search in the mushaf text as people type it: without vowel marks, in any form of alif and hamza, and in today's spelling
 * where the Uthmani one differs (الصلاة finds ٱلصَّلَوٰةَ). Places typed by name or number are found too.
 */
object MushafSearch {
    data class Hit(val verse: Int,val sura: Int,val aya: Int,val page: Int)

    fun normalize(text: String)=MushafText.key(text).replace(Regex(" +")," ").trim()

    @Volatile private var index: List<MushafText.Entry>?=null
    private fun entries(d: Mushaf.Data)=index ?: d.verses.map {MushafText.Entry(it.text)}.also {index=it}
    /** Builds the index ahead of the first search. */
    fun warm(d: Mushaf.Data) {entries(d)}

    fun search(d: Mushaf.Data,query: String,limit: Int=200): List<Hit> {
        val q=normalize(query)
        if(q.length<2)return emptyList()
        val loose=MushafText.looseQuery(query).takeIf {it.length>=3}
        val all=entries(d)
        // The very words first, so a loose likeness never takes the place of a verse that has them.
        val same=all.indices.filter {all[it].says(q)}.take(limit)
        val seatless=MushafText.seatless(query)
        val like=if(same.size>=limit || loose==null && seatless==null) emptyList() else same.toSet().let {have->all.indices.asSequence().filter {it !in have && all[it].isLike(loose,seatless)}.take(limit-same.size).toList()}
        return (same+like).map {i->d.verses[i].let {v->Hit(i,v.sura,v.aya,d.pageOf(i))}}
    }
    fun surahs(d: Mushaf.Data,query: String)=if(query.isBlank()) emptyList() else d.surahs.filter {MushafText.surahMatches(it.name,it.latin,query,MushafText.turkishNames[it.number-1])}
        .sortedBy {!MushafText.surahIsNamed(it.name,it.latin,query,MushafText.turkishNames[it.number-1])}
    fun jumps(d: Mushaf.Data,query: String)=MushafText.jumps(query,{d.surahs[it-1].verses}) {name->surahs(d,name).map {it.number}}
}
