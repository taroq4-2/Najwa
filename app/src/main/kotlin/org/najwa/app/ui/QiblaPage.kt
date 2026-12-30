package org.najwa.app.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Looper
import android.provider.Settings
import android.view.Surface
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.location.LocationManagerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.openSystemSettings
import org.najwa.core.*

/** What the compass reads: heading (true north, degrees; null without a reading), and whether to warn. */
private data class CompassReading(val heading: Float?,val calibrate: Boolean,val interference: Boolean) {
    /** The needle can be followed. */
    val sure get()=heading!=null && !calibrate && !interference
}
private fun Context.may(permission: String)=checkSelfPermission(permission)==PackageManager.PERMISSION_GRANTED

/**
 * Compass heading from the rotation-vector sensor, corrected to true north for [lat],[lon]. The raw magnetometer is
 * watched too: its accuracy says when to calibrate, and a field far from the Earth's (about 25–65 µT) means metal or a
 * magnet nearby, which throws any compass off. The sensors rest while the page is not in sight.
 */
@Composable private fun rememberHeading(lat: Double,lon: Double): CompassReading {
    val context=LocalContext.current
    val lifecycle=LocalLifecycleOwner.current.lifecycle
    var heading by remember {mutableStateOf<Float?>(null)}
    var calibrate by remember {mutableStateOf(false)}
    var interference by remember {mutableStateOf(false)}
    val declination by rememberUpdatedState(remember(lat,lon) {GeomagneticField(lat.toFloat(),lon.toFloat(),0f,System.currentTimeMillis()).declination})
    DisposableEffect(lifecycle) {
        val manager=context.getSystemService(SensorManager::class.java)
        val sensor=manager?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val magnetic=manager?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        val rotation=FloatArray(9);val flat=FloatArray(9);val upright=FloatArray(9);val orientation=FloatArray(3)
        var weak=false;var doubt=false
        // The display rotation, read safely: a wrapped (language) context may have no display of its own.
        fun displayRotation(): Int=runCatching {
            if(Build.VERSION.SDK_INT>=30)(context.findActivity()?.display ?: context.display)?.rotation ?: Surface.ROTATION_0
            else @Suppress("DEPRECATION") (context.getSystemService(android.view.WindowManager::class.java)?.defaultDisplay?.rotation ?: Surface.ROTATION_0)
        }.getOrDefault(Surface.ROTATION_0)
        val listener=object: SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                if(event.sensor.type==Sensor.TYPE_MAGNETIC_FIELD) {
                    val (x,y,z)=Triple(event.values[0],event.values[1],event.values[2])
                    interference=sqrt(x*x+y*y+z*z).let {it<20f || it>75f}
                    return
                }
                // The sensor's own estimate of its error, where the phone gives one (radians).
                doubt=event.values.size>4 && event.values[4]>Math.toRadians(25.0)
                calibrate=weak || doubt
                SensorManager.getRotationMatrixFromVector(rotation,event.values)
                val (ax,ay)=when(displayRotation()) {
                    Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
                    Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
                    Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
                    else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
                }
                SensorManager.remapCoordinateSystem(rotation,ax,ay,flat)
                // Held up like a camera, the phone's top points at the sky: the way it looks is the heading then.
                val standing=abs(flat[8])<.42f
                if(standing)SensorManager.remapCoordinateSystem(flat,SensorManager.AXIS_X,SensorManager.AXIS_Z,upright)
                SensorManager.getOrientation(if(standing) upright else flat,orientation)
                val raw=((Math.toDegrees(orientation[0].toDouble()).toFloat()+declination)+720f)%360f
                // Low-pass across the 0/360 seam so the needle does not jitter.
                heading=heading?.let {old->
                    val delta=((raw-old+540f)%360f)-180f
                    (old+delta*.15f+360f)%360f
                } ?: raw
            }
            override fun onAccuracyChanged(sensor: Sensor,accuracy: Int) {
                if(sensor.type==Sensor.TYPE_MAGNETIC_FIELD) {weak=accuracy<=SensorManager.SENSOR_STATUS_ACCURACY_LOW;calibrate=weak || doubt}
            }
        }
        fun start() {
            if(sensor!=null)manager.registerListener(listener,sensor,SensorManager.SENSOR_DELAY_UI)
            if(magnetic!=null)manager.registerListener(listener,magnetic,SensorManager.SENSOR_DELAY_UI)
        }
        val observer=LifecycleEventObserver {_,event->when(event) {
            Lifecycle.Event.ON_RESUME -> start()
            Lifecycle.Event.ON_PAUSE -> manager?.unregisterListener(listener)
            else -> {}
        }}
        lifecycle.addObserver(observer)
        onDispose {lifecycle.removeObserver(observer);manager?.unregisterListener(listener)}
    }
    return CompassReading(heading,calibrate,interference)
}

