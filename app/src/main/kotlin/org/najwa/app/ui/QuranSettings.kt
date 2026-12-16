package org.najwa.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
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
 * Every Quran setting in one place, in four groups: how the page looks, the khatma and its reminders, memorization,
 * and the reading itself. Each also stays where it was (the reader's own buttons, Settings).
 */
@Composable fun QuranSettingsScreen(p: Preferences,onSave: (Preferences)->Unit,onTahfiz: ()->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var mode by remember {mutableStateOf(ReadingPrefs.mode(context))}
    var follows by remember {mutableStateOf(ReadingPrefs.follows(context))}
    var tajweed by remember {mutableStateOf(ReadingPrefs.tajweed(context))}
    var view by remember {mutableStateOf(MushafViewPrefs.view(context))}
    var size by remember {mutableFloatStateOf(MushafViewPrefs.largeSize(context))}
    var spread by remember {mutableStateOf(MushafViewPrefs.spread(context))}
    var awake by remember {mutableStateOf(ReadingPrefs.keepAwake(context))}
    var auto by remember {mutableStateOf(QuranStore.autoRecord(context))}
    var goal by remember {mutableIntStateOf(QuranStore.read(context).goal)}
    var tahfiz by remember {mutableStateOf(TahfizPrefs.enabled(context))}
    BackLink(stringResource(R.string.mushaf_title),onBack)
    PageHeading(stringResource(R.string.qs20_title),stringResource(R.string.qs20_intro))

    // 1. The page.
    SettingsCard(stringResource(R.string.qs20_look),stringResource(R.string.qs20_look_help)) {
        Text(stringResource(R.string.qs20_theme),color=c.secondary,fontSize=13.sp)
        Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            listOf(ReadingMode.PAPER to R.string.qs20_paper,ReadingMode.NIGHT to R.string.qs20_night).forEach {(m,label)->
                ThemeSwatch(m,stringResource(label),!follows && mode==m,Modifier.weight(1f)) {mode=m;follows=false;ReadingPrefs.setMode(context,m)}
            }
        }
        PreferenceSwitch(stringResource(R.string.qs20_follow),stringResource(R.string.qs20_follow_help),follows) {follows=it;ReadingPrefs.setFollows(context,it)}
        PreferenceSwitch(stringResource(R.string.qs20_tajweed),stringResource(R.string.qs20_tajweed_help),tajweed) {tajweed=it;ReadingPrefs.setTajweed(context,it)}
        Text(stringResource(R.string.mushaf_view),color=c.secondary,fontSize=13.sp)
        Choice(view,listOf(MushafView.PAGE,MushafView.LARGE),{context.getString(if(it==MushafView.PAGE) R.string.mushaf_view_page else R.string.mushaf_reflow)}) {
            view=it;MushafViewPrefs.setView(context,it)
        }
        if(view==MushafView.LARGE) {
            Text(numberText(R.string.qs20_size,size.toInt()),color=c.secondary,fontSize=13.sp)
            Slider(size,{size=it;MushafViewPrefs.setLargeSize(context,it)},valueRange=MushafViewPrefs.MIN_SIZE..MushafViewPrefs.MAX_SIZE)
            Text("بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ",fontFamily=QuranFont,fontSize=size.sp,color=c.text,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth())
        }
        PreferenceSwitch(stringResource(R.string.mushaf_spread),stringResource(R.string.qs20_spread_help),spread) {spread=it;MushafViewPrefs.setSpread(context,it)}
        PreferenceSwitch(stringResource(R.string.qs20_awake),stringResource(R.string.qs20_awake_help),awake) {awake=it;ReadingPrefs.setKeepAwake(context,it)}
    }
    Spacer(Modifier.height(14.dp))

    // 2. The khatma, its daily portion and its reminders.
    SettingsCard(stringResource(R.string.qs20_khatma),stringResource(R.string.qs20_khatma_help)) {
        KhatmaPlanPicker(goal,appPlanColors()) {goal=it;org.najwa.app.platform.DayWidget.update(context)}
        PreferenceSwitch(stringResource(R.string.wird_reminder_title),stringResource(R.string.wird_reminder_help),p.wirdReminder) {onSave(p.copy(wirdReminder=it))}
        if(p.wirdReminder) OptionGrid(listOf(Prayer.FAJR,Prayer.ASR,Prayer.ISHA).filter {it in WIRD_PRAYERS},p.wirdReminderAfter,
            {context.getString(R.string.wird_reminder_after,context.getString(prayerNameResource(it)))},3) {onSave(p.copy(wirdReminderAfter=it))}
        PreferenceSwitch(stringResource(R.string.mushaf_auto_title),stringResource(R.string.mushaf_auto_text),auto) {auto=it;QuranStore.setAutoRecord(context,it)}
        PreferenceSwitch(stringResource(R.string.kahf_reminder),stringResource(R.string.kahf_reminder_help),p.kahfReminder) {onSave(p.copy(kahfReminder=it))}
    }
    Spacer(Modifier.height(14.dp))

    // 3. Memorization: the reader's own mode, and the family circle as an option of its own.
    SettingsCard(stringResource(R.string.qs20_hifz),stringResource(R.string.qs20_hifz_help)) {
        PreferenceSwitch(stringResource(R.string.t20_title),stringResource(R.string.qs20_tahfiz_help),tahfiz) {tahfiz=it;TahfizPrefs.setEnabled(context,it)}
        if(tahfiz) Action(stringResource(R.string.qs20_open_tahfiz),Modifier.fillMaxWidth(),true,onTahfiz)
        Text(stringResource(R.string.mushaf_memorize_help),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
    }
    Text(stringResource(R.string.mushaf_source),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=14.dp))
}

@Composable private fun ThemeSwatch(mode: ReadingMode,label: String,on: Boolean,modifier: Modifier,onClick: ()->Unit) {
    val r=remember(mode) {readingColors(mode)}
    Surface(onClick=onClick,shape=RoundedCornerShape(16.dp),color=r.page,border=BorderStroke(if(on) 2.dp else 1.dp,if(on) r.marker else r.frame),modifier=modifier) {
        Column(Modifier.padding(vertical=12.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(4.dp)) {
            Text("ٱلْحَمْدُ لِلَّهِ",fontFamily=QuranFont,fontSize=20.sp,color=r.ink)
            Text(label,color=r.muted,fontSize=12.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Normal)
        }
    }
}
