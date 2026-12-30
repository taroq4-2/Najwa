package org.najwa.app.platform

import android.graphics.Path
import android.graphics.RectF
import org.najwa.app.platform.LockPen.Item
import org.najwa.app.platform.LockPen.Role
import org.najwa.core.CountdownPhase
import org.najwa.core.LockRect
import org.najwa.core.LockSlot
import org.najwa.core.Prayer
import java.time.Instant
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** The wide place of a design, in its ten layouts. Measures are parts of [LockPen.unit]. */
object LockWide {
    fun draw(p: LockPen) = when {
        p.isBare->bare(p)
        else->when(p.design.rect) {
            LockRect.HERO->p.items.firstOrNull {it.value.long}?.let {mixed(p,it)} ?: hero(p)
            LockRect.COLUMNS->columns(p)
            LockRect.LINES->lines(p)
            LockRect.TIMES->times(p)
            LockRect.ARC->arc(p)
            LockRect.WORDS->words(p)
            LockRect.SOLO->solo(p)
            LockRect.DATE->date(p)
            LockRect.NIGHT->night(p)
            LockRect.WEEK->week(p)
        }
    }

    /** Without a prayer's time: the leaf and the city, never an empty place. Where all is hidden, Najwa's name. */
    private fun bare(p: LockPen) {
        val u=p.unit;val name=if(p.items.isEmpty() || p.data.countdown==null) p.data.prefs.city.shown(p.data.context) else p.data.brand;val date=p.data.value(LockSlot.HIJRI).text
        val room=p.w-40*u;val big=p.sized(21*u,room) {p.width(name,it)};val low=p.sized(12*u,room) {p.width(date,it,Role.LABEL)}
        val tall=p.height(big,name)+p.height(low,date,Role.LABEL)+2*u;var y=(p.h-tall)/2
        p.leaf(p.left(0f,28*u)+14*u,p.h/2,34*u,accent=true)
        p.line(name,big,p.left(39*u,p.width(name,big)),y+p.up(big,name),p.color());y+=p.height(big,name)+2*u
        p.line(date,low,p.left(39*u,p.width(date,low,Role.LABEL)),y+p.up(low,date,Role.LABEL),p.color(.78f),Role.LABEL)
    }

    // ── One small line: what it is, then the value, at the two edges or in the middle

    private fun label(i: Item)=if(i.slot.tellsItself) "" else i.value.label
    private fun noteWidth(p: LockPen,i: Item,s: Float)=p.width(label(i),s,Role.LABEL)+(if(label(i).isEmpty()) 0f else s*.34f)+p.width(i.value,s)
    private fun noteSize(p: LockPen,all: List<Item>,size: Float,room: Float)=p.sized(size,room) {s->all.sumOf {noteWidth(p,it,s).toDouble()}.toFloat()+s*1.1f*(all.size-1)}
    private fun noteUp(p: LockPen,all: List<Item>,s: Float)=all.maxOf {max(p.up(it.value,s),p.up(s,label(it),Role.LABEL))}
    fun notesHeight(p: LockPen,all: List<Item>,s: Float)=if(all.isEmpty()) 0f else all.maxOf {max(p.height(it.value,s),p.height(s,label(it),Role.LABEL))}
    private fun note(p: LockPen,i: Item,s: Float,from: Float,base: Float) {
        var x=from;val name=label(i)
        if(name.isNotEmpty()) {val wide=p.width(name,s,Role.LABEL);p.line(name,s,p.left(x,wide),base,p.color(.76f,i.id),Role.LABEL);x+=wide+s*.34f}
        val wide=p.width(i.value,s);p.line(i.value,s,p.left(x,wide),base,p.color(1f,i.id),-1)
    }
    /** Between [from] and [from]+[room], measured from where lines begin. */
    fun notes(p: LockPen,all: List<Item>,size: Float,from: Float,y: Float,room: Float,center: Boolean=p.centered) {
        if(all.isEmpty())return
        val s=noteSize(p,all,size,room);val base=y+noteUp(p,all,s);val wide=all.map {noteWidth(p,it,s)}
        if(center) {var x=from+(room-wide.sum()-s*1.1f*(all.size-1))/2;all.forEachIndexed {n,i->note(p,i,s,x,base);x+=wide[n]+s*1.1f}}
        else all.forEachIndexed {n,i->note(p,i,s,if(n==0) from else from+room-wide[n],base)}
    }

    // ── A large name, and a large value at the far edge

