package org.najwa.app.platform

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.app.ui.AdhkarCategory
import org.najwa.core.GoalKind
import org.najwa.core.NextStep
import org.najwa.core.Preferences
import org.najwa.core.Prayer
import org.najwa.core.PrayerEvent
import org.najwa.core.PrayerStatus
import org.najwa.core.StepKind

/** The day engine's step in words (title and detail), the same on the home screen and in the widget. */
object StepText {
    /** The prayer asked about now, by the name of its day. */
    fun prayer(strings: Context,q: Prayer): String {
        val p=runCatching {WorshipDay.preferences(strings)}.getOrNull()
        return if(p!=null) strings.prayerName(PrayerEvent(q,java.time.Instant.now()),p) else strings.say(prayerNameResource(q))
    }
    fun title(strings: Context,n: NextStep): String {
        val prayer=n.prayer?.let {prayer(strings,it)}.orEmpty()
        return when(n.kind) {
            StepKind.PRAYER -> strings.say(R.string.next_prayer,prayer)
            StepKind.AFTER_PRAYER_ADHKAR -> strings.say(R.string.next_after_prayer,prayer)
            StepKind.MORNING_ADHKAR -> strings.say(R.string.reminder_morning_title)
            StepKind.EVENING_ADHKAR -> strings.say(R.string.reminder_evening_title)
            StepKind.WIRD -> strings.say(R.string.day_wird_title)
            StepKind.QADA -> strings.say(R.string.next_qada)
            StepKind.SLEEP_ADHKAR -> strings.say(R.string.sleep_adhkar_title)
            StepKind.LOG_PRAYERS -> strings.say(R.string.next_log_prayers)
            StepKind.DONE -> strings.say(R.string.next_done)
        }
    }
    fun detail(strings: Context,n: NextStep): String?=when(n.kind) {
        StepKind.PRAYER -> strings.say(R.string.next_prayer_detail)
        StepKind.WIRD -> strings.say(R.string.next_left,Counts.pages(strings,n.left))
        StepKind.QADA -> strings.say(R.string.next_left,Counts.format(strings,n.left.toLong()))
        StepKind.LOG_PRAYERS -> strings.say(R.string.next_unrecorded,Counts.format(strings,n.left.toLong()))
        StepKind.DONE -> null
        else -> strings.say(R.string.next_left,Counts.adhkar(strings,n.left))
    }
}

/** What to do now, with a button that records the running prayer. */
class NowWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {PrayerWidget.updateAll(context)}
}

/** A short verse each day, opened in its place in the mushaf with a tap; its button brings another. */
class VerseWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {PrayerWidget.updateAll(context)}
    override fun onReceive(context: Context,intent: Intent) {if(intent.action==NEXT)runPrayerWork {VerseOfDay.next(context);QuickWidgets.update(context)} else super.onReceive(context,intent)}
    companion object {const val NEXT="org.najwa.widget.VERSE_NEXT"}
}

/** The day's hasanat and what is left of its goal. */
class HasanatWidget: AppWidgetProvider() {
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
            if(AdhkarLook.read(context).haptics)CountTouch.felt(context,finished)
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
        return keep(context,day,0)
    }
    /** Another verse, for the rest of the day; tomorrow has its own. */
    fun next(context: Context): Verse {
        val day=WorshipDay.today(context);val store=context.getSharedPreferences("verse-of-day",Context.MODE_PRIVATE)
        return keep(context,day,(if(store.getString("day",null)==day.toString()) store.getInt("step",0) else 0)+1)
    }
    private fun keep(context: Context,day: java.time.LocalDate,step: Int)=pick(Mushaf.load(context),day.toEpochDay()+step*10_007L).also {
        context.getSharedPreferences("verse-of-day",Context.MODE_PRIVATE).edit().putString("day",day.toString()).putInt("step",step).putString("text",it.text).putString("reference",it.reference).putInt("page",it.page).apply()
    }
}

