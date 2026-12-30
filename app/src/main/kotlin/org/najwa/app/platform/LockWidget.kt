package org.najwa.app.platform

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.min

/** The person's own design on the home screen, and on the lock screen of the phones that take widgets there. */
class LockWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {runPrayerWork {draw(context)}}
    override fun onAppWidgetOptionsChanged(context: Context,manager: AppWidgetManager,id: Int,options: Bundle) {runPrayerWork {draw(context)}}
    override fun onDeleted(context: Context,ids: IntArray) {LockPlace.forget(context,ids)}
    override fun onReceive(context: Context,intent: Intent) {
        when(intent.action) {
            TICK->runPrayerWork {draw(context)}
            // Swiped away: it stays away for the rest of the day.
            AWAY->runPrayerWork {LockNotice.away(context)}
            else->super.onReceive(context,intent)
        }
    }
    companion object {
        private const val TICK="org.najwa.widget.DESIGN_TICK"
        internal const val AWAY="org.najwa.widget.DESIGN_AWAY"
        internal const val FLAGS=PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        private val worker=Executors.newSingleThreadScheduledExecutor {r->Thread(r,"najwa-design").apply {isDaemon=true}}
        private val pending=AtomicBoolean(false)
        private fun component(context: Context)=ComponentName(context,LockWidget::class.java)
        fun ids(context: Context): IntArray=runCatching {AppWidgetManager.getInstance(context).getAppWidgetIds(component(context))}.getOrDefault(IntArray(0))
        private fun tick(context: Context)=PendingIntent.getBroadcast(context,880,Intent(context,LockWidget::class.java).setAction(TICK),FLAGS)
        fun requestPin(context: Context)=runCatching {val m=AppWidgetManager.getInstance(context);m.isRequestPinAppWidgetSupported && m.requestPinAppWidget(component(context),null,null)}.getOrDefault(false)

        /** Soon, and once for a burst of changes. */
        fun update(context: Context) {
            val app=context.applicationContext
            if(pending.compareAndSet(false,true))worker.schedule({pending.set(false);draw(app)},250,TimeUnit.MILLISECONDS)
        }
        /** Now, on this thread: a receiver may end as soon as it returns. */
        @Synchronized fun draw(context: Context) {
            val ids=ids(context);val notice=LockPlace.notice(context);val alarm=context.getSystemService(AlarmManager::class.java)
            val faces=FaceWidget.ids(context)
            if(ids.isEmpty() && faces.isEmpty() && notice==null) {runCatching {alarm.cancel(tick(context))};return}
            val p=PreferencesStore(context).read();val now=Instant.now();val changes=mutableListOf<Instant>();val manager=AppWidgetManager.getInstance(context)
            ids.forEach {id->runCatching {
                if(!LockPlace.chosen(context,id))LockPlace.setWidget(context,id,LockPlace.widget(context,id))
                val worn=LockPlace.widget(context,id);val q=WidgetLooks.read(context,id).on(p);val d=LockPlace.design(p,worn.design);val data=LockData.of(context,d,now,q)
                manager.updateAppWidget(id,views(context,q,id,manager.getAppWidgetOptions(id),worn.shape,data.worn(d),data));changes+=data.nextChange(d)
            }}
            faces.forEach {(id,round)->runCatching {
                val d=LockPlace.design(p,LockPlace.face(context));val data=LockData.of(context,d,now,p);val worn=data.worn(d).copy(ground=false);val o=manager.getAppWidgetOptions(id)
                @Suppress("DEPRECATION") val size=if(Build.VERSION.SDK_INT>=31) o.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)?.firstOrNull() else null
                val w=size?.width ?: if(round) 56f else 124f;val h=size?.height ?: 56f
                manager.updateAppWidget(id,FaceWidget.view(context,id,round,worn,data,w.coerceIn(40f,520f),h.coerceIn(40f,300f)));changes+=data.nextChange(d)
            }}
            if(notice!=null)runCatching {LockNotice.show(context,p,now)?.let {changes+=it}}
            // Never wakes a sleeping phone: what changed in the dark is drawn as the screen lights.
            changes.minOrNull()?.toEpochMilli()?.let {at->runCatching {if(Build.VERSION.SDK_INT<31 || alarm.canScheduleExactAlarms())alarm.setExact(AlarmManager.RTC,at,tick(context)) else alarm.set(AlarmManager.RTC,at,tick(context))}}
        }

        private fun views(context: Context,p: Preferences,id: Int,options: Bundle,shape: LockPlace.Shape,d: LockDesign,data: LockData): RemoteViews {
            fun one(w: Float,h: Float)=view(context,p,8000+id*4,shape,d,data,w.coerceIn(60f,520f),h.coerceIn(50f,520f))
            if(Build.VERSION.SDK_INT>=31) {
                @Suppress("DEPRECATION") val sizes=options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES).orEmpty().distinct().take(2)
                if(sizes.isNotEmpty())return RemoteViews(sizes.associateWith {one(it.width,it.height)})
            }
            val narrow=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,250).toFloat();val wide=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,320).toFloat()
            val low=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,110).toFloat();val high=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,150).toFloat()
            return RemoteViews(one(wide,low),one(narrow,high))
        }
        /** The three places as the room allows: the round one alone in a small square, the line over the wide one where it is tall. */
        fun view(context: Context,p: Preferences,code: Int,shape: LockPlace.Shape,d: LockDesign,data: LockData,w: Float,h: Float): RemoteViews {
            val colors=widgetColors(context,p);val alone=shape==LockPlace.Shape.ROUND || shape==LockPlace.Shape.AUTO && w<130
            val v=RemoteViews(context.packageName,if(alone) R.layout.lock_widget_round else R.layout.lock_widget)
            v.setInt(R.id.lock_root,"setLayoutDirection",data.context.prayerLayoutDirection)
            v.setImageViewResource(R.id.lock_card,colors.card);v.setInt(R.id.lock_card,"setImageAlpha",p.widgetOpacity.coerceIn(0,100)*255/100)
            val ink=Ink(colors.text,colors.adhan)
            if(alone) {round(context,v,code,d,data,w-16,h-16,ink);return v}
            val lined=h>=134;val both=shape==LockPlace.Shape.AUTO && w>=290;val tall=h-20-(if(lined) 30 else 0)
            v.setViewVisibility(R.id.lock_line,if(lined) View.VISIBLE else View.GONE);if(lined)line(context,v,code,d,data,w-28,26f,ink)
            v.setViewVisibility(R.id.lock_round,if(both) View.VISIBLE else View.GONE);if(both)round(context,v,code,d,data,84f,tall,ink)
            wide(context,v,code,d,data,w-28-(if(both) 94 else 0),tall,ink);return v
        }

        // ── One place: its picture, the clocks that run in it, and the page it opens

        /** [night]: the ink in the dark, where the system changes it by itself. */
        class Ink(val color: Int,val accent: Int=color,val night: Int?=null)
        private class Place(val root: Int,val art: Int,val spots: List<Pair<Int,Int>>)
        private val WIDE_PLACE=Place(R.id.lock_wide,R.id.lock_wide_art,listOf(R.id.lock_wide_spot0 to R.id.lock_wide_clock0,R.id.lock_wide_spot1 to R.id.lock_wide_clock1))
        private val ROUND_PLACE=Place(R.id.lock_round,R.id.lock_round_art,listOf(R.id.lock_round_spot to R.id.lock_round_clock))
        private val LINE_PLACE=Place(R.id.lock_line,R.id.lock_line_art,listOf(R.id.lock_line_spot to R.id.lock_line_clock))

        fun wide(context: Context,v: RemoteViews,code: Int,d: LockDesign,data: LockData,w: Float,h: Float,ink: Ink,most: Float=.56f,/** Kept clear at the sides and, by half, above and below. */ clear: Float=0f) {
            val across=w-clear*2;val tall=min(h-clear,across*most)
            place(context,v,WIDE_PLACE,code,data.link(d,true),data.spoken(d,true),w,h,ink) {c,k->LockArt.wide(context,c,d,data,clear,(h-tall)/2,across,tall,k)}
        }
        fun round(context: Context,v: RemoteViews,code: Int,d: LockDesign,data: LockData,w: Float,h: Float,ink: Ink,clear: Float=0f) {
            val side=min(w,h)-clear*2;place(context,v,ROUND_PLACE,code+1,data.link(d,false),data.spoken(d,false),w,h,ink) {c,k->LockArt.round(context,c,d,data,(w-side)/2,(h-side)/2,side,k)}
        }
        fun line(context: Context,v: RemoteViews,code: Int,d: LockDesign,data: LockData,w: Float,h: Float,ink: Ink,size: Float=15f,center: Boolean=true) {
            val first=d.inline.firstOrNull {data.page(it)!=null && !data.veils(it)}
            place(context,v,LINE_PLACE,code+2,"najwa://"+(first?.let(data::page) ?: "home"),LockLine.text(d,data),w,h,ink) {c,k->LockArt.line(context,c,d,data,0f,0f,w,h,size,k,center)}
        }
        private fun place(context: Context,v: RemoteViews,at: Place,code: Int,link: String,said: String,w: Float,h: Float,ink: Ink,draw: (android.graphics.Canvas,LockInk)->Unit) {
            val live=mutableListOf<LiveSpot>();val m=context.resources.displayMetrics
            v.setImageViewBitmap(at.art,LockArt.bitmap(w,h,m.density) {draw(it,LockInk(ink.color,ink.accent,live,at.spots.size))})
            if(ink.night!=null && Build.VERSION.SDK_INT>=31)v.setColorInt(at.art,"setColorFilter",ink.color,ink.night)
            v.setContentDescription(at.root,said)
            v.setOnClickPendingIntent(at.root,PendingIntent.getActivity(context,code,Intent(context,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS))
            at.spots.forEachIndexed {i,(box,clock)->
                val s=live.getOrNull(i);v.setViewVisibility(box,if(s==null) View.GONE else View.VISIBLE);if(s==null)return@forEachIndexed
                fun px(x: Float)=(x*m.density).toInt()
                v.setViewPadding(box,px(s.x).coerceAtLeast(0),px(s.y).coerceAtLeast(0),px(w-s.x-s.width).coerceAtLeast(0),0)
                v.setTextViewTextSize(clock,TypedValue.COMPLEX_UNIT_DIP,s.size);v.setTextColor(clock,s.color)
                if(ink.night!=null && Build.VERSION.SDK_INT>=31)v.setColorInt(clock,"setTextColor",ink.color,ink.night)
                if(Build.VERSION.SDK_INT>=31)v.setInt(clock,"setGravity",Gravity.TOP or (if(s.side<0) Gravity.LEFT else if(s.side>0) Gravity.RIGHT else Gravity.CENTER_HORIZONTAL))
                v.setChronometerCountDown(clock,true);v.setChronometer(clock,SystemClock.elapsedRealtime()+s.until.toEpochMilli()-System.currentTimeMillis(),null,true)
            }
        }
    }
}

