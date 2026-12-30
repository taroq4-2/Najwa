package org.najwa.app.ui

import android.content.Context
import android.content.res.Configuration
import androidx.compose.ui.graphics.Color
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.AdhanSound
import org.najwa.core.*
import java.time.Instant
import java.util.Locale

/** Every page of the settings, once: its name, its sign, and the words people look for it by. */
enum class SettingsPage(val title: Int,val glyph: String,val color: Long,val screen: Screen?,val words: List<Int> = emptyList(),val synonyms: String="") {
    TIMES(R.string.times_page_23,"pin",0xFF1F9E74,Screen.CALCULATION,listOf(R.string.offsets_title,R.string.hijri_title,R.string.elevation_title,R.string.second_city_title),
        "موقع مدينة توقيت صيفي حنفي تعديل الدقائق طريقة الحساب عصر زاوية سفر location city GPS DST method hanafi adjust travel angle"),
    IQAMA(R.string.system_iqama,"people",0xFFC8893A,Screen.IQAMA,listOf(R.string.alerts_iqama_times_title,R.string.jumuah_title,R.string.mosque_title,R.string.iqama_clock_title),"ساعة ثابتة وقت ثابت وقت الإقامة مسجد عداد جمعة fixed clock congregation countdown"),
    TIMER(R.string.timer_title,"timer",0xFFE08A2B,Screen.TIMER,listOf(R.string.alarm_group,R.string.wake_alarm_23,R.string.timer_before_adhan,R.string.timer_before_iqama),"فجر استيقاظ شاشة القفل نشاط مباشر عداد عد تنازلي منبه بطاقة حية live update countdown lock screen alarm wake"),
    SILENCE(R.string.silence_phone_23,"moon",0xFF6A5BD0,Screen.SILENCE,listOf(R.string.silence_prayers_23,R.string.prayer_length_title,R.string.silence_now_23,R.string.silence_stage3_23,R.string.silence_by_button_23,R.string.silence_taraweeh_23),
        "عدم الإزعاج صامت اهتزاز تلقائي كتم رنين تراويح do not disturb mute vibrate ringer automation"),
    ALERTS(R.string.alerts_title_23,"bell",0xFFD9534A,Screen.NOTIFICATIONS,listOf(R.string.system_adhan,R.string.system_iqama,R.string.pre_adhan_title,R.string.alerts_status_title,R.string.alert_picture_23,R.string.status_needs_23,R.string.hide_details_23),
        "يؤذن يأذن لا يصل يوصل إشعارات اشعار اختبار تجربة جرس جمعة تفاصيل شاشة القفل notifications test banner friday"),
    SOUNDS(R.string.sounds_page_23,"speaker",0xFFB0506A,Screen.SOUND,listOf(R.string.sound_each_23,R.string.iqama_sound_23,R.string.enhanced_title,R.string.access_title),"مؤذن نغمة صوت فجر تدرج سماعة فلاش نطق muezzin ringtone audio fade flash headphones"),
    REMINDERS(R.string.sunnah_title,"sparkle",0xFFC8893A,Screen.SUNNAH,listOf(R.string.ramadan_title,R.string.suhoor_title,R.string.qiyam_reminder,R.string.wird_reminder_title,R.string.kahf_reminder,R.string.r20_reminders_switch,R.string.fasting_reminders,R.string.sunrise_reminder,R.string.extra_times_title),
        "سحور تراويح كهف صيام نوم قيام شروق ضحى ليل ramadan suhoor fasting duha kahf night"),
    READING(R.string.quran_settings,"book",0xFF8A6BD1,Screen.QURAN_SETTINGS,listOf(R.string.tajweed_title,R.string.reading_colors_title),"ليلي مظلم خط حجم تفسير حفظ مراجعة خلفية ورقي تجويد night dark font memorize tajweed"),
    KHATMA(R.string.mushaf_plan_title,"target",0xFF1F9E74,Screen.KHATMA_PLAN,emptyList(),"ختمة ورد صفحات plan pages khatma"),
    ADHKAR(R.string.adhkar_settings_23,"beads",0xFF7C6BD6,Screen.ADHKAR_SETTINGS,listOf(R.string.tasbeeh_title,R.string.touch_title_23),"ورد خط مسبحة سبحة حجم تباعد dhikr beads font size"),
    COMPANION(R.string.companion_title,"chart",0xFF2F7BD6,Screen.COMPANION,listOf(R.string.log_setting,R.string.goal_title),"سجل قضاء حسنات هدف تركيز tracker streak goal qada reward"),
    APPEARANCE(R.string.settings_appearance,"palette",0xFF3A9BD6,Screen.APPEARANCE,listOf(R.string.start_tab_23),"تكبير الخط الأرقام العربية ليلي داكن مبسط كبار السن لون أرقام ٢٤ ساعة dark mode simple elderly color digits hour"),
    HOME(R.string.home_layout_23,"layers",0xFF4F7FB8,Screen.HOME_LAYOUT,listOf(R.string.q19_home_customize,R.string.dua_setting,R.string.extra_times_show,R.string.hero_style_23),"تخصيص الرئيسية ترتيب إخفاء أدوات حج عمرة home order hide tools hajj umrah"),
    WIDGETS(R.string.section_widget,"widget",0xFF2F8F8F,Screen.WIDGET,listOf(R.string.widget_transparency_label,R.string.canvas_title_23),"رسم لوحة صورة أيقونة draw board picture icon ودجت ويدجت شفافية خلفية آية اليوم wallpaper transparent glass home screen verse"),
    LOCK(R.string.studio_title,"lockscreen",0xFF4F7FB8,Screen.STUDIO,emptyList(),"شاشة القفل ودجت ويدجت تصميم خط تخصيص lock screen widget design font customize"),
    DHIKR(R.string.dhikr_title,"repeat",0xFF7C6BD6,Screen.DHIKR_PLAN,emptyList(),"ذكر عشوائي أدعية دعاء ودجت ويدجت شاشة القفل random dhikr dua lock screen widget"),
    CONNECTIONS(R.string.phone_links_title,"link",0xFF4E6A8A,Screen.PHONE_LINKS,listOf(R.string.automation_title),"أتمتة ساعة بلاطة إعدادات سريعة مساعد جوجل اختصارات سيارة tasker automation quick settings tile google assistant shortcuts watch"),
    MOSQUES(R.string.mosque_title,"mosque",0xFF2F9C7A,Screen.MOSQUES,emptyList(),"مساجد مسجد جماعة رمز QR mosques"),
    DATA(R.string.backup_title,"data",0xFF7A7F87,Screen.BACKUP,listOf(R.string.data_title),"نسخة احتياطية حذف مسح نقل استعادة مجلد يومي كلمة مرور تصدير delete erase export import transfer restore daily password"),
    LANGUAGE(R.string.app_language_label,"language",0xFF3C8D6A,null,emptyList(),"language لغة عربي english اردو bahasa türkçe বাংলা हिन्दी"),
    SHARE(R.string.share_app_title,"share",0xFFB0698A,null,emptyList(),"مشاركة التطبيق رابط صديق share QR link friend"),
    CONTACT(R.string.contact_title_23,"mail",0xFF2F7BD6,Screen.CONTACT,emptyList(),"تواصل بريد اقتراح مشكلة email support feedback bug"),
    PRIVACY(R.string.privacy_title_page,"shield",0xFF7A7F87,Screen.PRIVACY,emptyList(),"خصوصية بيانات privacy data"),
    ABOUT(R.string.about_title_page,"info",0xFF1F9E74,Screen.ABOUT,listOf(R.string.whats_new_title),"ترخيص مصادر إصدار تحديث جديد license sources version update new"),
    ;
    companion object {
        /** What is used most. The rest is one step further, on the page it belongs to; the search finds every page. */
        val groups=listOf(R.string.group_prayer to listOf(TIMES,ALERTS,IQAMA,SILENCE,TIMER,SOUNDS,REMINDERS,MOSQUES),R.string.group_quran to listOf(READING,KHATMA,ADHKAR,COMPANION),
            R.string.group_look to listOf(APPEARANCE,HOME,WIDGETS,LOCK,DHIKR,LANGUAGE),R.string.settings_group_more to listOf(DATA,CONNECTIONS,SHARE,CONTACT,PRIVACY,ABOUT))
        /** What the person put at the top; nothing, until they do. */
        fun pinned(p: Preferences)=p.pinnedSettings.mapNotNull {n->entries.firstOrNull {it.name==n}}
    }
}