/** Draws the three small cards: they share one layout and the theme of the other widgets. */
object QuickWidgets {
    private val cards=listOf<Pair<Class<*>,(Context,Preferences)->RemoteViews>>(
        NowWidget::class.java to ::now,VerseWidget::class.java to ::verse,AdhkarWidget::class.java to ::adhkar,HasanatWidget::class.java to ::hasanat)
    private fun ids(context: Context,cls: Class<*>)=AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context,cls))
    /** These change with the time of day, so they need the prayer widgets' clock. */
    fun present(context: Context)=runCatching {cards.any {ids(context,it.first).isNotEmpty()}}.getOrDefault(false)

    fun update(context: Context) = cards.forEach {(cls,draw)->
        runCatching {
            val ids=ids(context,cls)
            WidgetLooks.each(context,PreferencesStore(context).read(),ids) {q,some->AppWidgetManager.getInstance(context).updateAppWidget(some,WidgetFit.fit(context,if(q.hideDetails && cls!=VerseWidget::class.java) veiled(context,q) else draw(context,q),some))}
        }
    }

    private const val FLAGS=PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    private fun open(context: Context,code: Int,action: String?,extra: Pair<String,Int>?=null)=PendingIntent.getActivity(context,code,
        Intent(context,MainActivity::class.java).apply {if(action!=null)setAction(action) else putExtra("open_home",true);extra?.let {putExtra(it.first,it.second)}}
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS)

    /** The card behind the words, as clear as was chosen. */
    internal fun back(v: RemoteViews,colors: WidgetColors,p: Preferences) {v.setImageViewResource(R.id.quick_background,colors.card);v.setInt(R.id.quick_background,"setImageAlpha",p.widgetOpacity.coerceIn(0,100)*255/100)}

    /** One card: a label and a count, the text, then a note and a button. */
    private fun card(context: Context,strings: Context,p: Preferences,label: String,text: String,note: String?,count: String?=null,button: String?=null,layout: Int=R.layout.quick_widget): RemoteViews {
        val colors=widgetColors(context,p)
        val v=RemoteViews(context.packageName,layout)
        v.setInt(R.id.widget_root,"setLayoutDirection",strings.prayerLayoutDirection)
        back(v,colors,p)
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
            StepKind.PRAYER -> strings.say(R.string.action_prayed)
            StepKind.LOG_PRAYERS -> strings.say(R.string.next_record)
            else -> strings.say(R.string.next_open)
        }
        val v=card(context,strings,p,strings.say(R.string.widget_now_title),StepText.title(strings,n),StepText.detail(strings,n),button=button)
        v.setTextViewTextSize(R.id.quick_text,TypedValue.COMPLEX_UNIT_SP,20f)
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

    /** «Hide details»: Najwa's name, and nothing of the day or of the person. */
    fun veiled(context: Context,p: Preferences): RemoteViews {
        val strings=context.prayerLanguage()
        return card(context,strings,p,strings.say(R.string.system_brand),strings.say(R.string.widget_hasanat_hidden_23),null).apply {setOnClickPendingIntent(R.id.widget_root,open(context,265,null))}
    }

    fun hasanat(context: Context,p: Preferences): RemoteViews {
        val strings=context.prayerLanguage();val s=DaySnapshot.get(context);val goal=s.goal?.takeIf {s.goalKind==GoalKind.HASANAT}
        val v=card(context,strings,p,strings.say(R.string.hasanat_hoped_23),Counts.format(context,s.virtues.hasanat ?: 0L),listOfNotNull(goal?.let {strings.say(R.string.widget_hasanat_goal_23,Counts.format(context,it.target))},
                listOf(R.string.day_src_quran to s.sources.quran,R.string.day_src_adhkar to s.sources.adhkar,R.string.day_src_prayers to s.sources.prayers).joinToString(" · ") {(name,n)->strings.say(name)+" "+Counts.format(context,n)}).joinToString("\n"),goal?.let {Counts.digits(context,"${it.permille/10}%")},layout=R.layout.quick_widget_number)
        v.setOnClickPendingIntent(R.id.widget_root,PendingIntent.getActivity(context,268,Intent(context,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(android.net.Uri.parse("najwa://hasanat"))
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS))
        return v
    }

    fun verse(context: Context,p: Preferences): RemoteViews {
        val strings=context.prayerLanguage()
        val verse=VerseOfDay.today(context)
        val v=card(context,strings,p,strings.say(R.string.widget_verse_title),verse.text,"[${verse.reference}]",layout=R.layout.quick_widget_ayah)
        v.setInt(R.id.quick_next,"setColorFilter",widgetColors(context,p).adhan);v.setContentDescription(R.id.quick_next,strings.say(R.string.widget_verse_next_23))
        v.setOnClickPendingIntent(R.id.quick_next,PendingIntent.getBroadcast(context,270,Intent(context,VerseWidget::class.java).setAction(VerseWidget.NEXT),FLAGS))
        v.setOnClickPendingIntent(R.id.widget_root,open(context,267,ACTION_QURAN,"page" to verse.page))
        return v
    }

    /** The adhkar in the letters chosen for them; a face that lacks a sign of these words gives its place to Naskh. */
    private fun letters(context: Context,text: String)=when(DhikrType(context,AdhkarLook.read(context).font,text).font) {
        org.najwa.core.LockFont.NASKH->R.layout.quick_widget_verse;org.najwa.core.LockFont.DAMASCUS->R.layout.quick_widget_amiri
        org.najwa.core.LockFont.NILE->R.layout.quick_widget_markazi;org.najwa.core.LockFont.GEEZA->R.layout.quick_widget_naskh;else->R.layout.quick_widget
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
        val done=strings.say(R.string.day_of_five,Counts.format(context,left.count {it==0}.toLong()),Counts.format(context,items.size.toLong()))
        val title=strings.say(category.title)
        val open=open(context,269,ACTION_ADHKAR,"adhkar" to category.ordinal)
        val v=if(i<0)card(context,strings,p,title,strings.say(R.string.adhkar_done_title,title),strings.say(R.string.adhkar_done_text),done)
            else card(context,strings,p,title,items[i].text,items[i].source,done,Counts.format(context,left[i].toLong()),letters(context,items[i].text))
        // The text and the number count; the title opens the page.
        if(i>=0) {
            v.setTextViewTextSize(R.id.quick_text,TypedValue.COMPLEX_UNIT_SP,15f)
            v.setTextViewTextSize(R.id.quick_button,TypedValue.COMPLEX_UNIT_SP,20f)
            val tap=PendingIntent.getBroadcast(context,268,Intent(context,AdhkarWidget::class.java).setAction(AdhkarWidget.TAP)
                .putExtra("category",category.key).putExtra("index",i),FLAGS)
            v.setOnClickPendingIntent(R.id.quick_button,tap);v.setOnClickPendingIntent(R.id.quick_text,tap)
        }
        v.setOnClickPendingIntent(R.id.widget_root,open)
        return v
    }
}
