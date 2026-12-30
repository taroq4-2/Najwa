package org.najwa.app.platform

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Shader
import android.text.TextPaint
import androidx.compose.ui.graphics.toArgb
import org.najwa.app.R
import org.najwa.app.ui.shades
import org.najwa.core.Accent
import org.najwa.core.Dhikr
import org.najwa.core.DhikrPaper
import org.najwa.core.DhikrPlan
import org.najwa.core.LockAlign
import org.najwa.core.Preferences
import org.najwa.core.guide
import org.najwa.core.loves
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/** How many times a dhikr was said, of how many. */
data class DhikrSaid(val count: Int,val target: Int) {
    val full get()=count>=target
    val share get()=if(target>0) (count/target.toFloat()).coerceIn(0f,1f) else 0f
}

/** The colours of the words on each paper, in the accent chosen for the adhkar or Najwa's own. Every pair reaches 4.5:1. */
data class DhikrInk(val light: Boolean,val text: Int,val soft: Int,val mark: Int) {
    companion object {
        private const val IVORY=0xFFF6F4EC.toInt()
        private const val INK=0xFF193C30.toInt()
        fun of(plan: DhikrPlan,p: Preferences,day: Boolean): DhikrInk {
            val s=(plan.accent ?: p.accent).shades
            val night=DhikrInk(false,IVORY,IVORY.alpha(.84f),s.dark.toArgb());val light=DhikrInk(true,INK,INK.alpha(.84f),s.light.toArgb())
            return when(plan.paper) {
                DhikrPaper.GLASS -> if(day)light else night
                DhikrPaper.DEEP -> night
                DhikrPaper.PAPER -> light
                // The gold of dawn asks for the deeper green by day, and for the brighter ivory by night.
                DhikrPaper.DAWN -> if(day)light.copy(soft=INK.alpha(.88f)) else night.copy(soft=IVORY.alpha(.9f))
            }
        }
    }
}
internal fun Int.alpha(a: Float)=Color.argb((Color.alpha(this)*a).roundToInt().coerceIn(0,255),Color.red(this),Color.green(this),Color.blue(this))

/** The measures of a widget's size, in dp. */
enum class DhikrShape(val least: Float,val most: Float,val foot: Float,val gap: Float,val ring: Float) {
    SMALL(11.5f,21f,24f,4f,24f),MEDIUM(12.5f,25f,26f,6f,26f),LARGE(14f,44f,30f,12f,66f);
    /** Only the large size has room for the mark in its own place, on its orbit; when it counts, the ring stands there. */
    fun head(mark: Boolean,counts: Boolean)=if(this!=LARGE) 0f else if(counts) 84f else if(mark) 46f else 0f
    companion object {fun of(width: Float,height: Float)=when {width>=230 && height>=240->LARGE;width>=230->MEDIUM;height>=240 && width>=170->LARGE;else->SMALL}}
}

/** The two shapes people send: a square for a chat, a tall one for a story. */
enum class DhikrFrame(val width: Float,val height: Float,val most: Float) {
    SQUARE(360f,360f,34f),TALL(360f,640f,42f);
    /** Najwa's name stands on a band of its own at the foot, and the words have the page above it. */
    val page get()=height-BAND
    /** Under the crown, over the seal of the source. */
    val top get()=if(this==SQUARE) 68f else 96f
    val bottom get()=page-(if(this==SQUARE) 68f else 92f)
    val room get()=(width-72) to (bottom-top)
    companion object {const val BAND=58f}
}

/**
 * Draws the changing adhkar: one hand for the widget, its previews in the app and the picture that is sent, so that what
 * is seen before is what is seen after. A dhikr is never cut: its size is chosen for the room there is. Measures are in dp.
 */
object DhikrArt {
    /** The room a widget keeps around its words. */
    const val EDGE=16f
    /** A bitmap travels to the launcher; this is as large as it needs to be. */
    private const val MOST_PIXELS=900_000f

    // ── What fits