private tailrec fun Context.findActivity(): android.app.Activity?=when(this) {
    is android.app.Activity -> this
    is android.content.ContextWrapper -> baseContext.findActivity()
    else -> null
}

/** The better of two fixes: a new one replaces a sharper one only after a minute. */
private fun better(old: Location?,new: Location)=if(old!=null && old.accuracy<new.accuracy && new.time-old.time<60_000) old else new

/**
 * The qibla compass. The direction is worked out from where the phone is, once its location is allowed (used while this
 * page is open and never stored), and from the chosen city's centre otherwise. Beside the Haram, or with a place too
 * uncertain for its distance, no direction is claimed. [onPlace] makes the nearest city to here the app's city.
 */
@Composable fun QiblaScreen(p: Preferences,onBack: ()->Unit,onPlace: (City)->Unit={},onCity: ()->Unit) {
    val c=LocalPalette.current
    val context=LocalContext.current
    val scope=rememberCoroutineScope()
    val view=LocalView.current
    val lifecycle=LocalLifecycleOwner.current.lifecycle
    val hasCompass=remember {context.getSystemService(SensorManager::class.java)?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)!=null}
    // Where you stand, for this visit only (not saved anywhere).
    var here by remember {mutableStateOf<Location?>(null)}
    // The person asked for the city's own direction.
    var fromCity by remember {mutableStateOf(false)}
    var locating by remember {mutableStateOf(false)}
    var locateError by remember {mutableStateOf<Int?>(null)}
    var refused by remember {mutableStateOf(false)}
    var turns by remember {mutableIntStateOf(0)}
    val fine=remember(turns) {context.may(Manifest.permission.ACCESS_FINE_LOCATION)}
    val allowed=fine || remember(turns) {context.may(Manifest.permission.ACCESS_COARSE_LOCATION)}
    val servicesOff=remember(turns) {context.getSystemService(LocationManager::class.java)?.let {!LocationManagerCompat.isLocationEnabled(it)} ?: true}
    val at=here.takeIf {!fromCity}
    val origin=at?.let {p.city.copy(latitude=it.latitude,longitude=it.longitude)} ?: p.city
    val bearing=qiblaBearing(origin).toFloat()
    val distance=qiblaDistanceKm(origin)
    val trust=qiblaTrust(distance,at?.accuracy?.toDouble())
    val away=at?.let {distanceKm(it.latitude,it.longitude,p.city.latitude,p.city.longitude).toInt()} ?: 0
    val reading=rememberHeading(origin.latitude,origin.longitude)
    val heading=reading.heading
    val offset=heading?.let {((bearing-it+540f)%360f)-180f}
    val aligned=offset!=null && trust==QiblaTrust.SURE && reading.sure && abs(offset)<=4f
    fun locate() {
        locating=true;locateError=null;fromCity=false
        scope.launch {
            try {
                // A fix from the last minutes is fine here; a fresh one is waited for briefly per source.
                val found=currentLocation(context,maxAgeMinutes=5,timeoutMs=8_000)
                if(found==null)locateError=R.string.locate_unavailable else here=better(here,found)
            } catch(e: kotlinx.coroutines.CancellationException) {throw e}
            catch(_: Exception) {locateError=R.string.locate_unavailable}
            finally {locating=false}
        }
    }
    val permission=rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {granted->
        turns++
        if(granted.values.any {it})locate() else refused=true
    }
    fun ask()=permission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION))
    fun appSettings()=openSystemSettings(context,Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:${context.packageName}")))
    // Followed while the page is in sight, once the location is allowed; the right itself is asked for by the button only.
    DisposableEffect(lifecycle,allowed,fine,fromCity) {
        val manager=context.getSystemService(LocationManager::class.java)
        val listener=object: LocationListener {
            override fun onLocationChanged(location: Location) {here=better(here,location);locateError=null}
            override fun onProviderDisabled(provider: String) {}
            override fun onProviderEnabled(provider: String) {}
            @Deprecated("Called by Android 8 and 9") override fun onStatusChanged(provider: String?,status: Int,extras: android.os.Bundle?) {}
        }
        @SuppressLint("MissingPermission") fun follow() {
            if(manager==null || !allowed || fromCity)return
            val sources=if(Build.VERSION.SDK_INT>=31) listOf(LocationManager.FUSED_PROVIDER) else listOfNotNull(LocationManager.NETWORK_PROVIDER,LocationManager.GPS_PROVIDER.takeIf {fine})
            sources.forEach {source->runCatching {
                manager.getLastKnownLocation(source)?.takeIf {System.currentTimeMillis()-it.time<300_000}?.let {here=better(here,it)}
                manager.requestLocationUpdates(source,5_000L,5f,listener,Looper.getMainLooper())
            }}
        }
        val observer=LifecycleEventObserver {_,event->when(event) {
            Lifecycle.Event.ON_RESUME -> {turns++;follow()}
            Lifecycle.Event.ON_PAUSE -> manager?.removeUpdates(listener)
            else -> {}
        }}
        lifecycle.addObserver(observer)
        onDispose {lifecycle.removeObserver(observer);manager?.removeUpdates(listener)}
    }
    // A short tick when you come round to face the Qibla.
    LaunchedEffect(aligned) {if(aligned)view.performHapticFeedback(if(Build.VERSION.SDK_INT>=30) android.view.HapticFeedbackConstants.CONFIRM else android.view.HapticFeedbackConstants.LONG_PRESS)}

    BackLink(stringResource(R.string.qibla_back),onBack)
    PageHeading(stringResource(R.string.qibla_title),stringResource(R.string.qibla_intro))
    // Said first, where it is seen: without the location the qibla is reckoned from the city's centre.
    @Composable fun Notice(text: String,action: String?=null,good: Boolean=false,onClick: ()->Unit={}) {FormGroup {if(action==null)NoteRow(text,good=good) else NoteRow(text,action,good=good) {onClick()}}}
    when {
        servicesOff -> Notice(stringResource(R.string.qibla_services_off_23),stringResource(R.string.settings_fix)) {openSystemSettings(context,Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))}
        refused && !allowed -> Notice(stringResource(R.string.qibla_denied_23,p.city.shown()),stringResource(R.string.settings_fix)) {appSettings()}
        trust==QiblaTrust.UNKNOWN && allowed && !fine -> Notice(stringResource(R.string.qibla_precise_off_23),stringResource(R.string.qibla_precise_allow_23)) {if(refused) appSettings() else {refused=true;ask()}}
    }
    if(trust==QiblaTrust.BESIDE)Notice(stringResource(R.string.qibla_at_haram))
    else if(trust==QiblaTrust.UNKNOWN)Notice(stringResource(R.string.qibla_near_makkah))
    // Somewhere else than the chosen city: the qibla is right, the prayer times are not.
    if(at!=null && away>=100)Notice(stringResource(R.string.qibla_far_23,p.city.shown(),digits(away)),stringResource(R.string.qibla_make_city_23)) {
        scope.launch {runCatching {withContext(Dispatchers.IO) {nearestCity(context,at)}}.onSuccess(onPlace).onFailure {locateError=R.string.locate_failed}}
    }
    val description=when {
        trust==QiblaTrust.UNKNOWN -> stringResource(R.string.qibla_near_makkah)
        aligned -> stringResource(R.string.qibla_aligned)
        offset!=null -> numberText(if(offset>0) R.string.qibla_turn_right else R.string.qibla_turn_left,abs(offset).roundToInt())
        else -> numberText(R.string.qibla_degrees,bearing.roundToInt())
    }
    val cardinals=stringResource(R.string.qibla_cardinals).split(",")
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.fillMaxWidth().padding(20.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(14.dp)) {
            val spoken=numberText(R.string.qibla_degrees,bearing.roundToInt())
            Box(Modifier.widthIn(max=330.dp).fillMaxWidth(.86f).aspectRatio(1f).alpha(if(trust==QiblaTrust.UNKNOWN || hasCompass && heading==null) .4f else 1f)
                .clearAndSetSemantics {contentDescription=spoken;stateDescription=description},contentAlignment=Alignment.Center) {
                QiblaDial(heading ?: 0f,bearing,aligned,cardinals,c)
            }
            if(trust!=QiblaTrust.UNKNOWN)Text(description,color=if(aligned)c.mint else c.text,fontSize=19.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
            // Heard once when the side to turn to changes, not at every degree.
            val side=when {trust==QiblaTrust.UNKNOWN || offset==null->0;aligned->1;abs(offset)<8f || abs(offset)>172f->-1;offset>0->2;else->3}
            var said by remember {mutableStateOf("")}
            LaunchedEffect(side) {if(side>0)said=description}
            Box(Modifier.size(1.dp).semantics {contentDescription=said;liveRegion=LiveRegionMode.Polite})
            when {
                !hasCompass -> NoteRow(numberText(R.string.qibla_no_compass,bearing.roundToInt()))
                reading.interference -> NoteRow(stringResource(R.string.qibla_interference))
                reading.calibrate || heading==null -> NoteRow(stringResource(R.string.qibla_calibrate_now_23))
                else -> Text(stringResource(R.string.qibla_calibrate),color=c.secondary,fontSize=12.sp,textAlign=TextAlign.Center)
            }
        }
    }
    FormGroup {
        Column(Modifier.padding(vertical=14.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            QiblaFact("qibla",numberText(R.string.qibla_degrees,bearing.roundToInt()))
            QiblaFact("ruler",stringResource(R.string.qibla_distance_23,Counts.format(context,distance.roundToInt().toLong())))
            QiblaFact("pin",if(at!=null) stringResource(R.string.qibla_here_accuracy_23,Counts.format(context,at.accuracy.roundToInt().coerceAtLeast(1).toLong())) else p.city.shown())
        }
    }
    MainButton(stringResource(if(locating) R.string.qibla_locating else R.string.qibla_use_location),"pin",enabled=!locating) {
        if(fine)locate() else if(allowed && refused)locate() else ask()
    }
    locateError?.let {Text(stringResource(it),color=c.amber,fontSize=13.sp,modifier=Modifier.padding(top=8.dp))}
    if(at==null && trust!=QiblaTrust.UNKNOWN && distance<250)Text(stringResource(R.string.qibla_near_23),color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(top=8.dp))
    Text(stringResource(R.string.qibla_location_note),color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(top=8.dp))
    if(at!=null)TextButton(onClick={fromCity=true}) {Text(stringResource(R.string.qibla_use_city,p.city.shown()),color=c.mint)}
    else TextButton(onClick=onCity) {Text(stringResource(R.string.qibla_change_city),color=c.mint)}
}

