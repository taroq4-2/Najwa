package org.najwa.app.platform

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.app.ui.AdhkarCategory
import org.najwa.core.NextStep
import org.najwa.core.Preferences
import org.najwa.core.PrayerStatus
import org.najwa.core.StepKind

/** The day engine's step in words (title and detail), the same on the home screen and in the widget. */
object StepText {
    fun title(strings: Context,n: NextStep): String {
        val prayer=n.prayer?.let {strings.getString(prayerNameResource(it))}.orEmpty()
        return when(n.kind) {
            StepKind.PRAYER -> strings.getString(R.string.next_prayer,prayer)
            StepKind.AFTER_PRAYER_ADHKAR -> strings.getString(R.string.next_after_prayer,prayer)
            StepKind.MORNING_ADHKAR -> strings.getString(R.string.reminder_morning_title)
            StepKind.EVENING_ADHKAR -> strings.getString(R.string.reminder_evening_title)
            StepKind.WIRD -> strings.getString(R.string.day_wird_title)
            StepKind.QADA -> strings.getString(R.string.next_qada)
            StepKind.SLEEP_ADHKAR -> strings.getString(R.string.sleep_adhkar_title)
            StepKind.LOG_PRAYERS -> strings.getString(R.string.next_log_prayers)
            StepKind.DONE -> strings.getString(R.string.next_done)
        }
    }
    fun detail(strings: Context,n: NextStep): String?=when(n.kind) {
        StepKind.PRAYER -> strings.getString(R.string.next_prayer_detail)
        StepKind.WIRD -> strings.getString(R.string.next_left,Counts.pages(strings,n.left))
        StepKind.QADA -> strings.getString(R.string.next_left,Counts.format(strings,n.left.toLong()))
        StepKind.LOG_PRAYERS -> strings.getString(R.string.next_unrecorded,Counts.format(strings,n.left.toLong()))
        StepKind.DONE -> null
        else -> strings.getString(R.string.next_left,Counts.adhkar(strings,n.left))
    }
}

/** What to do now, with a button that records the running prayer. */
class NowWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {PrayerWidget.updateAll(context)}
}

/** A short verse each day, opened in its place in the mushaf with a tap. */
class VerseWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {PrayerWidget.updateAll(context)}
}

/** The adhkar of the moment, counted with a tap on the home screen. */
class AdhkarWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {PrayerWidget.updateAll(context)}
    override fun onReceive(context: Context,intent: Intent) {
        if(intent.action!=TAP) {super.onReceive(context,intent);return}
        val category=AdhkarCategory.entries.firstOrNull {it.key==intent.getStringExtra("category")} ?: return
        val index=intent.getIntExtra("index",-1)
        runPrayerWork {
            val items=category.items()
            val before=AdhkarProgressStore.remaining(context,category.key,items.size) ?: items.map {it.count}
            // Only the dhikr that is on the screen is counted: a late tap never spills onto the next one.
            if(index<0 || index!=before.indexOfFirst {it>0})return@runPrayerWork
            val next=before.toMutableList().also {it[index]--}
            val finished=next[index]==0
            AdhkarProgressStore.saveRemaining(context,category.key,next)
            if(finished && WorshipSettingsStore.read(context).enabled)WorshipRecorder.onAdhkar(context,category.key,items,next)
            runCatching {context.getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createOneShot(if(finished) 70L else 16L,110))}
            DaySnapshot.invalidate()
            QuickWidgets.update(context)
            if(finished)DayWidget.update(context)
        }
    }
    companion object {const val TAP="org.najwa.widget.ADHKAR_TAP"}
}

