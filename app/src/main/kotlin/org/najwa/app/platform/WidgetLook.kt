package org.najwa.app.platform

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews
import org.najwa.app.R
import org.najwa.core.suggestedMethod
import org.najwa.core.widgetPrayer
import java.time.Instant
import org.najwa.core.Accent
import org.najwa.core.Preferences
import org.najwa.core.WidgetTheme

/**
 * How one widget is to look, when it is to look other than the rest: what is null follows the widgets' own page. [second]: it tells
 * the times of the second city, as for one whose family is in another land.
 */
data class WidgetLook(val theme: WidgetTheme?=null,val opacity: Int?=null,val accent: Accent?=null,val second: Boolean=false) {
    val plain get()=this==WidgetLook()
    /** The settings as this widget sees them. */
    fun on(p: Preferences): Preferences {
        val city=if(second && p.secondCity!=null) p.elsewhere(p.secondCity!!) else p
        return city.copy(widgetTheme=theme ?: p.widgetTheme,widgetOpacity=opacity ?: p.widgetOpacity,accent=accent ?: p.accent,
            // The changing dhikr has a colour of its own; one chosen for this widget is nearer.
            dhikr=if(accent!=null) p.dhikr.copy(accent=accent) else p.dhikr)
    }
}

/** The settings for another city: its own method where its country has one, and none of what was measured for this one. */
fun Preferences.elsewhere(city: org.najwa.core.City)=copy(city=city,method=if(city.countryCode!=this.city.countryCode) suggestedMethod(city.countryCode) ?: method else method,
    offsets=emptyMap(),elevation=0,activeMosque=null,iqamaClock=emptyMap(),showIqamaCountdown=false,autoSilent=false)

/** Every kind of widget, once: its class, its name, its sign, and what may be chosen for it. */
enum class WidgetKind(val cls: Class<*>,val title: Int,val glyph: String,/** Tells the times of a city. */ val city: Boolean=false,/** Has a card behind it to see through. */ val card: Boolean=true) {
    DAY(DayWidget::class.java,R.string.widget_day_label,"sun"),DESIGN(LockWidget::class.java,R.string.lock_widget_name_23,"palette"),
    DHIKR(DhikrWidget::class.java,R.string.dhikr_widget_name_23,"repeat"),HASANAT(HasanatWidget::class.java,R.string.lock_slot_hasanat_23,"star"),
    NOW(NowWidget::class.java,R.string.widget_now_title,"clocktime"),ADHKAR(AdhkarWidget::class.java,R.string.widget_adhkar_title,"beads"),
    VERSE(VerseWidget::class.java,R.string.widget_verse_title,"quote"),PRAYER(PrayerWidget::class.java,R.string.widget_desc_prayer,"mosque",city=true),
    TIMES(PrayerListWidget::class.java,R.string.widget_desc_list,"list",city=true),CLEAR(MinimalWidget::class.java,R.string.widget_desc_minimal,"timer",city=true,card=false),
    QURAN(QuranWidget::class.java,R.string.widget_desc_quran,"mushaf"),LOG(PrayerLogWidget::class.java,R.string.widget_log_label,"check"),
    TASBEEH(TasbeehWidget::class.java,R.string.widget_desc_tasbeeh,"target"),
    /** Dressed in its own editor. */ BOARD(CanvasWidget::class.java,R.string.canvas_widget_23,"pencil",card=false);
    /** The very widget, drawn at [w] by [h] with the settings [q] it would wear. */
    fun draw(context: Context,id: Int,q: Preferences,now: Instant,w: Int,h: Int): RemoteViews {
        if(q.hideDetails && this!=VERSE && this!=DHIKR && this!=DESIGN && this!=PRAYER && this!=CLEAR && this!=BOARD)return QuickWidgets.veiled(context,q)
        fun next()=widgetPrayer(now,q,WorshipDay.log(context))
        val v=when(this) {
            DAY->DayWidget.render(context,q,now,h);DHIKR->return DhikrWidget.view(context,q,/* what stands on the screen stays its own */ 0,w.toFloat(),h.toFloat(),now,false)
            DESIGN->{val worn=LockPlace.widget(context,id);val d=LockPlace.design(q,worn.design);val data=LockData.of(context,d,now,q);return LockWidget.view(context,q,8000+id*4,worn.shape,data.worn(d),data,w.toFloat(),h.toFloat())}
            BOARD->{val d=CanvasWidget.board(context,id);return CanvasWidget.view(context,7000+id,d,CanvasArt.data(context,d,now,q),w.toFloat(),h.toFloat())}
            HASANAT->QuickWidgets.hasanat(context,q);NOW->QuickWidgets.now(context,q);ADHKAR->QuickWidgets.adhkar(context,q);VERSE->QuickWidgets.verse(context,q)
            PRAYER->PrayerWidget.views(context,q,now,w,h);TIMES->PrayerWidget.listViews(context,q,now,next(),widgetColors(context,q));CLEAR->PrayerWidget.minimalViews(context,q,now,next(),q.widgetTheme==WidgetTheme.LIGHT)
            QURAN->QuranWidget.views(context,q);LOG->PrayerLogWidget.views(context,q);TASBEEH->TasbeehWidget.views(context,q)
        }
        return WidgetFit.fit(context,v,w,h)
    }
    fun ids(context: Context): IntArray=runCatching {AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context,cls))}.getOrDefault(IntArray(0))
    companion object {
        fun of(context: Context,id: Int)=entries.firstOrNull {id in it.ids(context)}
        /** Those that stand on the phone's screens now. */
        fun placed(context: Context)=entries.flatMap {k->k.ids(context).sorted().map {it to k}}
    }
}

/** The looks chosen on this phone, each by the number the system gave its widget. */
object WidgetLooks {
    private fun store(context: Context)=context.applicationContext.getSharedPreferences("widget_looks",Context.MODE_PRIVATE)
    fun read(context: Context,id: Int): WidgetLook {
        val t=store(context).getString("w$id",null)?.split('|') ?: return WidgetLook()
        return WidgetLook(WidgetTheme.entries.firstOrNull {it.name==t.getOrNull(0)},t.getOrNull(1)?.toIntOrNull()?.coerceIn(0,100),Accent.entries.firstOrNull {it.name==t.getOrNull(2)},t.getOrNull(3)=="2")
    }
    fun write(context: Context,id: Int,l: WidgetLook) {
        store(context).edit().run {if(l.plain) remove("w$id") else putString("w$id",listOf(l.theme?.name.orEmpty(),l.opacity?.toString().orEmpty(),l.accent?.name.orEmpty(),if(l.second) "2" else "").joinToString("|"))}.commit()
    }
    /** What was taken off the screen leaves nothing behind. */
    fun tidy(context: Context) {
        val kept=store(context).all.keys;if(kept.isEmpty())return
        val here=WidgetKind.placed(context).map {"w${it.first}"}.toSet();val gone=kept-here;if(gone.isNotEmpty())store(context).edit().run {gone.forEach(::remove);apply()}
    }
    /** [ids] by their looks, so that those that look alike are drawn once. */
    fun each(context: Context,p: Preferences,ids: IntArray,draw: (Preferences,IntArray)->Unit) {
        ids.groupBy {read(context,it)}.forEach {(look,some)->runCatching {draw(look.on(p),some.toIntArray())}}
    }
}
