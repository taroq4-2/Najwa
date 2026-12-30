package org.najwa.app

import android.os.Bundle
import android.content.Intent
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import org.najwa.app.platform.ACTION_QIBLA
import org.najwa.app.platform.ACTION_SILENCE_NOW
import org.najwa.app.platform.ACTION_ADHKAR
import org.najwa.app.platform.ACTION_PRAYER_LOG
import org.najwa.app.platform.ACTION_TASBEEH
import org.najwa.app.platform.ACTION_QURAN
import org.najwa.app.platform.LaunchToken
import org.najwa.app.platform.doorOf
import org.najwa.app.platform.prayerLanguage
import org.najwa.core.Door
import org.najwa.core.Screen
import org.najwa.app.ui.Request
import org.najwa.app.ui.NajwaApp
import org.najwa.app.ui.InterfaceLanguage
import java.util.Locale

class MainActivity: ComponentActivity() {
    private val resumed=mutableIntStateOf(0)
    private val request=mutableStateOf<Request?>(null)
    private var asked=0
    override fun attachBaseContext(base: Context) {
        SystemLanguage.forget()
        val locale=Locale.forLanguageTag(appLanguage(base))
        val config=Configuration(base.resources.configuration).apply {setLocale(locale)}
        super.attachBaseContext(base.createConfigurationContext(config))
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // A request is answered once: a page turned with the phone does not ask for it again.
        asked=savedInstanceState?.getInt("asked") ?: 0
        if(savedInstanceState==null)handle(intent)
        setContent { InterfaceLanguage {NajwaApp((application as NajwaApplication).runtime,resumed.intValue,request.value)} }
        prayerExecutor.execute {publishShortcuts(applicationContext)}
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent);setIntent(intent)
        handle(intent)
    }
    override fun onSaveInstanceState(outState: Bundle) {super.onSaveInstanceState(outState);outState.putInt("asked",asked)}
    private fun handle(intent: Intent?) {
        intent ?: return
        // A card's own button opened the app: close the card.
        intent.getIntExtra("cancel_notification",-1).takeIf {it>=0 && LaunchToken.matches(this,intent)}?.let {getSystemService(android.app.NotificationManager::class.java).cancel(it)}
        // Test builds only: any page by its name, so each can be photographed and measured. R8 takes this out of what is published.
        if(BuildConfig.DEBUG)intent.getStringExtra("page")?.let {name->Screen.entries.firstOrNull {it.name==name}}?.let {ask(Door.Page(it),true);return}
        // What another app asks for is confirmed where it matters; Najwa's own shortcuts, tiles and widgets carry its token.
        doorOf(this,intent)?.let {ask(it,LaunchToken.matches(this,intent))}
    }
    private fun ask(door: Door,trusted: Boolean) {asked++;request.value=Request(door,trusted,asked)}
    /** With a keyboard: Ctrl+1 to 5 for the sections, 6 for the challenge, R to read on, the comma for settings. */
    override fun onKeyShortcut(keyCode: Int,event: android.view.KeyEvent): Boolean {
        val door=when(keyCode) {
            in android.view.KeyEvent.KEYCODE_1..android.view.KeyEvent.KEYCODE_5 -> Door.Section(keyCode-android.view.KeyEvent.KEYCODE_1)
            android.view.KeyEvent.KEYCODE_6 -> Door.Page(Screen.QUIZ)
            android.view.KeyEvent.KEYCODE_R -> Door.Reading
            android.view.KeyEvent.KEYCODE_COMMA -> Door.Section(Screen.SETTINGS.tab)
            else -> null
        }
        if(door==null || !event.isCtrlPressed) return super.onKeyShortcut(keyCode,event)
        ask(door,true);return true
    }
    override fun onProvideKeyboardShortcuts(data: MutableList<android.view.KeyboardShortcutGroup>,menu: android.view.Menu?,deviceId: Int) {
        super.onProvideKeyboardShortcuts(data,menu,deviceId)
        val ctrl=android.view.KeyEvent.META_CTRL_ON
        val keys=listOf(R.string.en_tab_home to android.view.KeyEvent.KEYCODE_1,R.string.tab_mushaf to android.view.KeyEvent.KEYCODE_2,R.string.tab_adhkar to android.view.KeyEvent.KEYCODE_3,
            R.string.tab_learn to android.view.KeyEvent.KEYCODE_4,R.string.en_tab_settings to android.view.KeyEvent.KEYCODE_5,R.string.tab_quiz to android.view.KeyEvent.KEYCODE_6,R.string.mushaf_continue to android.view.KeyEvent.KEYCODE_R)
        data.add(android.view.KeyboardShortcutGroup(getString(R.string.en_app_name),keys.map {(name,key)->android.view.KeyboardShortcutInfo(getString(name),key,ctrl)}))
    }
    /** The tasbeeh screen can count with the volume keys (when chosen there). */
    override fun onKeyDown(keyCode: Int,event: android.view.KeyEvent?): Boolean {
        val counter=org.najwa.app.ui.VolumeKeyCounter.onPress
        if(counter!=null && (keyCode==android.view.KeyEvent.KEYCODE_VOLUME_UP || keyCode==android.view.KeyEvent.KEYCODE_VOLUME_DOWN)) {
            if(event?.repeatCount==0)counter()
            return true
        }
        return super.onKeyDown(keyCode,event)
    }
    override fun onKeyUp(keyCode: Int,event: android.view.KeyEvent?): Boolean {
        if(org.najwa.app.ui.VolumeKeyCounter.onPress!=null && (keyCode==android.view.KeyEvent.KEYCODE_VOLUME_UP || keyCode==android.view.KeyEvent.KEYCODE_VOLUME_DOWN))return true
        return super.onKeyUp(keyCode,event)
    }
    override fun onResume() {
        super.onResume()
        val app=application as NajwaApplication
        prayerExecutor.execute {
            app.runtime.reconcile()
            org.najwa.app.platform.PrayerWidget.updateAll(app)
            runOnUiThread { if(!isDestroyed)resumed.intValue++ }
            org.najwa.app.platform.AutoBackup.runIfDue(app.runtime,app)
        }
    }
}

