package org.najwa.app.ui

import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import android.Manifest
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.text.KeyboardOptions
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.Surface
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.najwa.app.NajwaRuntime
import org.najwa.app.R
import org.najwa.app.platform.MakerLaunch
import org.najwa.app.platform.say
import org.najwa.app.platform.CityCatalog
import org.najwa.app.platform.openSystemSettings
import org.najwa.app.prayerDispatcher
import org.najwa.core.*
import java.time.LocalDate
import java.util.Locale
import java.util.TimeZone
import kotlin.coroutines.resume
import kotlin.math.abs
import kotlin.math.roundToInt

// ───────────────────────────── Settings backup ─────────────────────────────

@Composable fun BackupScreen(runtime: NajwaRuntime,onBack: ()->Unit,onRestored: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var message by remember {mutableStateOf<Pair<Int,Boolean>?>(null)}
    // Optional password: typed by the person here, used once and never stored.
    var protect by rememberSaveable {mutableStateOf(false)}
    var password by remember {mutableStateOf("")}
    var again by remember {mutableStateOf("")}
    val passwordOk=!protect || (password.length>=8 && password==again)
    // A file read for restore: asked for its password when protected, then previewed before it replaces anything.
    var pending by remember {mutableStateOf<String?>(null)}
    var locked by remember {mutableStateOf<String?>(null)}
    var unlock by remember {mutableStateOf("")}
    var unlockWrong by remember {mutableStateOf(false)}
    var opening by remember {mutableStateOf(false)}
    val save=rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) {uri->
        if(uri!=null)scope.launch {
            val chars=password.toCharArray()
            val ok=withContext(Dispatchers.IO) {runCatching {
                val plain=runtime.exportSettings()
                val text=if(protect) org.najwa.app.platform.BackupCrypto.encrypt(plain,chars) else plain
                context.contentResolver.openOutputStream(uri,"wt")!!.use {it.write(text.toByteArray(Charsets.UTF_8))}
            }.isSuccess}
            chars.fill(' ')
            message=(if(ok)R.string.backup_saved else R.string.backup_save_failed) to ok
        }
    }
    val open=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) {uri->
        if(uri!=null)scope.launch {
            val text=withContext(Dispatchers.IO) {runCatching {
                context.contentResolver.openInputStream(uri)!!.use {input->String(input.readNBytesCompat(32*1024*1024),Charsets.UTF_8)}
            }.getOrNull()}
            when {
                text==null -> message=R.string.backup_invalid to false
                org.najwa.app.platform.BackupCrypto.isEncrypted(text) -> {locked=text;unlock="";unlockWrong=false}
                else -> {pending=withContext(Dispatchers.Default) {runtime.readable(text)};if(pending==null)message=R.string.backup_invalid to false}
            }
        }
    }
    fun restore(text: String) {
        scope.launch {
            val ok=withContext(prayerDispatcher) {runtime.importSettings(text)}
            if(ok)onRestored()
            message=(if(ok)R.string.backup_restored else R.string.backup_invalid) to ok
        }
    }
    BackLink(stringResource(R.string.backup_back),onBack)
    PageHeading(stringResource(R.string.backup_title),stringResource(R.string.backup_intro))
    Text(stringResource(R.string.backup_worship_note)+" "+stringResource(R.string.backup_more_23),color=c.secondary,fontSize=13.sp,modifier=Modifier.padding(bottom=12.dp))
    SettingsCard(stringResource(R.string.backup_save_title),stringResource(R.string.backup_save_help)) {
        PreferenceSwitch(stringResource(R.string.backup_protect),stringResource(R.string.backup_protect_help),protect) {protect=it}
        if(protect) {
            OutlinedTextField(password,{password=it},label={Text(stringResource(R.string.backup_password))},singleLine=true,
                visualTransformation=androidx.compose.ui.text.input.PasswordVisualTransformation(),
                keyboardOptions=KeyboardOptions(keyboardType=androidx.compose.ui.text.input.KeyboardType.Password),modifier=Modifier.fillMaxWidth())
            OutlinedTextField(again,{again=it},label={Text(stringResource(R.string.backup_password_again))},singleLine=true,
                visualTransformation=androidx.compose.ui.text.input.PasswordVisualTransformation(),isError=again.isNotEmpty() && !passwordOk,
                keyboardOptions=KeyboardOptions(keyboardType=androidx.compose.ui.text.input.KeyboardType.Password),modifier=Modifier.fillMaxWidth())
            if(again.isNotEmpty() && !passwordOk)Text(stringResource(R.string.backup_password_mismatch),color=c.amber,fontSize=12.sp)
        }
        Action(stringResource(R.string.backup_save),Modifier.fillMaxWidth(),passwordOk) {
            if(passwordOk)runCatching {save.launch("najwa-backup-${LocalDate.now()}.json")}.onFailure {message=R.string.backup_save_failed to false}
        }
    }
    AutoBackupCard(runtime)
    SettingsCard(stringResource(R.string.backup_restore_title),stringResource(R.string.backup_restore_help_23)) {
        Action(stringResource(R.string.backup_restore),Modifier.fillMaxWidth()) {
            runCatching {open.launch(arrayOf("application/json","text/plain","application/octet-stream"))}.onFailure {message=R.string.backup_invalid to false}
        }
    }
    message?.let {(text,ok)->Text(stringResource(text),color=if(ok)c.mint else c.amber,fontSize=14.sp)}
    Text(stringResource(R.string.backup_note_23),color=c.secondary,fontSize=12.sp)

    locked?.let {text->
        AlertDialog(onDismissRequest={if(!opening)locked=null},title={Text(stringResource(R.string.backup_password_needed))},text={
            Column {
                OutlinedTextField(unlock,{unlock=it;unlockWrong=false},label={Text(stringResource(R.string.backup_password))},singleLine=true,
                    visualTransformation=androidx.compose.ui.text.input.PasswordVisualTransformation(),isError=unlockWrong,
                    keyboardOptions=KeyboardOptions(keyboardType=androidx.compose.ui.text.input.KeyboardType.Password),modifier=Modifier.fillMaxWidth())
                if(unlockWrong)Text(stringResource(R.string.backup_password_wrong),color=c.amber,fontSize=12.sp)
            }
        },confirmButton={TextButton(enabled=!opening && unlock.isNotEmpty(),onClick={
            // Making the key takes a second or more on purpose: never on the page's own thread.
            val chars=unlock.toCharArray();opening=true
            scope.launch {
                val plain=withContext(Dispatchers.Default) {org.najwa.app.platform.BackupCrypto.decrypt(text,chars)}
                chars.fill(' ')
                if(plain==null)unlockWrong=true else {
                    locked=null;unlock="";pending=withContext(Dispatchers.Default) {runtime.readable(plain)}
                    if(pending==null)message=R.string.backup_invalid to false
                }
                opening=false
            }
        }) {Text(stringResource(R.string.mushaf_done))}},
            dismissButton={TextButton(enabled=!opening,onClick={locked=null}) {Text(stringResource(R.string.action_cancel))}})
    }
    pending?.let {text->
        val preview=remember(text) {org.najwa.app.platform.BackupPreview.of(text)}
        AlertDialog(onDismissRequest={pending=null},title={Text(stringResource(R.string.backup_preview_title))},text={
            Text(if(preview==null) stringResource(R.string.backup_invalid) else if(!preview.records) stringResource(R.string.backup_settings_only_23,preview.city) else stringResource(R.string.backup_preview_text,preview.city,
                org.najwa.app.platform.Counts.format(context,preview.page.toLong()),org.najwa.app.platform.Counts.format(context,preview.khatmas.toLong()),
                org.najwa.app.platform.Counts.format(context,preview.logDays.toLong()),org.najwa.app.platform.Counts.format(context,preview.mosques.toLong()))+
                (if(preview.tests+preview.quizDays>0) "\n\n"+stringResource(R.string.backup_quiz_23,org.najwa.app.platform.Counts.format(context,preview.tests.toLong()),org.najwa.app.platform.Counts.format(context,preview.quizDays.toLong())) else "")+
                (if(preview.children) "\n\n"+stringResource(R.string.backup_circle_23) else ""))
        },confirmButton={if(preview!=null)TextButton(onClick={pending=null;restore(text)}) {Text(stringResource(R.string.backup_replace))}},
            dismissButton={TextButton(onClick={pending=null}) {Text(stringResource(R.string.action_cancel))}})
    }
}

