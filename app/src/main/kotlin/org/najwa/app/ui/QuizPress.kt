package org.najwa.app.ui

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.CharacterStyle
import android.text.style.ForegroundColorSpan
import android.text.style.TypefaceSpan
import androidx.core.content.res.ResourcesCompat
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.*
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.chrono.HijrahDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoField
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.*

// What a person keeps and shares after «تحدّي نجوى»: a certificate on one A4 sheet, then the questions with their answers and
// sources; a certificate for all four levels; and the same in a tall picture for messages. Everything is drawn in code, so it
// stays sharp at any size; the colours are those of print, whatever the phone's theme. Each level is set a little richer than
// the one before it (its orbits, its corners, its seal), and one may choose between three templates. Measures are in points.

private const val IVORY=0xFFFBFAF4.toInt();private const val PAPER=0xFFF7F6EF.toInt();private const val INK=0xFF193C30.toInt()
private const val QUIET=0xFF536B60.toInt();private const val LINE=0xFFD8E0D4.toInt();private const val JADE=0xFF126D53.toInt();private const val LEAF=0xFF3EB28C.toInt()
private const val GOLD=0xFFC8923A.toInt();private const val BRONZE=0xFF8A5A14.toInt();private const val DAWN=0xFFF0C787.toInt();private const val CORAL=0xFFB4471B.toInt()
private const val EMERALD=0xFF184B3C.toInt();private const val DEEP=0xFF0F2E24.toInt();private const val NIGHT=0xFF081C19.toInt()
private const val MINT=0xFFA5E8C4.toInt();private const val SAGE=0xFFB8CBC0.toInt();private const val LIGHT=0xFFF6F4EC.toInt()
private fun Int.fade(a: Float)=(this and 0xFFFFFF) or ((Color.alpha(this)*a).roundToInt() shl 24)

// ── Ornament ──

private fun fill(color: Int)=Paint(Paint.ANTI_ALIAS_FLAG).apply {this.color=color}
private fun pen(color: Int,width: Float)=fill(color).apply {style=Paint.Style.STROKE;strokeWidth=width}
/** Gold leaf: light runs over it from corner to corner. */
private fun foil(r: RectF)=LinearGradient(r.left,r.top,r.right,r.bottom,intArrayOf(BRONZE,GOLD,DAWN,GOLD,BRONZE,GOLD,DAWN,GOLD),floatArrayOf(0f,.14f,.30f,.46f,.58f,.72f,.86f,1f),Shader.TileMode.CLAMP)
private fun ground(r: RectF)=LinearGradient(r.left,r.top,r.right,r.bottom,intArrayOf(EMERALD,DEEP,NIGHT),null,Shader.TileMode.CLAMP)
private fun Paint.with(s: Shader)=apply {shader=s}
private fun around(x: Float,y: Float,r: Float)=RectF(x-r,y-r,x+r,y+r)

private fun Path.star(x: Float,y: Float,outer: Float,inner: Float,points: Int)=apply {
    for(i in 0 until points*2) {val a=i*PI/points-PI/2;val r=if(i%2==0) outer else inner;val px=x+r*cos(a).toFloat();val py=y+r*sin(a).toFloat();if(i==0)moveTo(px,py) else lineTo(px,py)};close()
}
/** Two squares, one turned: the eight-pointed star. */
private fun Path.khatam(x: Float,y: Float,r: Float)=star(x,y,r,r*.7654f,8)
private fun Path.disc(x: Float,y: Float,r: Float)=apply {addCircle(x,y,r,Path.Direction.CW)}
/** One ellipse turned many times, as banknotes are drawn. */
private fun turned(x: Float,y: Float,a: Float,b: Float,n: Int)=Path().apply {
    val e=Path().apply {addOval(-a,-b,a,b,Path.Direction.CW)}
    for(i in 0 until n)addPath(e,Matrix().apply {setRotate(180f*i/n);postTranslate(x,y)})
}

private data class P(val x: Double,val y: Double)
/**
 * Eight-fold girih on a square grid: a star in every octagon, a small cross where four meet, and straps that pass over and
 * under one another in turn, as they do in carved wood. A strap that passes under is cut on both sides of the one above it.
 */
private class Lattice(centres: List<P>,step: Double,strap: Double) {
    val straps=Path();val stars=Path().apply {fillType=Path.FillType.EVEN_ODD};val hearts=Path()
    init {
        val r=step/2;val half=strap/2;val clear=strap*.30;val reach=step*(sqrt(2.0)-1)/2*.4142
        val m=List(8) {P(r*cos(it*PI/4),r*sin(it*PI/4))};val ways=List(8) {way(m[it],m[(it+3)%8])}
        // The faces between straps are dark and light by turns; a strap lies above where the face beside it is dark.
        fun above(at: P,a: P,b: P): Boolean {
            val side=if(cross(a,b)>0) 1 else -1;val e=step*.004;val q=P(at.x+(a.x+b.x*side)*e,at.y+(a.y+b.y*side)*e)
            return (0 until 8).count {k->cross(ways[k],P(q.x-m[k].x,q.y-m[k].y))*cross(ways[k],P(-m[k].x,-m[k].y))<0}%2==0
        }
        // Where the two edges of a strap along u meet a line through at along v, moved off to the side asked for.
        fun cut(at: P,u: P,v: P,side: Double,off: Double): Pair<P,P> {
            val n=P(-u.y,u.x);val d=cross(v,u);val far=side*(if(d<0) -off else off)
            fun edge(e: Double): P {val s=(far-e*cross(v,n))/d;return P(at.x+u.x*s+n.x*e,at.y+u.y*s+n.y*e)}
            return edge(half) to edge(-half)
        }
        val pieces=mutableListOf<List<P>>();fun piece(a: Pair<P,P>,b: Pair<P,P>) {pieces+=listOf(a.first,b.first,b.second,a.second)}
        for(i in 0 until 8) {
            val u=ways[i];val n=P(-u.y,u.x)
            val meets=(0 until 8).filter {it!=i}.mapNotNull {j->val d=cross(u,ways[j]);if(abs(d)<=1e-6)return@mapNotNull null
                val t=cross(P(m[j].x-m[i].x,m[j].y-m[i].y),ways[j])/d;val x=P(m[i].x+u.x*t,m[i].y+u.y*t);if(hypot(x.x,x.y)<=r*1.001) Triple(t,x,ways[j]) else null}.sortedBy {it.first}
            var from: Pair<P,P>?=null
            meets.forEachIndexed {k,(_,at,v)->val over=above(at,u,v)
                // The strap goes on in the next octagon: a hair of overlap hides the seam.
                if(k==0)from=if(over) cut(at,u,n,1.0,-.03) else cut(at,u,v,1.0,half+clear)
                else if(!over || k==meets.lastIndex) {
                    from?.let {piece(it,if(over) cut(at,u,n,-1.0,-.03) else cut(at,u,v,-1.0,half+clear))}
                    from=if(over) null else cut(at,u,v,1.0,half+clear)
                }
            }
        }
        for(k in 1 until 8 step 2) {
            // Into the small square between four octagons, to the bend where the neighbour's strap comes to meet it.
            val q=P(if(m[k].x>0) r else -r,if(m[k].y>0) r else -r)
            val ends=listOf(P(if(q.x>0) q.x-reach else q.x+reach,q.y),P(q.x,if(q.y>0) q.y-reach else q.y+reach));val w=ends.map {way(m[k],it)}
            for(e in 0..1) {val u=w[e];val v=w[1-e];val n=P(-u.y,u.x);piece(if(above(m[k],u,v)) cut(m[k],u,n,1.0,-.03) else cut(m[k],u,v,1.0,half+clear),cut(ends[e],u,way(q,ends[e]),-1.0,-.02))}
        }
        fun Path.shape(c: P,l: List<P>) {l.forEachIndexed {i,p->if(i==0)moveTo((p.x+c.x).toFloat(),(p.y+c.y).toFloat()) else lineTo((p.x+c.x).toFloat(),(p.y+c.y).toFloat())};close()}
        for(c in centres) {pieces.forEach {straps.shape(c,it)};stars.shape(c,List(8) {m[it*3%8]});hearts.khatam(c.x.toFloat(),c.y.toFloat(),(step*.085).toFloat())}
    }
    /** As it is seen: gold straps over deep green. */
    fun draw(c: Canvas,over: RectF) {c.drawPath(stars,fill(EMERALD));c.drawPath(hearts,fill(DAWN));c.drawPath(straps,fill(GOLD).with(foil(over)))}
    private fun cross(a: P,b: P)=a.x*b.y-a.y*b.x
    private fun way(a: P,b: P): P {val l=hypot(b.x-a.x,b.y-a.y);return P((b.x-a.x)/l,(b.y-a.y)/l)}
}