internal val supportedLanguages = linkedMapOf(
    "ar" to "العربية", "en" to "English", "id" to "Bahasa Indonesia",
    "ur" to "اردو", "bn" to "বাংলা", "hi" to "हिन्दी", "tr" to "Türkçe"
)

/**
 * What the system Settings say, asked of the system itself: a question to another process each time. Every number on a page asks
 * for the language, so the answer is kept for a moment; a change of it brings the app a new configuration, which forgets it.
 */
internal object SystemLanguage {
    private const val KEPT_MS=3_000L
    @Volatile private var kept: Pair<Long,String?>?=null
    fun forget() {kept=null}
    private var chosen: Pair<java.lang.ref.WeakReference<Context>,android.content.SharedPreferences>?=null
    /** Where Najwa keeps its own choice. Opening it by name goes to the phone's files each time, and a page of numbers asks hundreds of times. */
    @Synchronized fun store(context: Context): android.content.SharedPreferences {
        val app=context.applicationContext ?: return context.getSharedPreferences("interface-language",Context.MODE_PRIVATE)
        chosen?.takeIf {it.first.get()===app}?.let {return it.second}
        return app.getSharedPreferences("interface-language",Context.MODE_PRIVATE).also {chosen=java.lang.ref.WeakReference(app) to it}
    }
    @androidx.annotation.RequiresApi(33) fun read(context: Context): String? {
        val now=android.os.SystemClock.elapsedRealtime()
        kept?.takeIf {now-it.first in 0 until KEPT_MS}?.let {return it.second}
        val system=runCatching {context.getSystemService(android.app.LocaleManager::class.java)?.applicationLocales}.getOrNull()
        return (system?.takeIf {!it.isEmpty}?.get(0)?.language?.let {if(it=="in")"id" else it}).also {kept=now to it}
    }
}
/** Android 13+ keeps a per-app language in system Settings; Najwa follows it when set. */
internal fun appLanguage(context: Context): String {
    if(Build.VERSION.SDK_INT>=33) {
        val tag=SystemLanguage.read(context)
        if(tag!=null && tag in supportedLanguages)return tag
    }
    return SystemLanguage.store(context).getString("language","ar")
        ?.takeIf {it in supportedLanguages} ?: "ar"
}