/** A copy a day, encrypted, in a folder of the person's choice. The password is typed here and never kept. */
@Composable private fun AutoBackupCard(runtime: NajwaRuntime) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var on by remember {mutableStateOf(org.najwa.app.platform.AutoBackup.on(context))}
    var last by remember {mutableStateOf(org.najwa.app.platform.AutoBackup.last(context))}
    var password by remember {mutableStateOf("")}
    var again by remember {mutableStateOf("")}
    var busy by remember {mutableStateOf(false)}
    var problem by remember {mutableStateOf(false)}
    val valid=password.length>=8 && password==again
    fun run(folder: android.net.Uri?=null) {
        busy=true
        val chars=password.toCharArray()
        password="";again=""
        scope.launch {
            problem=!withContext(Dispatchers.IO) {
                (folder==null || org.najwa.app.platform.AutoBackup.start(context,folder,chars)) && org.najwa.app.platform.AutoBackup.run(runtime,context)
            }
            chars.fill(' ')
            on=org.najwa.app.platform.AutoBackup.on(context);last=org.najwa.app.platform.AutoBackup.last(context);busy=false
        }
    }
    val choose=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) {uri->if(uri!=null)run(uri)}
    SettingsCard(stringResource(R.string.autobackup_title),stringResource(R.string.autobackup_help)) {
        if(on) {
            Text("${stringResource(R.string.autobackup_last)}: "+(last?.let {
                org.najwa.app.platform.Counts.digits(context,java.time.format.DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM,java.time.format.FormatStyle.SHORT)
                    .withLocale(context.resources.configuration.locales[0]).format(it.atZone(java.time.ZoneId.systemDefault())))} ?: "—"),color=c.text,fontSize=14.sp)
            if(remember(busy) {org.najwa.app.platform.WorshipBackup.damagedOn(context)}!=null)Text(stringResource(R.string.autobackup_kept_23),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            Action(stringResource(R.string.autobackup_now),Modifier.fillMaxWidth(),true) {if(!busy)run()}
            TextButton(onClick={org.najwa.app.platform.AutoBackup.stop(context);on=false;last=null;problem=false}) {Text(stringResource(R.string.autobackup_stop),color=c.amber)}
        } else {
            listOf(password to R.string.backup_password,again to R.string.backup_password_again).forEachIndexed {i,(value,label)->
                OutlinedTextField(value,{if(i==0)password=it else again=it},label={Text(stringResource(label))},singleLine=true,
                    visualTransformation=androidx.compose.ui.text.input.PasswordVisualTransformation(),
                    keyboardOptions=KeyboardOptions(keyboardType=androidx.compose.ui.text.input.KeyboardType.Password),modifier=Modifier.fillMaxWidth())
            }
            if(again.isNotEmpty() && !valid)Text(stringResource(R.string.backup_password_mismatch),color=c.amber,fontSize=12.sp)
            Action(stringResource(R.string.autobackup_folder),Modifier.fillMaxWidth(),valid) {
                if(valid && !busy)runCatching {choose.launch(null)}.onFailure {problem=true}
            }
        }
        if(problem)Text(stringResource(if(remember(busy) {org.najwa.app.platform.WorshipBackup.health(context)}==org.najwa.app.platform.WorshipBackup.Health.UNREADABLE) R.string.autobackup_record_23 else R.string.autobackup_failed),color=c.amber,fontSize=13.sp)
    }
}