/** The measure of a frame: whole stars along each side, and corners that grow with the level. */
private class FramePlan(val w: Float,val h: Float,val level: QuizLevel,val step: Float,val across: Int,val down: Int) {
    val k=step/20.6f
    val outer=RectF((w-step*across)/2,(h-step*down)/2,(w+step*across)/2,(h+step*down)/2)
    private val inner=RectF(outer).apply {inset(step,step)}
    // A quarter of a circle in each corner; from the third level on, half of one in the middle of each side.
    private val corner=listOf(27,45,45,66)[level.ordinal]*k;private val side=listOf(0,0,33,42)[level.ordinal]*k
    private class At(val x: Float,val y: Float,val dx: Float,val dy: Float)
    private val corners=listOf(At(inner.left,inner.top,1f,1f),At(inner.right,inner.top,-1f,1f),At(inner.left,inner.bottom,1f,-1f),At(inner.right,inner.bottom,-1f,-1f))
    private val sides=if(side==0f) emptyList() else listOf(At(inner.left,inner.centerY(),1f,0f),At(inner.right,inner.centerY(),-1f,0f))
    /** The edge of the open field, [d] points further in: round where the ornament enters it, with a small step at each end. */
    private fun field(d: Float): Path {
        val p=Path().apply {addRect(RectF(inner).apply {inset(d,d)},Path.Direction.CW)}
        fun less(o: Path) {p.op(o,Path.Op.DIFFERENCE)}
        fun box(x: Float,y: Float,dx: Float,dy: Float)=less(Path().apply {addRect(min(x,x+dx),min(y,y+dy),max(x,x+dx),max(y,y+dy),Path.Direction.CW)})
        val notch=7*k+d
        for(c in corners) {val r=corner+d;val low=sqrt(max(r*r-notch*notch,0f));less(Path().disc(c.x,c.y,r));box(c.x,c.y,low*c.dx,notch*c.dy);box(c.x,c.y,notch*c.dx,low*c.dy)}
        for(s in sides) {val r=side+d;val low=sqrt(max(r*r-notch*notch,0f));less(Path().disc(s.x,s.y,r));box(s.x,s.y-low,notch*s.dx,low*2)}
        return p
    }
    /** A star for every square of the grid that the ornament reaches. */
    val lattice by lazy {
        val cells=buildList {for(i in 0 until across)for(j in 0 until down) {
            val l=outer.left+i*step;val t=outer.top+j*step
            fun near(a: At,radius: Float)=hypot(a.x-a.x.coerceIn(l,l+step),a.y-a.y.coerceIn(t,t+step))<radius
            if(i==0 || j==0 || i==across-1 || j==down-1 || corners.any {near(it,corner)} || sides.any {near(it,side)})add(P(l+step/2.0,t+step/2.0))
        }}
        Lattice(cells,step.toDouble(),1.02*k)
    }
    val fields by lazy {listOf(field(0f),field(4*k),field(6.4f*k))}
    val band by lazy {Path().apply {fillType=Path.FillType.EVEN_ODD;addRect(outer,Path.Direction.CW);addPath(fields[0])}}
    companion object {
        /** Woven once for each level and sheet: weaving takes far longer than drawing. */
        private val made=HashMap<Pair<QuizLevel,Boolean>,FramePlan>()
        @Synchronized fun of(l: QuizLevel,tall: Boolean)=made.getOrPut(l to tall) {if(tall) FramePlan(432f,540f,l,416.57f/27,27,34) else FramePlan(842f,595f,l,247f/12,39,27)}
    }
}

/** What a template is drawn with. The layout is one and the same, so every language and every name is as sure in each of them. */
private class Dress(val look: QuizLook) {
    val night=look==QuizLook.NIGHT
    val ink=if(night) LIGHT else INK;/** The name, and the facts inside a sentence. */ val fact=if(night) DAWN else JADE
    val quiet=if(night) SAGE else QUIET;val gold=if(night) DAWN else GOLD;val hair=if(night) MINT else LEAF
}

private fun frame(c: Canvas,plan: FramePlan,dress: Dress) {
    val k=plan.k;val o=plan.outer
    if(dress.look==QuizLook.SERENE) {
        // Little ink: two lines that bend around a star in each corner, and as many of Najwa's orbits as the level has.
        val r=RectF(o).apply {inset(3*k,3*k)}
        fun edge(d: Float)=Path().apply {addRect(RectF(r).apply {inset(d,d)},Path.Direction.CW);for(x in listOf(r.left,r.right))for(y in listOf(r.top,r.bottom))op(Path().disc(x,y,22*k+d),Path.Op.DIFFERENCE)}
        val inside=edge(4*k)
        c.save();c.clipPath(inside)
        for(i in 0..plan.level.ordinal) {val q=(74+28*i)*k;val a=floatArrayOf(.92f,.42f,1.12f,.62f)[i]
            for((x,way) in listOf(r.left to 1f,r.right to -1f)) {c.drawCircle(x,r.top,q,fill(LEAF.fade(.035f)));c.drawCircle(x,r.top,q,pen(LEAF.fade(.42f),.6f));c.drawCircle(x+way*q*cos(a),r.top+q*sin(a),2.7f*k,fill(GOLD))}}
        c.restore()
        c.drawPath(edge(0f),pen(GOLD,1.1f*k));c.drawPath(inside,pen(LEAF,.5f))
        for(x in listOf(r.left,r.right))for(y in listOf(r.top,r.bottom))c.drawPath(Path().khatam(x+(if(x==r.left) 6 else -6)*k,y+(if(y==r.top) 6 else -6)*k,8*k),fill(GOLD))
        return
    }
    c.save();c.clipPath(plan.band)
    c.drawRect(o,if(dress.night) fill(NIGHT) else fill(DEEP).with(ground(o)));plan.lattice.draw(c,o);c.restore()
    c.drawRect(RectF(o).apply {inset(-4*k,-4*k)},pen(dress.gold,.45f))
    c.drawRect(o,pen(GOLD,1.6f*k).with(foil(o)));c.drawPath(plan.fields[0],pen(GOLD,1.6f*k).with(foil(o)))
    c.drawPath(plan.fields[1],pen(dress.hair.fade(if(dress.night) .55f else 1f),.5f));c.drawPath(plan.fields[2],pen(dress.gold,.8f*k))
}
/** The ground of the open field, and the level's orbits on it: each a braid of hairlines with its planet, one more for every level. */
private fun field(c: Canvas,plan: FramePlan,dress: Dress,cy: Float,/** The sheet of all four levels: its sentence stands higher. */ whole: Boolean) {
    val cx=plan.w/2;val wide=plan.w>plan.h
    c.drawColor(if(dress.look==QuizLook.SERENE) Color.WHITE else if(dress.night) NIGHT else IVORY)
    if(dress.look==QuizLook.SERENE)return
    c.drawRect(0f,0f,plan.w,plan.h,if(dress.night) fill(NIGHT).with(RadialGradient(cx,cy,plan.w*.62f,intArrayOf(EMERALD,DEEP,NIGHT),null,Shader.TileMode.CLAMP))
        else fill(PAPER).with(RadialGradient(cx,plan.h/2,plan.w*.62f,intArrayOf(0xFFFEFDF7.toInt(),PAPER),floatArrayOf(.08f,1f),Shader.TileMode.CLAMP)))
    c.save();c.clipPath(plan.fields[2])
    // Where no words stand.
    val angles=if(wide) floatArrayOf(140f,297f,101f,263f) else if(whole) floatArrayOf(90f,297f,60f,331f) else floatArrayOf(114f,297f,60f,331f)
    for(i in 0..plan.level.ordinal) {
        val r=if(wide) 158f+50*i else 104f+34*i;val color=if(i%2==0) dress.hair else dress.gold;val a=angles[i]*PI.toFloat()/180;val x=cx+(r-4.5f)*sin(a);val y=cy-(r-4.5f)*cos(a)
        c.drawPath(turned(cx,cy,r,r-9,13+2*i),pen(color.fade(if(dress.night) .30f else .40f),.3f));c.drawCircle(x,y,5f,fill(if(dress.night) DEEP else IVORY));c.drawCircle(x,y,2.9f,fill(color))
    }
    c.restore()
}
/** A small star between two gold strokes that thin out like the end of a pen's line. */
private fun flourish(c: Canvas,x: Float,y: Float,width: Float,gold: Int,bud: Int,scale: Float=1f) {
    c.save();c.translate(x,y);c.scale(scale,scale)
    for(side in listOf(-1f,1f))c.drawPath(Path().apply {moveTo(side*24,-.55f);lineTo(side*width/2,0f);lineTo(side*24,.55f);close()},fill(gold))
    c.drawPath(Path().khatam(-14f,0f,2f).khatam(14f,0f,2f),fill(bud));c.drawPath(Path().khatam(0f,0f,5f),fill(gold));c.restore()
}

