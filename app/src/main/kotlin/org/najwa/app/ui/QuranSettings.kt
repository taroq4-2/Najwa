package org.najwa.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.QuranStore
import org.najwa.app.platform.prayerNameResource
import org.najwa.core.Prayer
import org.najwa.core.Preferences
import org.najwa.core.WIRD_PRAYERS

/** Whether the memorization circle shows in the Quran tab: a choice of its own, off until the person turns it on. */
object TahfizPrefs {
    private fun prefs(context: android.content.Context)=context.getSharedPreferences("quran_hub",android.content.Context.MODE_PRIVATE)
    fun enabled(context: android.content.Context)=prefs(context).getBoolean("tahfiz",false)
    fun setEnabled(context: android.content.Context,on: Boolean)=prefs(context).edit().putBoolean("tahfiz",on).apply()
}

/**
 * Every Quran setting in one place: how the page looks and is read, the khatma and its reminders, and memorization.
 * Each also stays where it was (the reader's own buttons, the worship plan).
 */
@Composable fun QuranSettingsScreen(p: Preferences,onSave: (Preferences)->Unit,onTahfiz: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val dark=LocalPalette.current.dark
    var style by remember {mutableStateOf(ReadingStyle.read(context))}
    var goal by remember {mutableIntStateOf(QuranStore.read(context).goal)}
    var tahfiz by remember {mutableStateOf(TahfizPrefs.enabled(context))}
    // A reminder that is turned on needs the right to notify; without it the switch would promise nothing.
    val ask=rememberNotificationAsk()
    fun save(next: Preferences,on: Boolean) {onSave(next);if(on)ask()}
    FormPage(stringResource(R.string.quran_settings),null,stringResource(R.string.mushaf_title),onBack) {
        ReadingStyleForm(style,dark,onLive={style=it}) {style=it;it.write(context)}
        FormGroup(stringResource(R.string.qs20_hifz)) {
            SwitchRow(stringResource(R.string.t20_title),tahfiz,stringResource(R.string.qs20_tahfiz_help),glyph="people") {tahfiz=it;TahfizPrefs.setEnabled(context,it)}
            if(tahfiz) {RowLine();LinkRow(stringResource(R.string.qs20_open_tahfiz),glyph="memorise",onClick=onTahfiz)}
        }
        Text(stringResource(R.string.mushaf_source),color=LocalPalette.current.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=14.dp))
    }
}