    private fun room(plan: DhikrPlan,shape: DhikrShape,w: Float,h: Float,foot: Boolean,counts: Boolean)=
        (w-2*EDGE) to (h-2*EDGE-(if(foot) shape.foot+shape.gap else 0f)-shape.head(plan.showMark,counts))
    /** Whether the whole dhikr can be read in a widget of this size. */
    fun fits(context: Context,plan: DhikrPlan,d: Dhikr,w: Float,h: Float,counts: Boolean): Boolean {
        val shape=DhikrShape.of(w,h);val (rw,rh)=room(plan,shape,w,h,true,counts)
        return DhikrType(context,plan.font,d.text).fits(rw,rh,shape.least)
    }
    /** The largest size the widget is offered in: what does not fit it fits nowhere. */
    fun fitsAnywhere(context: Context,plan: DhikrPlan,d: Dhikr)=fits(context,plan,d,320f,324f,plan.tap==org.najwa.core.DhikrTap.COUNT)
    fun fitsSmall(context: Context,plan: DhikrPlan,d: Dhikr)=fits(context,plan,d,148f,148f,plan.tap==org.najwa.core.DhikrTap.COUNT)
    fun fitsLock(context: Context,plan: DhikrPlan,d: Dhikr,w: Float=157f,h: Float=72f)=DhikrType(context,plan.font,d.text).fits(w,h,11f)

    /** Whether a lock design can hold it whole: words to say, and short enough to be read at a glance. */
    fun canLock(context: Context,d: Dhikr)=d.guide==null && d.text.codePointCount(0,d.text.length)<=200 && fitsLock(context,DhikrPlan(),d)

    private fun homeFit(type: DhikrType,plan: DhikrPlan,shape: DhikrShape,w: Float,h: Float): DhikrType.Fit {
        val most=(shape.most*plan.scale).toFloat()
        val f=type.fit(w,h,shape.least,most) ?: return type.forced(w,h,shape.least,most)
        // A little air around the words, more or less of it with the size chosen, and never under what can be read.
        return if(f.size>=most-.1f) f else type.laid(max(min(f.size,(f.size*.96f*plan.scale).toFloat()),shape.least),w)
    }

    // ── The widget

    class Look(val context: Context,val plan: DhikrPlan,val prefs: Preferences,val day: Boolean) {
        /** Digits, and which side a line begins at, as in the app. */
        val rtl=context.prayerLayoutDirection==android.view.View.LAYOUT_DIRECTION_RTL
        val opacity get()=if(plan.paper==DhikrPaper.GLASS) prefs.widgetOpacity.coerceIn(0,100)/100f else 1f
        val ink=DhikrInk.of(plan,prefs,day)
    }
    /** The person's own words, when they asked Najwa to hide details. */
    fun secret(p: Preferences,d: Dhikr)=p.hideDetails && d.text in p.dhikr.own

    /** The whole widget as one picture. [next]: the button that brings another, and the heart where there is room for it. */
    fun widget(look: Look,d: Dhikr,w: Float,h: Float,said: DhikrSaid?,next: Boolean=true,corner: Float=24f,density: Float): Bitmap {
        val scale=min(density,sqrt(MOST_PIXELS/(w*h)))
        val b=Bitmap.createBitmap(max((w*scale).roundToInt(),1),max((h*scale).roundToInt(),1),Bitmap.Config.ARGB_8888)
        val c=Canvas(b);c.scale(b.width/w,b.height/h)
        paper(c,look,w,h,corner)
        face(c,look,d,w,h,said,next)
        return b
    }

    fun face(c: Canvas,look: Look,d: Dhikr,w: Float,h: Float,said: DhikrSaid?,next: Boolean) {
        val plan=look.plan;val ink=look.ink;val shape=DhikrShape.of(w,h)
        val source=if(plan.showSource) d.source else ""
        val foot=next || source.isNotEmpty() || d.count>1 || (plan.showMark && shape!=DhikrShape.LARGE) || said!=null
        val (rw,rh)=room(plan,shape,w,h,foot,said!=null);val head=shape.head(plan.showMark,said!=null)
        // Words over see-through glass stay readable on any wallpaper.
        val shadow=if(look.opacity>.8f) 0 else if(ink.light) Color.WHITE.alpha(.7f) else Color.BLACK.alpha(.6f)
        if(shape==DhikrShape.LARGE && said!=null)ring(c,look,said,w/2,EDGE+shape.ring/2,shape.ring)
        else if(head>0)crest(c,ink,w/2,EDGE+14,w-2*EDGE)
        val type=DhikrType(look.context,plan.font,d.text)
        type.draw(c,homeFit(type,plan,shape,rw,max(rh,10f)),EDGE,EDGE+head,rw,max(rh,10f),plan.align==LockAlign.CENTER,ink.text,shadow)
        if(!foot)return
        val y=h-EDGE-shape.foot/2;val rtl=if(plan.align==LockAlign.CENTER) look.rtl else DhikrType.isRtl(d.text)
        // Distances are from the side a line begins at.
        fun at(x: Float)=if(rtl) w-x else x
        var from=EDGE
        if(shape!=DhikrShape.LARGE && said!=null) {ring(c,look,said,at(EDGE+shape.ring/2),y,shape.ring);from=EDGE+shape.ring+8}
        else if(shape!=DhikrShape.LARGE && plan.showMark) {mark(c,at(EDGE+6),y,14.5f,ink.mark);from=EDGE+12+8}
        if(next && shape!=DhikrShape.SMALL) {val x=heartAt(plan,shape,said!=null);heart(c,look,at(x),y,plan.loves(d));from=x+12+8}
        val end=if(next) EDGE+24+8 else EDGE
        if(next)chevron(c,look,at(w-EDGE-12),y,rtl)
        if(plan.align==LockAlign.CENTER) {
            // The two corners weigh the same, so that the source stands in the middle.
            val side=max(from,end);caption(c,look,d,source,side,w-side,y,0,shape)
        } else caption(c,look,d,source,if(rtl) end else from,if(rtl) w-from else w-end,y,if(rtl) 1 else -1,shape)
    }
    /** Where the heart stands from the beginning of the line: the touch areas of the widget are laid over the same places. */
    fun heartAt(plan: DhikrPlan,shape: DhikrShape,counts: Boolean)=when {shape==DhikrShape.LARGE->EDGE+12;counts->EDGE+shape.ring+18+12;plan.showMark->EDGE+24+12;else->EDGE+12}