/** The settings' search: in the language shown, in English, and in the words people use. */
class SettingsIndex(private val context: Context) {
    private val english=context.createConfigurationContext(Configuration(context.resources.configuration).apply {setLocale(Locale.ENGLISH)})
    private fun key(id: Int)=citySearchKey(context.say(id)+" "+english.getString(id))
    private val hay=SettingsPage.entries.associateWith {p->citySearchKey((listOf(p.title)+p.words).joinToString(" ") {context.say(it)+" "+english.getString(it)}+" "+p.synonyms)}
    fun find(query: String): List<SettingsPage> {
        val whole=citySearchKey(query);val terms=SettingsSearch.terms(query)
        if(whole.isEmpty())return emptyList()
        return SettingsPage.entries.filter {SettingsSearch.matches(terms,hay.getValue(it)) || hay.getValue(it).contains(whole)}
            .sortedBy {if(SettingsSearch.matches(terms,key(it.title)))0 else 1}
    }
    /** The setting inside the page that holds the words, to say why the page was found. */
    fun hit(page: SettingsPage,query: String): String? {
        val terms=SettingsSearch.terms(query)
        if(terms.isEmpty() || SettingsSearch.matches(terms,key(page.title)))return null
        return page.words.firstOrNull {SettingsSearch.matches(terms,key(it))}?.let(context::getString)
    }
}
