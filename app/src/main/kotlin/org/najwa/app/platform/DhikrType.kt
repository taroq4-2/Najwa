package org.najwa.app.platform

import android.content.Context
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.LineHeightSpan
import android.text.style.MetricAffectingSpan
import android.util.LruCache
import androidx.core.content.res.ResourcesCompat
import org.najwa.app.R
import org.najwa.core.LockFont
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/**
 * The faces of the adhkar and of the person's own designs. Apple's Geeza, Damascus and Nile are not Android's to use: free
 * faces of the same hand stand for them (Noto Naskh Arabic, Amiri and Markazi Text, SIL Open Font License).
 */
object DhikrFonts {
    fun face(context: Context,font: LockFont,bold: Boolean=false): Typeface = when(font) {
        LockFont.ROUNDED -> load(context,if(bold)R.font.noto_sans_arabic_bold else R.font.noto_sans_arabic_regular,Typeface.SANS_SERIF)
        LockFont.PLAIN -> if(bold)Typeface.DEFAULT_BOLD else Typeface.SANS_SERIF
        LockFont.SERIF -> if(bold)Typeface.create(Typeface.SERIF,Typeface.BOLD) else Typeface.SERIF
        LockFont.NASKH -> load(context,R.font.kfgqpc_hafs,Typeface.SERIF)
        LockFont.GEEZA -> load(context,R.font.noto_naskh_arabic,Typeface.SERIF)
        LockFont.DAMASCUS -> load(context,if(bold)R.font.amiri_bold else R.font.amiri_regular,Typeface.SERIF)
        LockFont.NILE -> load(context,R.font.markazi_text,Typeface.SERIF)
    }
    private fun load(context: Context,id: Int,other: Typeface)=runCatching {ResourcesCompat.getFont(context.applicationContext ?: context,id)}.getOrNull() ?: other
}

/**
 * Sets a dhikr in the chosen face, and answers how large it can stand in a place without a word cut or left out.
 * Every measure is in dp; the drawing is scaled to the screen afterwards, so that a preview and a widget are the same.
 */
class DhikrType(private val context: Context,wanted: LockFont,private val text: String,private val bold: Boolean=false) {
    /** The face for these words: one that lacks a sign of theirs would have it borrowed in the middle of a word. */
    val font: LockFont=if(wanted in setOf(LockFont.NILE,LockFont.DAMASCUS) && lacks(DhikrFonts.face(context,wanted),text)) LockFont.GEEZA else wanted
    private val face=DhikrFonts.face(context,font,bold)
    private val lender=if(font==LockFont.NASKH) DhikrFonts.face(context,LockFont.GEEZA) else face
    /** What makes the faces look equally large beside one another. */
    val even=when(font) {LockFont.ROUNDED,LockFont.PLAIN,LockFont.SERIF->1f;LockFont.NASKH->1.16f;LockFont.GEEZA->1.08f;LockFont.DAMASCUS->1.2f;LockFont.NILE->1.36f}
    private val rtl=isRtl(text)
    private val runs=if(font==LockFont.NASKH) runs(text) else listOf(text to false)
    private val styled: CharSequence=SpannableStringBuilder().apply {
        runs.forEach {(part,borrowed)->val at=length;append(part);if(borrowed)setSpan(Borrowed(lender),at,length,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)}
    }

    /** How far the ink of these words rises over the line and falls under it, for a letter size of one. */
    private val ink: Pair<Float,Float> by lazy {
        remember("i $bold $font $text") {
            var top=0f;var bottom=0f;val box=Rect()
            runs.forEach {(part,borrowed)->
                val p=paint(if(borrowed) 90f/U else 100f/U,if(borrowed) lender else face)
                val line=part.replace('\n',' ')
                p.getTextBounds(line,0,line.length,box)
                top=max(top,-box.top/100f);bottom=max(bottom,box.bottom/100f)
            }
            top to bottom
        }
    }
    /** The height of a line for a letter size of one: the marks of one line never reach the letters of another. */
    val pitch get()=max(ink.first+ink.second+.05f,1.3f)

