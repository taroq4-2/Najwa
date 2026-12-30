package org.najwa.app.platform

import android.content.Context
import org.najwa.app.R
import org.najwa.core.LockDesign
import org.najwa.core.Preferences
import org.najwa.core.LockSlot

/** Where designs stand on this phone: which one is in each widget, and which on the lock screen. The designs themselves are among the settings. */
object LockPlace {
    enum class Shape {AUTO,WIDE,ROUND}
    data class Worn(val design: String,val shape: Shape)
    private const val FILE="lock_place"
    private fun store(context: Context)=context.applicationContext.getSharedPreferences(FILE,Context.MODE_PRIVATE)

    /** The design on the lock screen's own notification; null while it is off. */
    fun notice(context: Context): String? = store(context).getString("notice",null)
    fun setNotice(context: Context,id: String?) {store(context).edit().putString("notice",id).apply();LockNotice.update(context)}
    fun widget(context: Context,id: Int): Worn = store(context).getString("w$id",null)?.split('|')?.let {(d,s)->Worn(d,Shape.entries.firstOrNull {it.name==s} ?: Shape.AUTO)} ?: Worn(newest(context),Shape.AUTO)
    fun chosen(context: Context,id: Int)=store(context).contains("w$id")
    fun setWidget(context: Context,id: Int,worn: Worn)=store(context).edit().putString("w$id",worn.design+"|"+worn.shape.name).commit()
    fun forget(context: Context,ids: IntArray)=store(context).edit().also {e->ids.forEach {e.remove("w$it")}}.apply()
    /** The design a widget added from the design's own page is to wear. */
    fun next(context: Context,id: String)=store(context).edit().putString("next",id).apply()
    private fun newest(context: Context)=store(context).getString("next",null) ?: "next"

    /** The design the Galaxy lock screen's widgets wear: the one chosen for them, else the one of the notification. */
    fun face(context: Context): String = store(context).getString("face",null) ?: notice(context) ?: "next"
    fun setFace(context: Context,id: String) {store(context).edit().putString("face",id).apply();LockWidget.update(context)}
    /** Samsung's lock screen takes widgets of its own kind, from any app. */
    val galaxy get()=android.os.Build.MANUFACTURER.equals("samsung",true) && android.os.Build.VERSION.SDK_INT>=34

    /** One that was deleted gives its place to «the next prayer». */
    fun design(p: Preferences,id: String?): LockDesign = (p.lockDesigns+LockDesign.ready).firstOrNull {it.id==id} ?: LockDesign.ready.first()
}

internal val LockDesign.isReady get()=LockDesign.ready.any {it.id==id}
internal fun LockDesign.title(context: Context)=readyTexts[id]?.let {context.say(it.first)} ?: name.ifEmpty {context.say(R.string.studio_unnamed_23)}
internal fun LockDesign.help(context: Context)=readyTexts[id]?.let {context.say(it.second)}
private val readyTexts=mapOf(
    "next" to (R.string.lock_ready_next_23 to R.string.lock_ready_next_help_23),"times" to (R.string.lock_ready_times_23 to R.string.lock_ready_times_help_23),
    "arc" to (R.string.lock_ready_arc_23 to R.string.lock_ready_arc_help_23),"day" to (R.string.lock_ready_day_23 to R.string.lock_ready_day_help_23),
    "date" to (R.string.lock_ready_date_23 to R.string.lock_ready_date_help_23),"calm" to (R.string.lock_ready_calm_23 to R.string.lock_ready_calm_help_23),
    "silence" to (R.string.lock_ready_silence_23 to R.string.lock_ready_silence_help_23),"flow" to (R.string.lock_ready_flow_23 to R.string.lock_ready_flow_help_23),
    "focus" to (R.string.lock_ready_focus_23 to R.string.lock_ready_focus_help_23),"hijri" to (R.string.lock_ready_hijri_23 to R.string.lock_ready_hijri_help_23),
    "night" to (R.string.lock_ready_night_23 to R.string.lock_ready_night_help_23),"week" to (R.string.lock_ready_week_23 to R.string.lock_ready_week_help_23),
    "clear" to (R.string.lock_ready_clear_23 to R.string.lock_ready_clear_help_23))
/** «تصميمي», then «تصميمي ٢» when that name is taken. */
internal fun freeName(context: Context,wanted: String,all: List<LockDesign>): String {
    val names=all.map {it.name}.toSet();if(wanted !in names)return wanted
    return (2..99).map {"$wanted "+Counts.format(context,it.toLong())}.first {it !in names}
}
internal val LockSlot.title get()=when(this) {
    LockSlot.NONE->R.string.lock_slot_none_23;LockSlot.PRAYER->R.string.lock_slot_prayer_23;LockSlot.ADHAN->R.string.lock_slot_adhan_23;LockSlot.COUNTDOWN->R.string.lock_slot_countdown_23
    LockSlot.IQAMA->R.string.lock_slot_iqama_23;LockSlot.AFTER->R.string.lock_slot_after_23;LockSlot.SILENCE->R.string.lock_slot_silence_23;LockSlot.RAWATIB->R.string.lock_slot_rawatib_23
    LockSlot.HIJRI->R.string.lock_slot_hijri_23;LockSlot.WEEKDAY->R.string.lock_slot_weekday_23;LockSlot.CITY->R.string.lock_slot_city_23;LockSlot.SUNRISE->R.string.lock_slot_sunrise_23
    LockSlot.LAST_THIRD->R.string.lock_slot_last_third_23;LockSlot.PRAYED->R.string.lock_slot_prayed_23;LockSlot.HASANAT->R.string.lock_slot_hasanat_23;LockSlot.PAGES->R.string.lock_slot_pages_23
    LockSlot.ADHKAR->R.string.lock_slot_adhkar_23;LockSlot.TASBEEH->R.string.lock_slot_tasbeeh_23;LockSlot.STREAK->R.string.lock_slot_streak_23;LockSlot.KAHF->R.string.lock_slot_kahf_23
    LockSlot.DHIKR->R.string.lock_slot_dhikr_23;LockSlot.TEXT->R.string.lock_slot_text_23
}