    /** The count and the source side by side, else one over the other, else the source's first book; never a word cut short. */
    private fun caption(c: Canvas,look: Look,d: Dhikr,source: String,left: Float,right: Float,y: Float,side: Int,shape: DhikrShape) {
        val ink=look.ink;val room=right-left;if(room<20)return
        val size=if(shape==DhikrShape.LARGE) 12f else 10.5f;val many=d.count>1
        val shown=Counts.digits(look.context,source);val parts=shown.split(" · ")
        val times=if(many) look.context.say(R.string.adhkar_times,Counts.format(look.context,d.count.toLong())) else ""
        fun wide(s: String,at: Float,bold: Boolean)=if(s.isEmpty()) 0f else words(look.context,at,bold).measureText(s)
        val pill=if(many) wide(times,size,true)+14 else 0f
        fun put(s: String,x: Float,y: Float,at: Float,bold: Boolean,color: Int) {val p=words(look.context,at,bold);p.color=color;c.drawText(s,x,y-(p.ascent()+p.descent())/2,p)}
        fun start(wide: Float)=when(side) {0->left+(room-wide)/2;1->right-wide;else->left}
        fun row(s: String): Boolean {
            val text=wide(s,size,false);val whole=pill+(if(pill>0 && text>0) 6 else 0)+text
            if(whole>room || whole==0f)return whole==0f
            var x=start(whole)
            // The count comes first in the line in either direction.
            val pillFirst=(side==0)!=DhikrType.isRtl(s.ifEmpty {times})
            fun pill() {if(pill>0) {c.drawRoundRect(x,y-size*.78f,x+pill,y+size*.78f,size,size,fill(ink.mark.alpha(if(ink.light) .12f else .18f)));put(times,x+7,y,size,true,ink.text);x+=pill+6}}
            fun text() {if(text>0) {put(s,x,y,size,false,ink.soft);x+=text+6}}
            if(pillFirst) {pill();text()} else {text();pill()}
            return true
        }
        fun two(a: String,b: String,first: Boolean): Boolean {
            if(max(wide(a,9.5f,first),wide(b,9.5f,false))>room)return false
            put(a,start(wide(a,9.5f,first)),y-6.6f,9.5f,first,if(first) ink.text else ink.soft);put(b,start(wide(b,9.5f,false)),y+6.6f,9.5f,false,ink.soft)
            return true
        }
        if(row(shown))return
        if(parts.size>1) {if(!many && two(parts[0],parts[1],false))return;if(row(parts[0]))return}
        if(many && shown.isNotEmpty() && two(times,parts[0],true))return
        if(many) {row("");return}
        if(wide(parts[0],9f,false)<=room)put(parts[0],start(wide(parts[0],9f,false)),y,9f,false,ink.soft)
    }

    // ── The Lock Screen: white words, as large as the place allows