// ── Letters ──

/** The faces of the printed pages, and how a line is set with them. */
/** [file]: for a PDF, where the letters are drawn as shapes and their words stand beneath them, to be searched, copied and read aloud. */
private class Press(given: Context,private val file: Boolean=false) {
    private val context=given.prayerLanguage()
    val language=Counts.language(context);val rtl=language=="ar" || language=="ur"
    private fun face(id: Int)=runCatching {ResourcesCompat.getFont(context,id)}.getOrNull() ?: Typeface.DEFAULT
    private val amiri=face(R.font.amiri_regular);val amiriBold=face(R.font.amiri_bold);private val sans=face(R.font.noto_sans_arabic_regular);private val sansBold=face(R.font.noto_sans_arabic_bold);val hafs=face(R.font.kfgqpc_hafs)
    private val serif=Typeface.create(Typeface.SERIF,Typeface.NORMAL);val serifBold: Typeface=Typeface.create(Typeface.SERIF,Typeface.BOLD);private val pen=Typeface.create("cursive",Typeface.BOLD)
    fun paint(face: Typeface,size: Float,color: Int)=TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {typeface=face;textSize=size;this.color=color;textLocale=Locale.forLanguageTag(this@Press.language)}
    /** Labels and the questions: a plain face. */
    fun plain(size: Float,color: Int,bold: Boolean=false,arabic: Boolean=rtl)=paint(if(arabic) (if(bold) sansBold else sans) else if(bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT,if(arabic) size*.94f else size,color).apply {if(arabic)textLocale=Locale.forLanguageTag(if(rtl) this@Press.language else "ar")}
    /** The text of the certificate: naskh in Arabic, a book face elsewhere. */
    fun text(size: Float,color: Int)=if(rtl) paint(amiri,size*1.08f,color) else paint(serif,size,color)
    fun title(size: Float,color: Int)=if(rtl) paint(amiriBold,size,color) else paint(serifBold,size*.8f,color)
    /** The script that holds every letter of the name: naskh, or a pen's hand for Latin names. */
    fun name(text: String,size: Float,color: Int): TextPaint {
        val letters=text.filter {it.isLetter()}
        for((f,scale) in listOf(amiriBold to 1f,pen to .82f)) {
            val p=paint(f,size*scale,color);val latin=letters.any {it.code<0x250}
            if((f===amiriBold)!=latin && letters.all {p.hasGlyph(it.toString())})return p
        }
        return paint(serifBold,size*.7f,color)
    }
    private fun layout(s: CharSequence,p: TextPaint,width: Float,align: Layout.Alignment,arabic: Boolean,space: Float)=StaticLayout.Builder.obtain(s,0,s.length,p,ceil(width).toInt().coerceAtLeast(1)).setAlignment(align).setIncludePad(false).setLineSpacing(space,1f)
        .setTextDirection(if(arabic) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR).build()
    /**
     * A PDF keeps the shapes of Arabic letters, joined, and loses which letters some of them were: what is copied from it comes out
     * with letters missing. So the shapes are drawn as lines, and under each line of them stand its own words, unseen, letter by letter.
     */
    private fun print(c: Canvas,l: Layout) {
        if(!file) {l.draw(c);return}
        val all=l.text;val styled=all as? Spanned
        for(n in 0 until l.lineCount) {
            val from=l.getLineStart(n);val to=l.getLineVisibleEnd(n);if(from>=to)continue
            val y=l.getLineBaseline(n).toFloat();val way=if(l.getParagraphDirection(n)==Layout.DIR_RIGHT_TO_LEFT) "\u200F" else "\u200E"
            var i=from
            while(i<to) {
                val end=styled?.nextSpanTransition(i,to,CharacterStyle::class.java) ?: to
                val brush=TextPaint(l.paint);styled?.getSpans(i,end,CharacterStyle::class.java)?.forEach {it.updateDrawState(brush)}
                val place=RectF();if(i==from && end==to) place.left=l.getLineLeft(n) else Path().also {l.getSelectionPath(i,end,it)}.computeBounds(place,true)
                val part=way+all.substring(i,end);val shape=Path();brush.getTextPath(part,0,part.length,place.left,y,shape);c.drawPath(shape,Paint(Paint.ANTI_ALIAS_FLAG).apply {color=brush.color})
                i=end
            }
            val words=way+all.substring(from,to).trim()
            val under=paint(sans,l.paint.textSize,l.paint.color).apply {alpha=1;isLinearText=true;fontFeatureSettings="'init' 0,'medi' 0,'fina' 0,'isol' 0,'rlig' 0,'liga' 0,'calt' 0,'ccmp' 0,'locl' 0"}
            // Smaller rather than narrower: what reads a PDF tells words apart by the room between them.
            val room=Layout.getDesiredWidth(all,from,to,l.paint).coerceAtMost(l.getLineWidth(n));val wide=under.measureText(words);if(wide>room)under.textSize*=room/wide
            c.drawText(words,if(l.getParagraphDirection(n)==Layout.DIR_RIGHT_TO_LEFT) l.getLineRight(n)-under.measureText(words) else l.getLineLeft(n),y,under)
        }
    }
    /** One line, smaller when it must be, its middle at [x] and [y]. By its ink: calligraphic faces reach far beyond their own line box. */
    fun line(c: Canvas,s: String,p: TextPaint,x: Float,y: Float,width: Float,height: Float=0f,side: Layout.Alignment=Layout.Alignment.ALIGN_CENTER,ltr: Boolean=false) {
        if(s.isEmpty())return
        val b=Rect();p.getTextBounds(s,0,s.length,b);val w=max(p.measureText(s),b.width().toFloat())
        var f=min(1f,width/max(w,1f));if(height>0 && b.height()>0)f=min(f,height/b.height())
        if(f<1f) {p.textSize*=f*.995f;p.getTextBounds(s,0,s.length,b)}
        // Labels keep one baseline whatever letters they hold; display type is set by what is seen of it.
        val m=p.fontMetrics;val mid=if(height>0) b.exactCenterY() else (m.ascent*.72f+m.descent*.28f)/2
        val l=layout(s,p,width+2,side,if(ltr) false else rtl,0f)
        c.save();c.translate(x-l.width/2f,y-mid-l.getLineBaseline(0));print(c,l);c.restore()
    }
    /** Lines in the middle of a box, as large as fits in it. */
    fun box(c: Canvas,s: CharSequence,p: TextPaint,x: Float,top: Float,width: Float,height: Float,most: Int,space: Float=2f,fromTop: Boolean=false) {
        val full=p.textSize;var l: StaticLayout
        do {l=layout(s,p,width,Layout.Alignment.ALIGN_CENTER,rtl,space);if(l.height<=height && l.lineCount<=most)break;p.textSize*=.97f} while(p.textSize>full*.5f)
        c.save();c.translate(x-l.width/2f,if(fromTop) top else top+(height-l.height)/2);print(c,l);c.restore()
    }
    /** A piece of a question: always from right to left, as it was asked. */
    fun piece(s: String,p: TextPaint,width: Float,space: Float=0f,arabic: Boolean=true): Piece {
        val need=Layout.getDesiredWidth(s,p)+1.5f;val l=layout(s,p,min(need,width),Layout.Alignment.ALIGN_NORMAL,arabic,space)
        return Piece(l.width.toFloat(),l.height.toFloat(),need<=width) {c,x,y->c.save();c.translate(x,y);print(c,l);c.restore()}
    }
}
/** Something with a size, that draws itself with its left and top given. */
private class Piece(val w: Float,val h: Float,/** All of it on one line. */ val single: Boolean=true,val draw: (Canvas,Float,Float)->Unit)
private fun column(l: List<Piece>,gap: Float)=Piece(l.maxOfOrNull {it.w} ?: 0f,l.sumOf {it.h.toDouble()}.toFloat()+gap*(l.size-1).coerceAtLeast(0),l.all {it.single}) {c,x,y->
    val w=l.maxOfOrNull {it.w} ?: 0f;var t=y;l.forEach {it.draw(c,x+w-it.w,t);t+=it.h+gap}}
/** From the right. */
private fun row(l: List<Piece>,gap: Float)=Piece(l.sumOf {it.w.toDouble()}.toFloat()+gap*(l.size-1).coerceAtLeast(0),l.maxOfOrNull {it.h} ?: 0f,l.all {it.single}) {c,x,y->
    var r=x+l.sumOf {it.w.toDouble()}.toFloat()+gap*(l.size-1);val h=l.maxOfOrNull {it.h} ?: 0f;l.forEach {r-=it.w;it.draw(c,r,y+(h-it.h)/2);r-=gap}}

// ── Words ──

/** How the words of every document are written. */
private class PaperWords(given: Context,val p: Preferences) {
    val context=given.prayerLanguage()
    val language=Counts.language(context);private val rtl=language=="ar" || language=="ur";private val locale: Locale=Locale.forLanguageTag(language)
    fun t(id: Int,vararg a: Any)=context.say(id,*a)
    fun number(n: Int)=Counts.format(context,n.toLong())
    /** With its sign where the language puts it, and isolated, or the words around it would move its sign to the other side. */
    fun percent(v: Int): String {
        val arabic=Counts.arabicDigits(context);val n=number(v);val whole=if(language=="tr") "%$n" else n+(if(arabic) "٪" else "%")
        return if(!rtl) whole else (if(arabic) "\u2067" else "\u2066")+whole+"\u2069"
    }
    /** Local days: a Hijri date goes by days, never by hours. */
    fun day(at: Long): LocalDate=Instant.ofEpochMilli(at).atZone(p.city.zoneId).toLocalDate()
    fun weekday(d: LocalDate): String=d.format(DateTimeFormatter.ofPattern("EEEE",locale))
    fun gregorian(d: LocalDate)=if(language=="ar") Counts.digits(context,d.format(DateTimeFormatter.ofPattern("d MMMM yyyy",locale))+" م") else dayText(context.prayerLanguage(),d,"dMMMMyyyy")
    fun hijri(d: LocalDate): String=runCatching {
        val h=HijrahDate.from(d).plus(p.hijriOffset.toLong(),ChronoUnit.DAYS)
        Counts.digits(context,"${h.get(ChronoField.DAY_OF_MONTH)} ${t(MONTHS[h.get(ChronoField.MONTH_OF_YEAR)-1])} ${h.get(ChronoField.YEAR)} ${t(R.string.cert_era)}")
    }.getOrDefault("")
    fun grade(g: QuizGrade)=t(when(g) {QuizGrade.EXCELLENT->R.string.cert_grade_excellent;QuizGrade.VERY_GOOD->R.string.cert_grade_verygood;QuizGrade.GOOD->R.string.cert_grade_good;QuizGrade.PASS->R.string.cert_grade_pass;QuizGrade.TRY_AGAIN->R.string.cert_grade_tryagain})
    fun level(l: QuizLevel)=t(when(l) {QuizLevel.EASY->R.string.cert_level_1;QuizLevel.MEDIUM->R.string.cert_level_2;QuizLevel.ADVANCED->R.string.cert_level_3;QuizLevel.EXPERT->R.string.cert_level_4})
    fun atLevel(l: QuizLevel)=t(when(l) {QuizLevel.EASY->R.string.cert_at_level_1;QuizLevel.MEDIUM->R.string.cert_at_level_2;QuizLevel.ADVANCED->R.string.cert_at_level_3;QuizLevel.EXPERT->R.string.cert_at_level_4})
    /** "قسم القرآن", "القرآن، الفقه", "جميع الأقسام: …". */
    fun about(l: List<QuizTopic>): String {
        val names=l.joinToString(if(rtl) "، " else ", ") {t(it.title)}
        return if(l.isEmpty()) "" else if(l.size==1) t(R.string.cert_subject_one,names) else if(l.size==QuizTopic.entries.size) t(R.string.cert_subjects_all,names) else names
    }
    /** The same in a few words, for one level among four. */
    fun brief(l: List<QuizTopic>)=if(l.size==QuizTopic.entries.size) t(R.string.quiz_topics_all) else if(l.size<=2) about(l) else t(R.string.cert_subjects_of,number(l.size),number(QuizTopic.entries.size))
    fun issued(d: LocalDate)=t(R.string.cert_issued,weekday(d),hijri(d),gregorian(d))
    companion object {
        private val MONTHS=org.najwa.app.platform.HIJRI_MONTHS
        /** On one line, and without the unseen marks that would turn its letters around. */
        fun name(given: String)=given.map {if(it.isISOControl() || it in '\u202A'..'\u202E' || it in '\u2066'..'\u2069' || it=='\u200E' || it=='\u200F' || it=='\u061C') ' ' else it}.joinToString("").split(Regex("\\s+")).filter {it.isNotEmpty()}.joinToString(" ")
    }
}

/** Everything one certificate says, whether for one test or for all four levels. */
private class CertPaper(w: PaperWords,val d: QuizPaper) {
    class Step(val level: String,val percent: String,val date: String,val about: String)
    val dress=Dress(d.look);val passed=d.passed;val percent=d.percent;val name=PaperWords.name(d.name);val serial=d.serial
    val level: QuizLevel;val stars: Int;val title: String;val opening: String;val plate: String;val seal: String;val sentence: String;val facts: List<String>
    val score=w.percent(d.percent);val scoreLabel: String;val detail: String
    val weekday: String;val hijri: String;val gregorian: String;val issued: String
    /** What the test was about: the names, and the sentence that holds them. */
    val subjects: List<String>;val about: String;val steps: List<Step>
    init {
        val day=w.day(d.date);weekday=w.weekday(day);hijri=w.hijri(day);gregorian=w.gregorian(day);issued=w.issued(day)
        when(d) {
            is QuizPaper.Test -> {val r=d.r;val grade=w.grade(r.grade);val place=w.atLevel(r.level)
                level=r.level;stars=r.level.ordinal+1;title=w.t(if(passed) R.string.cert_title_pass else R.string.cert_title_part);opening=w.t(if(passed) R.string.cert_opening_pass else R.string.cert_opening_part)
                plate=w.t(R.string.cert_level_of,w.number(stars),w.number(4));seal=if(passed) grade else w.t(R.string.cert_took_part)
                sentence=if(passed) w.t(R.string.cert_body_pass,place,score,grade) else w.t(R.string.cert_body_part,place,score);facts=listOfNotNull(place,score,if(passed) grade else null)
                scoreLabel=w.t(R.string.cert_score);detail=w.t(R.string.cert_right)+": "+w.t(R.string.cert_right_of,w.number(r.right),w.number(r.total))
                subjects=r.subjects.map {w.t(it.title)};about=w.about(r.subjects);steps=emptyList()
            }
            is QuizPaper.All -> {val k=d.c;val grade=w.grade(k.grade)
                level=QuizLevel.EXPERT;stars=4;title=w.t(R.string.cert_title_all);opening=w.t(R.string.cert_opening_pass);plate=w.t(R.string.cert_all_levels);seal=grade
                sentence=w.t(R.string.cert_body_all,score,grade);facts=listOf(score,grade);scoreLabel=w.t(R.string.cert_average);detail=w.t(R.string.cert_all_passed,w.number(k.steps.size),w.number(4))
                subjects=emptyList();about="";steps=k.steps.map {Step(w.level(it.level),w.percent(it.percent),w.gregorian(w.day(it.date)),it.subjects?.let(w::brief).orEmpty())}
            }
        }
    }
    /** For whoever listens: the whole certificate, in the order it is read. */
    val spoken=(listOf(title,plate,about,opening,name,sentence)+steps.map {listOf(it.level,it.percent,it.about,it.date).filter {t->t.isNotEmpty()}.joinToString(" ")}+listOf(issued,w.t(R.string.cert_serial)+" "+serial,w.t(R.string.cert_honest))).filter {it.isNotEmpty()}.joinToString(". ").replace('\n',' ')
}

// ── The certificate ──

/** The measures of a sheet: A4 on its side to print and frame, or tall for messages. */
private data class Measure(val top: Float,val bottom: Float,val lockup: Float,val titleW: Float,val titleH: Float,val plateW: Float,val plateH: Float,val opening: Float,val nameW: Float,val nameH: Float,
    val sentenceW: Float,val sentenceH: Float,val body: Float,val seal: Float,val footW: Float,val footH: Float,val small: Float,val centre: Float) {
    /** Room for the four levels between the sentence and the seal. */
    fun all(tall: Boolean)=copy(titleH=titleH*(if(tall) .80f else .84f),nameH=nameH*(if(tall) .80f else .90f),sentenceH=sentenceH*(if(tall) .72f else .90f),seal=seal*.80f,footH=footH*.93f,opening=opening*.94f,body=body*.95f)
    /** Room for the subjects under the level, on one line or two. */
    fun named(two: Boolean)=copy(titleH=titleH*(if(two) .84f else .90f),nameH=nameH*(if(two) .88f else .93f),seal=seal*(if(two) .86f else .88f),footH=footH*(if(two) .90f else .92f))
    companion object {
        val A4=Measure(58f,57f,32f,500f,64f,268f,26f,15f,600f,56f,580f,54f,17f,118f,640f,118f,10.5f,.455f)
        val TALL=Measure(38f,33f,28f,300f,50f,216f,21f,13f,314f,46f,292f,66f,14f,104f,358f,104f,8.6f,.44f)
    }
}
/** Najwa's logo and name, as on every platform; its middle at [x], or its own side of the page when [w] is given. */
private fun lockup(c: Canvas,press: Press,words: PaperWords,x: Float,y: Float,s: Float,light: Boolean,centred: Boolean=true) {
    val brand=press.plain(s*.52f,if(light) LIGHT else INK,true);val under=press.plain(s*.25f,if(light) SAGE else QUIET)
    val name=words.t(R.string.system_brand);val madar=words.t(R.string.cert_madar);val wide=max(brand.measureText(name),under.measureText(madar))+2;val all=s+s*.26f+wide
    // Without centring, x is the side that reading starts from.
    val left=if(centred) x-all/2 else if(press.rtl) x-all else x;val box=if(press.rtl) left+wide+s*.26f else left;val text=if(press.rtl) left else left+s*1.26f
    val r=RectF(box,y-s/2,box+s,y+s/2)
    c.drawRoundRect(r,s*.25f,s*.25f,fill(if(light) Color.WHITE.fade(.08f) else INK));if(light)c.drawRoundRect(r,s*.25f,s*.25f,pen(Color.WHITE.fade(.18f),.6f))
    DhikrArt.mark(c,r.centerX(),r.centerY(),s*.75f,MINT)
    press.line(c,name,brand,text+wide/2,y-s*.17f,wide,side=Layout.Alignment.ALIGN_NORMAL);press.line(c,madar,under,text+wide/2,y+s*.31f,wide,side=Layout.Alignment.ALIGN_NORMAL)
}
/** A plate with pointed ends that says the level, its stars on both sides. */
private fun plate(c: Canvas,press: Press,p: CertPaper,x: Float,y: Float,w: Float,h: Float) {
    val filled=p.passed && p.dress.look!=QuizLook.SERENE;val r=RectF(x-w/2,y-h/2,x+w/2,y+h/2)
    fun shape(d: Float): Path {val s=h/2-d;val e=d*1.42f;return Path().apply {moveTo(r.left+e,y);lineTo(r.left+e+s,r.top+d);lineTo(r.right-e-s,r.top+d);lineTo(r.right-e,y);lineTo(r.right-e-s,r.bottom-d);lineTo(r.left+e+s,r.bottom-d);close()}}
    if(filled)c.drawPath(shape(0f),fill(DEEP).with(ground(r)))
    c.drawPath(shape(0f),if(filled) pen(GOLD,.9f).with(foil(r)) else pen(p.dress.gold,.9f));c.drawPath(shape(2.6f),pen((if(filled) DAWN else p.dress.gold).fade(.45f),.4f))
    val star=h*.42f;val gap=star*.45f;val pair=star*2+gap;val room=w-h*2-pair*2-h;val paint=press.plain(h*.47f,if(filled) LIGHT else p.dress.ink,true)
    val text=min(paint.measureText(p.plate),room);press.line(c,p.plate,paint,x,y,room)
    val color=if(filled) DAWN else p.dress.gold;val from=text/2+h*.5f
    for(i in 1..4) {
        // The first two stand where reading begins.
        val at=if(i<=2) -(from+pair-star/2-(i-1)*(star+gap)) else from+star/2+(i-3)*(star+gap)
        c.drawPath(Path().khatam(x+(if(press.rtl) -at else at),y,star/2),if(i<=p.stars) fill(color) else pen(color.fade(.7f),star*.06f).apply {strokeJoin=Paint.Join.ROUND})
    }
}
/**
 * The seal: a pleated rosette around Najwa's mark, with the grade. Gold for a pass, green for having taken part. A hundred
 * beads run around it, lit as far as the result; from the third level on, the rays of a shamsa stand behind it.
 */
private fun seal(c: Canvas,press: Press,words: PaperWords,p: CertPaper,x: Float,y: Float,size: Float) {
    val r=size/2;val gold=p.passed;val level=p.level.ordinal+1;val all=around(x,y,r*1.2f);val shade=ground(around(x,y,r*.8f))
    for(side in listOf(-1f,1f)) {
        // A ribbon's end, cut to a fork.
        val w=r*.25f;val long=r*1.36f;c.save();c.translate(x,y);c.rotate(-side*.46f*180/PI.toFloat())
        c.drawPath(Path().apply {moveTo(-w,0f);lineTo(w,0f);lineTo(w,long);lineTo(0f,long-w*.8f);lineTo(-w,long);close()},fill(if(gold) EMERALD else JADE))
        for(e in listOf(-w*.68f,w*.68f))c.drawLine(e,0f,e,long-w*.36f,pen(if(gold) GOLD else MINT,.9f));c.restore()
    }
    if(gold && level>2) {
        val rays=Path().star(x,y,r*(if(level>3) 1.17f else 1.14f),r*.90f,if(level>3) 24 else 16);c.drawPath(rays,fill(GOLD).with(foil(all)));c.drawPath(rays,pen(BRONZE.fade(.6f),.35f))
        if(level>3)for(i in 0 until 24) {val t=i*PI/12-PI/2;c.drawCircle(x+r*1.205f*cos(t).toFloat(),y+r*1.205f*sin(t).toFloat(),size*.008f,fill(p.dress.gold))}
    }
    c.drawPath(Path().star(x,y,r,r*.925f,40),if(gold) fill(GOLD).with(foil(all)) else fill(JADE))
    val pleat=pen((if(gold) BRONZE else DEEP).fade(.55f),.5f)
    for(i in 0 until 80) {val t=i*PI/40;val a=cos(t).toFloat();val b=sin(t).toFloat();c.drawLine(x+r*.94f*a,y+r*.94f*b,x+r*.81f*a,y+r*.81f*b,pleat)}
    c.drawCircle(x,y,r*.835f,if(level>1) fill(DEEP).with(shade) else fill(IVORY));c.drawCircle(x,y,r*.80f,fill(IVORY));c.drawCircle(x,y,r*.775f,pen(if(gold) GOLD else LEAF,.5f));c.drawCircle(x,y,r*.745f,fill(DEEP).with(shade))
    c.drawPath(turned(x,y,r*.62f,r*.44f,24),pen(MINT.fade(.20f),.3f))
    // From the top, clockwise in every language.
    for(i in 0 until 100) {val t=i*PI/50-PI/2;c.drawCircle(x+r*.68f*cos(t).toFloat(),y+r*.68f*sin(t).toFloat(),size*(if(i%25==0) .0105f else .0062f),fill(if(i<p.percent) (if(gold) DAWN else MINT) else Color.WHITE.fade(.22f)))}
    DhikrArt.mark(c,x,y-size*.10f,size*.25f,if(gold) DAWN else MINT)
    press.line(c,p.seal,press.name(words.t(R.string.cert_grade_good),size*.24f,LIGHT),x,y+size*.115f,size*.47f,size*.155f)
}
/** One certificate on its sheet. Below sixty in a hundred it says, honestly, that the person took part. */
private fun sheet(c: Canvas,press: Press,words: PaperWords,p: CertPaper,tall: Boolean) {
    val plan=FramePlan.of(p.level,tall);val dress=p.dress;val two=tall && p.subjects.size>5;val base=if(tall) Measure.TALL else Measure.A4
    val m=if(p.steps.isNotEmpty()) base.all(tall) else if(p.subjects.isEmpty()) base else base.named(two);val x=plan.w/2
    c.save();c.clipRect(0f,0f,plan.w,plan.h);field(c,plan,dress,plan.h*m.centre,p.steps.isNotEmpty());frame(c,plan,dress)
    val columns=if(tall) 2 else 4;val rows=(p.steps.size+columns-1)/columns;val stepH=if(tall) 32f else 40f
    // From top to bottom; a number alone is a gap, and the room left over is shared out among the gaps.
    val stack=mutableListOf<Pair<Float,((Float)->Unit)?>>()
    fun gap(share: Float) {stack+=-11*share to null};fun put(h: Float,draw: (Float)->Unit) {stack+=h to draw}
    put(m.lockup) {lockup(c,press,words,x,it+m.lockup/2,m.lockup,dress.night)};gap(1.2f)
    put(m.titleH) {press.line(c,p.title,press.title(m.titleH*1.1f,dress.ink),x,it+m.titleH/2,m.titleW,m.titleH)};gap(1.2f)
    put(m.plateH) {plate(c,press,p,x,it+m.plateH/2,m.plateW,m.plateH)}
    if(p.subjects.isNotEmpty()) {
        // What the test was about, right under its level: each subject between two small golden stars. Two even lines on the tall sheet.
        gap(.7f);val h=m.small*(if(two) 3.7f else 1.9f);val half=if(two) (p.subjects.size+1)/2 else -1
        val line=if(p.subjects.size==1) p.about else p.subjects.foldIndexed("") {i,s,t->if(i==0) t else s+(if(i==half) "\n" else "  ✦  ")+t}
        put(h) {top->press.box(c,SpannableString(line).apply {Regex("✦").findAll(line).forEach {setSpan(ForegroundColorSpan(dress.gold),it.range.first,it.range.last+1,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)}},press.plain(m.small*1.3f,dress.fact,true),x,top,if(tall) 300f else 620f,h,if(two) 2 else 1)}
    }
    gap(1f);put(m.opening*1.5f) {press.line(c,p.opening,press.text(m.opening,dress.quiet),x,it+m.opening*.75f,m.nameW)};gap(.3f)
    // The name is the hero of the page; without one, a dotted line waits for a pen.
    put(m.nameH) {if(p.name.isEmpty())c.drawLine(x-m.nameW*.35f,it+m.nameH*.74f,x+m.nameW*.35f,it+m.nameH*.74f,pen(dress.ink.fade(.7f),1.2f).apply {strokeCap=Paint.Cap.ROUND;pathEffect=DashPathEffect(floatArrayOf(.1f,4f),0f)})
        else press.line(c,p.name,press.name(p.name,m.nameH*1.1f,dress.fact),x,it+m.nameH/2,m.nameW,m.nameH)}
    gap(.6f);put(10f) {flourish(c,x,it+5,m.nameW*.5f,dress.gold,dress.hair)};gap(.6f)
    put(m.sentenceH) {press.box(c,SpannableString(p.sentence).apply {p.facts.forEach {f->val i=p.sentence.indexOf(f);if(f.isNotEmpty() && i>=0) {
        setSpan(ForegroundColorSpan(dress.fact),i,i+f.length,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);if(android.os.Build.VERSION.SDK_INT>=28)setSpan(TypefaceSpan(if(press.rtl) press.amiriBold else press.serifBold),i,i+f.length,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)}}},
        press.text(m.body,dress.ink),x,it,m.sentenceW,m.sentenceH,4)}
    if(p.steps.isNotEmpty()) {gap(.6f);put(rows*stepH+(rows-1)*5) {steps(c,press,p,m,x,it,if(tall) 330f else 640f,stepH,columns,if(tall) 8f else 12f)}}
    gap(1.4f);put(m.footH) {foot(c,press,words,p,m,x,it)};gap(1.4f)
    val honest=if(tall) 21f else 13f;put(honest) {press.box(c,words.t(R.string.cert_honest),press.plain(if(tall) 7.4f else 9f,dress.quiet),x,it,if(tall) 256f else 560f,honest,if(tall) 2 else 1,0f,true)}
    val room=plan.h-m.top-m.bottom;val fixed=stack.sumOf {(if(it.second!=null) it.first else 0f).toDouble()}.toFloat();val gaps=-stack.sumOf {(if(it.second==null) it.first else 0f).toDouble()}.toFloat()
    val share=((room-fixed)/gaps).coerceIn(0f,1f);var y=m.top+max(0f,(room-fixed-gaps*share)/2)
    for((h,draw) in stack)if(draw==null)y-=h*share else {draw(y);y+=h}
    c.restore()
}
/** The seal between what was reached and when, each over its own gold line. */
private fun foot(c: Canvas,press: Press,words: PaperWords,p: CertPaper,m: Measure,x: Float,top: Float) {
    val mid=top+m.footH/2;val s=m.small;val sealW=m.seal*1.28f;val w=(m.footW-sealW)/2;val off=(sealW+w)/2*(if(press.rtl) -1 else 1);val d=p.dress
    val from=mid-(s*4.4f+s+8+s*2.7f)/2;val line=from+s*4.4f+s*.5f+4
    val a=x-off;press.line(c,p.score,press.plain(s*3,d.ink,true),a,from+s*3f,w);flourish(c,a,line,s*12,d.gold,d.hair,.8f)
    press.line(c,p.scoreLabel,press.plain(s*.95f,d.quiet),a,line+s*1.3f,w);press.line(c,p.detail,press.plain(s*.95f,d.quiet),a,line+s*2.7f,w)
    seal(c,press,words,p,x,mid-(if(p.steps.isEmpty()) m.seal*.05f else 0f),m.seal)
    val b=x+off;press.line(c,p.weekday,press.plain(s*.95f,d.quiet),b,from+s*.6f,w);press.line(c,p.hijri,press.plain(s*1.3f,d.ink,true),b,from+s*2.1f,w);press.line(c,p.gregorian,press.plain(s*1.05f,d.ink),b,from+s*3.7f,w)
    flourish(c,b,line,s*12,d.gold,d.hair,.8f);press.line(c,words.t(R.string.cert_date),press.plain(s*.95f,d.quiet),b,line+s*1.3f,w);serial(c,press,words.t(R.string.cert_serial),p.serial,b,line+s*2.7f,w,s,d.quiet,d.ink)
}
/** Its label in the page's language, and the number itself always from left to right. */
private fun serial(c: Canvas,press: Press,label: String,number: String,x: Float,y: Float,w: Float,s: Float,quiet: Int,ink: Int) {
    val a=press.plain(s*.86f,quiet);val b=press.paint(Typeface.create(Typeface.MONOSPACE,Typeface.BOLD),s*.8f,ink);val la=min(a.measureText(label),w*.6f);val lb=b.measureText(number);val all=la+4+lb;val way=if(press.rtl) -1 else 1
    press.line(c,label,a,x+way*(-all/2+la/2),y,la+1);press.line(c,number,b,x+way*(all/2-lb/2),y,lb+1,ltr=true)
}
/** The four levels, each with its percentage and its day. */
private fun steps(c: Canvas,press: Press,p: CertPaper,m: Measure,x: Float,top: Float,width: Float,h: Float,columns: Int,gap: Float) {
    val w=(width-gap*(columns-1))/columns;val way=if(press.rtl) -1 else 1;val d=if(columns==2) 22f else 27f;val dress=p.dress;val s=m.small
    p.steps.forEachIndexed {i,t->
        val cx=x+way*(-width/2+w/2+(i%columns)*(w+gap));val cy=top+(i/columns)*(h+5)+h/2;val r=RectF(cx-w/2,cy-h/2,cx+w/2,cy+h/2)
        // Its own ground, so no orbit runs through the words.
        c.drawRoundRect(r,7f,7f,fill(if(dress.night) DEEP else if(dress.look==QuizLook.SERENE) Color.WHITE else IVORY));c.drawRoundRect(r,7f,7f,pen(dress.gold.fade(.55f),.6f))
        val sx=cx+way*(-w/2+9+d/2);val a=around(sx,cy,d/2);c.drawPath(Path().khatam(sx,cy,d/2),fill(GOLD).with(foil(a)));c.drawPath(Path().khatam(sx,cy,d*.40f),fill(DEEP).with(ground(a)))
        c.drawPath(Path().apply {moveTo(sx-d*.14f,cy+d*.01f);lineTo(sx-d*.03f,cy+d*.12f);lineTo(sx+d*.15f,cy-d*.11f)},pen(DAWN,d*.07f).apply {strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND})
        val tw=w-18-d-7;val tx=cx+way*(w/2-9-tw/2);val lines=if(t.about.isEmpty()) 2 else 3;val gapY=s*1.28f;val first=cy-gapY*(lines-1)/2f
        val level=press.plain(s,dress.ink,true);val share=press.plain(s,dress.fact,true);val pw=share.measureText(t.percent);val lw=min(level.measureText(t.level),tw-pw-5)
        press.line(c,t.level,level,tx+way*(-tw/2+lw/2),first,lw+1);press.line(c,t.percent,share,tx+way*(-tw/2+lw+5+pw/2),first,pw+1)
        if(t.about.isNotEmpty())press.line(c,t.about,press.plain(s*.78f,dress.ink),tx,first+gapY,tw,side=Layout.Alignment.ALIGN_NORMAL)
        press.line(c,t.date,press.plain(s*.78f,dress.quiet),tx,first+gapY*(lines-1),tw,side=Layout.Alignment.ALIGN_NORMAL)
    }
}

// ── The questions ──

/** How closely the questions are set: the size of the type, and which of them keep their teaching line (0 all, 1 the missed, 2 none). */
private val DENSITY=listOf(1.30f to 0,1.22f to 0,1.14f to 0,1.07f to 0,1f to 0,.94f to 0,.89f to 0,.94f to 1,.89f to 1,.92f to 2,.86f to 2,.80f to 2,.74f to 2,.68f to 2,.62f to 2,.55f to 2)
private const val ROOM_W=511f;private const val ROOM_H=628f;private const val BAND=555f/27;private const val HEAD=20+104+BAND

/** A tick or a cross in a circle, so that right and wrong are told by the sign as well as by the colour. */
private fun verdict(right: Boolean,size: Float)=Piece(size,size) {c,x,y->val u=size/12
    c.drawCircle(x+size/2,y+size/2,size/2,fill(if(right) JADE else CORAL))
    c.drawPath(Path().apply {if(right) {moveTo(x+3.4f*u,y+6.3f*u);lineTo(x+5.3f*u,y+8.2f*u);lineTo(x+8.7f*u,y+4.2f*u)} else {moveTo(x+4.1f*u,y+4.1f*u);lineTo(x+7.9f*u,y+7.9f*u);moveTo(x+7.9f*u,y+4.1f*u);lineTo(x+4.1f*u,y+7.9f*u)}},
        pen(Color.WHITE,1.5f*u).apply {strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND})}
/** One question of the test, always from right to left as it was asked. */
private fun question(press: Press,words: PaperWords,a: QuizAnswer,number: Int,s: Float,notes: Int): Piece {
    val q=a.question;val w=ROOM_W-31*s;val ar={t: String->Phrases.render(t,words.p.digits,"ar")}
    val ask=press.piece(ar(q.text),press.plain(11*s,INK,true,true),w)
    fun verse(t: String,size: Float,color: Int,room: Float)=press.piece(t,press.paint(press.hafs,size,color),room)
    val label=press.piece(words.t(R.string.cert_source),press.plain(8.6f*s,BRONZE,true),w,arabic=press.rtl)
    val source=row(listOf(label,press.piece(ar(q.source),press.plain(8.6f*s,QUIET,false,true),w-label.w-5*s)),5*s)
    fun choice(key: Int?,t: String,right: Boolean): Piece {
        val color=if(right) JADE else CORAL;val sign=verdict(right,10.5f*s);val k=key?.let {press.piece(words.t(it),press.plain(8.6f*s,QUIET),w,arabic=press.rtl)};val room=w-sign.w-(k?.w ?: 0f)-9*s
        return row(listOfNotNull(sign,k,if(q.scripture && key!=null) verse(t,13.5f*s,color,room) else press.piece(if(key!=null) ar(t) else t,press.plain(10.4f*s,color,true,key!=null || press.rtl),room,arabic=key!=null || press.rtl)),4.5f*s)
    }
    val chosen=a.chosen?.let(q.options::getOrNull)
    val choices=listOfNotNull(if(chosen!=null) choice(R.string.cert_chosen,chosen,a.right) else choice(null,words.t(R.string.cert_none),false),if(!a.right) q.options.getOrNull(q.answer)?.let {choice(R.string.cert_correct,it,true)} else null)
    // The source at the far end of the line when it holds everything; else as many lines as are needed.
    fun beside(p: Piece)=if(p.single && source.single && p.w+16*s+source.w<=w) Piece(w,max(p.h,source.h)) {c,x,y->val h=max(p.h,source.h);p.draw(c,x+w-p.w,y+(h-p.h)/2);source.draw(c,x,y+(h-source.h)/2)} else null
    val inline=row(choices,16*s)
    val l=buildList {
        if(q.scripture)add(beside(ask) ?: column(listOf(ask,source),3*s)) else add(ask)
        q.quote?.let {add(verse(it,14.5f*s,JADE,w))}
        if(q.scripture)add(column(choices,2*s)) else add(beside(inline) ?: if(inline.single && inline.w<=w) column(listOf(inline,source),3*s) else column(choices+source,3*s))
        if((notes==0 || notes==1 && !a.right) && q.note.isNotEmpty())add(press.piece(ar(q.note),press.plain(9*s,QUIET,false,true),w,1*s))
    }
    val text=column(l,3.6f*s);val head=2.5f*s
    return Piece(ROOM_W,max(text.h+head,22*s)) {c,x,y->
        c.drawPath(Path().khatam(x+ROOM_W-11*s,y+11*s,11*s),fill(INK));press.line(c,words.number(number),press.plain(9.5f*s,LIGHT,true),x+ROOM_W-11*s,y+11*s,17*s)
        text.draw(c,x+w-text.w,y+head)
    }
}
private fun questions(press: Press,words: PaperWords,l: List<QuizAnswer>,from: Int,density: Int)=DENSITY[density].let {(s,n)->l.mapIndexed {i,a->question(press,words,a,from+i,s,n)}}
private fun needed(l: List<Piece>,density: Int)=l.sumOf {it.h.toDouble()}.toFloat()+(l.size-1).coerceAtLeast(0)*(10*DENSITY[density].first+.6f)

/** The sheets that follow: every question as it was asked, what was chosen, what is right, and where it comes from. */
private fun review(c: Canvas,press: Press,words: PaperWords,r: QuizResult,list: List<Piece>,density: Int,page: Int,pages: Int) {
    c.drawColor(if(QuizLook.of(r.look)==QuizLook.SERENE) Color.WHITE else PAPER)
    val sheet=RectF(20f,20f,575f,822f);val head=RectF(20f,20f,575f,HEAD);val band=RectF(20f,124f,575f,HEAD);val name=PaperWords.name(r.name);val day=words.day(r.date)
    c.save();c.clipRect(head);c.drawRect(head,fill(DEEP).with(ground(head)));for(o in listOf(90f,132f,178f,228f))c.drawCircle(297.5f,30f,o,pen(MINT.fade(.10f),.6f))
    c.clipRect(band);c.drawRect(band,fill(NIGHT));Lattice(List(27) {P(20+BAND*(it+.5),124+BAND/2.0)},BAND.toDouble(),1.02).draw(c,band);c.restore()
    for(y in listOf(124f,HEAD))c.drawLine(20f,y,575f,y,pen(GOLD,1.1f).with(foil(head)))
    lockup(c,press,words,if(press.rtl) 557f else 38f,72f,36f,true,false)
    val x=297.5f;val about=r.subjects;val lines=if(about.isEmpty()) 4 else 5;var y=if(lines==5) 33f else 38f
    press.line(c,words.t(R.string.cert_review),press.plain(9.5f,SAGE),x,y,255f);y+=21
    if(name.isEmpty())press.line(c,words.t(R.string.cert_name_of_test),press.plain(19f,LIGHT,true),x,y,235f) else press.line(c,name,press.name(name,30f,LIGHT),x,y,235f,26f)
    y+=22;val line=words.level(r.level)+" · "+words.t(R.string.cert_right_of,words.number(r.right),words.number(r.total));val lp=press.plain(9f,DAWN,true);val lw=min(lp.measureText(line),200f);val stars=4*8.5f+3*3.6f;val way=if(press.rtl) -1 else 1;val all=stars+7+lw
    for(i in 0 until 4)c.drawPath(Path().khatam(x+way*(-all/2+4.25f+i*12.1f),y,4.25f),if(i<=r.level.ordinal) fill(DAWN) else pen(DAWN.fade(.6f),.47f))
    press.line(c,line,lp,x+way*(all/2-lw/2),y,lw+1);y+=15
    if(about.isNotEmpty()) {press.line(c,words.about(about),press.plain(8f,LIGHT),x,y,255f);y+=13}
    press.line(c,words.hijri(day)+" · "+words.gregorian(day),press.plain(8f,SAGE),x,y,255f)
    ring(c,press,words,r,if(press.rtl) 79f else 516f,72f,82f)
    // The room left over is shared out between the questions.
    val gap=if(list.size<2) 0f else min(13f,(ROOM_H-list.sumOf {it.h.toDouble()}.toFloat()-(list.size-1)*.6f)/(list.size-1)/2).coerceAtLeast(5*DENSITY[density].first);val left=(595-ROOM_W)/2;var t=HEAD+14
    list.forEachIndexed {i,p->if(i>0) {t+=gap;c.drawRect(left,t,left+ROOM_W,t+.6f,fill(LINE));t+=.6f+gap};p.draw(c,left,t);t+=p.h}
    val foot=sheet.bottom-14;val label=words.t(R.string.cert_serial);val a=press.plain(7.8f,QUIET);val b=press.paint(Typeface.create(Typeface.MONOSPACE,Typeface.BOLD),7.5f,QUIET);val sw=a.measureText(label)+4+b.measureText(r.serial);val start=if(press.rtl) left+ROOM_W-sw/2 else left+sw/2
    serial(c,press,label,r.serial,start,foot,sw+2,9.2f,QUIET,QUIET);press.line(c,words.t(R.string.cert_name_of_test),press.plain(7.8f,JADE,true),x,foot,160f)
    val n=words.t(R.string.cert_page,words.number(page),words.number(pages));val nw=a.measureText(n)+2;press.line(c,n,press.plain(7.8f,QUIET),if(press.rtl) left+nw/2 else left+ROOM_W-nw/2,foot,nw)
    c.drawRect(sheet,pen(GOLD,1.2f).with(foil(sheet)));val i=RectF(sheet).apply {inset(3.4f,3.4f)};c.drawPath(Path().apply {moveTo(i.left,HEAD);lineTo(i.left,i.bottom);lineTo(i.right,i.bottom);lineTo(i.right,HEAD)},pen(LEAF,.4f))
}
/** The percentage on Madar's orbit: a hundred fine marks, an arc for what was earned, and the planet where it ends. */
private fun ring(c: Canvas,press: Press,words: PaperWords,r: QuizResult,x: Float,y: Float,size: Float) {
    val q=size*.395f;val share=r.percent/100f
    for(i in 0 until 100) {val t=i*PI/50;val a=sin(t).toFloat();val b=-cos(t).toFloat();val far=size*(if(i%25==0) .498f else if(i%5==0) .485f else .474f);val on=i<r.percent;c.drawLine(x+size*.45f*a,y+size*.45f*b,x+far*a,y+far*b,if(on) pen(DAWN,size*.0085f) else pen(Color.WHITE.fade(.28f),size*.0045f))}
    c.drawCircle(x,y,q,pen(Color.WHITE.fade(.14f),size*.042f));if(share>0)c.drawArc(around(x,y,q),-90f,360*share,false,pen(MINT,size*.042f).apply {strokeCap=Paint.Cap.ROUND})
    val ex=x+q*sin(share*2*PI).toFloat();val ey=y-q*cos(share*2*PI).toFloat();c.drawCircle(ex,ey,size*.044f,fill(DEEP));c.drawCircle(ex,ey,size*.030f,fill(DAWN))
    press.line(c,words.percent(r.percent),press.plain(size*.235f,LIGHT,true),x,y-size*.05f,size*.6f);press.line(c,words.t(R.string.cert_score),press.plain(size*.085f,SAGE),x,y+size*.14f,size*.6f)
}

// ── The file ──

/** The certificate as a file to print, and as a picture to share or to see on the page. None of it waits on the network. */
object QuizPress {
    private const val PER_SHEET=10
    /** Its words, for whoever cannot see the picture. */
    fun spoken(context: Context,d: QuizPaper,p: Preferences)=CertPaper(PaperWords(context,p),d).spoken
    /** [width] pixels across. */
    fun picture(context: Context,d: QuizPaper,p: Preferences,width: Int,tall: Boolean=false): Bitmap {
        val words=PaperWords(context,p);val w=if(tall) 432f else 842f;val h=if(tall) 540f else 595f;val k=width/w
        val b=Bitmap.createBitmap(width,(h*k).roundToInt(),Bitmap.Config.ARGB_8888);val c=Canvas(b);c.scale(k,k);sheet(c,Press(context),words,CertPaper(words,d),tall);return b
    }
    /** The sheets of real lines and letters: the certificate, then ten questions to a sheet. */
    fun pdf(context: Context,d: QuizPaper,p: Preferences,to: java.io.OutputStream) {
        val press=Press(context,file=true);val words=PaperWords(context,p);val doc=PdfDocument()
        fun page(n: Int,w: Int,h: Int,draw: (Canvas)->Unit) {val s=doc.startPage(PdfDocument.PageInfo.Builder(w,h,n).create());draw(s.canvas);doc.finishPage(s)}
        try {
            page(1,842,595) {sheet(it,press,words,CertPaper(words,d),false)}
            if(d is QuizPaper.Test) {
                val sheets=d.r.answers.chunked(PER_SHEET)
                // One setting for all the sheets: the most open in which each of them keeps to its height.
                val density=DENSITY.indices.firstOrNull {i->sheets.all {needed(questions(press,words,it,1,i),i)<=ROOM_H}} ?: DENSITY.lastIndex
                sheets.forEachIndexed {i,l->page(i+2,595,842) {review(it,press,words,d.r,questions(press,words,l,i*PER_SHEET+1,density),density,i+2,sheets.size+1)}}
            }
            doc.writeTo(to)
        } finally {doc.close()}
    }
    /** Written in the app's own cache, where only the app one shares it with can read it, and only it; the ones before it go. */
    fun file(context: Context,d: QuizPaper,p: Preferences): File=write(context,d,"pdf") {pdf(context,d,p,it)}
    fun image(context: Context,d: QuizPaper,p: Preferences): File=write(context,d,"png") {out->val b=picture(context,d,p,1080,true);b.compress(Bitmap.CompressFormat.PNG,100,out);b.recycle()}
    private fun write(context: Context,d: QuizPaper,end: String,make: (java.io.OutputStream)->Unit): File {
        val dir=File(context.cacheDir,"shared/quiz").apply {mkdirs()};val old=System.currentTimeMillis()-3_600_000;dir.listFiles()?.filter {it.lastModified()<old}?.forEach {it.delete()}
        return File(dir,fileName(context,d)+"."+end).also {f->f.outputStream().buffered().use(make)}
    }
    /** "شهادة نجوى - متقدّم - الاسم": letters, digits and spaces only, and never longer than a file system takes. */
    fun fileName(context: Context,d: QuizPaper): String {
        val w=PaperWords(context,Preferences())
        val kind=when(d) {is QuizPaper.Test->w.t(if(d.passed) R.string.cert_file_pass else R.string.cert_file_part)+" - "+w.level(d.r.level);is QuizPaper.All->w.t(R.string.cert_file_pass)+" - "+w.t(R.string.cert_all_levels)}
        var clean=PaperWords.name(d.name).replace(Regex("[^\\p{L}\\p{M}\\p{N}-]+")," ").trim()
        while(clean.toByteArray().size>140)clean=clean.substring(0,clean.offsetByCodePoints(clean.length,-1))
        return if(clean.isEmpty()) kind else "$kind - $clean"
    }
}
