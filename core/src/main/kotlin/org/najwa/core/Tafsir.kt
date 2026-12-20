package org.najwa.core

/**
 * One step of a tafsir: a phrase of the ayah, quoted, and what it means.
 * An opening remark before the first quoted phrase has an empty [phrase].
 */
data class Gloss(val phrase: String,val meaning: String)

/** Reads Tafsir al-Jalalayn, where the words of the Quran are quoted in « » and explained after them. */
object Tafsir {
    /** "sura|ayah|text" lines, comments starting with #, into ayah key → text. */
    fun parseFile(lines: Sequence<String>): Map<Int,String> {
        val out=HashMap<Int,String>(6300)
        lines.forEach {line->
            if(line.isBlank() || line.startsWith("#")) return@forEach
            val a=line.indexOf('|'); val b=line.indexOf('|',a+1)
            if(a<=0 || b<=a) return@forEach
            val sura=line.substring(0,a).toIntOrNull() ?: return@forEach
            val aya=line.substring(a+1,b).toIntOrNull() ?: return@forEach
            if(sura in 1..114 && aya in 1..286) out[key(sura,aya)]=line.substring(b+1).trim()
        }
        return out
    }
    fun key(sura: Int,aya: Int)=sura*1000+aya

    /** Words before a quote that show it is another verse brought as evidence, not a phrase of this ayah. */
    private val citing=listOf("بدليل","قال تعالى","قوله تعالى","كقوله","لقوله")

    /**
     * The tafsir as phrase → meaning steps, in order. A verse quoted from elsewhere as evidence stays inside
     * the step it supports; [inAyah], when given, also keeps there a comparison («كـ…») that is not in this ayah.
     */
    fun glosses(text: String,inAyah: ((String)->Boolean)?=null): List<Gloss> {
        val steps=glossSteps(text)
        val out=ArrayList<Gloss>()
        for((g,open) in steps) {
            val before=if(open>0) text.substring(0,open).trimEnd() else ""
            val cited=g.phrase.isNotEmpty() && out.isNotEmpty() &&
                (citing.any {before.endsWith(it)} || (inAyah!=null && g.phrase.startsWith("ك") && !inAyah(g.phrase)))
            if(cited) {val p=out.removeAt(out.size-1); out+=p.copy(meaning=listOf(p.meaning,"«${g.phrase}»",g.meaning).filter {it.isNotEmpty()}.joinToString(" "))}
            else out+=g
        }
        return out
    }

    private fun glossSteps(text: String): List<Pair<Gloss,Int>> {
        val out=ArrayList<Gloss>(); val at=ArrayList<Int>()
        var i=0
        val intro=text.substringBefore('«',text).let(::tidy)
        if(intro.isNotEmpty() && text.contains('«')) {out+=Gloss("",intro);at+=0}
        else if(!text.contains('«')) return if(intro.isEmpty()) emptyList() else listOf(Gloss("",intro) to 0)
        while(true) {
            val open=text.indexOf('«',i); if(open<0) break
            val close=text.indexOf('»',open+1); if(close<0) break
            val next=text.indexOf('«',close+1).let {if(it<0) text.length else it}
            val phrase=text.substring(open+1,close).trim()
            val meaning=tidy(text.substring(close+1,next))
            // Two phrases quoted back to back share the meaning that follows them.
            if(phrase.isNotEmpty()) {
                if(meaning.isEmpty() && next<text.length) {
                    val after=text.indexOf('»',next+1)
                    if(after>0) {i=next;out+=Gloss(phrase,"");at+=open;continue}
                }
                out+=Gloss(phrase,meaning);at+=open
            }
            i=next
        }
        // A phrase left without a meaning takes the one after it.
        for(k in out.indices.reversed()) if(out[k].meaning.isEmpty() && k+1<out.size) out[k]=out[k].copy(meaning=out[k+1].meaning)
        return out.indices.filter {out[it].meaning.isNotEmpty() || out[it].phrase.isNotEmpty()}.map {out[it] to at[it]}
    }

    /** Leading joiners and stray marks off; inner punctuation kept. */
    private fun tidy(s: String)=s.trim().trimStart(':','،',',','-',' ').trimEnd(' ','،',',',':').trim()

    /** The plain text with the quoted words marked by ranges, for drawing them apart. */
    fun quotedRanges(text: String): List<IntRange> {
        val out=ArrayList<IntRange>()
        var i=0
        while(true) {
            val open=text.indexOf('«',i); if(open<0) break
            val close=text.indexOf('»',open+1); if(close<0) break
            out+=open..close; i=close+1
        }
        return out
    }
}