internal fun java.io.InputStream.readNBytesCompat(limit: Int): ByteArray {
    val out=java.io.ByteArrayOutputStream()
    val buffer=ByteArray(8192)
    while(true) {
        val n=read(buffer); if(n<0)break
        out.write(buffer,0,n)
        require(out.size()<=limit) {"too_large"}
    }
    return out.toByteArray()
}

// ───────────────────────────── Background running ─────────────────────────────

/** The phone's own word on Najwa's work in the background: a card while it is held back, a line that all is well otherwise. */
@Composable fun BackgroundReadiness(resumed: Int) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val maker=remember {MakerLaunch.maker()}
    if(maker?.batteryToo==false)return
    val samsung="samsung" in Build.MANUFACTURER.lowercase(Locale.ROOT)
    fun openSamsung()=listOf("com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity","com.samsung.android.sm" to "com.samsung.android.sm.ui.battery.BatteryActivity").firstOrNull {(pkg,cls)->runCatching {
        context.startActivity(Intent().setComponent(android.content.ComponentName(pkg,cls)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));true
    }.getOrDefault(false)}
    if(remember(resumed) {org.najwa.app.platform.worksInBackground(context)}) {
        // Where a maker asks for more, its own card has said so.
        if(maker==null)FormGroup(stringResource(R.string.bg_title)) {
            NoteRow(stringResource(R.string.bg_ok_23),good=true)
            if(samsung) {RowLine();LinkRow(stringResource(R.string.bg_sleeping_23),help=stringResource(R.string.bg_sleeping_help_23),glyph="sleep") {openSamsung()}}
        }
        return
    }
    SettingsCard(stringResource(R.string.bg_title),stringResource(R.string.bg_text)) {
        if(samsung) {
            Text(stringResource(R.string.bg_samsung),color=c.text,fontSize=13.sp)
            Action(stringResource(R.string.oem_open),Modifier.fillMaxWidth()) {openSamsung()}
        }
        Action(stringResource(R.string.bg_open),Modifier.fillMaxWidth(),true) {
            val list=Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            if(!openSystemSettings(context,list))
                openSystemSettings(context,Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:${context.packageName}")))
        }
        Text(stringResource(R.string.bg_why_23),color=c.secondary,fontSize=12.sp)
    }
}