    private fun paint(size: Float,face: Typeface)=TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
        typeface=face;textSize=size*U;textLocale=ARABIC;if(bold && font in setOf(LockFont.GEEZA,LockFont.NILE)) fontVariationSettings="'wght' 700"
    }

    private fun layout(size: Float,width: Float,center: Boolean=true): StaticLayout {
        val p=paint(size*even,face)
        val whole=SpannableStringBuilder(styled)
        val line=ceil(pitch*size*even*U).toInt();val under=((pitch-ink.first-ink.second)/2+ink.second)*size*even*U
        whole.setSpan(Line(line,under.toInt()),0,whole.length,Spanned.SPAN_INCLUSIVE_EXCLUSIVE)
        return StaticLayout.Builder.obtain(whole,0,whole.length,p,max(ceil(width*U).toInt(),1))
            .setAlignment(if(center) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL).setIncludePad(false)
            .setTextDirection(if(rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
            .setBreakStrategy(android.graphics.text.LineBreaker.BREAK_STRATEGY_SIMPLE).setHyphenationFrequency(Layout.HYPHENATION_FREQUENCY_NONE).build()
    }
    private fun lines(size: Float,width: Float)=layout(size,width).lineCount
    private fun height(size: Float,width: Float)=lines(size,width)*pitch*size*even
    /** The widest word, for a letter size of one: no word is ever broken in two. */
    private val widest: Float by lazy {
        remember("w $bold $font $text") {
            text.split(Regex("\\s+")).filter {it.isNotEmpty()}.maxOfOrNull {w->
                (if(font==LockFont.NASKH) runs(w) else listOf(w to false)).sumOf {(part,borrowed)->paint(if(borrowed) 90f/U else 100f/U,if(borrowed) lender else face).measureText(part).toDouble()}.toFloat()
            }?.let {it/100f*even} ?: 0f
        }
    }

    data class Fit(val size: Float,val width: Float,val height: Float,val lines: Int)

    /** Whether the whole dhikr can be read in the room at [least]. */
    fun fits(width: Float,height: Float,least: Float): Boolean = remember("s $bold $font $width $height $least $text") {
        width>20 && height>8 && widest*least<=width-1 && height(least,width-1)<=height
    }
    /** The largest size at which the whole dhikr stands in the room, up to [most]; null when even [least] is too large. */
    fun fit(width: Float,height: Float,least: Float,most: Float): Fit? {
        if(!fits(width,height,least))return null
        return remember("f $bold $font $width $height $least $most $text") {
            val top=if(widest>0) min(most,(width-1)/widest) else most
            var low=least;var high=max(top,least)
            if(height(high,width-1)<=height)low=high else while(high-low>.2f) {val mid=(low+high)/2;if(height(mid,width-1)<=height)low=mid else high=mid}
            laid(low,width)
        }
    }
    /** The words at a size, in lines of like length: no word is left alone on the last. */
    fun laid(size: Float,room: Float): Fit = remember("l $bold $font $size $room $text") {
        val n=lines(size,room-1);val word=widest*size
        var low=room/2;var high=room
        if(n>1)while(high-low>1) {val mid=(low+high)/2;if(word<=mid-1 && lines(size,mid-1)==n)high=mid else low=mid}
        Fit(size,ceil(high),n*pitch*size*even,n)
    }
    /** What stands in the room whatever it takes: asked for a shape without room, the words are still whole, only smaller. */
    fun forced(width: Float,height: Float,least: Float,most: Float)=fit(width,height,least,most) ?: fit(width,height,4f,least) ?: laid(4f,width)

    /** Draws the words in a box of [width]×[height] whose corner is at (x, y), in dp. */
    fun draw(canvas: android.graphics.Canvas,f: Fit,x: Float,y: Float,width: Float,height: Float,center: Boolean,color: Int,shadow: Int=0) {
        val l=layout(f.size,f.width,center)
        l.paint.color=color
        if(shadow!=0)l.paint.setShadowLayer(2f*U,0f,.5f*U,shadow)
        canvas.save()
        val left=if(center) x+(width-f.width)/2 else if(rtl) x+width-f.width else x
        canvas.translate(left,y+(height-l.height/U)/2)
        canvas.scale(1/U,1/U)
        l.draw(canvas)
        canvas.restore()
    }

    private class Borrowed(private val face: Typeface): MetricAffectingSpan() {
        override fun updateDrawState(p: TextPaint) {p.typeface=face;p.textSize*=.9f}
        override fun updateMeasureState(p: TextPaint) {p.typeface=face;p.textSize*=.9f}
    }
    private class Line(private val height: Int,private val under: Int): LineHeightSpan {
        override fun chooseHeight(text: CharSequence?,start: Int,end: Int,spanstartv: Int,v: Int,fm: Paint.FontMetricsInt) {
            fm.descent=under;fm.ascent=under-height;fm.top=fm.ascent;fm.bottom=fm.descent
        }
    }

    companion object {
        /** Measured four times finer than a dp, since Android rounds a line's width and height to whole units. */
        private const val U=4f
        private val ARABIC=java.util.Locale("ar")
        private val kept=LruCache<String,Any>(900)
        @Suppress("UNCHECKED_CAST")
        private fun <T: Any> remember(key: String,make: ()->T): T = (kept.get(key) as T?) ?: make().also {kept.put(key,it)}

        private fun lacks(face: Typeface,text: String): Boolean {
            val p=Paint().apply {typeface=face}
            return text.toSet().any {it in '\u0600'..'\u06FF' && !p.hasGlyph(it.toString())}
        }
        /** The person's own words may be in any language. */
        fun isRtl(s: String): Boolean {
            val first=s.firstOrNull {it.isLetter()} ?: return true
            return first in '\u0590'..'\u08FF' || first in '\uFB1D'..'\uFEFF'
        }
        /** What the mushaf's font draws by itself: it has a round sign in place of «،», and no «آ» in one piece. */
        private fun known(c: Char)=when(c) {
            in '\u0621'..'\u063A',in '\u0640'..'\u0657',in '\u0660'..'\u0669','\u0670','\u0671',in '\u06D6'..'\u06DE',in '\u06E0'..'\u06E9','\u06ED',' ','\n','\u00A0' -> true
            else -> false
        }
        /** The words in runs: those the mushaf's font writes, and those borrowed from the naskh. */
        fun runs(text: String): List<Pair<String,Boolean>> {
            // The same letter in its two parts, which the font joins as the mushaf does.
            val whole=text.replace("\u0622","\u0627\u0653")
            // A word in Urdu or Persian is kept in one face, or its letters would not join.
            if(whole.any {it in '\u0600'..'\u06FF' && !known(it) && it.isLetter()})return listOf(text to true)
            val out=mutableListOf<Pair<StringBuilder,Boolean>>()
            whole.forEach {c->
                val b=!known(c)
                if(out.lastOrNull()?.second==b)out.last().first.append(c) else out+=StringBuilder().append(c) to b
            }
            return out.map {it.first.toString() to it.second}
        }
    }
}
