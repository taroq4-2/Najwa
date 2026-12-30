package org.najwa.app.platform

import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import org.najwa.app.R
import org.najwa.app.platform.LockPen.Role
import org.najwa.core.*
import java.time.Instant
import kotlin.math.IEEErem
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** One thing in a tier of the round place. */
private sealed interface Bit {
    data object Leaf: Bit
    data class Words(val text: String): Bit
    data class Sign(val name: String): Bit
    data class Running(val value: LockValue): Bit
}
private fun letters(s: String)=s.count {Character.getType(it).let {t->t!=Character.NON_SPACING_MARK.toInt() && t!=Character.ENCLOSING_MARK.toInt() && t!=Character.FORMAT.toInt()}}
/** A place's name of two long words stands on two lines. */
private val Bit?.wide get()=this is Bit.Words && ' ' in text && letters(text)>9
/** A place's name without what follows its comma. */
private fun place(s: String)=s.split(',','،','(').first().trim().ifEmpty {s}

/** What a bare number counts, in a word that stands beside it. */
internal fun LockData.short(s: LockSlot): String = when(s) {
    LockSlot.PRAYED->say(R.string.lock_round_short_prayed_23);LockSlot.RAWATIB->say(R.string.lock_round_short_rawatib_23);LockSlot.HASANAT->say(R.string.lock_round_short_hasanat_23)
    LockSlot.PAGES->say(R.string.lock_round_short_pages_23);LockSlot.ADHKAR->say(R.string.lock_round_short_adhkar_23);LockSlot.TASBEEH->say(R.string.lock_round_short_tasbeeh_23)
    LockSlot.STREAK->say(R.string.lock_round_short_streak_23);else->""
}

/** The value of the design sorted into its parts, for each look to set out in its own way. */
private class RoundWords(design: LockDesign,data: LockData) {
    /** The large middle: a time without its «م», the day of a date. */
    var big: Bit?=null
    var small: Bit?=null;var before: Bit?=null;var after: Bit?=null
    /** The value in one line, and what it is. */
    var whole: Bit?=null;var label: Bit?=null
    /** A dhikr or the person's own words: they take the whole middle. */
    var long: LockPen.Item?=null
    var symbol: String?=null;var glyph: Bit?=null
    var share: Float?=null;var parts=1
    init {
        var first=design.roundSlot(0);var second=design.roundSlot(1)
        // The small word alone is not left small.
        if(data.value(first).isEmpty) {first=second;second=LockSlot.NONE}
        if(first==second)second=LockSlot.NONE
        val v=data.value(first);val now=data.value(second)
        listOf(first,second).firstOrNull {data.value(it).share!=null}?.let {s->
            share=data.value(s).share.takeIf {!s.waits || data.hasRange};parts=if(s==LockSlot.PRAYED && !data.veils(s)) 5 else 1
        }
        if(!v.isEmpty)sort(first,second,v,now,design,data)
    }
    private fun bit(v: LockValue,s: LockSlot): Bit? = if(v.until!=null) Bit.Running(v) else if(v.text.isEmpty() || v.long) null else Bit.Words(if(s==LockSlot.CITY) place(v.text) else v.text)
    private fun sort(first: LockSlot,second: LockSlot,v: LockValue,now: LockValue,design: LockDesign,data: LockData) {
        if(v.long) {long=LockPen.Item(0,first,v);return}
        // A time that is not the next prayer's never stands under its name.
        val own=first in setOf(LockSlot.AFTER,LockSlot.SUNRISE,LockSlot.LAST_THIRD,LockSlot.SILENCE) && second in setOf(LockSlot.NONE,LockSlot.PRAYER) || first==LockSlot.IQAMA && second==LockSlot.NONE
        small=if(own) Bit.Words(v.label) else if(now.text==v.text) null else bit(now,second)
        whole=bit(v,first);big=whole
        // A prayer is told by its sun or moon, unless its name is hidden.
        symbol=if(!first.waits) v.glyph else if(design.mark || data.prefs.hideDetails) null else data.countdown?.let {LockSigns.sky(it.prayer)}
        if(first.personal)glyph=Bit.Sign(v.glyph)
        // Under a sign a short word is enough, not a long one in tiny letters.
        val what=if(first.personal && !data.prefs.hideDetails && letters(v.label)>12) data.short(first).ifEmpty {v.label} else v.label
        label=(if(first==LockSlot.IQAMA) null else small) ?: what.takeIf {it.isNotEmpty()}?.let(Bit::Words)
        if(v.until!=null || first==LockSlot.CITY || first==LockSlot.PRAYER || data.veils(first))return
        // «٣:١٢ م» is a time and a small letter; «١٥ رجب» a day and its month; a weekday stands over its date.
        val parts=v.text.split(Regex("\\s+")).map {it.trim(',','،','.')}.filter {it.isNotEmpty()}.toMutableList()
        val i=parts.indexOfFirst {it.first().isDigit()};if(parts.size<2 || i<0)return
        val number=parts.removeAt(i);big=Bit.Words(number)
        if(first==LockSlot.WEEKDAY) {val at=max(parts.indexOf(data.weekdayName),0);val day=parts.removeAt(at);before=Bit.Words(day);whole=Bit.Words("$day $number")}
        if(parts.isNotEmpty())after=Bit.Words(parts.joinToString(" "))
        if(first==LockSlot.HIJRI || first==LockSlot.WEEKDAY)label=small ?: after
        // Beside a word there is no doubt between morning and evening; an iqama is told from its adhan.
        else if(small!=null)after=if(first==LockSlot.IQAMA && !own) Bit.Words(v.label) else null
    }
}

