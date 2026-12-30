package org.najwa.app.platform

import android.content.Context
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.MetricAffectingSpan
import android.util.LruCache
import androidx.core.graphics.PathParser
import org.najwa.core.Adhkar
import org.najwa.core.LockAlign
import org.najwa.core.LockDesign
import org.najwa.core.LockFont
import org.najwa.core.LockRect
import org.najwa.core.LockSlot
import org.najwa.core.LockWeight
import org.najwa.core.CountdownPhase
import java.time.Instant
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

// The hand that draws a design. Rank is told by size, weight and strength, never by colour, so a design is read on any picture.
// Every line is measured before it is drawn: nothing is cut, and no two words of a row differ in size by accident.

/** Where a running clock stands in a widget: Android moves it by itself, and the picture leaves its place empty. In dp. */
data class LiveSpot(val x: Float,val y: Float,val width: Float,val height: Float,val size: Float,val side: Int,val color: Int,val weight: LockWeight,val until: Instant)

/** The face in which the phone itself runs a clock. */
object PhoneClock {
    val face: Typeface by lazy {Typeface.create("sans-serif-medium",Typeface.NORMAL)}
    /** The same time in the other figures: a launcher follows the phone's language, whatever Najwa's is. */
    fun figures(s: String): List<String> = listOf(s.map {if(it in '٠'..'٩') '0'+(it-'٠') else it}.joinToString(""),s.map {if(it in '0'..'9') '٠'+(it-'0') else it}.joinToString(""))
    /** The widest it can stand, for letters of [size]. */
    fun width(s: String,size: Float): Float {val p=TextPaint(Paint.ANTI_ALIAS_FLAG).apply {typeface=face;textSize=100f;fontFeatureSettings="'tnum'"};return figures(s).maxOf(p::measureText)*size/100f}
}

/** What a drawing is made with: its ink, the ink of what stands out, and the places left for the running clocks (null: they are written), [most] of them. */
class LockInk(val color: Int,val accent: Int=color,val live: MutableList<LiveSpot>?=null,val most: Int=2)

internal object LockSigns {
    private val own=mapOf(
        "mosque" to "M5 12 A6 6 0 0 1 17 12 M5 12 V21 H17 V12 M11 3 V6 M20.500 6 V21 M2 21 H22 M9 21 V16 H13 V21",
        "speaker" to "M3 9 H7 L12 5 V19 L7 15 H3 Z M16.200 8 A5.500 5.500 0 0 1 16.200 16 M19 5.500 A9 9 0 0 1 19 18.500",
        "people" to "M9 4.600 A3.400 3.400 0 1 0 9 11.400 A3.400 3.400 0 1 0 9 4.600 M3 20 A6 6 0 0 1 15 20 M17 6.400 A2.600 2.600 0 1 0 17 11.600 A2.600 2.600 0 1 0 17 6.400 M17.500 14.500 C20 15 21.500 17 21.500 19.500",
        "moon" to "M16 3.500 C8 3 3 8.500 3.500 13 C4 18.500 10 22 17 19.500 C11.500 18 8.500 14 9.500 9.500 C10.300 6.500 12.800 4.300 16 3.500 Z",
        "sunrise" to "M7 15 A5 5 0 0 1 17 15 M2 18 H22 M12 3 V6.500 M4.500 8 L6.500 10 M19.500 8 L17.500 10 M7 21 H17",
        "calendar" to "M4 6 H20 V20 H4 Z M4 10 H20 M8 3 V7 M16 3 V7 M8 14 V14.100 M12 14 V14.100 M16 14 V14.100",
        "pin" to "M12 22 C1 11 5 3 12 3 C19 3 23 11 12 22 Z M12 7.500 A2.500 2.500 0 1 0 12 12.500 A2.500 2.500 0 1 0 12 7.500",
        "sparkle" to "M12 3 Q13 11 21 12 Q13 13 12 21 Q11 13 3 12 Q11 11 12 3 Z",
        "check" to "M5 12 L10 17 L20 7","plus" to "M12 5 V19 M5 12 H19",
        "book" to "M12 6 L6 4 L3 5 V19 L6 18 L12 20 L18 18 L21 19 V5 L18 4 Z M12 6 V20",
        "beads" to "M12 4 A7 7 0 1 0 12 18 A7 7 0 1 0 12 4 M12 18 V22 M10.500 22 H13.500",
        "flame" to "M12 2.500 C13 7 19 9 18.500 15 C18 19 15 21.500 12 21.500 C9 21.500 5.500 19 5.500 15 C5.500 12 7.500 10.500 8.500 8.500 C9 11 11.500 9 12 2.500 Z",
        "sun" to "M12 8 A4 4 0 1 0 12 16 A4 4 0 1 0 12 8 M12 2 V5 M12 19 V22 M2 12 H5 M19 12 H22 M5 5 L7 7 M17 17 L19 19 M5 19 L7 17 M17 7 L19 5",
        "bell" to "M5 17 L7 14 V8 L9 5 H15 L17 8 V14 L19 17 Z M10 19.500 A2 2 0 0 0 14 19.500")
    private val made=HashMap<String,Path>()
    @Synchronized fun path(name: String): Path=made.getOrPut(name) {PathParser.createPathFromPathData(own[name] ?: org.najwa.app.ui.signText(name) ?: own.getValue("sparkle")) ?: Path()}
    /** A prayer by the sky of its hour. */
    fun sky(p: org.najwa.core.Prayer)=when(p) {
        org.najwa.core.Prayer.FAJR->"dawn";org.najwa.core.Prayer.SUNRISE->"sunrise";org.najwa.core.Prayer.DHUHR->"sun";org.najwa.core.Prayer.ASR->"afternoon"
        org.najwa.core.Prayer.MAGHRIB->"sunset";org.najwa.core.Prayer.ISHA->"moon"
    }
}