    fun lock(c: Canvas,context: Context,plan: DhikrPlan,d: Dhikr,x: Float,y: Float,w: Float,h: Float,said: DhikrSaid?,color: Int=Color.WHITE) {
        val type=DhikrType(context,plan.font,d.text);val foot=12f;val most=(24*plan.scale).toFloat()
        val caption=caption(context,plan,d)
        val full=type.fit(w,h,11f,most);val less=if(caption.isEmpty() && !plan.showMark && said==null) null else type.fit(w,h-foot,11f,most)
        // The small line stays when the words keep nearly all their size, or are large anyway.
        val footed=less!=null && (said!=null || less.size>=15 || less.size>=(full?.size ?: 0f)*.93f)
        val high=if(footed) h-foot else h
        val f=((if(footed) less else full) ?: type.forced(w,high,11f,most)).let {if(plan.scale<1) type.laid(max((it.size*plan.scale).toFloat(),11f),w) else it}
        type.draw(c,f,x,y,w,high,plan.align==LockAlign.CENTER,color)
        if(!footed)return
        val at=y+h-foot/2
        val rtl=DhikrType.isRtl(d.text)
        if(said!=null) {
            val text=context.say(R.string.day_of_five,Counts.format(context,said.count.toLong()),Counts.format(context,said.target.toLong()))
            val p=words(context,10.5f,true);p.color=color;val wide=p.measureText(text);val whole=wide+6+60
            val left=if(plan.align==LockAlign.CENTER) x+(w-whole)/2 else if(rtl) x+w-whole else x
            c.drawText(text,if(rtl) left+66 else left,at-(p.ascent()+p.descent())/2,p)
            val bar=if(rtl) left else left+wide+6
            c.drawRoundRect(bar,at-1.5f,bar+60,at+1.5f,1.5f,1.5f,fill(color.alpha(.28f)))
            val done=60*said.share;val from=if(rtl) bar+60-done else bar
            c.drawRoundRect(from,at-1.5f,from+done,at+1.5f,1.5f,1.5f,fill(color))
            return
        }
        val p=words(context,9.5f,false);p.color=color.alpha(.72f)
        val room=w-(if(plan.showMark) 12 else 0);while(p.measureText(caption)>room && p.textSize>6)p.textSize-=.25f
        val wide=p.measureText(caption);val whole=wide+(if(plan.showMark) 8+(if(wide>0) 4 else 0) else 0)
        val left=if(plan.align==LockAlign.CENTER) x+(w-whole)/2 else if(rtl) x+w-whole else x
        if(plan.showMark)mark(c,if(rtl) left+whole-4 else left+4,at,9.5f,color.alpha(.72f))
        if(wide>0)c.drawText(caption,if(rtl) left else left+whole-wide,at-(p.ascent()+p.descent())/2,p)
    }

    /** Where it is from and how often it is said; each part keeps its own direction. */
    fun caption(context: Context,plan: DhikrPlan,d: Dhikr)=
        listOf(if(plan.showSource) Counts.digits(context,d.source) else "",if(d.count>1) context.say(R.string.adhkar_times,Counts.format(context,d.count.toLong())) else "")
            .filter {it.isNotEmpty()}.joinToString(" · ") {"\u2068$it\u2069"}
    fun spoken(context: Context,d: Dhikr,plan: DhikrPlan)=listOf(d.text,caption(context,plan,d)).filter {it.isNotEmpty()}.joinToString("، ")

    // ── A picture to send: whole, in Najwa's papers, with where it is from