/** The round place of a design, in its eight looks. It is drawn for 76 dp and fills whatever square it is given. */
class LockRoundArt(private val p: LockPen) {
    private val d=p.design;private val side=min(p.w,p.h);private val u=side/76;private val m=side/2;private val w=RoundWords(d,p.data)
    private val k=1+(d.scale.toFloat().coerceIn(.8f,1.3f)-1)*.8f
    private var cut=false
    private fun ink(a: Float=1f,accent: Boolean=false)=if(cut) p.ink.color.alpha(1f) else p.color(a,0,accent)

    fun draw() {
        when(d.round) {
            LockRound.RING->{gauge(side);tiers(31.5f*u)}
            LockRound.DIAL->{gauge(side,open=true);tiers(31.5f*u,foot=true)}
            LockRound.MARK->mark()
            LockRound.STACK->{p.c.drawCircle(m,m,m,p.fill(ink(.16f)));stack()}
            LockRound.SOLID->solid()
            LockRound.ORBIT->orbit()
            LockRound.MOON->moon()
            LockRound.NIGHT->night()
        }
    }

    // ── The line round the edge: the wait or the day's share, whole or open at its foot

    private fun gauge(side: Float,open: Boolean=false,width: Float?=null) {
        val band=width ?: side*(if(open) .05f else .068f);val thick=side*5.5f/58;val inset=if(open) thick/2 else band/2;val r=side/2-inset
        val box=RectF(m-r,m-r,m+r,m+r);val sweep=if(open) 270f else 360f;val start=if(open) 135f else -90f;val share=w.share
        fun arc(a: Float,b: Float,wide: Float,color: Int)=p.c.drawArc(box,start+a*sweep,max((b-a)*sweep,.01f),false,p.stroke(color,wide))
        if(share==null) {arc(0f,1f,side*.016f,ink(.45f));return}
        if(w.parts>1) {
            val done=Math.round(share*w.parts);val gap=(band*1.8f/(Math.PI.toFloat()*2*r))*360/sweep/2
            repeat(w.parts) {i->arc(i/w.parts.toFloat()+(if(open && i==0) 0f else gap),(i+1)/w.parts.toFloat()-(if(open && i==w.parts-1) 0f else gap),band,ink(if(i<done) 1f else .26f,i<done))};return
        }
        val v=share.coerceIn(0f,1f)
        if(open)arc(0f,1f,thick,ink(.12f))
        arc(0f,1f,band,ink(.26f));if(v>0)arc(0f,v,band,ink(if(open) .7f else 1f,true))
        if(open)arc(min(v,.999f),min(v,.999f)+.001f,thick,ink(1f,true))
    }

