package org.najwa.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.najwa.app.platform.CanvasStore
import org.najwa.app.platform.CanvasWidget
import org.najwa.app.platform.LaunchToken
import org.najwa.app.platform.PreferencesStore
import org.najwa.app.ui.InterfaceLanguage
import org.najwa.app.ui.NajwaTheme
import org.najwa.app.ui.BoardChoice
import org.najwa.core.ThemeChoice
import java.util.Locale

/** Which of the person's boards a widget is to wear: when it is placed, and later from its own menu. */
class CanvasChoiceActivity: ComponentActivity() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base.createConfigurationContext(Configuration(base.resources.configuration).apply {setLocale(Locale.forLanguageTag(appLanguage(base)))}))
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState);enableEdgeToEdge()
        val id=intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,AppWidgetManager.INVALID_APPWIDGET_ID);val answer=Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id);setResult(RESULT_CANCELED,answer)
        // Only a widget of this kind, which the system says is ours, is answered.
        if(id !in CanvasWidget.ids(this)) {finish();return}
        val p=PreferencesStore(this).read()
        setContent {InterfaceLanguage {
            val dark=when(p.theme) {ThemeChoice.DARK->true;ThemeChoice.LIGHT->false;else->androidx.compose.foundation.isSystemInDarkTheme()}
            NajwaTheme(dark,p.dynamicColor,p.accent) {BoardChoice(p,CanvasStore.widget(this,id),::finish,{
                startActivity(Intent(this,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(android.net.Uri.parse("najwa://boards")).putExtra(LaunchToken.EXTRA,LaunchToken.get(this)));setResult(RESULT_OK,answer);finish()
            }) {board->
                CanvasStore.setWidget(this,id,board);val app=applicationContext;prayerExecutor.execute {CanvasWidget.draw(app)}
                setResult(RESULT_OK,answer);finish()
            }}
        }}
    }
}