/** The verse of the day: chosen from the app's own mushaf, and kept until the day turns. */
object VerseOfDay {
    data class Verse(val text: String,val reference: String,val page: Int)
    fun pick(d: Mushaf.Data,epochDay: Long): Verse {
        // Letters without their marks: a verse that fits a widget, and is more than a word.
        val short=d.verses.indices.filter {i->d.verses[i].text.count {Character.getType(it)!=Character.NON_SPACING_MARK.toInt()} in 25..110}
        val i=short[Math.floorMod(epochDay*7919L,short.size.toLong()).toInt()]
        val v=d.verses[i]
        return Verse(d.displayText(v),"${d.surahs[v.sura-1].name}: ${Mushaf.arabicDigits(v.aya)}",d.pageOf(i))
    }
    fun today(context: Context): Verse {
        val day=WorshipDay.today(context)
        val store=context.getSharedPreferences("verse-of-day",Context.MODE_PRIVATE)
        if(store.getString("day",null)==day.toString())store.getString("text",null)?.let {
            return Verse(it,store.getString("reference","").orEmpty(),store.getInt("page",1))
        }
        return pick(Mushaf.load(context),day.toEpochDay()).also {
            store.edit().putString("day",day.toString()).putString("text",it.text).putString("reference",it.reference).putInt("page",it.page).apply()
        }
    }
}