@Composable private fun QiblaFact(glyph: String,text: String) {
    val c=LocalPalette.current
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {Glyph(glyph,c.mint,Modifier.size(18.dp));Text(text,color=c.text,fontSize=14.sp)}
}

/** The dial and its needle, both worked out from the same heading so neither runs ahead of the other. */
@Composable private fun QiblaDial(heading: Float,bearing: Float,aligned: Boolean,cardinals: List<String>,c: Palette) {
    val ring=if(aligned) c.mint else c.border
    val accent=if(aligned) c.mint else c.amber
    val letterColor=c.secondary.toArgb();val northColor=c.amber.toArgb()
    Canvas(Modifier.fillMaxSize()) {
        val r=size.minDimension/2-16.dp.toPx()
        val center=Offset(size.width/2,size.height/2+8.dp.toPx())
        drawCircle(c.surface,r,center)
        drawCircle(ring,r-2.dp.toPx(),center,style=Stroke(if(aligned) 4.dp.toPx() else 2.dp.toPx()))
        // The dial turns with the phone: north stays north.
        rotate(-heading,center) {
            for(i in 0 until 60) {
                val long=i%5==0
                val a=Math.toRadians(i*6.0-90)
                val inner=r-(if(long) 18.dp.toPx() else 11.dp.toPx());val outer=r-6.dp.toPx()
                drawLine(if(long) c.text.copy(alpha=.7f) else c.secondary.copy(alpha=.45f),Offset(center.x+inner*cos(a).toFloat(),center.y+inner*sin(a).toFloat()),
                    Offset(center.x+outer*cos(a).toFloat(),center.y+outer*sin(a).toFloat()),if(long) 2.2f.dp.toPx() else 1.dp.toPx(),StrokeCap.Round)
            }
            // Qibla needle with the Kaaba at its tip.
            rotate(bearing,center) {
                val top=center.y-r+34.dp.toPx();val k=22.dp.toPx()
                drawLine(accent,center,Offset(center.x,top+k),5.dp.toPx(),StrokeCap.Round)
                drawCircle(accent.copy(alpha=.16f),k,Offset(center.x,top+k/2))
                drawRoundRect(androidx.compose.ui.graphics.Color(0xFF141414),Offset(center.x-k/2,top),Size(k,k),CornerRadius(3.dp.toPx()))
                drawLine(androidx.compose.ui.graphics.Color(0xFFE3B75C),Offset(center.x-k/2,top+k*.32f),Offset(center.x+k/2,top+k*.32f),3.dp.toPx())
            }
        }
        // North, east, south and west, kept upright as the dial turns; a letter the Kaaba would cover steps inside.
        val paint=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {textAlign=android.graphics.Paint.Align.CENTER;textSize=15.sp.toPx();isFakeBoldText=true}
        cardinals.take(4).forEachIndexed {i,letter->
            val apart=((i*90-bearing+900f)%360f)-180f
            val aside=if(abs(apart)<10f) (if(apart<0) -16 else 16) else 0
            val a=Math.toRadians(i*90.0+aside-heading)
            val d=r-(if(abs(apart)<22f) 84.dp else 36.dp).toPx()
            paint.color=if(i==0) northColor else letterColor
            drawContext.canvas.nativeCanvas.drawText(letter,center.x+d*sin(a).toFloat(),center.y-d*cos(a).toFloat()+paint.textSize*.35f,paint)
        }
        drawCircle(accent,7.dp.toPx(),center)
        // Fixed marker: the top of the phone.
        val top=Path();top.moveTo(center.x,center.y-r-2.dp.toPx());top.lineTo(center.x-8.dp.toPx(),center.y-r-16.dp.toPx());top.lineTo(center.x+8.dp.toPx(),center.y-r-16.dp.toPx());top.close()
        drawPath(top,if(aligned) c.mint else c.text)
    }
}