    // ── Words at their height in the circle. They stand by their baseline, so every face sits alike

    private fun tier(b: Bit?,want: Float,y: Float,room: Float,strong: Boolean=false,tight: Boolean=false,a: Float=1f) {
        if(b==null)return
        val two=strong && !tight && b.wide;val far=abs(y)+want*(if(two) .5f else .36f);val wide=2*sqrt(max(room*room-far*far,16f))
        val role=if(strong) Role.WORDS else Role.LABEL;val color=ink(a,strong)
        when(b) {
            Bit.Leaf->DhikrArt.mark(p.c,m,m+y,want,color)
            is Bit.Sign->p.sign(b.name,m,m+y,want*1.15f,color)
            is Bit.Running->{val s=p.sized(want,wide*.96f) {p.width(b.value,it)};p.line(b.value,s,m-p.width(b.value,s)/2,m+y+s*.34f,if(p.ink.live!=null && d.round==LockRound.SOLID) over() else color)}
            is Bit.Words->if(two) {
                val (x,z)=p.folded(b.text);val rows=listOf(x,z).filter {it.isNotEmpty()};val s=p.sized(want*.62f,wide) {q->rows.maxOf {p.width(it,q)}}
                rows.forEachIndexed {i,t->p.line(t,s,m-p.width(t,s)/2,m+y+s*.34f+(i-(rows.size-1)/2f)*s*1.25f,color)}
            } else if(!strong && ' ' in b.text.trim() && p.sized(want,wide) {p.width(b.text,it,role)}<want*.72f) {
                // A long name takes two lines rather than letters too small to read.
                val (x,z)=p.folded(b.text);val rows=listOf(x,z);val away=if(y<0) -1 else 1;val edge=abs(y)+want*.75f
                val s=p.sized(want*.82f,2*sqrt(max(room*room-edge*edge,16f))) {q->rows.maxOf {p.width(it,q,role)}}
                rows.forEachIndexed {i,t->p.line(t,s,m-p.width(t,s,role)/2,m+y+away*s*.2f+s*.33f+(i-.5f)*s*1.12f,color,role)}
            } else {val s=p.sized(want,wide) {p.width(b.text,it,role)};p.line(b.text,s,m-p.width(b.text,s,role)/2,m+y+s*.33f,color,role)}
        }
    }
    /** What is read on the full disc, where a running clock cannot be cut out of it. */
    private fun over()=if(androidx.core.graphics.ColorUtils.calculateLuminance(p.ink.color.alpha(1f) or 0xFF000000.toInt())>.5) 0xFF10201B.toInt() else 0xFFFFFFFF.toInt()
    private fun long(i: LockPen.Item,room: Float) {
        val n=letters(i.value.text);val size=(if(n>26) 11f else if(n>16) 12.5f else 15f)*u*min(d.scale.toFloat(),1.15f)
        val wide=room*1.56f;val tall=room*1.42f;p.passage(i,m-wide/2,m-tall/2,wide,tall,size,true,least=6.5f*u)
    }
    private fun leaf(tall: Float,y: Float=0f)=DhikrArt.mark(p.c,m,m+y,tall,ink(1f,true))

