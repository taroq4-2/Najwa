package org.najwa.app.ui

import android.app.NotificationManager
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.AdhanSounds

/** Which adhan sound the phone will actually play. */
private sealed interface SoundChoice {
    data class BuiltIn(val index: Int): SoundChoice
    data object Alarm: SoundChoice
    data object Custom: SoundChoice
    data object Silent: SoundChoice
    data object Unavailable: SoundChoice
    data object None: SoundChoice
}

/** The sound of one prayer's adhan, from home or from the sounds page: the same as the rest, or one of its own. */
@Composable fun PrayerSoundDialog(prayer: org.najwa.core.Prayer,onDismiss: ()->Unit) {
    val context=LocalContext.current
    val runtime=remember {(context.applicationContext as org.najwa.app.NajwaApplication).runtime}
    OwnSoundDialog(runtime,runtime.notifications.soundsFor(prayer),stringResource(R.string.row_sound_23)+" · "+localizedPrayerName(prayer),stringResource(R.string.sound_same_23),onDismiss)
}
/** A sound of its own for one thing, or [without] one: what it then does. */
@Composable fun OwnSoundDialog(runtime: NajwaRuntime,sounds: AdhanSounds,title: String,without: String,onDismiss: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var own by remember(sounds) {mutableStateOf(sounds.hasOwn())}
    AlertDialog(onDismissRequest=onDismiss,containerColor=c.surface,title={Text(title,color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold)},text={
        Column(Modifier.verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            SoundRow(without,"",!own,true) {if(own) {org.najwa.app.prayerExecutor.execute {sounds.clear()};own=false}}
            SoundRow(stringResource(R.string.sound_own),"",own,true) {if(!own) {own=true}}
            if(own)AdhanSoundSettings(runtime,{i->openSystemIntent(context,i)},sounds,plain=true)
        }
    },confirmButton={TextButton(onDismiss) {Text(stringResource(R.string.mushaf_done),color=c.mint,fontWeight=FontWeight.Bold)}})
}

@Composable fun AdhanSoundSettings(runtime: NajwaRuntime,open: (Intent)->Unit,sounds: AdhanSounds=runtime.notifications.sounds,plain: Boolean=false) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val scope=rememberCoroutineScope()
    var busy by remember {mutableStateOf(false)}
    var message by remember {mutableStateOf<String?>(null)}
    var refresh by remember {mutableIntStateOf(0)}
    val fajr=sounds.slot.isNotEmpty()
    // A slot of its own starts empty: nothing in it is chosen yet.
    val empty=remember(refresh,sounds) {!sounds.hasOwn()}
    val choice=remember(refresh) {sounds.selected()}
    val channel=remember(refresh) {context.getSystemService(NotificationManager::class.java).getNotificationChannel(choice.channelId)}
    val current: SoundChoice=when {
        choice.error!=null -> SoundChoice.Unavailable
        empty -> SoundChoice.None
        channel!=null && channel.sound==null -> SoundChoice.Silent
        else -> AdhanSounds.builtInIndex(channel?.sound?.toString() ?: choice.uri)?.let {SoundChoice.BuiltIn(it)}
            ?: if(choice.fileName!=null)SoundChoice.Custom else SoundChoice.Alarm
    }
    val adhanNames=AdhanSounds.BUILT_IN.associateWith {stringResource(if(it==1)R.string.sound_adhan_1 else R.string.sound_adhan_2)}
    val name=when(current) {
        is SoundChoice.BuiltIn -> adhanNames.getValue(current.index)
        SoundChoice.Custom -> choice.name
        SoundChoice.Silent -> stringResource(R.string.sound_phone_silent)
        SoundChoice.Unavailable -> stringResource(R.string.sound_unavailable_title)
        SoundChoice.Alarm -> stringResource(R.string.sound_alarm_default)
        SoundChoice.None -> stringResource(R.string.sound_same_23)
    }
    val (previewing,preview,stopPreview)=rememberAdhanPreview {message=context.say(R.string.sound_preview_failed)}
    fun change(done: Int,failed: Int,action: ()->Unit) {
        busy=true;message=null;stopPreview()
        scope.launch {
            try {withContext(Dispatchers.IO) {action()};refresh++;message=context.say(done)}
            catch(_: Exception) {message=context.say(failed)}
            finally {busy=false}
        }
    }
    val picker=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) {uri: Uri?->
        if(uri!=null) {
            busy=true;message=null;stopPreview()
            scope.launch {
                try {
                    val imported=withContext(Dispatchers.IO) {sounds.importAudio(uri)}
                    refresh++;message=context.say(R.string.sound_saved,imported.name)
                } catch(_: Exception) {message=context.say(R.string.sound_import_failed)}
                finally {busy=false}
            }
        }
    }
    val content: @Composable ColumnScope.()->Unit={
        if(!plain)Text(stringResource(R.string.sound_choose_help),color=c.secondary,fontSize=13.sp)
        AdhanSounds.BUILT_IN.forEach {index->
            SoundRow(adhanNames.getValue(index),stringResource(if(index==1)R.string.sound_adhan_1_detail else R.string.sound_adhan_2_detail),
                current==SoundChoice.BuiltIn(index),!busy,
                preview=if(previewing==index)stringResource(R.string.sound_preview_stop) else stringResource(R.string.sound_preview),
                onPreview={preview(index)}) {change(R.string.sound_selected,R.string.sound_reset_failed) {sounds.builtIn(index)}}
        }
        SoundRow(stringResource(R.string.sound_alarm_default),stringResource(R.string.sound_alarm_detail),current==SoundChoice.Alarm,!busy) {
            change(R.string.sound_reset_done,R.string.sound_reset_failed) {sounds.reset()}
        }
        SoundRow(if(current==SoundChoice.Custom)choice.name else stringResource(R.string.sound_from_phone),stringResource(R.string.sound_from_phone_detail),
            current==SoundChoice.Custom,!busy) {
            try {picker.launch(arrayOf("audio/*","application/ogg"))} catch(_: Exception) {message=context.say(R.string.sound_picker_failed)}
        }
        if(busy)LinearProgressIndicator(Modifier.fillMaxWidth())
        message?.let {Text(it,color=c.mint,fontSize=13.sp)}
        if(current==SoundChoice.Unavailable)Text(stringResource(R.string.sound_unavailable_detail),color=c.amber,fontSize=13.sp)
        TextButton(onClick={open(Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,context.packageName)
            .putExtra(Settings.EXTRA_CHANNEL_ID,choice.channelId))}) {Text(stringResource(R.string.sound_system_settings))}
        Text(stringResource(R.string.sound_volume_note),color=c.secondary,fontSize=12.sp)
    }
    if(plain)Column(verticalArrangement=Arrangement.spacedBy(10.dp),content=content)
    else ExpandableSettings(stringResource(if(fajr)R.string.fajr_adhan_title else R.string.sound_title),name,initiallyExpanded=choice.error!=null || fajr,content=content)
}