internal fun changeAppLanguage(activity: MainActivity,language: String) {
    require(language in supportedLanguages)
    SystemLanguage.forget()
    activity.getSharedPreferences("interface-language",Context.MODE_PRIVATE).edit().putString("language",language).apply()
    val app=activity.application as NajwaApplication
    prayerExecutor.execute {
        app.runtime.notifications.updateChannels()
        publishShortcuts(app)
    }
    if(Build.VERSION.SDK_INT>=33) {
        // Keeps system Settings › Apps › Najwa › Language in step; Android recreates the activity.
        runCatching {activity.getSystemService(android.app.LocaleManager::class.java)?.applicationLocales=LocaleList.forLanguageTags(language)}
            .onFailure {activity.recreate()}
    } else activity.recreate()
}

/** Long-press shortcuts on the launcher icon, in the app language. */
internal fun publishShortcuts(context: Context) {
    runCatching {
        val strings=context.prayerLanguage()
        fun shortcut(id: String,action: String,short: Int,long: Int,icon: Int,extra: String?=null)=ShortcutInfoCompat.Builder(context,id)
            .setShortLabel(strings.getString(short)).setLongLabel(strings.getString(long))
            .setIcon(IconCompat.createWithResource(context,icon))
            .setIntent(Intent(context,MainActivity::class.java).setAction(action).apply {if(extra!=null)putExtra(extra,true)}
                .putExtra(org.najwa.app.platform.LaunchToken.EXTRA,org.najwa.app.platform.LaunchToken.get(context))
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            .build()
        fun page(id: String,link: String,name: Int,icon: Int)=ShortcutInfoCompat.Builder(context,id).setShortLabel(strings.getString(name)).setLongLabel(strings.getString(name)).setIcon(IconCompat.createWithResource(context,icon))
            .setIntent(Intent(context,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(android.net.Uri.parse("najwa://$link")).putExtra(org.najwa.app.platform.LaunchToken.EXTRA,org.najwa.app.platform.LaunchToken.get(context)).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)).build()
        // A launcher takes only so many (five on older phones), and refuses them all when there are more: the first are the most used.
        ShortcutManagerCompat.setDynamicShortcuts(context,listOf(
            page("pray","pray",R.string.intent_mark_title_23,R.drawable.ic_shortcut_log),
            shortcut("silence_now",ACTION_SILENCE_NOW,R.string.shortcut_silence_short,R.string.shortcut_silence_long,R.drawable.ic_shortcut_silence),
            // Continue at the khatma bookmark; the adhkar of this moment (morning or evening).
            shortcut("quran",ACTION_QURAN,R.string.shortcut_quran_short,R.string.shortcut_quran_long,R.drawable.ic_shortcut_quran,"bookmark"),
            shortcut("adhkar_now",ACTION_ADHKAR,R.string.shortcut_adhkar_short,R.string.shortcut_adhkar_long,R.drawable.ic_shortcut_adhkar,"now"),
            shortcut("prayer_log",ACTION_PRAYER_LOG,R.string.shortcut_log_short,R.string.shortcut_log_long,R.drawable.ic_shortcut_log),
            shortcut("qibla",ACTION_QIBLA,R.string.shortcut_qibla_short,R.string.shortcut_qibla_long,R.drawable.ic_shortcut_qibla),
            shortcut("tasbeeh",ACTION_TASBEEH,R.string.shortcut_tasbeeh_short,R.string.shortcut_tasbeeh_long,R.drawable.ic_shortcut_tasbeeh),
            page("daily","daily",R.string.links_daily_23,R.drawable.ic_shortcut_adhkar)).take(ShortcutManagerCompat.getMaxShortcutCountPerActivity(context).coerceAtLeast(1)))
    }
}