/**
 * The maker's own page that lets Najwa be started by its alarms, where a phone has one. It stays until an alarm proves it was
 * set, or the person says it was; an alarm that never came brings it back.
 */
@Composable fun LaunchCard(resumed: Int) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val maker=remember {MakerLaunch.maker()} ?: return
    var needed by remember(resumed) {mutableStateOf(MakerLaunch.needed(context))}
    if(!needed)return
    var opened by rememberSaveable {mutableStateOf(false)}
    SettingsCard(stringResource(R.string.launch_title_23),stringResource(if(remember(resumed) {MakerLaunch.lost(context)}) R.string.launch_lost_23 else R.string.launch_text_23)) {
        Text(stringResource(maker.how),color=c.text,fontSize=14.sp,lineHeight=22.sp)
        Action(stringResource(R.string.oem_open),Modifier.fillMaxWidth(),!opened) {opened=true;MakerLaunch.open(context)}
        if(opened)Action(stringResource(R.string.launch_done_23),Modifier.fillMaxWidth(),true) {MakerLaunch.given(context);needed=false}
    }
}

// ───────────────────────────── One-time location ─────────────────────────────

/** Finds the nearest catalogue city to the phone's current (coarse) location. The location is
 * used once on the device and never stored: only the chosen city is saved. */
