package org.najwa.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.najwa.app.platform.LockWidget
import org.najwa.app.platform.PreferencesStore
import org.najwa.app.platform.PrayerWidget
import org.najwa.app.platform.WidgetKind
import org.najwa.app.platform.WidgetLooks
import org.najwa.app.ui.InterfaceLanguage
import org.najwa.app.ui.NajwaTheme
import org.najwa.app.ui.WidgetLookPage
import org.najwa.core.ThemeChoice
import java.util.Locale

/** One widget's own look and city. */
class WidgetLookActivity: ComponentActivity() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base.createConfigurationContext(Configuration(base.resources.configuration).apply {setLocale(Locale.forLanguageTag(appLanguage(base)))}))
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState);enableEdgeToEdge()
        val id=intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,AppWidgetManager.INVALID_APPWIDGET_ID);val answer=Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id);setResult(RESULT_CANCELED,answer)
        // Only a widget which the system says is ours is answered.
        val kind=WidgetKind.of(applicationContext,id) ?: run {finish();return}
        val p=PreferencesStore(this).read()
        setContent {InterfaceLanguage {
            val dark=when(p.theme) {ThemeChoice.DARK->true;ThemeChoice.LIGHT->false;else->androidx.compose.foundation.isSystemInDarkTheme()}
            NajwaTheme(dark,p.dynamicColor,p.accent) {WidgetLookPage(p,kind,id,WidgetLooks.read(this,id),::finish) {look->
                WidgetLooks.write(this,id,look);val app=applicationContext;prayerExecutor.execute {PrayerWidget.updateAll(app);LockWidget.draw(app)}
                setResult(RESULT_OK,answer);finish()
            }}
        }}
    }
}