/** The wide and the round place of the design as widgets of the Galaxy lock screen, in one light colour as the phone asks. */
open class FaceWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {runPrayerWork {LockWidget.draw(context)}}
    override fun onAppWidgetOptionsChanged(context: Context,manager: AppWidgetManager,id: Int,options: Bundle) {runPrayerWork {LockWidget.draw(context)}}
    companion object {
        /** Each one that stands on the lock screen, and whether it is the round place. */
        fun ids(context: Context): List<Pair<Int,Boolean>> = listOf(FaceWide::class.java to false,FaceRound::class.java to true).flatMap {(cls,round)->
            runCatching {AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context,cls)).map {it to round}}.getOrDefault(emptyList())}
        fun view(context: Context,id: Int,round: Boolean,d: LockDesign,data: LockData,w: Float,h: Float): RemoteViews {
            val v=RemoteViews(context.packageName,if(round) R.layout.lock_face_round else R.layout.lock_face_wide);val ink=LockWidget.Companion.Ink(0xFFFFFFFF.toInt())
            v.setInt(R.id.lock_root,"setLayoutDirection",data.context.prayerLayoutDirection)
            // One row of the lock screen holds the two large values of the tall shape.
            val low=if(d.rect==LockRect.HERO && h<84) d.copy(slots=d.slots.take(2)+listOf(LockSlot.NONE,LockSlot.NONE),scale=1.3) else d
            // The phone cuts the picture itself to the round corners of the card: the margins are inside the picture.
            if(round)LockWidget.round(context,v,20000+id*4,d,data,w,h,ink,3f) else LockWidget.wide(context,v,20000+id*4,low,data,w,h,ink,1f,10f)
            return v
        }
    }
}
class FaceWide: FaceWidget()
class FaceRound: FaceWidget()