    fun pictureFits(context: Context,plan: DhikrPlan,d: Dhikr,f: DhikrFrame)=DhikrType(context,plan.font,d.text).fits(f.room.first,f.room.second,14f)
    /**
     * The same picture whoever sends it, whatever the size of letters or the hour on their phone: a page of the chosen paper with
     * Najwa's mark at its head, the words in its middle, where they are from in a seal, and the app's name on the band beneath.
     */
    fun picture(context: Context,p: Preferences,d: Dhikr,frame: DhikrFrame,scale: Float=3f): Bitmap {
        val look=Look(context,p.dhikr,p.copy(widgetOpacity=100),true);val ink=look.ink;val w=frame.width;val h=frame.height;val page=frame.page;val tall=frame==DhikrFrame.TALL
        val b=Bitmap.createBitmap((w*scale).roundToInt(),(h*scale).roundToInt(),Bitmap.Config.ARGB_8888);val c=Canvas(b);c.scale(scale,scale)
        paper(c,look,w,page,0f)
        // The paper of the mushaf has a frame of its own.
        if(p.dhikr.paper!=DhikrPaper.PAPER) {frame(c,13f,1f,ink.mark.alpha(.42f),w,page,34f);frame(c,17f,.6f,ink.mark.alpha(.2f),w,page,34f)}
        val head=if(tall) 58f else 41f
        petals(c,w/2,head,21f,fill(ink.mark.alpha(.14f)));petals(c,w/2,head,21f,line(ink.mark.alpha(.45f),.9f));mark(c,w/2,head,21f,ink.mark)
        rule(c,w/2-32,w/2-32-62,head,ink.mark);rule(c,w/2+32,w/2+32+62,head,ink.mark)
        val type=DhikrType(context,p.dhikr.font,d.text);val (rw,rh)=frame.room
        type.draw(c,type.forced(rw,rh,14f,frame.most),36f,frame.top,rw,rh,true,ink.text)
        seals(c,context,d,ink,w,frame.bottom+(if(tall) 40f else 30f),rw)
        band(c,context,(p.dhikr.accent ?: p.accent),look.rtl,page,w,h)
        return b
    }
    /** A round of eight soft petals, as the tools have on the home page. */
    private fun petals(c: Canvas,x: Float,y: Float,r: Float,paint: Paint) {
        val path=Path();for(i in 0..144) {val a=2*PI*i/144;val q=r*(.945f+.055f*cos(8*a).toFloat());val px=x+q*sin(a).toFloat();val py=y-q*cos(a).toFloat();if(i==0)path.moveTo(px,py) else path.lineTo(px,py)}
        path.close();c.drawPath(path,paint)
    }
    /** A line that fades as it leaves the middle, and a small diamond where it begins. */
    private fun rule(c: Canvas,from: Float,to: Float,y: Float,color: Int) {
        c.drawLine(from,y,to,y,line(color,.9f).apply {shader=LinearGradient(from,y,to,y,color.alpha(.6f),color.alpha(0f),Shader.TileMode.CLAMP)})
        c.save();c.rotate(45f,from,y);c.drawRect(from-2.2f,y-2.2f,from+2.2f,y+2.2f,fill(color.alpha(.75f)));c.restore()
    }
    /** Where it is from, and how often it is said, each in its seal. */
    private fun seals(c: Canvas,context: Context,d: Dhikr,ink: DhikrInk,w: Float,y: Float,room: Float) {
        val said=listOfNotNull(Counts.digits(context,d.source).takeIf {it.isNotEmpty()},if(d.count>1) context.say(R.string.adhkar_times,Counts.format(context,d.count.toLong())) else null);if(said.isEmpty())return
        val paint=words(context,12.5f,true);paint.color=ink.text
        fun whole()=said.sumOf {(paint.measureText(it)+26).toDouble()}.toFloat()+8*(said.size-1)
        while(whole()>room && paint.textSize>7)paint.textSize-=.25f
        var x=(w-whole())/2
        for(s in if(context.prayerLayoutDirection==android.view.View.LAYOUT_DIRECTION_RTL) said.reversed() else said) {
            val wide=paint.measureText(s)+26
            c.drawRoundRect(x,y-13.5f,x+wide,y+13.5f,13.5f,13.5f,fill(ink.mark.alpha(if(ink.light) .13f else .2f)));c.drawRoundRect(x,y-13.5f,x+wide,y+13.5f,13.5f,13.5f,line(ink.mark.alpha(.4f),.8f))
            c.drawText(s,x+13,y-(paint.ascent()+paint.descent())/2,paint);x+=wide+8
        }
    }
    /** Najwa's name as on its own icon, and what it is in a line. */
    private fun band(c: Canvas,context: Context,a: Accent,rtl: Boolean,y: Float,w: Float,h: Float) {
        val s=a.shades;c.save();c.clipRect(0f,y,w,h);c.translate(0f,y);val tall=h-y;night(c,a,w,tall)
        val far=if(rtl) w*.1f else w*.9f;listOf(46f,74f,104f).forEach {c.drawCircle(far,tall*.5f,it,line(s.dark.toArgb().alpha(.16f),.8f))}
        c.drawRect(0f,0f,w,1.2f,fill(GOLD.alpha(.8f)))
        val size=36f;val x=if(rtl) w-22-size else 22f;val top=(tall-size)/2
        c.drawRoundRect(x,top,x+size,top+size,11f,11f,fill(Color.WHITE.alpha(.12f)));c.drawRoundRect(x,top,x+size,top+size,11f,11f,line(Color.WHITE.alpha(.28f),.8f));mark(c,x+size/2,tall/2,21f,s.dark.toArgb())
        val name=words(context,17f,true);name.color=0xFFF6F4EC.toInt();val line=words(context,10.5f,false);line.color=0xFFF6F4EC.toInt().alpha(.84f)
        listOf(name,line).forEach {it.textAlign=if(rtl) Paint.Align.RIGHT else Paint.Align.LEFT};val at=if(rtl) x-11 else x+size+11
        val says=context.say(R.string.brand_line);while(line.measureText(says)>w-size-22-11-22 && line.textSize>7)line.textSize-=.25f
        c.drawText(context.say(R.string.system_brand),at,tall/2-2.5f,name);c.drawText(says,at,tall/2+14f,line);c.restore()
    }