@Composable fun rememberCityLocator(onCity: (City)->Unit,onError: (Int)->Unit): Pair<Boolean,()->Unit> {
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    var busy by remember {mutableStateOf(false)}
    fun locate() {
        busy=true
        scope.launch {
            try {
                val location=currentLocation(context)
                if(location==null) {onError(R.string.locate_unavailable);return@launch}
                val city=withContext(Dispatchers.IO) {nearestCity(context,location)}
                onCity(city)
            } catch(e: kotlinx.coroutines.CancellationException) {throw e}
            catch(_: Exception) {onError(R.string.locate_failed)}
            finally {busy=false}
        }
    }
    val permission=rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {granted->
        if(granted)locate() else onError(R.string.locate_denied)
    }
    return busy to {
        if(context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED)locate()
        else permission.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
    }
}

@Suppress("MissingPermission")
internal suspend fun currentLocation(context: Context,maxAgeMinutes: Int=15,timeoutMs: Long=15_000): Location? {
    val manager=context.getSystemService(LocationManager::class.java) ?: return null
    val providers=listOfNotNull(
        if(Build.VERSION.SDK_INT>=31)LocationManager.FUSED_PROVIDER else null,
        LocationManager.NETWORK_PROVIDER,LocationManager.GPS_PROVIDER
    ).filter {runCatching {manager.isProviderEnabled(it)}.getOrDefault(false)}
    if(providers.isEmpty())return null
    // A recent fix is accurate enough (a city, or the Qibla within a degree or two), and instant.
    providers.mapNotNull {runCatching {manager.getLastKnownLocation(it)}.getOrNull()}
        .filter {System.currentTimeMillis()-it.time<maxAgeMinutes*60_000L}.maxByOrNull {it.time}?.let {return it}
    if(Build.VERSION.SDK_INT>=30) {
        for(provider in providers) {
            val found=withTimeoutOrNull(timeoutMs) {
                suspendCancellableCoroutine<Location?> {cont->
                    val signal=android.os.CancellationSignal()
                    cont.invokeOnCancellation {signal.cancel()}
                    manager.getCurrentLocation(provider,signal,context.mainExecutor) {cont.resume(it)}
                }
            }
            if(found!=null)return found
        }
    }
    return providers.mapNotNull {runCatching {manager.getLastKnownLocation(it)}.getOrNull()}.maxByOrNull {it.time}
}

internal fun nearestCity(context: Context,location: Location): City {
    val zone=TimeZone.getDefault().id
    val countries=CityCatalog.countries(context)
    val country=CityCatalog.countryForZone(context,zone,countries)
    fun distance(place: CityCatalog.Place)=distanceKm(location.latitude,location.longitude,place.lat,place.lon)
    fun near(place: CityCatalog.Place)=distance(place)<=60.0
    val arabic=Regex("[ء-ي]")
    val wantsArabic=context.resources.configuration.locales[0].language in setOf("ar","ur")
    // Fast path: the country the phone's time zone names. Otherwise (travel, border areas,
    // a generic GMT/UTC zone) look across the whole catalogue.
    val nearest=country?.let {choice->
        val ranked=CityCatalog.load(context,choice).sortedBy(::distance).take(25)
        val closest=ranked.firstOrNull()?.takeIf(::near) ?: return@let null
        // Some small places only carry a Latin name; prefer a close one written in the app's script.
        val readable=if(wantsArabic)ranked.firstOrNull {arabic.containsMatchIn(it.name) && distance(it)<=distance(closest)+10.0} else null
        (readable ?: closest).city(choice)
    } ?: CityCatalog.nearestAnywhere(context,location.latitude,location.longitude,countries)
        ?.takeIf {near(it.second)}?.let {(choice,place)->place.city(choice)}
    return nearest ?: City(context.say(R.string.locate_my_location),
        (location.latitude*1e4).roundToInt()/1e4,(location.longitude*1e4).roundToInt()/1e4,zone)
}
