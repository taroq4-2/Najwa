package org.najwa.app.platform

import android.content.Context
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.view.View
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The hand that draws a board: the same one for the widget and for the page where it is made. Units are those of the board; the
 * caller scales them. [live]: the places left for the clocks that the system runs by itself; null where they are only written.
 */
class CanvasArt(private val context: Context,private val c: Canvas,private val d: CanvasDesign,private val data: LockData,private val live: MutableList<Spot>?=null) {
    /** A clock's place on the board: its box, the size of its letters, and to what it counts (null: the hour). */
    data class Spot(val x: Float,val y: Float,val w: Float,val size: Float,val side: Int,val color: Int,val until: Instant?)
    private val rtl=data.context.prayerLayoutDirection==View.LAYOUT_DIRECTION_RTL

    /** [w]×[h]: the place it is drawn in, whose ground is filled whatever the proportion; the board keeps its own in the middle. */
    fun draw(w: Float,h: Float,lifted: String?=null) {
        ground(w,h);val (k,dx,dy)=fit(d,w,h)
        c.save();c.translate(dx,dy);c.scale(k,k)
        d.shown.forEach {if(it.id!=lifted)part(it)}
        c.restore()
    }

    // ── What lies under the pieces
    private fun ground(w: Float,h: Float) {
        val g=d.ground;val box=RectF(0f,0f,w,h);val r=g.round/100f*min(w,h)/2;val u=w/CanvasDesign.WIDTH.toFloat()
        val edge=Path().apply {addRoundRect(box,r,r,Path.Direction.CW)}
        c.save();if(r>0)c.clipPath(edge)
        if(g.alpha>0) {
            val p=Paint(Paint.ANTI_ALIAS_FLAG).apply {color=g.color.alpha(g.alpha/100f);g.color2?.let {shader=gradient(w,h,g.angle,g.color.alpha(g.alpha/100f),it.alpha(g.alpha/100f))}}
            c.drawPath(edge,p)
            CanvasStore.picture(context,g.picture)?.let {b->
                c.drawBitmap(b,cover(b.width,b.height,box),Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG).apply {alpha=g.alpha*255/100})
                if(g.shade>0)c.drawRect(box,Paint().apply {color=(0xFF000000.toInt()).alpha(g.shade/100f*g.alpha/100f)})
            }
        }
        pattern(g,w,h,u);c.restore()
        if(g.line>0) {val s=g.line.toFloat()*u;c.drawRoundRect(RectF(s/2,s/2,w-s/2,h-s/2),(r-s/2).coerceAtLeast(0f),(r-s/2).coerceAtLeast(0f),stroke(g.lineColor,s))}
    }
    private fun gradient(w: Float,h: Float,angle: Int,a: Int,b: Int): Shader {
        val t=angle*PI/180;val x=cos(t).toFloat();val y=sin(t).toFloat();val reach=(abs(x)*w+abs(y)*h)/2
        return LinearGradient(w/2-x*reach,h/2-y*reach,w/2+x*reach,h/2+y*reach,a,b,Shader.TileMode.CLAMP)
    }
    private fun pattern(g: CanvasGround,w: Float,h: Float,u: Float) {
        if(g.pattern==CanvasPattern.NONE)return
        val step=110f*g.patternSize/100f*u;val thin=max(3f*u,.4f);val line=stroke(g.patternColor,thin);val dot=Paint(Paint.ANTI_ALIAS_FLAG).apply {color=g.patternColor}
        fun each(do_: (Float,Float)->Unit) {var y=step/2;while(y<h+step) {var x=step/2;while(x<w+step) {do_(x,y);x+=step};y+=step}}
        when(g.pattern) {
            CanvasPattern.NONE->{}
            CanvasPattern.DOTS->each {x,y->c.drawCircle(x,y,step*.07f,dot)}
            CanvasPattern.GRID->{var x=step;while(x<w) {c.drawLine(x,0f,x,h,line);x+=step};var y=step;while(y<h) {c.drawLine(0f,y,w,y,line);y+=step}}
            CanvasPattern.LINES->{var x=-h;while(x<w) {c.drawLine(x,h,x+h,0f,line);x+=step*.6f}}
            // Eight-pointed stars, two squares turned over one another, joined at their corners.
            CanvasPattern.STARS->each {x,y->for(turn in 0..1) {c.save();c.rotate(45f*turn,x,y);val s=step*.32f;c.drawRect(x-s,y-s,x+s,y+s,line);c.restore()}}
            CanvasPattern.ORBITS->(1..7).forEach {c.drawCircle(if(rtl) 0f else w,0f,it*step*1.5f,line)}
            CanvasPattern.WAVES->{
                var y=step*.5f;while(y<h+step) {
                    val p=Path();p.moveTo(-step,y);var x=-step;var up=true;while(x<w+step) {p.rQuadTo(step/2,if(up) -step*.35f else step*.35f,step,0f);x+=step;up=!up};c.drawPath(p,line);y+=step*.6f
                }
            }
        }
    }

    // ── One piece
    fun part(p: CanvasPart) {
        val w=p.w.toFloat();val h=p.h.toFloat();c.save();c.translate(p.x.toFloat(),p.y.toFloat())
        if(!p.live && p.turn!=0.0)c.rotate(p.turn.toFloat())
        c.translate(-w/2,-h/2)
        when(p.kind) {
            CanvasKind.VALUE,CanvasKind.TEXT->text(p,w,h)
            CanvasKind.SIGN->{
                val side=min(w,h);val k=side/24f;c.translate((w-side)/2,(h-side)/2);c.scale(k,k)
                c.drawPath(LockSigns.path(p.sign),ink(p,24f,24f,if(p.line>0) (p.line.toFloat()/k).coerceIn(.6f,4f) else 1.8f))
            }
            CanvasKind.SHAPE->{
                // The line of an outline stays inside the box.
                val s=if(p.shape==CanvasShape.LINE) 0f else p.line.toFloat();c.translate(s/2,s/2)
                val a=(w-s).coerceAtLeast(1f);val b=(h-s).coerceAtLeast(1f)
                c.drawPath(shape(p.shape,a,b,p.round),ink(p,a,b,if(p.shape==CanvasShape.LINE) (if(p.line>0) p.line.toFloat() else 8f) else s))
            }
            CanvasKind.BAR->{
                val r=p.round/100f*min(w,h)/2;val share=share(p)
                c.drawRoundRect(0f,0f,w,h,r,r,Paint(Paint.ANTI_ALIAS_FLAG).apply {color=tone(p.color,p,p.track/100f)})
                val part=max(w*share,if(share>0) min(r*2,w) else 0f)
                // Upright bars fill from their foot, lying ones from where the language begins.
                if(share>0) {
                    if(h>w) {val tall=max(h*share,min(r*2,h));c.drawRoundRect(0f,h-tall,w,h,r,r,ink(p,w,h,0f))}
                    else c.drawRoundRect(if(rtl) w-part else 0f,0f,if(rtl) w else part,h,r,r,ink(p,w,h,0f))
                }
            }
            CanvasKind.RING->{
                val s=(if(p.line>0) p.line.toFloat() else 40f).coerceAtMost(min(w,h)/2);val box=RectF(s/2,s/2,w-s/2,h-s/2)
                c.drawOval(box,stroke(tone(p.color,p,p.track/100f),s));val share=share(p)
                if(share>0)c.drawArc(box,-90f,(if(rtl) -360f else 360f)*share,false,ink(p,w,h,s))
            }
            CanvasKind.DRAW->{val paint=ink(p,w,h,if(p.line>0) p.line.toFloat() else 10f);p.strokes.forEach {c.drawPath(hand(it,w,h),paint)}}
            CanvasKind.PICTURE->CanvasStore.picture(context,p.picture)?.let {b->
                val box=RectF(0f,0f,w,h);val r=p.round/100f*min(w,h)/2;c.save();c.clipPath(Path().apply {addRoundRect(box,r,r,Path.Direction.CW)})
                c.drawBitmap(b,cover(b.width,b.height,box),Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG).apply {alpha=p.alpha*255/100});c.restore()
                if(p.line>0) {val s=p.line.toFloat();c.drawRoundRect(RectF(s/2,s/2,w-s/2,h-s/2),r,r,ink(p,w,h,s))}
            } ?: c.drawRoundRect(0f,0f,w,h,20f,20f,stroke(tone(p.color,p,.5f),4f))
        }
        c.restore()
    }
    private fun share(p: CanvasPart)=(if(p.value.slot==LockSlot.NONE) null else data.value(p.value.slot).share)?.coerceIn(0f,1f) ?: 0f
    private fun tone(color: Int,p: CanvasPart,k: Float=1f)=color.alpha(p.alpha/100f*k)
    private fun stroke(color: Int,width: Float)=Paint(Paint.ANTI_ALIAS_FLAG).apply {this.color=color;style=Paint.Style.STROKE;strokeWidth=width;strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND}
    /** Filled where [line] is nothing. */
    private fun ink(p: CanvasPart,w: Float,h: Float,line: Float)=(if(line>0) stroke(tone(p.color,p),line) else Paint(Paint.ANTI_ALIAS_FLAG).apply {color=tone(p.color,p)}).apply {dress(p,w,h)}
    private fun Paint.dress(p: CanvasPart,w: Float,h: Float) {
        p.color2?.let {shader=LinearGradient(0f,0f,0f,h,tone(p.color,p),tone(it,p),Shader.TileMode.CLAMP)}
        if(p.shadow>0) {val r=p.shadow/100f*36f+1;setShadowLayer(r,0f,r*.35f,0xFF000000.toInt().alpha(.55f*p.alpha/100f))}
    }
    private fun cover(w: Int,h: Int,box: RectF)=Matrix().apply {val k=max(box.width()/w,box.height()/h);setScale(k,k);postTranslate(box.left+(box.width()-w*k)/2,box.top+(box.height()-h*k)/2)}
    private fun hand(s: CanvasStroke,w: Float,h: Float)=Path().apply {
        val q=s.points;moveTo(q[0]*w,q[1]*h);if(q.size==2) {rLineTo(.1f,0f);return@apply}
        for(i in 2 until q.size-2 step 2)quadTo(q[i]*w,q[i+1]*h,(q[i]+q[i+2])/2*w,(q[i+1]+q[i+3])/2*h)
        lineTo(q[q.size-2]*w,q[q.size-1]*h)
    }

    // ── Words
    /** What a piece says at this moment. */
    fun words(p: CanvasPart): String {
        if(p.kind==CanvasKind.TEXT)return if(data.prefs.hideDetails) data.brand else data.digits(p.text)
        val v=p.value;val hidden=data.prefs.hideDetails
        val (value,name)=when {
            v==CanvasValue.CLOCK->hour() to data.say(R.string.canvas_clock_23)
            v.prayer!=null->data.time(data.today?.time(v.prayer!!)) to if(hidden) data.brand else data.today?.events?.firstOrNull {it.prayer==v.prayer}?.let {data.context.prayerName(it,data.prefs)} ?: data.context.prayerName(v.prayer!!)
            else->data.value(v.slot).let {x->(x.until?.let(data::clock) ?: x.text) to x.label}
        }
        return when(p.say) {CanvasSay.VALUE->value;CanvasSay.NAME->name;CanvasSay.BOTH->if(value.isEmpty()) "" else listOf(name,value).filter {it.isNotEmpty()}.joinToString(" ")}
    }
    private fun hour(): String {val z=(data.live ?: data.now).atZone(data.zone);val h=if(data.prefs.hour24) z.hour else (z.hour+11)%12+1;return data.digits("%d:%02d".format(java.util.Locale.ROOT,h,z.minute))}
    private fun side(p: CanvasPart)=when(p.align) {CanvasAlign.CENTER->0;CanvasAlign.START->if(rtl) 1 else -1;CanvasAlign.END->if(rtl) -1 else 1}
    private fun text(p: CanvasPart,w: Float,h: Float) {
        val s=words(p);if(s.isBlank())return
        val until=if(p.live && p.value==CanvasValue.COUNTDOWN) data.value(LockSlot.COUNTDOWN).until else null
        // The system's clocks have the phone's own face: what is seen while making the board is what will stand on the screen.
        val face=if(p.live) PhoneClock.face else DhikrFonts.face(context,p.font,p.bold)
        val paint=TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
            typeface=face;color=tone(p.color,p);fontFeatureSettings="'tnum'";if(!p.live && p.bold && p.font in setOf(LockFont.GEEZA,LockFont.NILE)) fontVariationSettings="'wght' 700"
        }
        // Whichever figures the phone writes, they have room.
        val wide=(if(until!=null) data.widest(until) else s).let {w->if(p.live) PhoneClock.figures(w).maxBy {paint.apply {textSize=100f}.measureText(it)} else w};val long=p.kind==CanvasKind.TEXT || p.value==CanvasValue.DHIKR
        val size=size(wide,paint,w,h,long && !p.live);paint.textSize=if(p.live) size*.96f else size;paint.dress(p,w,h)
        if(live!=null && p.live && (until!=null || p.value==CanvasValue.CLOCK) && live.count {(it.until==null)==(until==null)}<(if(until==null) 1 else 2)) {
            val m=paint.fontMetrics;live+=Spot(p.x.toFloat()-w/2,p.y.toFloat()-(m.descent-m.ascent)/2,w,paint.textSize,side(p),tone(p.color,p),until);return
        }
        val l=layout(s,paint,w,p);c.save();c.translate(0f,(h-l.height)/2);l.draw(c);c.restore()
    }
    private fun layout(s: String,paint: TextPaint,w: Float,p: CanvasPart?): StaticLayout {
        val right=DhikrType.isRtl(s);val side=p?.let(::side) ?: 0
        return StaticLayout.Builder.obtain(s,0,s.length,paint,max(ceil(w).toInt(),1)).setIncludePad(false).setLineSpacing(0f,1f).setTextDirection(if(right) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
            .setAlignment(if(side==0) Layout.Alignment.ALIGN_CENTER else if((side>0)==right) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_OPPOSITE).build()
    }
    /** The largest letters with which the words stand whole in the box: on one line, or on as many as it has room for. */
    private fun size(s: String,base: TextPaint,w: Float,h: Float,many: Boolean): Float {
        val key="$many $w $h ${System.identityHashCode(base.typeface)} ${base.fontVariationSettings} $s";sizes.get(key)?.let {return it}
        val paint=TextPaint(base).apply {shader=null;clearShadowLayer()};var low=6f;var high=max(h*1.1f,8f)
        fun holds(z: Float): Boolean {
            paint.textSize=z
            if(!many) {if(paint.measureText(s)>w)return false;val m=paint.fontMetrics;return if(s.any {it in '\u064B'..'\u0652'}) m.descent-m.ascent<=h else z<=h}
            val l=layout(s,paint,w,null);return l.height<=h && s.split(' ','\n').all {paint.measureText(it)<=w}
        }
        repeat(12) {val mid=(low+high)/2;if(holds(mid))low=mid else high=mid};sizes.put(key,low);return low
    }

    companion object {
        private val sizes=android.util.LruCache<String,Float>(400)
        /** How the board stands in a place: its scale, and what is left beside it and above it. */
        fun fit(d: CanvasDesign,w: Float,h: Float): Triple<Float,Float,Float> {
            val k=min(w/CanvasDesign.WIDTH.toFloat(),h/d.height.toFloat());return Triple(k,(w-k*CanvasDesign.WIDTH.toFloat())/2,(h-k*d.height.toFloat())/2)
        }
        fun shape(s: CanvasShape,w: Float,h: Float,round: Int): Path=Path().apply {
            // Drawn in a square of two around nothing, and stretched to the box.
            fun points(n: Int,from: Double,r: (Int)->Double) {repeat(n) {i->val a=from+2*PI*i/n;val x=(cos(a)*r(i)).toFloat();val y=(sin(a)*r(i)).toFloat();if(i==0)moveTo(x,y) else lineTo(x,y)};close()}
            when(s) {
                CanvasShape.RECT->{val r=round/100f*min(w,h)/2;addRoundRect(RectF(0f,0f,w,h),r,r,Path.Direction.CW);return@apply}
                CanvasShape.LINE->{if(w>=h) {moveTo(0f,h/2);lineTo(w,h/2)} else {moveTo(w/2,0f);lineTo(w/2,h)};return@apply}
                CanvasShape.CIRCLE->addOval(RectF(-1f,-1f,1f,1f),Path.Direction.CW)
                CanvasShape.STAR->points(16,-PI/2) {if(it%2==0) 1.0 else .765}
                CanvasShape.HEX->points(6,-PI/2) {1.0}
                CanvasShape.DIAMOND->points(4,-PI/2) {1.0}
                CanvasShape.TRIANGLE->{moveTo(0f,-1f);lineTo(1f,1f);lineTo(-1f,1f);close()}
                CanvasShape.PETALS->{val n=96;repeat(n) {i->val a=2*PI*i/n;val r=.88+.12*cos(8*a);val x=(cos(a)*r).toFloat();val y=(sin(a)*r).toFloat();if(i==0)moveTo(x,y) else lineTo(x,y)};close()}
                CanvasShape.CRESCENT->{addOval(RectF(-1f,-1f,1f,1f),Path.Direction.CW);op(Path().apply {addOval(RectF(-.42f,-.86f,1.3f,.86f),Path.Direction.CW)},Path.Op.DIFFERENCE)}
                // A mihrab: upright sides, and two curves that meet in a point.
                CanvasShape.ARCH->{moveTo(-1f,1f);lineTo(-1f,-.1f);cubicTo(-1f,-.6f,-.35f,-.72f,0f,-1f);cubicTo(.35f,-.72f,1f,-.6f,1f,-.1f);lineTo(1f,1f);close()}
                CanvasShape.DROP->{moveTo(0f,-1f);cubicTo(.25f,-.45f,.8f,-.05f,.8f,.35f);cubicTo(.8f,.75f,.45f,1f,0f,1f);cubicTo(-.45f,1f,-.8f,.75f,-.8f,.35f);cubicTo(-.8f,-.05f,-.25f,-.45f,0f,-1f);close()}
                CanvasShape.HEART->{moveTo(0f,1f);cubicTo(-1.1f,.2f,-1.15f,-.45f,-.85f,-.78f);cubicTo(-.55f,-1.08f,-.12f,-.95f,0f,-.55f);cubicTo(.12f,-.95f,.55f,-1.08f,.85f,-.78f);cubicTo(1.15f,-.45f,1.1f,.2f,0f,1f);close()}
            }
            transform(Matrix().apply {setScale(w/2,h/2);postTranslate(w/2,h/2)})
        }
        /** What the board needs of the day, asked for in the terms of the other designs. */
        fun asDesign(d: CanvasDesign): LockDesign {
            val s=d.slots.sortedBy {it!=LockSlot.DHIKR && it!=LockSlot.SILENCE}
            return LockDesign(rect=LockRect.HERO,slots=(s.take(4)+List(4) {LockSlot.NONE}).take(4),round=if(d.runs) LockRound.RING else LockRound.STACK,roundSlots=listOf(LockSlot.NONE,LockSlot.NONE),inline=listOf(LockSlot.NONE,LockSlot.NONE),bar=d.runs)
        }
        fun data(context: Context,d: CanvasDesign,now: Instant=Instant.now(),p: Preferences=WorshipDay.preferences(context))=LockData.of(context,asDesign(d),now,p)
        /** The board in words, for who hears the screen. */
        fun spoken(context: Context,d: CanvasDesign,data: LockData): String {
            val hand=CanvasArt(context,Canvas(),d,data)
            return d.shown.filter {it.kind==CanvasKind.VALUE || it.kind==CanvasKind.TEXT}.map {hand.words(if(it.kind==CanvasKind.VALUE && it.say==CanvasSay.VALUE && it.value.live) it.copy(value=CanvasValue.ADHAN,say=CanvasSay.BOTH) else it)}
                .filter {it.isNotBlank()}.distinct().joinToString(" · ").ifEmpty {data.brand}
        }
        fun link(d: CanvasDesign,data: LockData): String="najwa://"+d.door.ifEmpty {d.shown.asSequence().filter {it.kind!=CanvasKind.TEXT && it.value.slot!=LockSlot.NONE && !data.veils(it.value.slot)}.mapNotNull {data.page(it.value.slot)}.firstOrNull() ?: "home"}
    }
}