private class AdhanPreview(val playing: Int?,val play: (Int)->Unit,val stop: ()->Unit) {operator fun component1()=playing;operator fun component2()=play;operator fun component3()=stop}
/** A listen to one of the recordings through the media volume; it stops when the page closes. */
@Composable private fun rememberAdhanPreview(onFailed: ()->Unit): AdhanPreview {
    val context=LocalContext.current
    var previewing by remember {mutableStateOf<Int?>(null)}
    val player=remember {arrayOfNulls<MediaPlayer>(1)}
    fun stop() {player[0]?.runCatching {stop();release()};player[0]=null;previewing=null}
    DisposableEffect(Unit) {onDispose {stop()}}
    return AdhanPreview(previewing,{index->
        val same=previewing==index;stop()
        if(!same)runCatching {
            MediaPlayer().apply {
                setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                setDataSource(context,AdhanSounds.builtInUri(context,index))
                setOnCompletionListener {stop()}
                prepare();start()
            }
        }.onSuccess {player[0]=it;previewing=index}.onFailure {onFailed()}
    },::stop)
}
@Composable internal fun adhanVoiceName(voice: Int)=stringResource(when(voice) {1->R.string.sound_adhan_1;2->R.string.sound_adhan_2;else->R.string.sound_alarm_default})
/** Which adhan is heard, listened to before it is chosen. 0 is the phone's own alarm tone. */
@Composable internal fun AdhanVoicePage(voice: Int,onClose: ()->Unit,onChoose: (Int)->Unit)=OverPage(stringResource(R.string.setup_voice_23),onClose) {
    val c=LocalPalette.current;val context=LocalContext.current;var failed by remember {mutableStateOf(false)}
    val (playing,play)=rememberAdhanPreview {failed=true}
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=16.dp)) {
        Text(stringResource(R.string.setup_voice_help_23),Modifier.padding(start=8.dp,end=8.dp,top=4.dp,bottom=14.dp),color=c.secondary,fontSize=15.sp,lineHeight=25.sp)
        RowList {
            (AdhanSounds.BUILT_IN+0).forEach {v->row(chosen=v==voice,minHeight=72.dp,onClick={onChoose(v)}) {
                if(v==0)RowSign("bell",size=48.dp) else RoundButton(stringResource(if(playing==v)R.string.sound_preview_stop else R.string.sound_preview)+" · "+adhanVoiceName(v),{failed=false;play(v)}) {Glyph(if(playing==v)"pause" else "play",c.mint,Modifier.size(22.dp))}
                RowWords(adhanVoiceName(v),stringResource(when(v) {1->R.string.sound_adhan_1_detail;2->R.string.sound_adhan_2_detail;else->R.string.sound_alarm_detail}),most=3)
                if(v==voice)Glyph("check",c.mint,Modifier.size(22.dp))
            }}
        }
        if(failed)NoteRow(stringResource(R.string.sound_preview_failed))
    }
    Box(Modifier.padding(start=16.dp,end=16.dp,top=8.dp,bottom=overBottom()-12.dp)) {MainButton(stringResource(R.string.setup_iqama_done_23),onClick=onClose)}
}

@Composable private fun SoundRow(title: String,detail: String,selected: Boolean,enabled: Boolean,preview: String?=null,onPreview: ()->Unit={},onSelect: ()->Unit) {
    val c=LocalPalette.current
    Surface(onClick=onSelect,enabled=enabled,modifier=Modifier.fillMaxWidth().semantics {this.selected=selected},shape=RoundedCornerShape(16.dp),
        color=if(selected)c.selected else c.surface,border=BorderStroke(1.dp,if(selected)c.green else c.border)) {
        Row(Modifier.padding(horizontal=12.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            RadioButton(selected=selected,onClick=onSelect,enabled=enabled)
            Column(Modifier.weight(1f)) {
                Text(title,color=if(selected)c.mint else c.text,fontWeight=if(selected)FontWeight.Bold else FontWeight.Normal,fontSize=15.sp)
                if(detail.isNotEmpty())Text(detail,color=c.secondary,fontSize=12.sp)
            }
            if(preview!=null)TextButton(onClick=onPreview,enabled=enabled) {Text(preview,fontSize=13.sp)}
        }
    }
}