    /** Small over large over small. [foot]: the small word stands in the dial's opening. */
    private fun tiers(room: Float,foot: Boolean=false,soft: Float=.82f) {
        val j=min(k,1.06f);val out=max(k-1,0f)*12;val mark: Bit?=if(d.mark) Bit.Leaf else null;val broad=w.big.wide;val last=if(k>1.1f || broad) null else mark
        w.long?.let {long(it,room);return}
        if(w.big==null) {leaf(33*u);return}
        if(foot) {
            val low=w.small ?: w.after ?: w.before ?: w.glyph ?: mark
            val high=(if(w.small!=null) w.before ?: w.after else if(w.after!=null) w.before else null) ?: if(low==Bit.Leaf) null else last
            tier(high,(if(high==Bit.Leaf) 9.5f else 9f)*u,-17*u,room-2*u,a=soft);tier(w.big,19*u*k,u,room-3*u,true);tier(low,10.5f*u*j,29.3f*u,38.6f*u,a=soft)
            return
        }
        val over=w.small ?: w.before ?: w.glyph ?: mark
        val under=(if(w.small!=null) w.before ?: w.after else w.after) ?: if(over==Bit.Leaf) null else last
        val three=over!=null && under!=null;val lone=over==null && under==null
        tier(over,(if(over==Bit.Leaf) 11f else 10.5f)*u*j,((if(three || broad) -18f else -14f)-out)*u,room,a=soft)
        tier(w.big,(if(lone) 21 else 20)*u*k,(if(lone) 0f else if(three) .5f else if(over==null) -4f else 5f)*u,room,true)
        tier(under,(if(under==Bit.Leaf) 8f else 9.5f)*u*j,((if(three) 18.5f else 14f)+out)*u,room,a=soft)
    }

    // ── The looks