    private fun hero(p: LockPen) {
        val u=p.unit;val top=p.items.filter {it.id<2};val low=p.items.filter {it.id>=2}
        val head=top.ifEmpty {low};val foot=if(top.isEmpty()) emptyList() else low;if(head.isEmpty())return
        val over=11*p.small;val note=11.5f*p.small;val gap=9*u;val barH=if(p.hasBar) 4*u else 0f
        // The two large ones share one size.
        val want=(if(head.size>1) 25 else 30)*u*p.scale
        // Before the iqama the name over the prayer already says what is counted.
        val twice=p.data.countdown?.phase==CountdownPhase.IQAMA && head.any {it.slot==LockSlot.PRAYER}
        val labels=head.map {if(twice && it.slot==LockSlot.COUNTDOWN) "" else it.value.label};val said=labels.joinToString("")
        val footH=notesHeight(p,foot,note);val fixed=footH+barH;val rows=1+(if(foot.isEmpty()) 0 else 1)+(if(p.hasBar) 1 else 0)
        fun size(mark: Boolean)=p.sized(want,p.w-gap*(head.size-1)) {s->head.sumOf {p.width(it.value,s).toDouble()}.toFloat()+if(mark) s*.86f else 0f}
        val one=head.maxOf {p.height(it.value,1f)};val crownH=p.height(over,said,Role.LABEL)
        // The large line gives up a little of its size for the names over it, not more.
        val left=p.h-crownH-fixed-rows*1.8f*u-1.5f*u;val under=min(size(false),left/one)
        val crowned=said.isNotEmpty() && under>=size(false)*.82f
        val main=if(crowned) under else min(size(p.design.mark),(p.h-fixed-rows*1.8f*u)/one)
        val used=fixed+main*one+if(crowned) crownH else 0f
        val space=((p.h-used)/max(rows+(if(crowned) 1 else 0)-1,1)).coerceIn(1.5f*u,6*u)
        var y=(p.h-used-space*(rows+(if(crowned) 1 else 0)-1))/2
        if(crowned) {crown(p,head,labels,over,y);y+=crownH+space}
        val mark=p.design.mark && !crowned;val lead=if(mark) main*.86f else 0f;val base=y+head.maxOf {p.up(it.value,main)}
        val wide=head.map {p.width(it.value,main)}
        var x=if(p.centered) (p.w-lead-wide.sum()-gap*(head.size-1))/2 else 0f
        if(mark)p.leaf(p.left(x,main*.58f)+main*.29f,base-main*.34f,main*.72f)
        x+=lead
        head.forEachIndexed {n,i->
            val at=if(p.centered || n==0) x else p.w-wide[n]
            p.line(i.value,main,p.left(at,wide[n]),base,p.color(1f,i.id,i.slot==LockSlot.COUNTDOWN),if(p.centered) 0 else if(n==0) -1 else 1);x+=wide[n]+gap
        }
        y+=main*one+space
        if(p.hasBar) {p.bar(0f,y,p.w);y+=barH+space}
        notes(p,foot,note,0f,y,p.w)
    }
    /** What the large ones are, over them. */
    private fun crown(p: LockPen,head: List<Item>,labels: List<String>,size: Float,y: Float) {
        val said=labels.filter {it.isNotEmpty()}.joinToString(" · ")
        val s=p.sized(size,p.w) {p.width(said,it,Role.LABEL)+if(p.design.mark) it*1.2f else 0f};val base=y+p.up(s,said,Role.LABEL)
        val lead=if(p.design.mark) s*1.2f else 0f;val whole=lead+p.width(said,s,Role.LABEL);val from=if(p.centered) (p.w-whole)/2 else 0f
        if(p.design.mark)p.leaf(p.left(from,s*.8f)+s*.4f,base-s*.34f,s,accent=true)
        if(p.centered) {p.line(said,s,p.left(from+lead,p.width(said,s,Role.LABEL)),base,p.color(.78f),Role.LABEL);return}
        labels.forEachIndexed {n,t->val wide=p.width(t,s,Role.LABEL);p.line(t,s,p.left(if(n==0) lead else p.w-wide,wide),base,p.color(.78f,head[n].id),Role.LABEL)}
    }
    /** A dhikr takes the middle; the other values stand small over it. */
    private fun mixed(p: LockPen,long: Item) {
        val u=p.unit;val rest=p.items.filter {!it.value.long}.take(2);var y=0f
        if(rest.isNotEmpty()) {
            val s=13*p.small;val lead=if(p.design.mark) 17*u else 0f
            if(p.design.mark)p.leaf(p.left(0f,10*p.small)+5*p.small,notesHeight(p,rest,s)/2,12*p.small)
            notes(p,rest,s,lead,0f,p.w-lead);y=notesHeight(p,rest,s)+2*u
        }
        val foot=if(p.hasBar) 7*u else 0f
        p.passage(long,0f,y,p.w,p.h-y-foot,19*u*p.scale,accent=true)
        if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
    }

    // ── Up to three equal columns: a gauge or a sign, the value, and what it is

