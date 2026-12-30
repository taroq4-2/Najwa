package org.najwa.app.platform

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import org.najwa.app.MainActivity
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.core.DhikrTap
import org.najwa.core.NajwaLink
import org.najwa.core.Preferences
import org.najwa.core.key
import org.najwa.core.loves
import org.najwa.core.loving
import java.time.Instant

/** Adhkar that change by themselves, as many and as often as the person chose; a touch brings another, counts it, or opens it. */
class DhikrWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {runPrayerWork {update(context)}}
    override fun onAppWidgetOptionsChanged(context: Context,manager: AppWidgetManager,id: Int,options: Bundle) {runPrayerWork {update(context)}}
    override fun onReceive(context: Context,intent: Intent) {
        val words=intent.getStringExtra("words").orEmpty()
        when(intent.action) {
            TICK -> runPrayerWork {update(context)}
            // A quick second touch still carries the words before it: it brings nothing more, and counts nothing unseen.
            NEXT -> runPrayerWork {
                val p=PreferencesStore(context).read()
                if(words==lastShown(context,intent.getIntExtra("id",0)))DhikrNow.next(context,p)
                update(context)
            }
            COUNT -> runPrayerWork {
                val touch=DhikrNow.say(context,PreferencesStore(context).read(),words)
                if(AdhkarLook.read(context).haptics && touch!=DhikrNow.Touch.NOTHING)CountTouch.felt(context,touch==DhikrNow.Touch.COMPLETE)
                update(context)
                if(touch==DhikrNow.Touch.COMPLETE) {DaySnapshot.invalidate();QuickWidgets.update(context);DayWidget.update(context)}
                TasbeehWidget.update(context)
            }
            LOVE -> runPrayerWork {
                // What the heart becomes, so that a touch sent twice changes nothing.
                (context.applicationContext as? NajwaApplication)?.runtime?.let {r->r.update(r.preferences.let {it.copy(dhikr=it.dhikr.loving(words,intent.getBooleanExtra("on",true)))})}
                update(context)
            }
            else -> super.onReceive(context,intent)
        }
    }
    companion object {
        private const val TICK="org.najwa.widget.DHIKR_TICK"
        private const val NEXT="org.najwa.widget.DHIKR_NEXT"
        private const val COUNT="org.najwa.widget.DHIKR_COUNT"
        private const val LOVE="org.najwa.widget.DHIKR_LOVE"
        private const val FLAGS=PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        private fun component(context: Context)=ComponentName(context,DhikrWidget::class.java)
        fun ids(context: Context): IntArray=runCatching {AppWidgetManager.getInstance(context).getAppWidgetIds(component(context))}.getOrDefault(IntArray(0))
        private fun store(context: Context)=context.getSharedPreferences("dhikr_widget",Context.MODE_PRIVATE)
        private fun lastShown(context: Context,id: Int)=store(context).getString("shown_$id",null)
        private fun tick(context: Context)=PendingIntent.getBroadcast(context,870,Intent(context,DhikrWidget::class.java).setAction(TICK),FLAGS)

        fun update(context: Context) {
            runCatching {
                val manager=AppWidgetManager.getInstance(context);val ids=ids(context);val alarm=context.getSystemService(AlarmManager::class.java)
                if(ids.isEmpty()) {alarm.cancel(tick(context));return}
                val p=PreferencesStore(context).read();val now=Instant.now()
                ids.forEach {id->manager.updateAppWidget(id,views(context,WidgetLooks.read(context,id).on(p),id,manager.getAppWidgetOptions(id),now))}
                // Never wakes a sleeping phone: the turn that passed in the dark is taken as the screen lights.
                val at=DhikrNow.changeAfter(context,p,now).toEpochMilli()
                if(Build.VERSION.SDK_INT<31 || alarm.canScheduleExactAlarms())alarm.setExact(AlarmManager.RTC,at,tick(context)) else alarm.set(AlarmManager.RTC,at,tick(context))
            }
        }

        private fun views(context: Context,p: Preferences,id: Int,options: Bundle,now: Instant): RemoteViews {
            // On the phone's Lock Screen it is there for others to read.
            val locked=options.getInt(AppWidgetManager.OPTION_APPWIDGET_HOST_CATEGORY,0)==AppWidgetProviderInfo.WIDGET_CATEGORY_KEYGUARD
            fun one(w: Float,h: Float)=view(context,p,id,w.coerceIn(110f,520f),h.coerceIn(80f,520f),now,locked)
            if(Build.VERSION.SDK_INT>=31) {
                @Suppress("DEPRECATION") val sizes=options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES).orEmpty().distinct().take(2)
                if(sizes.isNotEmpty())return RemoteViews(sizes.associateWith {one(it.width,it.height)})
            }
            val narrow=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,250).toFloat();val wide=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,320).toFloat()
            val low=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,110).toFloat();val high=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,150).toFloat()
            return RemoteViews(one(wide,low),one(narrow,high))
        }

        /** The widget drawn whole, with the places a finger can touch laid over it. */
        fun view(context: Context,p: Preferences,id: Int,w: Float,h: Float,now: Instant,locked: Boolean): RemoteViews {
            val strings=context.prayerLanguage();val plan=if(locked) DhikrNow.forAll(p) else p.dhikr
            val look=DhikrArt.Look(strings,plan,p,widgetColors(context,p).light);val shape=DhikrShape.of(w,h)
            val moment=DhikrNow.moment(context,p,now);val tap=DhikrNow.tap(p)
            val d=DhikrNow.shown(context,p,plan,now,w,h,moment=moment)
            val said=if(tap==DhikrTap.COUNT) DhikrNow.said(context,d,moment,plan,WorshipDay.today(context,now)) else null
            store(context).edit().putString("shown_$id",d.text).apply()
            val v=RemoteViews(context.packageName,R.layout.dhikr_widget)
            val corner=if(Build.VERSION.SDK_INT>=31) context.resources.run {getDimension(android.R.dimen.system_app_widget_background_radius)/displayMetrics.density} else 22f
            v.setImageViewBitmap(R.id.dhikr_art,DhikrArt.widget(look,d,w,h,said,corner=corner,density=context.resources.displayMetrics.density))
            val center=plan.align==org.najwa.core.LockAlign.CENTER
            v.setInt(R.id.dhikr_foot,"setLayoutDirection",if(if(center) look.rtl else DhikrType.isRtl(d.text)) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
            fun code(n: Int)=9000+id*8+n
            fun send(action: String,n: Int,more: Intent.()->Unit={})=PendingIntent.getBroadcast(context,code(n),Intent(context,DhikrWidget::class.java).setAction(action).putExtra("words",d.text).putExtra("id",id).apply(more),FLAGS)
            val open=PendingIntent.getActivity(context,code(0),Intent(context,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse(NajwaLink.dhikr(d.key)))
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS)
            val next=send(NEXT,1);val count=send(COUNT,2)
            val spoken=DhikrArt.spoken(strings,d,plan)
            v.setContentDescription(R.id.dhikr_words,if(said==null) spoken else spoken+". "+strings.say(R.string.day_of_five,Counts.format(context,said.count.toLong()),Counts.format(context,said.target.toLong())))
            v.setOnClickPendingIntent(R.id.dhikr_words,when(tap) {DhikrTap.NEXT->next;DhikrTap.COUNT->if(said!=null) count else open;DhikrTap.OPEN->open})
            // Whatever a touch on the words does, the source beneath them opens the dhikr's own page.
            v.setOnClickPendingIntent(R.id.dhikr_open,open);v.setContentDescription(R.id.dhikr_open,strings.say(R.string.dhikr_open_this_23))
            val ring=said!=null && shape!=DhikrShape.LARGE
            v.setViewVisibility(R.id.dhikr_ring,if(ring)View.VISIBLE else View.GONE)
            v.setViewVisibility(R.id.dhikr_leaf,if(!ring && plan.showMark && shape!=DhikrShape.LARGE)View.VISIBLE else View.GONE)
            if(ring) {v.setOnClickPendingIntent(R.id.dhikr_ring,count);v.setContentDescription(R.id.dhikr_ring,strings.say(R.string.dhikr_count_it_23))}
            val on=plan.loves(d)
            v.setViewVisibility(R.id.dhikr_heart,if(shape==DhikrShape.SMALL)View.GONE else View.VISIBLE)
            v.setOnClickPendingIntent(R.id.dhikr_heart,send(LOVE,3) {putExtra("on",!on)});v.setContentDescription(R.id.dhikr_heart,strings.say(if(on)R.string.dhikr_unlove_23 else R.string.dhikr_love_23))
            v.setOnClickPendingIntent(R.id.dhikr_next,next);v.setContentDescription(R.id.dhikr_next,strings.say(R.string.dhikr_next_23))
            return v
        }
    }
}
