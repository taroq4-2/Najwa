package org.najwa.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.najwa.app.platform.LockPlace
import org.najwa.app.platform.LockWidget
import org.najwa.app.platform.PreferencesStore
import org.najwa.app.ui.InterfaceLanguage
import org.najwa.app.ui.NajwaTheme
import org.najwa.app.ui.LockChoice
import org.najwa.core.ThemeChoice
import java.util.Locale

/** «تصميمك» asks which design a widget is to wear: when it is put on the home screen, and later from its own menu. */
class LockChoiceActivity: ComponentActivity() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base.createConfigurationContext(Configuration(base.resources.configuration).apply {setLocale(Locale.forLanguageTag(appLanguage(base)))}))
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState);enableEdgeToEdge()
        val id=intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,AppWidgetManager.INVALID_APPWIDGET_ID);setResult(RESULT_CANCELED,Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id))
        // Only a widget of this kind, which the system says is ours, is answered.
        if(id !in LockWidget.ids(this)) {finish();return}
        val p=PreferencesStore(this).read()
        setContent {InterfaceLanguage {
            val dark=when(p.theme) {ThemeChoice.DARK->true;ThemeChoice.LIGHT->false;else->androidx.compose.foundation.isSystemInDarkTheme()}
            NajwaTheme(dark,p.dynamicColor,p.accent) {LockChoice(p,LockPlace.widget(this,id),::finish,{startActivity(Intent(this,WidgetLookActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id))}) {worn->
                LockPlace.setWidget(this,id,worn);val app=applicationContext;prayerExecutor.execute {LockWidget.draw(app)}
                setResult(RESULT_OK,Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id));finish()
            }}
        }}
    }
}
