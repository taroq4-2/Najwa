package org.najwa.app.ui

import android.app.StatusBarManager
import android.content.ComponentName
import android.graphics.drawable.Icon
import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.NajwaTile
import org.najwa.core.Preferences
import org.najwa.core.Screen

/** Where Najwa stands outside its own pages: Quick Settings, its icon, widgets, the assistant, and other apps. */
@Composable fun PhoneLinksScreen(p: Preferences,onSave: (Preferences)->Unit,onOpen: (Screen)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current;var added by remember {mutableStateOf(setOf<Class<*>>())}
    FormPage(stringResource(R.string.phone_links_title),stringResource(R.string.links_intro_23),stringResource(R.string.settings_back),onBack) {
        FormGroup(stringResource(R.string.links_tiles_23),stringResource(if(Build.VERSION.SDK_INT>=33) R.string.links_tiles_note_23 else R.string.links_tiles_manual_23)) {
            NajwaTile.all.forEachIndexed {i,(tile,name,icon)->
                if(i>0)RowLine()
                val label=stringResource(name);val help=stringResource(when(name) {R.string.action_prayed->R.string.links_tile_prayed_23;R.string.tasbeeh_title->R.string.links_tile_tasbeeh_23;R.string.tile_label->R.string.links_tile_silence_23;else->R.string.links_tile_open_23})
                LinkRow(label,if(tile in added) stringResource(R.string.links_added_23) else null,help,when(name) {R.string.action_prayed->"check";R.string.tasbeeh_title->"tap";R.string.mushaf_continue->"book";R.string.qibla_title->"needle";R.string.tab_adhkar->"hands";else->"moon"},
                    onClick=if(Build.VERSION.SDK_INT<33) null else {{
                        runCatching {context.getSystemService(StatusBarManager::class.java).requestAddTileService(ComponentName(context,tile),label,Icon.createWithResource(context,icon),context.mainExecutor) {
                            if(it==StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED || it==StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED)added=added+tile
                        }}
                    }})
            }
        }
        FormGroup(stringResource(R.string.links_screen_23),stringResource(R.string.links_icon_note_23)) {
            LinkRow(stringResource(R.string.widget_gallery_title_23),glyph="layers") {onOpen(Screen.WIDGET)};RowLine()
            LinkRow(stringResource(R.string.studio_title),glyph="lockscreen") {onOpen(Screen.STUDIO)}
        }
        FormGroup(stringResource(R.string.links_assistant_23),stringResource(R.string.links_assistant_note_23)) {
            Text(stringResource(R.string.links_assistant_say_23),Modifier.padding(vertical=8.dp),color=c.text,fontSize=15.sp,lineHeight=26.sp)
        }
        FormGroup(stringResource(R.string.automation_title),stringResource(R.string.watch_note)) {
            SwitchRow(stringResource(R.string.automation_switch),p.broadcastEvents,stringResource(R.string.automation_switch_help)) {onSave(p.copy(broadcastEvents=it))}
            if(p.broadcastEvents)Text("org.najwa.action.PRAYER_EVENT\nprayer = fajr | dhuhr | asr | maghrib | isha\nstage = before_adhan | adhan | iqama | silence",Modifier.fillMaxWidth().padding(bottom=8.dp).background(c.bg,RoundedCornerShape(12.dp)).padding(12.dp),
                color=c.mint,fontSize=12.sp,fontFamily=FontFamily.Monospace)
        }
    }
}