    private fun columns(p: LockPen) {
        val u=p.unit;val long=p.items.firstOrNull {it.value.long};var all=p.items.filter {!it.value.long}.take(if(long==null) 3 else 2)
        val leaf=if(p.design.mark) (if(all.size>2) 18 else 24)*u else 0f;val tall=p.h-if(p.hasBar) 9*u else 0f
        val wide=if(long==null) (p.w-leaf-9*u*(all.size-1))/max(all.size,1) else 46*u
        // A narrow column has room for «الجمعة ٢٥», not for the month after it.
        all=all.map {i->if(i.slot!=LockSlot.WEEKDAY) i else p.data.weekday(false).let {t->i.copy(value=i.value.copy(text=if(p.width(t,12*u)<=wide) t else p.data.weekday(false,true)))}}
        if(p.design.mark)p.leaf(p.left(0f,leaf)+(if(p.rtl) leaf*.55f else leaf*.45f),tall/2,leaf*.86f)
        var x=leaf
        if(long!=null) {
            val room=p.w-leaf-all.size*(wide+9*u);p.passage(long,p.left(leaf,room),0f,room,tall,17*u*p.scale,p.centered || all.isEmpty());x+=room+9*u
            if(all.isNotEmpty())p.divider(p.left(x-4.5f*u,0f),4*u,tall-4*u,.8f,.42f)
        }
        if(all.isNotEmpty()) {
            val want=(if(all.size>2) 18.5f else 23f)*u*p.scale;val most=9.8f*p.small
            val sizes=all.map {i->p.sized(want,wide) {p.width(i.value,it)}}
            // A date in words does not make the others small: it takes two lines of its own.
            val open=all.indices.filter {all[it].slot.tellsItself && sizes[it]<max(11*u,most*1.1f)}.toSet()
            var value=all.indices.filter {it !in open}.minOfOrNull {sizes[it]} ?: 15*u
            val names=all.indices.filter {it !in open}.map {all[it].value.label}.filter {it.isNotEmpty()}
            var note=names.minOfOrNull {n->p.sized(most,wide) {p.width(n,it,Role.LABEL)}} ?: 0f;note=min(note,value*.9f);var folded=false
            // A long name is folded in two rather than made too small to read.
            if(note>0 && note<8.6f*u) {
                val s=names.minOf {n->val (a,b)=p.folded(n);p.sized(min(most,value*.9f),wide) {max(p.width(a,it,Role.LABEL),p.width(b,it,Role.LABEL))}}
                if(s>note+.5f) {note=s;folded=true}
            }
            val noteH=if(names.isEmpty()) 0f else if(folded) note*2.36f else p.height(note,names.joinToString(""),Role.LABEL)
            val one=all.maxOf {p.height(it.value,1f)};value=min(value,(tall-25*u-noteH)/one)
            val under=max(value*one+noteH,if(open.isEmpty()) 0f else 34*u)
            val ring=min(25*u*min(p.scale,1.08f),max(tall-under-5*u,13*u));val top=(tall-ring-3*u-under)/2
            all.forEachIndexed {n,i->
                if(n>0)p.divider(p.left(x-4.5f*u,0f),4*u,tall-4*u,.8f,.42f)
                val cx=p.left(x,wide)+wide/2
                gauge(p,i,cx,top+ring/2,ring)
                val y=top+ring+3*u
                if(n in open)p.passage(i,p.left(x,wide),y,wide,under,14*u*p.scale,true)
                else {
                    val w=p.width(i.value,value);p.line(i.value,value,cx-w/2,y+p.up(i.value,value),p.color(1f,i.id))
                    var at=y+value*one
                    if(folded) {val (a,b)=p.folded(i.value.label);listOf(a,b).filter {it.isNotEmpty()}.forEach {t->p.line(t,note,cx-p.width(t,note,Role.LABEL)/2,at+note*.92f,p.color(.8f,i.id),Role.LABEL);at+=note*1.14f}}
                    else if(note>0)p.line(i.value.label,note,cx-p.width(i.value.label,note,Role.LABEL)/2,at+p.up(note,i.value.label,Role.LABEL),p.color(.8f,i.id),Role.LABEL)
                }
                x+=wide+9*u
            }
        }
        if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
    }
    /** A sign in a thin ring that shows its share, or on a quiet disc when there is none. */
    private fun gauge(p: LockPen,i: Item,x: Float,y: Float,side: Float) {
        val band=side*.105f;val share=i.value.share;val r=side/2-band/2
        if(share!=null) {
            p.c.drawCircle(x,y,r,p.stroke(p.color(.28f,i.id),band))
            if(share>0)p.c.drawArc(RectF(x-r,y-r,x+r,y+r),-90f,360*share.coerceIn(0f,1f),false,p.stroke(p.color(1f,i.id,true),band))
        } else p.c.drawCircle(x,y,side/2,p.fill(p.color(.2f,i.id)))
        p.sign(i.value.glyph,x,y,side*.5f,p.color(1f,i.id))
    }

    // ── Up to three rows: the sign, what it is, and the value at the far edge

    private fun lines(p: LockPen) {
        val u=p.unit;val all=p.items;val barH=if(p.hasBar) 8*u else 0f
        // Dates and places say themselves what they are: they stand beside their signs, and the leaf takes the free edge.
        val bare=all.all {it.slot.tellsItself};val side=if(p.design.mark) (if(bare) 30 else 21)*u else 0f
        val wide=p.w-side;val each=(p.h-barH)/all.size;val want=min((if(all.size>2) 15 else if(all.size>1) 19 else 25)*u*p.scale,each/all.maxOf {if(it.value.long) 1.2f else p.height(it.value,1f)})
        fun row(i: Item,s: Float)=(if(bare) 0f else p.width(i.value.label,s*.86f,Role.LABEL)+s*.6f)+p.width(i.value,s)
        val short=all.filter {!it.value.long}
        // One size for all, unless a long one would make the others too small: that one shrinks alone.
        val size=max(short.minOfOrNull {i->p.sized(want,wide) {it*1.62f+row(i,it)}} ?: want,want*.7f)
        fun fit(i: Item)=p.sized(size,wide-size*1.62f) {row(i,it)}
        val names=short.maxOfOrNull {p.width(it.value.label,fit(it)*.86f,Role.LABEL)} ?: 0f;val values=short.maxOfOrNull {p.width(it.value,fit(it))} ?: 0f
        val block=if(p.centered && short.size==all.size) min(size*1.62f+values+if(bare) 0f else names+size*.6f,wide) else wide
        val from=(if(p.design.mark && !bare) side else 0f)+(wide-block)/2
        if(p.design.mark) {if(bare) p.leaf(p.left(p.w-side,side)+side/2,(p.h-barH)/2,27*u,accent=true) else p.leaf(p.left(0f,14*u)+7*u,(p.h-barH)/2,15*u,accent=true)}
        all.forEachIndexed {n,i->
            val y=each*n;val mid=y+each/2
            p.sign(i.value.glyph,p.left(from,size*1.2f)+size*.6f,mid,size*.95f,p.color(.82f,i.id))
            if(i.value.long) {p.passage(i,p.left(from+size*1.62f,block-size*1.62f),y,block-size*1.62f,each,size*1.1f,false);return@forEachIndexed}
            val s=fit(i);val base=mid+s*.34f
            if(!bare)p.line(i.value.label,s*.86f,p.left(from+size*1.62f,p.width(i.value.label,s*.86f,Role.LABEL)),base,p.color(.78f,i.id),Role.LABEL)
            val w=p.width(i.value,s);p.line(i.value,s,p.left(if(bare) from+size*1.62f else from+block-w,w),base,p.color(1f,i.id),if(bare) -1 else 1)
        }
        if(p.hasBar)p.bar(p.left(if(p.design.mark && !bare) side else 0f,wide),p.h-4*u,wide)
    }