    // ── Papers

    fun paper(c: Canvas,look: Look,w: Float,h: Float,corner: Float) {
        val accent=look.plan.accent ?: look.prefs.accent
        c.save()
        if(corner>0)c.clipPath(Path().apply {addRoundRect(0f,0f,w,h,corner,corner,Path.Direction.CW)})
        when(look.plan.paper) {
            DhikrPaper.GLASS -> glass(c,look,accent,w,h,corner)
            DhikrPaper.DEEP -> {night(c,accent,w,h);orbits(c,accent.shades.dark.toArgb(),w,h,look.rtl);lip(c,accent.shades.dark.toArgb(),false,w,h,corner)}
            DhikrPaper.PAPER -> {
                val s=accent.shades
                gradient(c,w,h,intArrayOf(0xFFFBFAF4.toInt(),0xFFF7F6EF.toInt(),0xFFF8EBD3.toInt()),null,0f,0f,w,h)
                rose(c,s.light.toArgb().alpha(.13f),w,h,look.rtl)
                frame(c,6f,.8f,0xFFC8923A.toInt().alpha(.55f),w,h,corner);frame(c,8.5f,.5f,s.light.toArgb().alpha(.28f),w,h,corner)
            }
            DhikrPaper.DAWN -> {
                val s=(if(accent==Accent.GOLD) Accent.JADE else accent).shades
                if(look.day) {
                    gradient(c,w,h,intArrayOf(s.dark.toArgb(),s.dayStart.toArgb(),0xFFF8EBD3.toInt(),GOLD),floatArrayOf(0f,.42f,.72f,1f),0f,0f,0f,h)
                    sun(c,Color.WHITE.alpha(.75f),0xFF8A5A14.toInt().alpha(.2f),w,h);lip(c,GOLD,true,w,h,corner)
                } else {
                    gradient(c,w,h,intArrayOf(s.nightEnd.toArgb(),s.nightMid.toArgb(),s.nightStart.toArgb()),null,0f,0f,0f,h)
                    sun(c,GOLD.alpha(.27f),GOLD.alpha(.22f),w,h);lip(c,GOLD,false,w,h,corner)
                }
            }
        }
        c.restore()
    }
    private const val GOLD=0xFFF0C787.toInt()
    private fun fill(color: Int)=Paint(Paint.ANTI_ALIAS_FLAG).apply {this.color=color}
    private fun line(color: Int,width: Float)=Paint(Paint.ANTI_ALIAS_FLAG).apply {this.color=color;style=Paint.Style.STROKE;strokeWidth=width}
    private fun words(context: Context,size: Float,bold: Boolean)=TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
        typeface=DhikrFonts.face(context,org.najwa.core.LockFont.ROUNDED,bold);textSize=size;textLocale=java.util.Locale("ar")
    }
    private fun gradient(c: Canvas,w: Float,h: Float,colors: IntArray,stops: FloatArray?,x0: Float,y0: Float,x1: Float,y1: Float,alpha: Float=1f)=
        c.drawRect(0f,0f,w,h,Paint().apply {shader=LinearGradient(x0,y0,x1,y1,colors,stops,Shader.TileMode.CLAMP);this.alpha=(255*alpha).roundToInt()})
    private fun night(c: Canvas,a: Accent,w: Float,h: Float,alpha: Float=1f)=a.shades.let {gradient(c,w,h,intArrayOf(it.nightStart.toArgb(),it.nightMid.toArgb(),it.nightEnd.toArgb()),null,0f,0f,w,h,alpha)}

    /** Android lets the wallpaper itself be seen through the glass: how much is chosen with the other widgets. */
    private fun glass(c: Canvas,look: Look,accent: Accent,w: Float,h: Float,corner: Float) {
        val light=look.ink.light;val strength=look.opacity
        if(light)gradient(c,w,h,intArrayOf(0xFFFBFAF4.toInt(),if(accent==Accent.JADE) 0xFFE5ECDF.toInt() else accent.shades.dayStart.toArgb()),null,0f,0f,w,h,strength) else night(c,accent,w,h,strength)
        val x=if(look.rtl) w*.12f else w*.88f;val r=max(w*.5f,h*.8f);val band=if(light) look.ink.mark else Color.WHITE
        listOf(r+w*.22f to .035f,r+w*.11f to .045f,r to .06f).forEach {(q,a)->c.drawCircle(x,-q*.12f,q,fill(band.alpha(a*(.4f+.6f*strength))))}
        listOf(r+w*.11f to .1f,r to .22f).forEach {(q,a)->c.drawCircle(x,-q*.12f,q,line(look.ink.mark.alpha(a*(.4f+.6f*strength)),.8f))}
        gradient(c,w,h,intArrayOf(Color.WHITE.alpha(if(light) .55f else .14f),Color.WHITE.alpha(if(light) .12f else .03f),Color.TRANSPARENT),floatArrayOf(0f,.28f,.55f),0f,0f,w,h,.5f*strength)
        lip(c,look.ink.mark,light,w,h,corner,.25f+.75f*strength)
    }
    private fun frame(c: Canvas,inset: Float,width: Float,color: Int,w: Float,h: Float,corner: Float) {val r=max(corner-inset,0f);c.drawRoundRect(inset,inset,w-inset,h-inset,r,r,line(color,width))}
    private fun lip(c: Canvas,color: Int,light: Boolean,w: Float,h: Float,corner: Float,strength: Float=1f) {
        if(corner<=0)return
        val p=line(Color.WHITE,1.2f).apply {shader=LinearGradient(0f,0f,w,h,intArrayOf(Color.WHITE.alpha((if(light) .9f else .34f)*strength),color.alpha(.28f*strength),Color.WHITE.alpha((if(light) .35f else .08f)*strength),color.alpha(.34f*strength)),null,Shader.TileMode.CLAMP)}
        c.drawRoundRect(.6f,.6f,w-.6f,h-.6f,corner-.6f,corner-.6f,p)
    }
    private fun glow(c: Canvas,x: Float,y: Float,r: Float,color: Int) {if(r>0)c.drawCircle(x,y,r,Paint(Paint.ANTI_ALIAS_FLAG).apply {shader=RadialGradient(x,y,r,color,color.alpha(0f),Shader.TileMode.CLAMP)})}

    /** Wide orbits from the upper corner, each with a small light on its way. */
    private fun orbits(c: Canvas,color: Int,w: Float,h: Float,rtl: Boolean) {
        val m=min(w,h);val cx=if(rtl) -m*.05f else w+m*.05f;val cy=-m*.08f
        glow(c,cx,cy,m,color.alpha(.22f))
        floatArrayOf(.42f,.72f,1.06f,1.46f,1.92f).forEachIndexed {i,k->
            val r=m*k
            c.drawCircle(cx,cy,r,fill(Color.WHITE.alpha(.016f)));c.drawCircle(cx,cy,r,line(color.alpha(.22f-i*.034f),.8f))
            // Only in the margin: beside a letter it would be read as one of its dots.
            val low=i%2==1;val y=if(low) h-8 else 8f;val reach=r*r-(y-cy)*(y-cy)
            if(reach>0) {
                val x=cx+(if(rtl) 1 else -1)*sqrt(reach);val d=if(low) 1.8f else 1.5f;val tone=if(i==2) GOLD else color
                if(x>22 && x<w-22) {glow(c,x,y,d*3,tone.alpha(.35f));c.drawCircle(x,y,d,fill(tone.alpha(.85f)))}
            }
        }
    }
    /** Circles turned about one point, as in the ornament of a mushaf's page, entering from a corner. */
    private fun rose(c: Canvas,color: Int,w: Float,h: Float,rtl: Boolean) {
        val m=min(w,h);val cx=if(rtl) 0f else w;val p=line(color,.6f)
        listOf(.27f to .27f,.40f to .20f).forEach {(reach,r)->repeat(24) {i->val a=i*PI.toFloat()/12;c.drawCircle(cx+cos(a)*m*reach,sin(a)*m*reach,m*r,p)}}
        floatArrayOf(.62f,.66f).forEach {c.drawCircle(cx,0f,m*it,p)}
    }
    /** A light under the lower edge, and the orbits it opens above it. */
    private fun sun(c: Canvas,core: Int,ring: Int,w: Float,h: Float) {
        val m=max(w*.62f,h*.7f);val cx=w/2;val cy=h*1.12f
        glow(c,cx,cy,m,core)
        floatArrayOf(.42f,.66f,.94f,1.26f).forEachIndexed {i,k->c.drawCircle(cx,cy,m*k,line(ring.alpha(1-i*.24f),.8f))}
    }

    // ── Signs

    /** Najwa's mark, never mirrored, in a square of [size] about a point. */
    fun mark(c: Canvas,x: Float,y: Float,size: Float,color: Int) {
        val s=size/48
        fun px(v: Float)=x+(v-28)*s
        fun py(v: Float)=y+(v-25)*s
        c.drawPath(Path().apply {
            moveTo(px(32f),py(4f));cubicTo(px(40f),py(4f),px(45f),py(11f),px(43f),py(19f));cubicTo(px(39f),py(34f),px(28f),py(43f),px(13f),py(46f))
            cubicTo(px(12f),py(46f),px(12f),py(45f),px(13f),py(44f));cubicTo(px(19f),py(34f),px(22f),py(24f),px(20f),py(18f));cubicTo(px(18f),py(10f),px(24f),py(4f),px(32f),py(4f));close()
        },fill(color))
    }
    /** The mark at the top of its orbit. */
    private fun crest(c: Canvas,ink: DhikrInk,x: Float,y: Float,w: Float) {
        val r=w*1.1f;val gap=24/r;val cy=y+r
        val p=line(ink.mark,.9f).apply {shader=LinearGradient(x-w/2,0f,x+w/2,0f,intArrayOf(ink.mark.alpha(0f),ink.mark.alpha(.7f),ink.mark.alpha(0f)),floatArrayOf(.12f,.5f,.88f),Shader.TileMode.CLAMP)}
        fun degrees(a: Float)=Math.toDegrees(a.toDouble()).toFloat()
        listOf(-.36f to -gap,gap to .36f).forEach {(a,b)->
            c.drawArc(x-r,cy-r,x+r,cy+r,-90+degrees(a),degrees(b-a),false,p)
            val inner=if(a<-gap) b else a;c.drawCircle(x+r*sin(inner),cy-r*cos(inner),1.6f,fill(ink.mark))
        }
        mark(c,x,y,22f,ink.mark)
    }
    /** The count inside its ring, from the top and clockwise in every language. */
    fun ring(c: Canvas,look: Look,said: DhikrSaid,x: Float,y: Float,size: Float) {
        val ink=look.ink;val w=max(size*.09f,2.2f);val r=size/2
        c.drawCircle(x,y,r,fill(ink.mark.alpha(if(ink.light) .07f else .1f)));c.drawCircle(x,y,r-w/2,line(ink.mark.alpha(.24f),w))
        if(said.share>0)c.drawArc(x-r+w/2,y-r+w/2,x+r-w/2,y+r-w/2,-90f,360*said.share,false,line(ink.mark,w).apply {strokeCap=Paint.Cap.ROUND})
        val s=size*.17f;val p=line(ink.mark,size*.07f).apply {strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND}
        when {
            // «٠» alone would look like a stray dot; before the first, the ring says what a touch does.
            said.count==0 -> {c.drawLine(x-s,y,x+s,y,p);c.drawLine(x,y-s,x,y+s,p)}
            said.full -> c.drawPath(Path().apply {moveTo(x-s,y+s*.1f);lineTo(x-s*.25f,y+s*.8f);lineTo(x+s*1.05f,y-s*.75f)},p)
            else -> {
                val text=Counts.format(look.context,said.count.toLong());val t=words(look.context,size*(if(text.length>2) .36f else .44f),true)
                t.color=ink.text;t.textAlign=Paint.Align.CENTER;c.drawText(text,x,y-(t.ascent()+t.descent())/2,t)
            }
        }
    }
    private fun disc(c: Canvas,look: Look,x: Float,y: Float)=c.drawCircle(x,y,12f,fill(look.ink.mark.alpha(if(look.ink.light) .1f else .16f)))
    private fun heart(c: Canvas,look: Look,x: Float,y: Float,on: Boolean) {
        disc(c,look,x,y)
        val p=Path().apply {
            moveTo(x,y+5f);cubicTo(x-2.2f,y+3.2f,x-6f,y+.6f,x-6f,y-2f);cubicTo(x-6f,y-4f,x-4.5f,y-5.2f,x-3f,y-5.2f);cubicTo(x-1.7f,y-5.2f,x-.6f,y-4.5f,x,y-3.4f)
            cubicTo(x+.6f,y-4.5f,x+1.7f,y-5.2f,x+3f,y-5.2f);cubicTo(x+4.5f,y-5.2f,x+6f,y-4f,x+6f,y-2f);cubicTo(x+6f,y+.6f,x+2.2f,y+3.2f,x,y+5f);close()
        }
        c.drawPath(p,if(on) fill(look.ink.mark) else line(look.ink.mark,1.4f).apply {strokeJoin=Paint.Join.ROUND})
    }
    private fun chevron(c: Canvas,look: Look,x: Float,y: Float,rtl: Boolean) {
        disc(c,look,x,y);val s=if(rtl) -1 else 1
        c.drawPath(Path().apply {moveTo(x-1.6f*s,y-3.8f);lineTo(x+2f*s,y);lineTo(x-1.6f*s,y+3.8f)},line(look.ink.mark,1.8f).apply {strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND})
    }
}
