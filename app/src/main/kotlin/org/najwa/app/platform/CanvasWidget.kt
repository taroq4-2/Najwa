package org.najwa.app.platform

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** A board of the person's own making, on the home screen and on the lock screens that take widgets. */
class CanvasWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {runPrayerWork {draw(context)}}
    override fun onAppWidgetOptionsChanged(context: Context,manager: AppWidgetManager,id: Int,options: Bundle) {runPrayerWork {draw(context)}}
    override fun onDeleted(context: Context,ids: IntArray) {CanvasStore.forget(context,ids)}
    override fun onReceive(context: Context,intent: Intent) {if(intent.action==TICK)runPrayerWork {draw(context)} else super.onReceive(context,intent)}
    companion object {
        private const val TICK="org.najwa.widget.BOARD_TICK"
        private val worker=Executors.newSingleThreadScheduledExecutor {r->Thread(r,"najwa-board").apply {isDaemon=true}}
        private val pending=AtomicBoolean(false)
        private fun component(context: Context)=ComponentName(context,CanvasWidget::class.java)
        fun ids(context: Context): IntArray=runCatching {AppWidgetManager.getInstance(context).getAppWidgetIds(component(context))}.getOrDefault(IntArray(0))
        private fun tick(context: Context)=PendingIntent.getBroadcast(context,890,Intent(context,CanvasWidget::class.java).setAction(TICK),LockWidget.FLAGS)
        fun requestPin(context: Context)=runCatching {val m=AppWidgetManager.getInstance(context);m.isRequestPinAppWidgetSupported && m.requestPinAppWidget(component(context),null,null)}.getOrDefault(false)
        /** Soon, and once for a burst of changes. */
        fun update(context: Context) {
            val app=context.applicationContext
            if(pending.compareAndSet(false,true))worker.schedule({pending.set(false);draw(app)},250,TimeUnit.MILLISECONDS)
        }
        @Synchronized fun draw(context: Context) {
            val ids=ids(context);val alarm=context.getSystemService(AlarmManager::class.java)
            if(ids.isEmpty()) {runCatching {alarm.cancel(tick(context))};return}
            val p=PreferencesStore(context).read();val now=Instant.now();val changes=mutableListOf<Instant>();val manager=AppWidgetManager.getInstance(context)
            ids.forEach {id->runCatching {
                val d=board(context,id);val q=WidgetLooks.read(context,id).on(p);val data=CanvasArt.data(context,d,now,q)
                manager.updateAppWidget(id,views(context,id,manager.getAppWidgetOptions(id),d,data));changes+=data.nextChange(CanvasArt.asDesign(d))
            }}
            // Never wakes a sleeping phone: what changed in the dark is drawn as the screen lights.
            changes.minOrNull()?.toEpochMilli()?.let {at->runCatching {if(Build.VERSION.SDK_INT<31 || alarm.canScheduleExactAlarms())alarm.setExact(AlarmManager.RTC,at,tick(context)) else alarm.set(AlarmManager.RTC,at,tick(context))}}
        }
        /** Until one is made, a board of Najwa's own. */
        fun board(context: Context,id: Int)=CanvasStore.worn(context,id) ?: CanvasDesign.starts()[1].second
        private fun views(context: Context,id: Int,options: Bundle,d: CanvasDesign,data: LockData): RemoteViews {
            fun one(w: Float,h: Float)=view(context,7000+id,d,data,w.coerceIn(50f,520f),h.coerceIn(40f,620f))
            if(Build.VERSION.SDK_INT>=31) {
                @Suppress("DEPRECATION") val sizes=options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES).orEmpty().distinct().take(2)
                if(sizes.isNotEmpty())return RemoteViews(sizes.associateWith {one(it.width,it.height)})
            }
            val narrow=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,250).toFloat();val wide=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,320).toFloat()
            val low=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,110).toFloat();val high=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,150).toFloat()
            return RemoteViews(one(wide,low),one(narrow,high))
        }
        fun view(context: Context,code: Int,d: CanvasDesign,data: LockData,w: Float,h: Float): RemoteViews {
            val v=RemoteViews(context.packageName,R.layout.canvas_widget);val spots=mutableListOf<CanvasArt.Spot>();val m=context.resources.displayMetrics
            v.setImageViewBitmap(R.id.canvas_art,LockArt.bitmap(w,h,m.density) {CanvasArt(context,it,d,data,spots).draw(w,h)})
            v.setContentDescription(R.id.canvas_root,CanvasArt.spoken(context,d,data))
            v.setOnClickPendingIntent(R.id.canvas_root,PendingIntent.getActivity(context,code,Intent(context,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse(CanvasArt.link(d,data))).putExtra(LaunchToken.EXTRA,LaunchToken.get(context))
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),LockWidget.FLAGS))
            val (k,dx,dy)=CanvasArt.fit(d,w,h);fun px(x: Float)=(x*m.density).toInt().coerceAtLeast(0)
            fun place(box: Int,clock: Int,s: CanvasArt.Spot?): Boolean {
                v.setViewVisibility(box,if(s==null) View.GONE else View.VISIBLE);if(s==null)return false
                val x=dx+s.x*k;v.setViewPadding(box,px(x),px(dy+s.y*k),px(w-x-s.w*k),0)
                v.setTextViewTextSize(clock,TypedValue.COMPLEX_UNIT_DIP,s.size*k);v.setTextColor(clock,s.color)
                if(Build.VERSION.SDK_INT>=31)v.setInt(clock,"setGravity",Gravity.TOP or (if(s.side<0) Gravity.LEFT else if(s.side>0) Gravity.RIGHT else Gravity.CENTER_HORIZONTAL))
                return true
            }
            val waits=spots.filter {it.until!=null}
            listOf(R.id.canvas_spot0 to R.id.canvas_count0,R.id.canvas_spot1 to R.id.canvas_count1).forEachIndexed {i,(box,clock)->val s=waits.getOrNull(i)
                if(place(box,clock,s)) {v.setChronometerCountDown(clock,true);v.setChronometer(clock,SystemClock.elapsedRealtime()+s!!.until!!.toEpochMilli()-System.currentTimeMillis(),null,true)}}
            if(place(R.id.canvas_spot2,R.id.canvas_clock,spots.firstOrNull {it.until==null})) {
                // The hour of the city whose prayers it tells, as the settings write it.
                v.setString(R.id.canvas_clock,"setTimeZone",data.zone.id);val f=if(data.prefs.hour24) "H:mm" else "h:mm"
                v.setCharSequence(R.id.canvas_clock,"setFormat12Hour",f);v.setCharSequence(R.id.canvas_clock,"setFormat24Hour",f)
            }
            return v
        }
    }
}
