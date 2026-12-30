package org.najwa.core

/**
 * One step of a tafsir: a phrase of the ayah, quoted, and what it means.
 * An opening remark before the first quoted phrase has an empty [phrase].
 */
data class Gloss(val phrase: String,val meaning: String,
    /** Where the phrase sits in the ayah; null when it was not looked for. */
    val place: IntRange?=null,
    /** The commentator's own wording (another reading, say), not the mushaf's: not shown in the mushaf's letters. */
    val other: Boolean=false)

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
            if(sura in 1..114 && aya in 1..286) out[key(sura,aya)]=quoted(line.substring(b+1).trim())
        }
        return out
    }
    fun key(sura: Int,aya: Int)=sura*1000+aya
    /** Some ayahs quote with round brackets all through: the same marks everywhere. */
    private fun quoted(t: String)=if('«' !in t && '»' !in t && '(' in t) t.replace('(','«').replace(')','»') else t

    /** The tafsir as phrase → meaning steps, in order. */
    fun glosses(text: String): List<Gloss> = join(steps(text))

    /**
     * The steps of one ayah, each with the place of its phrase in [ayah]. The commentator goes through the ayah in order, so
     * a phrase is looked for after the one before it first; a word that comes twice is then the one he explains. The tafsir
     * also quotes other ayahs and readings: those stay inside the explanation, never shown as words of this ayah.
     */
    fun glosses(text: String,ayah: String): List<Gloss> {
        val out=ArrayList<Gloss>();var from=0
        for(g in steps(text)) {
            if(g.phrase.isEmpty()) {out+=g;continue}
            val at=find(ayah,g.phrase,from) ?: find(ayah,g.phrase)
            if(at!=null) {
                from=at.last+1
                val own=ayah.substring(at);val same=sameWords(own,g.phrase)
                out+=Gloss(if(same) own else g.phrase,g.meaning,at,!same)
                continue
            }
            val more="«${g.phrase}»"+if(g.meaning.isEmpty()) "" else " "+g.meaning
            val last=out.removeLastOrNull()
            out+=last?.copy(meaning=if(last.meaning.isEmpty()) more else last.meaning+" "+more) ?: Gloss("",more)
        }
        return join(out)
    }

    /** A phrase left without a meaning takes the one after it: two quoted back to back share it. */
    private fun join(list: List<Gloss>): List<Gloss> {
        val out=list.toMutableList()
        for(k in out.indices.reversed()) if(out[k].meaning.isEmpty() && k+1<out.size) out[k]=out[k].copy(meaning=out[k+1].meaning)
        return out.filter {it.meaning.isNotEmpty() || it.phrase.isNotEmpty()}
    }

    private fun steps(text: String): List<Gloss> {
        val first=text.indexOf('«')
        if(first<0) return tidy(text).let {if(it.isEmpty()) emptyList() else listOf(Gloss("",it))}
        val out=ArrayList<Gloss>()
        tidy(text.substring(0,first)).let {if(it.isNotEmpty()) out+=Gloss("",it)}
        var i=first
        while(true) {
            val open=text.indexOf('«',i); if(open<0) break
            val close=text.indexOf('»',open+1); if(close<0) break
            val next=text.indexOf('«',close+1).let {if(it<0) text.length else it}
            val phrase=text.substring(open+1,close).trim()
            if(phrase.isNotEmpty()) out+=Gloss(phrase,tidy(text.substring(close+1,next)))
            i=next
        }
        return out
    }

    /** A letter with the marks written over it, as [start, end) in the text. */
    private class Sign(val start: Int,var end: Int,val letter: Char,val marks: StringBuilder=StringBuilder())
    private fun signs(s: String): List<Sign> {
        val out=ArrayList<Sign>()
        s.forEachIndexed {i,c->
            if(Character.getType(c)==Character.NON_SPACING_MARK.toInt() && out.isNotEmpty()) out.last().apply {end=i+1;marks.append(c)} else out+=Sign(i,i+1,c)
        }
        return out
    }
    /** The letter alone, without the marks it carries in the mushaf. Every alif and hamza is one letter. */
    private fun base(x: Sign): Char? {
        // A small yeh written over the line, and a waw that carries the small alif and is read as one.
        if('\u06E7' in x.marks) return 'ي'
        if(x.letter=='و' && '\u0670' in x.marks && '\u064E' !in x.marks) return 'ا'
        return when(x.letter) {
            in '\u064B'..'\u065F','\u0670','\u0640',in '\u06D6'..'\u06ED' -> null
            'أ','إ','آ','ٱ','ء','ؤ','ئ','ا' -> 'ا'
            'ى' -> 'ي'
            'ة' -> 'ه'
            else -> x.letter.takeIf {it.isLetter()}
        }
    }

    /** Where a quoted phrase sits in the ayah, comparing letters only: the tafsir is in plain script, the ayah in the mushaf's. */
    fun find(ayah: String,phrase: String,after: Int=0): IntRange? {
        val want=signs(phrase).mapNotNull(::base).filter {it!='ا'};val count=want.size
        if(count<2) return null
        val all=ArrayList<Char>();val at=ArrayList<Int>()
        signs(ayah).forEach {x->if(x.start>=after) base(x)?.takeIf {it!='ا'}?.let {all+=it;at+=x.start}}
        if(all.size<count) return null
        // Whole words first; then a word that only carries a joined particle (و ف ب ل ك س). Never the middle of another word.
        fun spaced(a: Int,b: Int)=ayah.indexOf(' ',a).let {it in a until b}
        fun opens(i: Int)=i==0 || spaced(at[i-1],at[i])
        fun closes(i: Int)=i+count==all.size || spaced(at[i+count-1],at[i+count])
        val found=(0..all.size-count).filter {all.subList(it,it+count)==want && closes(it)}
        val start=found.firstOrNull(::opens) ?: found.firstOrNull {i->
            i>0 && all[i-1] in "وفبلكس" && (opens(i-1) || (i>1 && opens(i-2) && all[i-2] in "وف"))} ?: return null
        // Whole words: the alifs left out of the comparison belong to them too.
        val low=ayah.lastIndexOf(' ',at[start])+1
        val to=ayah.indexOf(' ',at[start+count-1]).let {if(it<0) ayah.length else it}
        return low until to
    }

    /**
     * Whether the mushaf's words and the commentator's are the same words. An alif written on the line in one and missing
     * from the other makes another word (الكافر and الكفار); one written small above the line may be left out in plain script.
     */
    internal fun sameWords(own: String,phrase: String): Boolean {
        // A letter, or an alif: '!' one that must be in both, '?' one that may be left out.
        fun read(s: String): String {
            val out=StringBuilder()
            fun alif(sure: Boolean) {when(out.lastOrNull()) {'!'->{};'?'->if(sure)out[out.length-1]='!';else->out.append(if(sure) '!' else '?')}}
            signs(s).forEach {x->
                val small=x.letter in "\u0670" || x.marks.any {it in "\u0670\u0654\u0655"}
                val b=base(x)
                when {
                    b!=null && b!='ا' -> {out.append(b);if(small)alif(false)}
                    // The alif after a waw of the plural, and the alif of joining, are written and not read.
                    b!=null -> alif(!(x.letter in "ٱوءأإؤئ" || x.marks.any {it in "\u06DF\u0652\u06E0"}))
                    small -> alif(false)
                }
            }
            return out.toString()
        }
        val a=read(own);val b=read(phrase)
        fun Char.alif()=this=='!' || this=='?'
        // The words may begin inside the mushaf's (a joined و or ف left out of the quotation).
        fun match(from: Int): Boolean {
            var i=from;var j=0
            while(i<a.length || j<b.length) {
                if(i<a.length && j<b.length) {
                    if(!a[i].alif() && !b[j].alif()) {if(a[i]!=b[j])return false;i++;j++;continue}
                    if(a[i].alif() && b[j].alif()) {i++;j++;continue}
                }
                if(i<a.length && a[i].alif()) {if(a[i]=='!')return false;i++;continue}
                if(j<b.length && b[j].alif()) {if(b[j]=='!')return false;j++;continue}
                return false
            }
            return true
        }
        return (0 until maxOf(minOf(a.length,4),1)).any(::match)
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