/** Draws the three small cards: they share one layout and the theme of the other widgets. */
object QuickWidgets {
    private val cards=listOf<Pair<Class<*>,(Context,Preferences)->RemoteViews>>(
        NowWidget::class.java to ::now,VerseWidget::class.java to ::verse,AdhkarWidget::class.java to ::adhkar)
    private fun ids(context: Context,cls: Class<*>)=AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context,cls))
    /** These change with the time of day, so they need the prayer widgets' clock. */
    fun present(context: Context)=runCatching {cards.any {ids(context,it.first).isNotEmpty()}}.getOrDefault(false)

    fun update(context: Context) = cards.forEach {(cls,draw)->
        runCatching {
            val ids=ids(context,cls)
            if(ids.isNotEmpty())AppWidgetManager.getInstance(context).updateAppWidget(ids,draw(context,PreferencesStore(context).read()))
        }
    }

    private const val FLAGS=PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    private fun open(context: Context,code: Int,action: String?,extra: Pair<String,Int>?=null)=PendingIntent.getActivity(context,code,
        Intent(context,MainActivity::class.java).apply {if(action!=null)setAction(action) else putExtra("open_home",true);extra?.let {putExtra(it.first,it.second)}}
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS)

    /** One card: a label and a count, the text, then a note and a button. */
    private fun card(context: Context,strings: Context,p: Preferences,label: String,text: String,note: String?,count: String?=null,button: String?=null): RemoteViews {
        val colors=widgetColors(context,p)
        val v=RemoteViews(context.packageName,R.layout.quick_widget)
        v.setInt(R.id.widget_root,"setLayoutDirection",strings.prayerLayoutDirection)
        v.setImageViewResource(R.id.quick_background,if(colors.light)R.drawable.widget_background_light else R.drawable.widget_background)
        v.setInt(R.id.quick_background,"setImageAlpha",p.widgetOpacity.coerceIn(0,100)*255/100)
        v.setTextViewText(R.id.quick_label,label);v.setTextColor(R.id.quick_label,colors.adhan)
        v.setTextViewText(R.id.quick_text,text);v.setTextColor(R.id.quick_text,colors.text)
        fun optional(id: Int,value: String?,color: Int) {
            v.setViewVisibility(id,if(value==null)View.GONE else View.VISIBLE)
            if(value!=null) {v.setTextViewText(id,value);v.setTextColor(id,color)}
        }
        optional(R.id.quick_note,note,colors.secondary);optional(R.id.quick_count,count,colors.secondary);optional(R.id.quick_button,button,colors.adhan)
        v.setInt(R.id.quick_button,"setBackgroundResource",if(colors.light)R.drawable.widget_pill_light else R.drawable.widget_pill)
        return v
    }

    fun now(context: Context,p: Preferences): RemoteViews {
        val strings=context.prayerLanguage()
        val s=DaySnapshot.get(context)
        val n=s.next
        val button=when(n.kind) {
            StepKind.DONE -> null
            StepKind.PRAYER -> strings.getString(R.string.action_prayed)
            StepKind.LOG_PRAYERS -> strings.getString(R.string.next_record)
            else -> strings.getString(R.string.next_open)
        }
        val v=card(context,strings,p,strings.getString(R.string.widget_now_title),StepText.title(strings,n),StepText.detail(strings,n),button=button)
        val open=when(n.kind) {
            StepKind.AFTER_PRAYER_ADHKAR -> open(context,262,ACTION_ADHKAR,"adhkar" to 2)
            StepKind.MORNING_ADHKAR -> open(context,262,ACTION_ADHKAR,"adhkar" to 0)
            StepKind.EVENING_ADHKAR -> open(context,262,ACTION_ADHKAR,"adhkar" to 1)
            StepKind.SLEEP_ADHKAR -> open(context,262,ACTION_ADHKAR,"adhkar" to 3)
            StepKind.WIRD -> open(context,263,ACTION_QURAN,"page" to (QuranStore.read(context).page+1).coerceIn(1,QuranStore.PAGES))
            StepKind.QADA,StepKind.LOG_PRAYERS -> open(context,264,ACTION_PRAYER_LOG)
            StepKind.PRAYER,StepKind.DONE -> open(context,265,null)
        }
        v.setOnClickPendingIntent(R.id.widget_root,open)
        val prayer=n.prayer
        v.setOnClickPendingIntent(R.id.quick_button,if(n.kind!=StepKind.PRAYER || prayer==null) open
            else PendingIntent.getBroadcast(context,266,Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.MARK_PRAYED)
                .putExtra("prayer",prayer.name).putExtra("status",PrayerStatus.ON_TIME.name)
                .putExtra("eventAt",s.date.atTime(12,0).atZone(p.city.zoneId).toInstant().toEpochMilli()),FLAGS))
        return v
    }

    fun verse(context: Context,p: Preferences): RemoteViews {
        val strings=context.prayerLanguage()
        val verse=VerseOfDay.today(context)
        val v=card(context,strings,p,strings.getString(R.string.widget_verse_title),verse.text,"[${verse.reference}]")
        v.setOnClickPendingIntent(R.id.widget_root,open(context,267,ACTION_QURAN,"page" to verse.page))
        return v
    }

    fun adhkar(context: Context,p: Preferences): RemoteViews {
        val strings=context.prayerLanguage()
        val s=DaySnapshot.get(context)
        val category=when {
            s.next.kind==StepKind.SLEEP_ADHKAR -> AdhkarCategory.SLEEP
            s.adhkarNow==StepKind.MORNING_ADHKAR -> AdhkarCategory.MORNING
            else -> AdhkarCategory.EVENING
        }
        val items=category.items()
        val left=AdhkarProgressStore.remaining(context,category.key,items.size) ?: items.map {it.count}
        val i=left.indexOfFirst {it>0}
        val done=strings.getString(R.string.day_of_five,Counts.format(context,left.count {it==0}.toLong()),Counts.format(context,items.size.toLong()))
        val title=strings.getString(category.title)
        val open=open(context,269,ACTION_ADHKAR,"adhkar" to category.ordinal)
        val v=if(i<0)card(context,strings,p,title,strings.getString(R.string.adhkar_done_title,title),strings.getString(R.string.adhkar_done_text),done)
            else card(context,strings,p,title,items[i].text,items[i].source,done,Counts.format(context,left[i].toLong()))
        // The text and the number count; the title opens the page.
        if(i>=0) {
            v.setTextViewTextSize(R.id.quick_text,TypedValue.COMPLEX_UNIT_SP,14f)
            v.setTextViewTextSize(R.id.quick_button,TypedValue.COMPLEX_UNIT_SP,20f)
            val tap=PendingIntent.getBroadcast(context,268,Intent(context,AdhkarWidget::class.java).setAction(AdhkarWidget.TAP)
                .putExtra("category",category.key).putExtra("index",i),FLAGS)
            v.setOnClickPendingIntent(R.id.quick_button,tap);v.setOnClickPendingIntent(R.id.quick_text,tap)
        }
        v.setOnClickPendingIntent(R.id.widget_root,open)
        return v
    }
}