/** Sets words in the design's face and measures them; draws in a place of [w]×[h] dp whose corner is at ([ox], [oy]). */
class LockPen(val context: Context,val c: Canvas,val design: LockDesign,val data: LockData,val w: Float,val h: Float,val ink: LockInk,
              private val ox: Float=0f,private val oy: Float=0f,private val zoom: Float=1f,private val lit: Int?=null) {
    enum class Role {WORDS,LABEL}
    data class Item(val id: Int,val slot: LockSlot,val value: LockValue)

    /** The place against the one the shapes were first drawn for, and the person's own scale. */
    val unit=min(w/172f,h/76f)
    val scale=design.scale.toFloat().coerceIn(.8f,1.3f)
    /** Small lines grow less than large ones, or they would push them out. */
    val small=unit*scale.coerceIn(.92f,1.14f)
    val centered=design.align==LockAlign.CENTER
    val rtl=data.context.prayerLayoutDirection==android.view.View.LAYOUT_DIRECTION_RTL
    val hasBar=design.bar && data.hasRange

    /** The filled places, in reading order. What is hidden is said once. */
    val items: List<Item> by lazy {
        var veiled=false
        (0 until design.rect.places).mapNotNull {i->
            val s=design.slot(i);val v=data.value(s)
            if(v.isEmpty || (s.needsPrayer && data.countdown==null))return@mapNotNull null
            if(data.veils(s)) {if(veiled)return@mapNotNull null;veiled=true}
            Item(i,s,v)
        }
    }
    /** Nothing to say: no time in the far north, no place filled, or all of it hidden. */
    val isBare get()=when(design.rect) {
        LockRect.TIMES,LockRect.ARC->data.countdown==null
        LockRect.DATE->false
        LockRect.NIGHT->data.night==null
        LockRect.WEEK->data.prefs.hideDetails
        else->items.all {data.veils(it.slot)}
    }

    // ── Ink

    /** One place lit and the others quiet, when a row of the editor speaks of it. */
    private fun strength(place: Int?)=if(lit==null || place==lit) 1f else .3f
    fun color(a: Float=1f,place: Int?=null,accent: Boolean=false)=(if(accent) ink.accent else ink.color).alpha(a*(if(place==null && lit!=null) .45f else strength(place)))
    fun fill(color: Int)=Paint(Paint.ANTI_ALIAS_FLAG).apply {this.color=color}
    fun stroke(color: Int,width: Float)=Paint(Paint.ANTI_ALIAS_FLAG).apply {this.color=color;style=Paint.Style.STROKE;strokeWidth=width;strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND}
    /** What [erase] draws is taken away from what [draw] drew. */
    inline fun layer(draw: ()->Unit) {val n=c.saveLayer(null,null);draw();c.restoreToCount(n)}
    fun eraser()=Paint(Paint.ANTI_ALIAS_FLAG).apply {xfermode=PorterDuffXfermode(PorterDuff.Mode.CLEAR)}
    /** The left edge of something this wide that begins so far from where lines begin. */
    fun left(from: Float,wide: Float)=if(rtl) w-from-wide else from

    fun leaf(x: Float,y: Float,size: Float,a: Float=1f,accent: Boolean=false)=DhikrArt.mark(c,x,y,size,color(a,accent=accent))
    fun sign(name: String,x: Float,y: Float,size: Float,color: Int) {
        c.save();c.translate(x-size/2,y-size/2);c.scale(size/24,size/24)
        // What points forward points the other way where lines begin at the right.
        if(rtl && name=="next") {c.translate(24f,0f);c.scale(-1f,1f)}
        c.drawPath(LockSigns.path(name),stroke(color,2.2f));c.restore()
    }

    // ── Faces

    private val even=when(design.font) {LockFont.ROUNDED,LockFont.PLAIN,LockFont.SERIF->1f;LockFont.NASKH->1.08f;LockFont.GEEZA->1.06f;LockFont.DAMASCUS->1.14f;LockFont.NILE->1.28f}
    /** The system's face that sits well beside an Arabic one, for Latin words, figures and small lines. */
    private val companion=when(design.font) {LockFont.NASKH,LockFont.NILE,LockFont.DAMASCUS->LockFont.SERIF;LockFont.GEEZA->LockFont.PLAIN;else->design.font}
    private data class Run(val text: String,val font: LockFont,val weight: LockWeight,val share: Float=1f)

    private fun arabic(s: String)=s.any {it in '\u0600'..'\u06FF' && it.isLetter()}
    private fun runs(s: String,role: Role): List<Run> {
        // A time or a count: figures of one width, with «م» or "PM" set small after them.
        if(role==Role.WORDS && s.any {it.isDigit()} && (':' in s || s.none {it.isLetter()})) {
            val out=mutableListOf<Run>();val letters=s.any {it.isLetter()}
            s.forEach {ch->
                val share=if(letters && (ch.isLetter() || ch.isWhitespace() || ch=='.')) .6f else 1f
                if(out.lastOrNull()?.share==share)out[out.lastIndex]=out.last().let {it.copy(text=it.text+ch)} else out+=Run(ch.toString(),companion,design.weight,share)
            }
            return out
        }
        // Small lines are never thinner than can be read over a photograph.
        if(role==Role.LABEL)return listOf(Run(s,companion,LockWeight.REGULAR))
        if(!arabic(s))return listOf(Run(s,companion,design.weight))
        if(design.font!=LockFont.NASKH)return listOf(Run(s,if(design.font in setOf(LockFont.NILE,LockFont.DAMASCUS) && lacks(design.font,s)) LockFont.GEEZA else design.font,design.weight,even))
        return DhikrType.runs(s).map {(t,borrowed)->Run(t,if(borrowed) LockFont.GEEZA else LockFont.NASKH,design.weight,if(borrowed) .96f else even)}
    }
    private fun lacks(f: LockFont,s: String): Boolean {val p=Paint().apply {typeface=DhikrFonts.face(context,f)};return s.any {it in '\u0600'..'\u06FF' && !p.hasGlyph(it.toString())}}

    private class Face(private val r: Run,private val face: Typeface): MetricAffectingSpan() {
        private fun set(p: TextPaint) {
            p.typeface=face;p.textSize*=r.share
            when(r.font) {
                LockFont.GEEZA,LockFont.NILE->p.fontVariationSettings=when(r.weight) {LockWeight.LIGHT->"'wght' 400";LockWeight.REGULAR->"'wght' 520";LockWeight.BOLD->"'wght' 700"}
                LockFont.NASKH,LockFont.PLAIN->{}
                // Two weights are all these faces have: the middle one is the thin one with a little more ink.
                else->if(r.weight==LockWeight.REGULAR) {p.style=Paint.Style.FILL_AND_STROKE;p.strokeWidth=p.textSize*.016f}
            }
        }
        override fun updateDrawState(p: TextPaint)=set(p)
        override fun updateMeasureState(p: TextPaint)=set(p)
    }
    private fun face(r: Run)=if(r.font==LockFont.PLAIN) when(r.weight) {LockWeight.LIGHT->Typeface.create("sans-serif-light",Typeface.NORMAL);LockWeight.REGULAR->Typeface.create("sans-serif-medium",Typeface.NORMAL);LockWeight.BOLD->Typeface.DEFAULT_BOLD}
        else DhikrFonts.face(context,r.font,r.weight==LockWeight.BOLD)
    private fun paint(size: Float,color: Int=ink.color)=TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {textSize=size*U;textLocale=ARABIC;fontFeatureSettings="'tnum'";this.color=color}
    private fun set(s: String,role: Role)=SpannableStringBuilder().apply {runs(s,role).forEach {r->val at=length;append(r.text);setSpan(Face(r,face(r)),at,length,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)}}
    private fun layout(s: String,size: Float,role: Role,color: Int=ink.color): StaticLayout {
        val text=set(s,role);val p=paint(size,color)
        return StaticLayout.Builder.obtain(text,0,text.length,p,ceil(Layout.getDesiredWidth(text,p)).toInt()+2).setIncludePad(false).setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR).setMaxLines(1).build()
    }

    fun width(s: String,size: Float,role: Role=Role.WORDS): Float {
        if(s.isEmpty())return 0f
        val key="${design.font}${design.weight}$role$s"
        val one=widths.get(key) ?: (Layout.getDesiredWidth(set(s,role),paint(50f))/U/50f+(if(design.font==LockFont.NASKH && role==Role.WORDS && arabic(s)) .05f else .01f)).also {widths.put(key,it)}
        return one*size
    }
    private fun shape(v: LockValue)=v.until?.let(data::widest) ?: v.text
    fun width(v: LockValue,size: Float)=width(shape(v),size)
    /** The size at which something this wide stands in its room. */
    inline fun sized(want: Float,room: Float,width: (Float)->Float): Float {val wide=width(want);return if(wide<=room) want else want*max(room,1f)/wide}

    /** The room over and under the line the letters stand on, for letters of one dp. */
    private fun box(s: String,role: Role)=when {
        role==Role.WORDS && arabic(s) && ':' !in s && design.font in setOf(LockFont.NASKH,LockFont.NILE,LockFont.DAMASCUS)->.98f to .42f
        s.any {it in '\u0600'..'\u06FF'}->.96f to .28f
        else->.9f to .24f
    }
    /** The height a line of this size takes. */
    fun height(size: Float,s: String="",role: Role=Role.WORDS)=box(s,role).let {(a,b)->size*(a+b)}
    fun height(v: LockValue,size: Float)=height(size,shape(v))
    fun up(size: Float,s: String,role: Role=Role.WORDS)=size*box(s,role).first
    fun up(v: LockValue,size: Float)=up(size,shape(v))

    /** One line whose letters stand on [base]. [x]: its left edge; it takes [width] of itself. */
    fun line(s: String,size: Float,x: Float,base: Float,color: Int,role: Role=Role.WORDS) {
        if(s.isEmpty() || size<=0)return
        val l=layout(s,size,role,color)
        c.save();c.translate(x,base-l.getLineBaseline(0)/U);c.scale(1/U,1/U);l.draw(c);c.restore()
    }
    /** A value: words, or a running time standing in the room of its widest moment. [side]: -1 where lines begin, 0 middle, 1 where they end. */
    fun line(v: LockValue,size: Float,x: Float,base: Float,color: Int,side: Int=0) {
        val until=v.until
        if(until==null) {line(v.text,size,x,base,color);return}
        val room=width(v,size);val live=ink.live
        // The clock's figures run from the left in every language: its edge is told by left and right.
        val edge=if(side==0) 0 else if((side<0)!=rtl) -1 else 1
        if(live!=null && live.size<ink.most) {
            // The phone writes it in its own letters and figures, which may be wider than the design's: it is given their room, or its seconds would be cut.
            val wide=max(room,PhoneClock.width(data.widest(until),size)*1.05f);val from=if(edge<0) x else if(edge>0) x+room-wide else x+(room-wide)/2
            live+=LiveSpot((ox+from*zoom),oy+(base-size)*zoom,wide*zoom,size*1.3f*zoom,size*zoom,edge,color,design.weight,until);return
        }
        val now=data.clock(until);val wide=width(now,size)
        line(now,size,if(edge<0) x else if(edge>0) x+room-wide else x+(room-wide)/2,base,color)
    }

    /** The line of time passed. */
    fun bar(x: Float,y: Float,wide: Float) {
        val t=4*unit;val done=max(wide*data.progress,t);val from=if(rtl) x+wide-done else x
        c.drawRoundRect(x,y,x+wide,y+t,t/2,t/2,fill(color(.28f)));c.drawRoundRect(from,y,from+done,y+t,t/2,t/2,fill(color(1f,accent=true)))
    }
    fun divider(x: Float,top: Float,bottom: Float,wide: Float,a: Float) {
        val k=color(a);c.drawRoundRect(x-wide/2,top,x+wide/2,bottom,wide,wide,Paint(Paint.ANTI_ALIAS_FLAG).apply {shader=LinearGradient(0f,top,0f,bottom,intArrayOf(k.alpha(0f),k,k.alpha(0f)),null,Shader.TileMode.CLAMP)})
    }

    // ── Long words

    private val heavy=design.weight==LockWeight.BOLD
    private fun type(s: String)=DhikrType(context,if(DhikrType.isRtl(s)) design.font else companion,s,heavy)
    /**
     * Words as large as their place allows. A dhikr is never cut: where the whole has no room, a short whole one takes its place.
     * The person's own words are made smaller, never shortened. Answers what was drawn.
     */
    fun passage(i: Item,x: Float,y: Float,wide: Float,tall: Float,most: Float,center: Boolean=centered,accent: Boolean=false,least: Float=7.5f*unit): String {
        if(wide<12 || tall<6)return ""
        var words=i.value.text
        if(i.slot==LockSlot.DHIKR && !type(words).fits(wide,tall,least))
            Adhkar.shortDhikr.sortedBy {it.text.length}.firstOrNull {type(it.text).fits(wide,tall,least)}?.let {words=it.text}
        val t=type(words);val f=t.forced(wide,tall,least,max(most,least))
        t.draw(c,f,x,y,wide,tall,center,color(1f,i.id,accent))
        return words
    }
    /** The size the words would have there. */
    fun passageSize(s: String,wide: Float,tall: Float,most: Float)=type(s).fit(wide,tall,7.5f*unit,max(most,7.5f*unit))?.size ?: 0f
    /** Two lines at most for a name under a column. */
    fun folded(s: String): Pair<String,String> {
        val parts=s.split(' ').filter {it.isNotEmpty()};if(parts.size<2)return s to ""
        return (1 until parts.size).map {n->parts.take(n).joinToString(" ") to parts.drop(n).joinToString(" ")}.minBy {(a,b)->max(width(a,10f,Role.LABEL),width(b,10f,Role.LABEL))}
    }

    companion object {
        /** Measured four times finer than a dp, since Android rounds a line's measures to whole units. */
        private const val U=4f
        private val ARABIC=java.util.Locale("ar")
        private val widths=LruCache<String,Float>(1200)
    }
}

/** Drawn for Arabic letters alone. */
internal val LockFont.arabicOnly get()=this in setOf(LockFont.NASKH,LockFont.GEEZA,LockFont.DAMASCUS,LockFont.NILE)
/** Needs a prayer's time, which the far north may not have. */
internal val LockSlot.needsPrayer get()=this in setOf(LockSlot.PRAYER,LockSlot.ADHAN,LockSlot.COUNTDOWN,LockSlot.IQAMA,LockSlot.AFTER)
/** Says by itself what it is: a date needs no «date» before it. */
internal val LockSlot.tellsItself get()=this in setOf(LockSlot.PRAYER,LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.CITY,LockSlot.DHIKR,LockSlot.TEXT)
internal val LockSlot.waits get()=this in setOf(LockSlot.PRAYER,LockSlot.ADHAN,LockSlot.COUNTDOWN,LockSlot.IQAMA)
