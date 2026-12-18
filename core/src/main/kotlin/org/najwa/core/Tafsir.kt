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

    /** The tafsir as phrase → meaning steps, in order. */
    fun glosses(text: String): List<Gloss> {
        val out=ArrayList<Gloss>()
        var i=0
        val intro=text.substringBefore('«',text).let(::tidy)
        if(intro.isNotEmpty() && text.contains('«')) out+=Gloss("",intro)
        else if(!text.contains('«')) return if(intro.isEmpty()) emptyList() else listOf(Gloss("",intro))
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
                    if(after>0) {i=next;out+=Gloss(phrase,"");continue}
                }
                out+=Gloss(phrase,meaning)
            }
            i=next
        }
        // A phrase left without a meaning takes the one after it.
        for(k in out.indices.reversed()) if(out[k].meaning.isEmpty() && k+1<out.size) out[k]=out[k].copy(meaning=out[k+1].meaning)
        return out.filter {it.meaning.isNotEmpty() || it.phrase.isNotEmpty()}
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