    // ── Today's five prayers, the next one on a plate

    private fun times(p: LockPen) {
        val u=p.unit;val cells=p.data.cells;val i=p.items.firstOrNull();val barH=if(p.hasBar) 8*u else 0f
        val k=p.small/u;val gap=1*u;val pad=2.6f*u;val tall=if(i==null) 1.1f else 1f
        val nameWant=12*p.small*tall;val timeWant=15*u*min(p.scale,1.2f)*tall;val hidden=p.data.prefs.hideDetails
        // Each column is as wide as it needs, and what is left is shared among them.
        fun need(f: Float)=cells.map {max(if(hidden) 0f else p.width(it.name,nameWant*f,Role.LABEL),p.width(it.hour,timeWant*f))}
        val free=p.w-gap*4-pad*2*cells.size;val f=p.sized(1f,free) {need(it).sum()};val name=nameWant*f;val time=timeWant*f
        val wide=need(f);val spare=max(free-wide.sum(),0f)/max(cells.size,1)
        var y=0f
        if(i!=null) {
            val s=12*u*k
            if(i.value.long) {p.passage(i,0f,0f,p.w,s*2,s*1.1f,true);y=s*2+3*u}
            else {
                val t=noteSize(p,listOf(i),s,p.w-s*1.4f);val whole=noteWidth(p,i,t)+if(p.design.mark) s*1.2f else 0f
                val from=if(p.centered || !p.design.mark) (p.w-whole)/2 else 0f;val base=noteUp(p,listOf(i),t)
                if(p.design.mark)p.leaf(p.left(from,s*.8f)+s*.4f,base-t*.34f,s*.95f,accent=true)
                note(p,i,t,from+if(p.design.mark) s*1.2f else 0f,base);y=notesHeight(p,listOf(i),t)+3*u
            }
        }
        val high=min(p.h-y-barH,52*u*tall);y+=(p.h-barH-y-high)/2
        val nameH=if(hidden) 13*u else cells.maxOfOrNull {p.height(name,it.name,Role.LABEL)} ?: 0f;val timeH=p.height(time,"٠")
        val top=y+(high-nameH-timeH-1.5f*u)/2;var x=0f
        cells.forEachIndexed {n,cell->
            val w=wide[n]+pad*2+spare;val l=p.left(x,w);val a=if(cell.active) 1f else if(cell.passed) .72f else .95f
            if(cell.active)p.c.drawRoundRect(l,y,l+w,y+high,11*u,11*u,p.fill(p.color(.24f,accent=true)))
            if(hidden)p.sign(LockSigns.sky(cell.prayer),l+w/2,top+nameH/2,12*u,p.color(a))
            else p.line(cell.name,name,l+(w-p.width(cell.name,name,Role.LABEL))/2,top+p.up(name,cell.name,Role.LABEL),p.color(a*(if(cell.active) 1f else .9f)),Role.LABEL)
            p.line(cell.hour,time,l+(w-p.width(cell.hour,time))/2,top+nameH+1.5f*u+p.up(time,cell.hour),p.color(a));x+=w+gap
        }
        if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
    }

    // ── The day as the sun's path from Fajr to Isha, and the present moment on it