/** The design on the lock screen of every phone: one quiet notification, there only when the person asks for it. */
object LockNotice {
    private const val CHANNEL="lock_face_v1"
    private const val ID=620
    fun allowed(context: Context): Boolean {
        val m=context.getSystemService(NotificationManager::class.java)
        return (Build.VERSION.SDK_INT<33 || ContextCompat.checkSelfPermission(context,Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED) && m.areNotificationsEnabled() &&
            m.getNotificationChannel(CHANNEL)?.importance!=NotificationManager.IMPORTANCE_NONE
    }
    private fun store(context: Context)=context.getSharedPreferences("lock_place",Context.MODE_PRIVATE)
    fun update(context: Context) {store(context).edit().remove("away").apply();if(LockPlace.notice(context)==null)context.getSystemService(NotificationManager::class.java).cancel(ID);LockWidget.update(context)}
    fun away(context: Context)=store(context).edit().putString("away",WorshipDay.today(context).toString()).apply()

    /** The width a phone leaves for a notification's own drawing, beside its icon and its arrow. */
    fun room(context: Context)=(context.resources.configuration.screenWidthDp.coerceIn(300,440)-148).toFloat()

    /** When it must be drawn again; null while it is not shown. */
    fun show(context: Context,p: Preferences,now: Instant): Instant? {
        val manager=context.getSystemService(NotificationManager::class.java);val strings=context.prayerLanguage()
        // Of ordinary importance without a sound: phones leave the «silent» ones out of the lock screen.
        manager.createNotificationChannel(android.app.NotificationChannel(CHANNEL,strings.say(R.string.studio_title),NotificationManager.IMPORTANCE_DEFAULT).apply {
            description=strings.say(R.string.studio_notice_help_23);setSound(null,null);enableVibration(false);setShowBadge(false);lockscreenVisibility=NotificationCompat.VISIBILITY_PUBLIC
        })
        val d=LockPlace.design(p,LockPlace.notice(context) ?: return null)
        if(!allowed(context))return null
        val data=LockData.of(context,d,now,p)
        if(store(context).getString("away",null)==WorshipDay.today(context,now).toString())return data.nextChange(d)
        val n=build(context,d,data)
        manager.notify(ID,n);return data.nextChange(d)
    }
    fun build(context: Context,d: LockDesign,data: LockData): android.app.Notification {
        val worn=data.worn(d).copy(ground=false);val dark=context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK==Configuration.UI_MODE_NIGHT_YES
        val deep=0xFF17342B.toInt();val light=0xFFF6F4EC.toInt()
        val ink=if(Build.VERSION.SDK_INT>=31) LockWidget.Companion.Ink(deep,deep,light) else LockWidget.Companion.Ink(if(dark) light else deep)
        val room=room(context);val rtl=data.context.prayerLayoutDirection
        val small=RemoteViews(context.packageName,R.layout.lock_notice).apply {
            setInt(R.id.lock_root,"setLayoutDirection",rtl);setViewVisibility(R.id.lock_line,View.GONE)
            // Room for one line of the design: its two large values, and the round place beside them.
            val low=if(worn.rect==LockRect.HERO) worn.copy(slots=worn.slots.take(2)+listOf(LockSlot.NONE,LockSlot.NONE),scale=1.3) else worn
            LockWidget.wide(context,this,8900,low,data,room-56,46f,ink,1f);LockWidget.round(context,this,8900,worn,data,48f,46f,ink)
        }
        val large=RemoteViews(context.packageName,R.layout.lock_notice).apply {
            setInt(R.id.lock_root,"setLayoutDirection",rtl);setViewVisibility(R.id.lock_line,View.VISIBLE)
            LockWidget.line(context,this,8900,worn,data,room,26f,ink);LockWidget.wide(context,this,8900,worn,data,room-92,92f,ink,.6f);LockWidget.round(context,this,8900,worn,data,84f,92f,ink)
        }
        val title=LockLine.text(worn,data)
        return NotificationCompat.Builder(context,CHANNEL).setSmallIcon(R.drawable.ic_notification).setContentTitle(title).setContentText(data.spoken(worn,true))
            .setCustomContentView(small).setCustomBigContentView(large).setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC).setSilent(true).setOnlyAlertOnce(true).setOngoing(true).setShowWhen(false).setLocalOnly(true).setCategory(NotificationCompat.CATEGORY_STATUS)
            .setContentIntent(PendingIntent.getActivity(context,8890,Intent(context,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse(data.link(worn,true))).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),LockWidget.FLAGS))
            .setDeleteIntent(PendingIntent.getBroadcast(context,8891,Intent(context,LockWidget::class.java).setAction(LockWidget.AWAY),LockWidget.FLAGS)).build()
    }
}