    /** Najwa's leaf among its orbits; the outermost one is the line of the wait. */
    private fun mark() {
        val x=if(p.rtl) -1 else 1;val quiet=if(w.long==null) 1f else .5f
        p.c.save();p.c.clipPath(Path().apply {addCircle(m,m,m-3.5f*u,Path.Direction.CW)})
        listOf(58f,45f,32f).forEach {r->p.c.drawCircle(m+17*u*x,m-25*u,r*u,p.fill(ink(.07f*quiet)));p.c.drawCircle(m+17*u*x,m-25*u,r*u,p.stroke(ink(.24f*quiet),.8f*u))}
        p.c.restore();gauge(side,width=2.6f*u)
        w.long?.let {long(it,32*u);return}
        if(w.whole!=null) {leaf(27*u,-8.5f*u);tier(w.whole,12.5f*u*d.scale.toFloat().coerceIn(.8f,1.15f),17.8f*u,32.5f*u,true,true)} else leaf(40*u)
    }
    /** A sign over the value over what it is. */
    private fun stack() {
        val room=34.5f*u;w.long?.let {long(it,room);return}
        if(w.big==null) {leaf(33*u);return}
        tier(w.symbol?.let {Bit.Sign(it)} ?: Bit.Leaf,(if(w.symbol==null) 16 else 14)*u,(if(w.label==null) -14 else -20)*u,room,a=.9f)
        tier(if(w.big.wide) w.whole else w.big,19.5f*u*k,(if(w.label==null) 8f else 1.5f)*u,room,true,true);tier(w.label,9*u*min(k,1.06f),20.5f*u,room,a=.8f)
    }
    /** The words are cut out of the disc, so what lies behind writes them; the wait is a fine groove round them. */
    private fun solid() {
        val line=d.bar && w.share!=null
        p.layer {
            p.c.drawCircle(m,m,m,p.fill(ink(.94f,true)))
            val n=p.c.saveLayer(null,Paint().apply {xfermode=PorterDuffXfermode(PorterDuff.Mode.DST_OUT)});cut=true
            // The groove's own strengths are kept: a faint way, and a full line for what has passed.
            if(line) {cut=false;gauge(side-6*u,width=2.4f*u);cut=true}
            tiers((if(line) 31 else 34)*u,soft=1f);cut=false;p.c.restoreToCount(n)
        }
    }
    /** The five prayers on the day's orbit, the present among them, and the way left to the next one. Noon above, midnight below. */
    private fun orbit() {
        val r=m-5.6f*u;val data=p.data;val c=data.countdown
        fun angle(t: Instant): Double {val z=t.atZone(data.zone);return (z.hour*60+z.minute)/1440.0*360+90}
        fun point(a: Double): Pair<Float,Float> {val q=Math.toRadians(a);return m+r*cos(q).toFloat() to m+r*sin(q).toFloat()}
        val now=angle(data.now);val day=data.today?.prayers.orEmpty()
        p.layer {
            p.c.drawCircle(m,m,r,p.stroke(ink(.32f),1.8f*u))
            if(d.bar && c!=null) {var to=angle(c.time);while(to<now)to+=360;p.c.drawArc(RectF(m-r,m-r,m+r,m+r),now.toFloat(),(to-now).toFloat(),false,p.stroke(ink(.95f,true),3*u))}
            val e=p.eraser();day.forEach {point(angle(it.time)).let {(x,y)->p.c.drawCircle(x,y,4.9f*u,e)}};point(now).let {(x,y)->p.c.drawCircle(x,y,7*u,e)}
        }
        day.forEach {e->
            val a=angle(e.time);val next=c?.phase==CountdownPhase.ADHAN && c.prayer==e.prayer;val (x,y)=point(a)
            if(abs((a-now).IEEErem(360.0))>7 || next) {if(next)p.c.drawCircle(x,y,3*u,p.stroke(ink(),1.9f*u)) else p.c.drawCircle(x,y,2.7f*u,p.fill(ink(if(e.time<=data.now) 1f else .62f)))}
        }
        point(now).let {(x,y)->p.c.drawCircle(x,y,5*u,p.fill(ink()))}
        tiers(29*u)
    }
    /** The moon as it stands tonight; a word under it, or the moon alone. */
    private fun moon() {
        p.c.drawCircle(m,m,m-.5f*u,p.stroke(ink(.3f),u));val south=p.data.prefs.city.latitude<0;val phase=moonPhase(p.data.now)
        w.long?.let {disc(33*u,m,phase,south,.22f);long(it,32*u);return}
        if(w.whole==null)disc(30*u,m,phase,south,1f) else {disc(19*u,m-9.5f*u,phase,south,1f);tier(w.whole,13*u*d.scale.toFloat().coerceIn(.8f,1.15f),20.5f*u,34.5f*u,true,true)}
    }
    private fun disc(r: Float,y: Float,phase: Double,south: Boolean,a: Float) {
        val side=if((phase<.5)!=south) 1 else -1;val edge=cos(2*Math.PI*phase).toFloat()*r
        p.c.drawCircle(m,y,r,p.fill(ink(.2f*a)))
        val lit=Path().apply {
            for(k in 0..40) {val q=Math.PI*(k/40.0-.5);val x=m+side*r*cos(q).toFloat();val z=y+r*sin(q).toFloat();if(k==0) moveTo(x,z) else lineTo(x,z)}
            for(k in 40 downTo 0) {val q=Math.PI*(k/40.0-.5);lineTo(m+side*edge*cos(q).toFloat(),y+r*sin(q).toFloat())}
            close()
        }
        p.layer {
            p.c.drawPath(lit,p.fill(ink(.96f*a,true)));p.c.save();p.c.clipPath(lit)
            // Its quiet seas, the same for ever.
            val sea=Paint(Paint.ANTI_ALIAS_FLAG).apply {xfermode=PorterDuffXfermode(PorterDuff.Mode.DST_OUT);color=android.graphics.Color.argb(51,0,0,0)}
            listOf(Triple(-.30f,-.28f,.24f),Triple(.06f,-.40f,.15f),Triple(.30f,-.06f,.19f),Triple(-.22f,.22f,.17f),Triple(.20f,.42f,.10f)).forEach {(x,z,q)->p.c.drawCircle(m+x*r,y+z*r,q*r,sea)}
            p.c.restore()
        }
    }
    /** The night round the edge in three parts, from Maghrib above to Fajr, the last the strongest. */
    private fun night() {
        val share=p.data.night?.share(p.data.now);val r=m-3.6f*u;val box=RectF(m-r,m-r,m+r,m+r)
        fun arc(a: Double,b: Double,paint: Paint)=p.c.drawArc(box,(a*360-90).toFloat(),((b-a)*360).toFloat(),false,paint)
        repeat(3) {i->
            val last=i==2;val a=i/3.0+.019;val b=(i+1)/3.0-.019;val wide=(if(last) 7f else 3.6f)*u
            arc(a,b,p.stroke(ink(if(last) (if(share==null) 1f else .42f) else .3f),wide))
            if(d.bar && share!=null && share>a)arc(a,min(share,b),p.stroke(ink(1f,true),wide))
        }
        tiers(30.5f*u)
    }
}