    private fun arc(p: LockPen) {
        val u=p.unit;val all=p.items;val long=all.firstOrNull {it.value.long}
        if(long!=null) {
            sky(p,54*u);var y=17*u;val wide=122*u;val x=(p.w-wide)/2
            all.firstOrNull {!it.value.long}?.let {o->
                val s=p.sized(13*u,90*u) {p.width(o.value,it)};val w=p.width(o.value,s);p.line(o.value,s,(p.w-w)/2,y+p.up(o.value,s),p.color(1f,o.id));y+=p.height(o.value,s)
            }
            p.passage(long,x,y,wide,p.h-y,17*u*p.scale,true);return
        }
        if(p.centered) {
            sky(p,54*u);val alone=all.size<2;var tall=0f
            val sizes=all.map {i->p.sized((if(i.id==0 && !alone) 17 else 22)*u*p.scale,(if(i.id==0) 104 else 124)*u) {p.width(i.value,it)}}
            all.forEachIndexed {n,i->tall+=p.height(i.value,sizes[n])}
            val mark=p.design.mark && (alone || p.scale<1.15f);val leaf=(if(alone) 16 else 9)*u
            var y=p.h-tall
            if(mark)p.leaf(p.w/2,y-leaf/2-(if(alone) 5 else 1)*u,leaf)
            all.forEachIndexed {n,i->val w=p.width(i.value,sizes[n]);p.line(i.value,sizes[n],(p.w-w)/2,y+p.up(i.value,sizes[n]),p.color(1f,i.id));y+=p.height(i.value,sizes[n])}
            return
        }
        val gap=10*u;val size=if(all.isEmpty()) 0f else p.sized(22*u*p.scale,p.w-gap) {s->all.sumOf {p.width(it.value,s).toDouble()}.toFloat()};val tall=all.maxOfOrNull {p.height(it.value,size)} ?: 0f
        sky(p,p.h-tall-15*u)
        if(p.design.mark)p.leaf(p.w/2,(p.h-tall+12*u)/2,16*u,accent=true)
        val base=p.h-tall+(all.maxOfOrNull {p.up(it.value,size)} ?: 0f)
        all.forEachIndexed {n,i->val w=p.width(i.value,size);p.line(i.value,size,p.left(if(n==0) 0f else p.w-w,w),base,p.color(1f,i.id),if(n==0) -1 else 1)}
    }
    private const val TAIL=.085
    private fun sky(p: LockPen,drop: Float) {
        val u=p.unit;val day=p.data.today;val a=day?.time(Prayer.FAJR);val b=day?.time(Prayer.ISHA);val now=p.data.now
        fun at(t: Instant): Double=if(a==null || b==null || a>=b) .5 else TAIL+(1-2*TAIL)*(t.epochSecond-a.epochSecond)/(b.epochSecond-a.epochSecond)
        // The ends of the path are left for the night: before Fajr, and after Isha has been called.
        val place=if(a==null || b==null) .5 else if(now<a) .018*p.data.progress else if(now>b) .982+.018*p.data.progress else at(now)
        val half=p.w/2-8*u;val h=max(min(drop,half),1f);val r=(half*half+h*h)/(2*h);val wide=asin(min(half/r,1f))
        fun point(t: Double): Pair<Float,Float> {val q=(2*t-1)*wide;return p.w/2+r*sin(q).toFloat()*(if(p.rtl) -1 else 1) to 8*u+r-r*cos(q).toFloat()}
        fun path(from: Double,to: Double)=Path().apply {point(from).let {moveTo(it.first,it.second)};for(i in 1..48)point(from+(to-from)*i/48).let {lineTo(it.first,it.second)}}
        val dots=day?.prayers.orEmpty().map {it.prayer to at(it.time)};val next=p.data.countdown?.takeIf {it.phase==CountdownPhase.ADHAN}?.prayer
        p.layer {
            p.c.drawPath(path(0.0,1.0),p.stroke(p.color(.34f),2.6f*u))
            if(p.design.bar)p.c.drawPath(path(0.0,place),p.stroke(p.color(1f,accent=true),2.6f*u))
            val e=p.eraser();dots.forEach {point(it.second).let {(x,y)->p.c.drawCircle(x,y,4.6f*u,e)}};point(place).let {(x,y)->p.c.drawCircle(x,y,8.2f*u,e)}
        }
        dots.filter {kotlin.math.abs(it.second-place)>.036}.forEach {(q,t)->
            val (x,y)=point(t)
            if(q==next)p.c.drawCircle(x,y,2.7f*u,p.stroke(p.color(),1.7f*u)) else p.c.drawCircle(x,y,2.5f*u,p.fill(p.color(if(t<place) 1f else .62f)))
        }
        point(place).let {(x,y)->p.c.drawCircle(x,y,7.4f*u,p.fill(p.color(.26f)));p.c.drawCircle(x,y,4.6f*u,p.fill(p.color()))}
    }

    // ── One text alone, as large as it fits, with its source when there is room

