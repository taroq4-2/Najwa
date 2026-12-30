package org.najwa.app.platform

import android.appwidget.AppWidgetManager
import android.content.Context
import android.util.TypedValue
import android.view.View
import android.view.ViewGroup
import android.widget.Chronometer
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView

/**
 * A widget is drawn by the launcher, where words too long for their place are cut to «…»: a long city, a prayer's name in
 * Bengali, or a larger font. It is laid out here first at the size it will have, and whatever would be cut is made smaller.
 */
object WidgetFit {
    private const val LEAST=.5f
    /** What a low place can do without: the rest is one touch away. */
    private val EXTRAS=listOf(org.najwa.app.R.id.quick_note,org.najwa.app.R.id.log_footer,org.najwa.app.R.id.tasbeeh_open,org.najwa.app.R.id.widget_compact_footer)
    /** Words that are cut in [root]: lines dropped, or an ellipsis. A counting clock is never one. */
    fun cut(root: View): List<TextView> = words(root).filter {v->val l=v.layout;l!=null && v.width>0 && ((0 until l.lineCount).any {l.getEllipsisCount(it)>0} || l.lineCount>v.maxLines || low(v))}
    /** Taller than the place it was given. */
    private fun low(v: TextView)=v.layout.let {l->l.getLineBottom(minOf(l.lineCount,v.maxLines)-1)>v.height-v.compoundPaddingTop-v.compoundPaddingBottom+v.textSize*.3f}
    private fun clocks(root: View)=buildList<TextView> {walk(root) {if(it is Chronometer)add(it)}}
    private fun words(root: View)=buildList {walk(root) {if(it !is Chronometer && it.text.isNotEmpty() && it.layout!=null)add(it)}}
    private fun walk(v: View,take: (TextView)->Unit) {
        if(v.visibility!=View.VISIBLE)return
        if(v is TextView)take(v) else if(v is ViewGroup)for(i in 0 until v.childCount)walk(v.getChildAt(i),take)
    }
    private fun beside(v: TextView): List<TextView> {
        val row=v.parent as? android.widget.LinearLayout ?: return emptyList()
        // A row inside a row, as in the heading of the day card: the city stands in the outer one.
        return listOfNotNull(row,row.parent as? android.widget.LinearLayout).filter {it.orientation==android.widget.LinearLayout.HORIZONTAL}
            .flatMap {r->(0 until r.childCount).map(r::getChildAt)}.filterIsInstance<TextView>().filter {it!==v && it !is Chronometer && it.visibility==View.VISIBLE}
    }
    /** Every part is measured anew: RemoteViews draws outside a window, where asking once is not passed up. */
    private fun again(v: View) {v.forceLayout();if(v is ViewGroup)for(i in 0 until v.childCount)again(v.getChildAt(i))}
    fun laid(context: Context,v: RemoteViews,width: Int,height: Int): View {
        val dp=context.resources.displayMetrics.density
        return v.apply(context,FrameLayout(context)).also {place(it,(width*dp).toInt(),(height*dp).toInt())}
    }
    private fun place(v: View,w: Int,h: Int) {
        v.measure(View.MeasureSpec.makeMeasureSpec(w,View.MeasureSpec.EXACTLY),View.MeasureSpec.makeMeasureSpec(h,View.MeasureSpec.EXACTLY));v.layout(0,0,v.measuredWidth,v.measuredHeight)
    }
    fun fit(context: Context,v: RemoteViews,width: Int,height: Int): RemoteViews=v.also {
        if(width<=0 || height<=0)return@also
        runCatching {
            val root=laid(context,v,width,height);val dp=context.resources.displayMetrics.density
            val first=HashMap<Int,Float>();val now=HashMap<Int,Float>()
            val size=(width*dp).toInt() to (height*dp).toInt()
            for(round in 0..12) {
                val tight=cut(root);if(tight.isEmpty())break
                val low=tight.filter(::low)
                // Words that are small already and still cut are pressed by what stands beside them, such as a long city.
                val all=(tight+tight.filter {(now[it.id] ?: 1f)<.85f}.flatMap(::beside)+(if(low.isEmpty()) emptyList() else words(root)+clocks(root))).distinct().filter {it.id!=View.NO_ID && (now[it.id] ?: 1f)>LEAST}
                if(all.isEmpty())break
                all.forEach {t->
                    val whole=first.getOrPut(t.id) {t.textSize};val scale=((now[t.id] ?: 1f)*.92f).coerceAtLeast(LEAST);now[t.id]=scale
                    t.setTextSize(TypedValue.COMPLEX_UNIT_PX,whole*scale)
                }
                // In a low place the note under the words gives them its room.
                if(round>0)EXTRAS.filter {id->low.isNotEmpty() || tight.any {it.id==id} && (now[id] ?: 1f)<.8f}.forEach {id->root.findViewById<View>(id)?.takeIf {it.visibility==View.VISIBLE}?.let {it.visibility=View.GONE;v.setViewVisibility(id,View.GONE)}}
                again(root);place(root,size.first,size.second)
            }
            // «5:44 · Iqama 5:49» in a narrow place: the first of the two, whole.
            cut(root).filter {it.id==org.najwa.app.R.id.widget_time && " · " in it.text}.forEach {t->t.text=t.text.toString().substringBefore(" · ");v.setTextViewText(t.id,t.text);now[t.id]=.9f;t.setTextSize(TypedValue.COMPLEX_UNIT_PX,first.getValue(t.id)*.9f);again(root);place(root,size.first,size.second);if(cut(root).any {it.id==t.id})now[t.id]=.7f}
            // Too low even for that: the count to the prayer says it.
            cut(root).filter {it.id==org.najwa.app.R.id.widget_time && low(it)}.forEach {v.setViewVisibility(it.id,View.GONE);it.visibility=View.GONE;again(root);place(root,size.first,size.second)}
            // A long verse in a small place: its opening, up to a whole word, and a touch opens the rest.
            cut(root).filter {it.id==org.najwa.app.R.id.quick_text}.forEach {t->
                val l=t.layout;var rows=0
                while(rows<minOf(l.lineCount,t.maxLines) && l.getLineBottom(rows)<=t.height-t.compoundPaddingTop-t.compoundPaddingBottom)rows++
                val end=l.getLineEnd((rows-1).coerceAtLeast(0)).coerceAtMost(t.text.length);var words=t.text.subSequence(0,end).trim().split(' ')
                while(words.size>2) {
                    words=words.dropLast(1);t.text=words.joinToString(" ")+" …";again(root);place(root,size.first,size.second)
                    if(cut(root).none {it===t})break
                }
                v.setTextViewText(t.id,t.text)
            }
            now.forEach {(id,scale)->v.setTextViewTextSize(id,TypedValue.COMPLEX_UNIT_PX,first.getValue(id)*scale*.97f)}
        }
    }
    /** At the narrowest and lowest of the places [ids] have on the launcher. */
    fun fit(context: Context,v: RemoteViews,ids: IntArray): RemoteViews {
        val all=AppWidgetManager.getInstance(context).let {m->ids.map(m::getAppWidgetOptions)}
        val w=all.mapNotNull {it.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).takeIf {n->n>0}}.minOrNull() ?: return v
        val h=all.mapNotNull {it.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).takeIf {n->n>0}}.minOrNull() ?: return v
        return fit(context,v,w,h)
    }
}