/** The one line of a design: a sign and a single text. Richer wordings come first, and the first that fits is shown. */
object LockLine {
    /** The place of the running time inside a sentence. */
    private const val HOLE='\uFFFC'
    private fun shown(d: LockDesign,data: LockData): List<LockSlot> {val said=mutableSetOf<String>();return d.inline.filter {val v=data.value(it);!v.isEmpty && said.add(v.text)}}
    /** Times and counts keep their own direction, whatever the language around them. */
    private fun own(s: String)="\u2068$s\u2069"
    private fun wait(data: LockData,name: String?): String {
        val c=data.countdown?.takeIf {it.time>data.now} ?: return say(LockSlot.ADHAN,data)
        return when(c.phase) {
            CountdownPhase.ADHAN->data.say(R.string.lock_round_in_23,name ?: data.say(R.string.system_adhan),HOLE.toString())
            CountdownPhase.IQAMA->data.say(R.string.lock_round_in_23,data.say(R.string.system_iqama),HOLE.toString())
            CountdownPhase.PRAYER->data.say(R.string.widget_prayer_ends)+" "+HOLE
        }
    }
    /** One place in words that stand alone: a number is told what it counts. In brief, a time goes without its «م» and a date without its month. */
    private fun say(s: LockSlot,data: LockData,brief: Boolean=false): String {
        val v=data.value(s)
        return when(s) {
            LockSlot.COUNTDOWN->if(v.until==null) v.text else wait(data,null)
            LockSlot.ADHAN,LockSlot.IQAMA,LockSlot.AFTER,LockSlot.SUNRISE,LockSlot.LAST_THIRD,LockSlot.SILENCE->
                v.label+" "+own(if(brief) v.text.split(' ').firstOrNull {it.firstOrNull()?.isDigit()==true} ?: v.text else v.text)
            LockSlot.PRAYED,LockSlot.RAWATIB,LockSlot.HASANAT,LockSlot.PAGES,LockSlot.ADHKAR,LockSlot.TASBEEH,LockSlot.STREAK->if(data.veils(s)) v.text else data.short(s)+" "+own(v.text)
            LockSlot.KAHF->if((v.share ?: 0f)>0) v.label+" "+own(v.text) else v.text
            LockSlot.WEEKDAY->if(brief) data.weekday(false) else v.text
            LockSlot.CITY->place(v.text)
            else->v.text.replace('\n',' ')
        }
    }
    private fun lines(d: LockDesign,data: LockData): List<String> {
        val slots=shown(d,data);val time=slots.firstOrNull {it==LockSlot.ADHAN || it==LockSlot.COUNTDOWN};val name=data.prayerName
        if(LockSlot.PRAYER in slots && time!=null)return when {
            time==LockSlot.ADHAN->listOf(name+" "+own(data.value(LockSlot.ADHAN).text))
            data.value(time).until==null->listOf(name+" "+own(data.value(time).text))
            // Hidden, it is only an adhan that is near.
            data.countdown?.phase==CountdownPhase.ADHAN->if(data.prefs.hideDetails) listOf(wait(data,null)) else listOf(wait(data,name),"$name $HOLE")
            else->listOf(name+" · "+wait(data,null),wait(data,null))
        }
        if(LockSlot.DHIKR in slots) {
            val whole=data.value(LockSlot.DHIKR).text.replace('\n',' ');val fit=Adhkar.shortDhikr.filter {letters(it.text)<=24}
            val words=listOfNotNull(whole,fit.getOrNull(letters(whole)%fit.size.coerceAtLeast(1))?.text);val other=slots.firstOrNull {it!=LockSlot.DHIKR}?.let {say(it,data)}
            return (other?.let {o->words.map {"$o · $it"}} ?: emptyList())+words
        }
        val all=slots.map {say(it,data)}
        return if(all.size>1) listOf(all.joinToString(" · "),slots.joinToString(" · ") {say(it,data,true)})+all else all.ifEmpty {listOf(data.brand)}
    }
    private fun symbol(d: LockDesign,data: LockData): String? {
        val s=shown(d,data).firstOrNull()?.takeIf {it!=LockSlot.DHIKR && it!=LockSlot.TEXT} ?: return null
        return if(!s.waits) data.value(s).glyph else if(data.prefs.hideDetails) null else data.countdown?.let {LockSigns.sky(it.prayer)}
    }
    /** The line as words alone, with the hour in place of the wait: what a notification says of itself. */
    fun text(d: LockDesign,data: LockData): String {
        val s=shown(d,data);val c=data.countdown
        val steady=if(c!=null && LockSlot.COUNTDOWN in s) d.copy(inline=d.inline.map {if(it==LockSlot.COUNTDOWN) LockSlot.ADHAN else it}.distinct()) else d
        return lines(steady,data).first().replace("\u2068","").replace("\u2069","")
    }
    fun draw(p: LockPen,size: Float,center: Boolean=true) {
        val sign=if(p.design.mark) symbol(p.design,p.data) else null;val lead=if(sign==null) 0f else size*1.35f
        val value=p.data.value(LockSlot.COUNTDOWN)
        fun wide(s: String,z: Float): Float {val (a,b)=split(s);return if(HOLE !in s) p.width(s,z,Role.LABEL) else p.width(a,z,Role.LABEL)+p.width(value,z)+p.width(b,z,Role.LABEL)+listOf(a,b).count {it.isNotEmpty()}*z*.3f}
        val all=lines(p.design,p.data);val room=p.w-lead
        val line=all.firstOrNull {wide(it,size)<=room} ?: all.firstOrNull {wide(it,size*.82f)<=room} ?: all.minBy {wide(it,size)}
        val s=p.sized(size,room) {wide(line,it)};val whole=wide(line,s)+lead*s/size;var x=if(center) (p.w-whole)/2 else 0f;val base=p.h/2+s*.33f
        if(sign!=null) {p.sign(sign,p.left(x,s)+s/2,p.h/2,s*1.1f,p.color(1f,0));x+=lead*s/size}
        if(HOLE !in line) {val w=p.width(line,s,Role.LABEL);p.line(line,s,p.left(x,w),base,p.color(1f,0),Role.LABEL);return}
        val (a,b)=split(line);val aw=p.width(a,s,Role.LABEL);val vw=p.width(value,s);val bw=p.width(b,s,Role.LABEL)
        p.line(a,s,p.left(x,aw),base,p.color(1f,0),Role.LABEL);if(a.isNotEmpty())x+=aw+s*.3f
        p.line(value,s,p.left(x,vw),base,p.color(1f,0));p.line(b,s,p.left(x+vw+s*.3f,bw),base,p.color(1f,0),Role.LABEL)
    }
    private fun split(s: String): Pair<String,String> {val i=s.indexOf(HOLE);return if(i<0) s to "" else s.take(i).trim() to s.drop(i+1).trim()}
}