    private fun words(p: LockPen) {
        val i=p.items.firstOrNull() ?: return;val u=p.unit;val barH=if(p.hasBar) 9*u else 0f
        if(i.value.until!=null) {
            // The wait alone: large, and running.
            val note=12*p.small;val name=i.value.label;val nameH=p.height(note,name,Role.LABEL)
            val size=min(p.sized(40*u*p.scale,p.w) {p.width(i.value,it)},(p.h-nameH-barH-3*u)/p.height(i.value,1f))
            var y=(p.h-nameH-p.height(i.value,size)-barH)/2
            val wide=p.width(name,note,Role.LABEL)+if(p.design.mark) note*1.2f else 0f;val from=if(p.centered) (p.w-wide)/2 else 0f;val base=y+p.up(note,name,Role.LABEL)
            if(p.design.mark)p.leaf(p.left(from,note*.8f)+note*.4f,base-note*.34f,note*.95f)
            p.line(name,note,p.left(from+(if(p.design.mark) note*1.2f else 0f),p.width(name,note,Role.LABEL)),base,p.color(.78f),Role.LABEL);y+=nameH+1*u
            val w=p.width(i.value,size);p.line(i.value,size,p.left(if(p.centered) (p.w-w)/2 else 0f,w),y+p.up(i.value,size),p.color(1f,i.id,true),if(p.centered) 0 else -1)
            if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
            return
        }
        val most=27*u*p.scale
        if(!i.value.long && !i.slot.tellsItself) {
            // A number or an hour, with what it counts over it.
            val note=11.5f*p.small;val name=i.value.label;val nameH=if(name.isEmpty()) 0f else p.height(note,name,Role.LABEL)+2*u;val lead=if(p.design.mark) note*1.2f else 0f
            val size=min(p.sized(38*u*p.scale,p.w) {p.width(i.value,it)},(p.h-nameH-barH-2*u)/p.height(i.value,1f));var y=(p.h-nameH-p.height(i.value,size)-barH)/2
            if(name.isNotEmpty()) {
                val s=p.sized(note,p.w-lead) {p.width(name,it,Role.LABEL)};val nw=p.width(name,s,Role.LABEL);val from=if(p.centered) (p.w-nw-lead)/2 else 0f;val base=y+p.up(note,name,Role.LABEL)
                if(p.design.mark)p.leaf(p.left(from,note*.8f)+note*.4f,base-note*.34f,note*.95f)
                p.line(name,s,p.left(from+lead,nw),base,p.color(.78f,i.id),Role.LABEL);y+=nameH
            }
            val w=p.width(i.value,size);p.line(i.value,size,p.left(if(p.centered) (p.w-w)/2 else 0f,w),y+p.up(i.value,size),p.color(1f,i.id,true))
            if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
            return
        }
        if(p.design.mark && !p.centered && !i.value.long && i.slot.tellsItself) {
            // A short word that needs no name under it has the leaf at its side, not alone on a line of its own.
            val leaf=26*u;p.leaf(p.left(0f,leaf*.8f)+leaf*.4f,(p.h-barH)/2,leaf);val x=leaf*.8f+9*u
            p.passage(i,p.left(x,p.w-x),0f,p.w-x,p.h-barH,most,false,true)
            if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
            return
        }
        val source=if(i.value.long) i.value.label else "";val note=9.5f*p.small;val foot=p.height(note,"ا",Role.LABEL)+2*u
        val alone=p.passageSize(i.value.text,p.w,p.h-barH,most);val shared=p.passageSize(i.value.text,p.w,p.h-barH-foot,most)
        // The source is left out when the words would shrink too much for it.
        val noted=(source.isNotEmpty() || p.design.mark) && shared>0 && (shared>=(if(p.design.mark) 10 else 13)*u || shared>=alone*.94f)
        val said=p.passage(i,0f,0f,p.w,p.h-barH-if(noted) foot else 0f,most,accent=true)
        if(noted && said==i.value.text) {
            val lead=if(p.design.mark) 11*u else 0f;val s=p.sized(note,p.w-14*u) {p.width(source,it,Role.LABEL)};val wide=lead+p.width(source,s,Role.LABEL);val base=p.h-barH-foot+2*u+p.up(note,"ا",Role.LABEL)
            // The source stands under the beginning of its words.
            val right=DhikrType.isRtl(said);val x=if(p.centered) (p.w-wide)/2 else if(right) p.w-wide else 0f
            if(p.design.mark)p.leaf(if(right) x+wide-4*u else x+4*u,base-s*.34f,9*u)
            p.line(source,s,if(right) x else x+lead,base,p.color(.76f,i.id),Role.LABEL)
        }
        if(p.hasBar)p.bar(0f,p.h-4*u,p.w)
    }

    // ── One value beside a fine ring that shows its share or the wait

    private fun solo(p: LockPen) {
        val u=p.unit;val i=p.items.firstOrNull() ?: return;val under=p.items.drop(1).firstOrNull();val side=min(62*u,p.h-6*u);val gap=11*u;val x=side+gap;val wide=p.w-x
        val waits=i.slot.waits;val share=i.value.share ?: if(waits) p.data.progress else null;val cx=p.left(0f,side)+side/2;val cy=p.h/2
        ring(p,cx,cy,side,side*.062f,share,if(i.slot==LockSlot.PRAYED) 5 else 1,i.id)
        // A prayer's sun or moon, unless Najwa's leaf is wanted or the prayer's name is hidden.
        val sign=if(!waits) i.value.glyph else if(p.design.mark || p.data.prefs.hideDetails) null else p.data.countdown?.let {LockSigns.sky(it.prayer)}
        if(sign!=null)p.sign(sign,cx,cy,side*.44f,p.color(1f,i.id,true)) else p.leaf(cx,cy,side*.46f,accent=true)
        p.items.firstOrNull {it.value.long}?.let {p.passage(it,p.left(x,wide),0f,wide,p.h,18*u*p.scale);return}
        val name=if(i.slot in setOf(LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.CITY)) "" else i.value.label
        val over=if(name.isEmpty()) 0f else p.sized(12*p.small,wide) {p.width(name,it,Role.LABEL)};val foot=if(under==null) 0f else noteSize(p,listOf(under),12.5f*p.small,wide)
        val overH=if(name.isEmpty()) 0f else p.height(over,name,Role.LABEL);val footH=if(under==null) 0f else notesHeight(p,listOf(under),foot)
        val size=min(p.sized((if(under==null) 36 else 31)*u*p.scale,wide) {p.width(i.value,it)},(p.h-overH-footH-4*u)/p.height(i.value,1f));val main=p.height(i.value,size)
        var y=(p.h-overH-main-footH)/2
        fun at(w: Float)=p.left(if(p.centered) x+(wide-w)/2 else x,w)
        if(name.isNotEmpty()) {p.line(name,over,at(p.width(name,over,Role.LABEL)),y+p.up(over,name,Role.LABEL),p.color(.78f,i.id),Role.LABEL);y+=overH}
        p.line(i.value,size,at(p.width(i.value,size)),y+p.up(i.value,size),p.color(1f,i.id),if(p.centered) 0 else -1);y+=main
        if(under!=null)notes(p,listOf(under),foot,x,y,wide)
    }
    /** From the top and clockwise in every language. */
    fun ring(p: LockPen,x: Float,y: Float,side: Float,band: Float,share: Float?,parts: Int=1,place: Int?=null) {
        val r=side/2-band/2;val box=RectF(x-r,y-r,x+r,y+r)
        if(share==null) {p.c.drawCircle(x,y,r,p.stroke(p.color(.45f,place),side*.016f));return}
        if(parts>1) {
            val done=Math.round(share*parts);val gap=Math.toDegrees((band*1.8/r)).toFloat();val each=360f/parts
            repeat(parts) {n->p.c.drawArc(box,-90+each*n+gap/2,each-gap,false,p.stroke(p.color(if(n<done) 1f else .26f,place,n<done),band))};return
        }
        p.c.drawCircle(x,y,r,p.stroke(p.color(.26f,place),band))
        if(share>0)p.c.drawArc(box,-90f,360*share.coerceIn(0f,1f),false,p.stroke(p.color(1f,place,true),band))
    }

    // ── The Hijri day as a block: its number very large, its month in the face chosen, and a line or two under it

    private fun date(p: LockPen) {
        val u=p.unit;val (day,month)=p.data.hijri;val all=p.items;val long=all.firstOrNull {it.value.long};val few=if(long==null) all.take(2) else emptyList();val gap=10*u
        val number=p.sized(min(62*u*min(p.scale,1.12f),p.h*.86f),(if(few.size>1) 54 else 66)*u) {p.width(day,it)};val block=p.width(day,number);val x=block+gap*2+1.4f*u;val wide=p.w-x
        // Two lines under the month are of one size.
        val note=few.minOfOrNull {noteSize(p,listOf(it),13*p.small,wide)} ?: 0f
        val underH=few.sumOf {(notesHeight(p,listOf(it),note)+2*u).toDouble()}.toFloat()+if(long==null) 0f else p.h*.48f
        val size=min(p.sized(30*u*p.scale,wide) {p.width(month,it)},(p.h-underH)/p.height(1f,month))
        p.line(day,number,p.left(0f,block),p.h/2+number*.355f,p.color(1f,accent=true))
        p.divider(p.left(block+gap+.7f*u,0f),p.h*.05f,p.h*.95f,1.4f*u,.55f)
        var y=(p.h-underH-p.height(size,month))/2;val mw=p.width(month,size)
        p.line(month,size,p.left(if(p.centered) x+(wide-mw)/2 else x,mw),y+p.up(size,month),p.color())
        if(p.design.mark && !p.centered && mw+18*u<wide)p.leaf(p.left(p.w-12*u,12*u)+6*u,y+p.up(size,month)-size*.3f,15*u)
        y+=p.height(size,month)+2*u
        if(long!=null)p.passage(long,p.left(x,wide),y,wide,p.h-y,14*u*p.scale)
        few.forEach {notes(p,listOf(it),note,x,y,wide);y+=notesHeight(p,listOf(it),note)+2*u}
    }

    // ── The night as a vault from Maghrib to Fajr in three equal parts, the last the strongest, with the moon where the night has come to

    private fun night(p: LockPen) {
        val u=p.unit;val n=p.data.night ?: return;val i=p.items.firstOrNull();val foot=11*p.small;val top=18*u
        val dusk=p.data.time(n.maghrib);val dawn=p.data.time(n.fajr);val footH=p.height(foot,dusk);val inside=p.h-top-footH-1*u
        val half=p.w/2-9*u;val h=max(min(p.h-28*u,half),1f);val r=(half*half+h*h)/(2*h);val reach=asin(min(half/r,1f));val flip=if(p.rtl) -1 else 1
        /** How wide words may be whose top stands here, clear of the line and of the moon on it. */
        fun room(y: Float): Float {val up=max(r-(y-7*u),0f);return max(2*(min(sqrt(max(r*r-up*up,0f)),half)-8*u),24*u)}
        fun point(t: Double): Pair<Float,Float> {val a=(2*t-1)*reach;return p.w/2+r*sin(a).toFloat()*flip to 7*u+r-r*cos(a).toFloat()}
        fun path(a: Double,b: Double)=Path().apply {point(a).let {moveTo(it.first,it.second)};for(k in 1..30)point(a+(b-a)*k/30).let {lineTo(it.first,it.second)}}
        val share=n.share(p.data.now)
        p.layer {
            repeat(3) {k->
                val last=k==2;val line=(if(last) 7.4f else 4.4f)*u;val a=k/3.0+(if(k==0) 0.0 else .021);val b=(k+1)/3.0-(if(last) 0.0 else .021)
                p.c.drawPath(path(a,b),p.stroke(p.color(if(last) (if(share==null) 1f else .5f) else .34f,accent=last),line))
                if(p.design.bar && share!=null && share>a)p.c.drawPath(path(a,min(share,b)),p.stroke(p.color(1f,accent=true),line))
            }
            if(share!=null)point(share).let {(x,y)->p.c.drawCircle(x,y,9.2f*u,p.eraser())}
        }
        // A crescent, open towards what is left of the night.
        if(share!=null)p.layer {val (x,y)=point(share);p.c.drawCircle(x,y,6.4f*u,p.fill(p.color()));p.c.drawCircle(x+2.9f*u*flip,y-1.7f*u,5.1f*u,p.eraser())}
        if(i==null) {if(p.design.mark)p.leaf(p.w/2,top+inside/2,28*u)}
        else if(i.value.long) {val wide=room(top+4*u);p.passage(i,(p.w-wide)/2,top,wide,inside,15*u*p.scale,true)}
        else {
            val name=if(i.slot in setOf(LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.CITY)) "" else i.value.label
            val over=if(name.isEmpty()) 0f else p.sized(11.5f*p.small,room(top+2*u)) {p.width(name,it,Role.LABEL)};val named=if(name.isEmpty()) 0f else p.height(over,name,Role.LABEL)
            val size=min(p.sized(27*u*min(p.scale,1.12f),room(top+named+4*u)) {p.width(i.value,it)},(inside-named)/p.height(i.value,1f));var y=top+(inside-named-p.height(i.value,size))/2
            if(name.isNotEmpty()) {p.line(name,over,(p.w-p.width(name,over,Role.LABEL))/2,y+p.up(over,name,Role.LABEL),p.color(.82f,i.id),Role.LABEL);y+=named}
            p.line(i.value,size,(p.w-p.width(i.value,size))/2,y+p.up(i.value,size),p.color(1f,i.id))
        }
        // Its two ends, by the sun that sets and the one that comes.
        val base=p.h-footH+p.up(foot,dusk);val s=foot
        p.sign("sunset",p.left(0f,s)+s/2,base-s*.34f,s*1.1f,p.color(.8f));p.line(dusk,s,p.left(s*1.35f,p.width(dusk,s)),base,p.color())
        val w=p.width(dawn,s);p.sign("dawn",p.left(p.w-w-s*1.35f,s)+s/2,base-s*.34f,s*1.1f,p.color(.8f));p.line(dawn,s,p.left(p.w-w,w),base,p.color())
        if(p.design.mark && i!=null)p.leaf(p.w/2,base-s*.34f,foot*1.05f,accent=true)
    }

    // ── The last seven days, each with its five prayers: full where one is recorded, open where it is not, a line on a day of excuse

    private fun week(p: LockPen) {
        val u=p.unit;val i=p.items.firstOrNull();val days=p.data.week;val letter=9*u;val foot=p.height(letter,"ا",Role.LABEL);val gap=2.8f*u
        val side=(p.h-foot-gap*5)/5;val between=gap*(if(i==null) 1.5f else 1.2f);val cell=if(i==null) (p.w-between*6)/7 else side;val whole=cell*7+between*6;val from=if(i==null) 0f else p.w-whole
        days.forEachIndexed {d,(name,marks)->
            val x=p.left(from+d*(cell+between),cell)
            marks.forEachIndexed {q,m->
                val y=q*(side+gap);val k=side*.32f
                when(m) {
                    LockWeekMark.PRAYED->p.c.drawRoundRect(x,y,x+cell,y+side,k,k,p.fill(p.color(1f,accent=true)))
                    LockWeekMark.OPEN->p.c.drawRoundRect(x,y,x+cell,y+side,k,k,p.fill(p.color(.24f)))
                    LockWeekMark.AHEAD->{val e=.55f*u;p.c.drawRoundRect(x+e,y+e,x+cell-e,y+side-e,k,k,p.stroke(p.color(.5f),1.1f*u))}
                    LockWeekMark.EXCUSED->{val t=1.1f*u;p.c.drawRoundRect(x,y+side/2-t,x+cell,y+side/2+t,t,t,p.fill(p.color(.5f)))}
                }
            }
            val s=p.sized(letter,cell+gap) {p.width(name,it,Role.LABEL)};p.line(name,s,x+(cell-p.width(name,s,Role.LABEL))/2,p.h-foot+p.up(letter,"ا",Role.LABEL),p.color(if(d==6) 1f else .72f),Role.LABEL)
        }
        if(i==null)return
        val room=p.w-whole-10*u
        if(i.value.long) {p.passage(i,p.left(0f,room),0f,room,p.h,13*u*p.scale);return}
        val size=p.sized(28*u*p.scale,room) {p.width(i.value,it)};val name=if(i.slot in setOf(LockSlot.HIJRI,LockSlot.WEEKDAY,LockSlot.CITY)) "" else i.value.label
        val (a,b)=if(p.width(name,11*p.small,Role.LABEL)<=room) name to "" else p.folded(name);val rows=listOf(a,b).filter {it.isNotEmpty()}
        val note=if(rows.isEmpty()) 0f else p.sized(11*p.small,room) {s->rows.maxOf {p.width(it,s,Role.LABEL)}};val leaf=if(p.design.mark) 17*u else 0f;val main=p.height(i.value,size)
        var y=(p.h-leaf-main-note*1.24f*rows.size)/2
        fun at(w: Float)=p.left(if(p.centered) (room-w)/2 else 0f,w)
        if(p.design.mark) {p.leaf(at(12*u)+6*u,y+7.5f*u,15*u);y+=leaf}
        p.line(i.value,size,at(p.width(i.value,size)),y+p.up(i.value,size),p.color(1f,i.id),if(p.centered) 0 else -1);y+=main
        rows.forEach {p.line(it,note,at(p.width(it,note,Role.LABEL)),y+note*.96f,p.color(.8f,i.id),Role.LABEL);y+=note*1.24f}
    }
}
