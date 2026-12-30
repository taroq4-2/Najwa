package org.najwa.app.ui

import android.content.Context
import android.os.Build
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.najwa.core.Accent
import org.najwa.core.PrayerStatus
import org.najwa.core.Stage

// Madar Al-Sakeenah, Najwa's identity on every platform: ink, jade and dawn gold, with quiet orbits behind the next prayer.

/** The identity's fixed colours. */
object Madar {
    val ink=Color(0xFF193C30);val paper=Color(0xFFF7F6EF);val deep=Color(0xFF0F2E24);val night=Color(0xFF081C19);val emerald=Color(0xFF184B3C)
    val mint=Color(0xFFA5E8C4);val ivory=Color(0xFFF6F4EC);val sage=Color(0xFFB8CBC0);val gold=Color(0xFFF0C787);val coral=Color(0xFFFF9E6D);val sky=Color(0xFF8FD0E6)
}

/** The seven shades of a colour the person can choose. White words stand on [light] only, never on [fill]. */
data class Shades(val fill: Color,val light: Color,val dark: Color,val dayStart: Color,val nightStart: Color,val nightMid: Color,val nightEnd: Color,
                  /** Text, symbols and switches that can be tapped at night: [fill], or a brighter one where it would be too dim. */
                  val nightAction: Color=fill)
private fun shades(fill: Long,light: Long,dark: Long,dayStart: Long,nightStart: Long,nightMid: Long,nightEnd: Long,nightAction: Long=fill)=
    Shades(Color(0xFF000000 or fill),Color(0xFF000000 or light),Color(0xFF000000 or dark),Color(0xFF000000 or dayStart),Color(0xFF000000 or nightStart),Color(0xFF000000 or nightMid),Color(0xFF000000 or nightEnd),Color(0xFF000000 or nightAction))
private val jade=shades(0x3EB28C,0x126D53,0xA5E8C4,0xDDF2E6,0x1E4B3C,0x102E27,0x081C19)
private val skyShades=shades(0x3A8FD6,0x1F5FA0,0x9CCBF5,0xDDEAF7,0x17405F,0x0F2638,0x071520)
private val goldShades=shades(0xC8923A,0x8A5A14,0xF2CF8E,0xF8EBD3,0x463616,0x2A2110,0x171208)
private val violetShades=shades(0x7C6BD6,0x5A48B0,0xC6BBFA,0xE9E5FB,0x332B62,0x1E1A3B,0x100E22,0x8E7EE0)
private val roseShades=shades(0xCB5F8B,0x9A3560,0xF5B5CD,0xFAE4EC,0x512339,0x301523,0x1B0B14,0xD26C97)
val Accent.shades: Shades get()=when(this) {Accent.JADE->jade;Accent.SKY->skyShades;Accent.GOLD->goldShades;Accent.VIOLET->violetShades;Accent.ROSE->roseShades}

/** The page colours in the chosen colour; [strong] is for whoever asked the phone for more contrast. */
fun palette(dark: Boolean,accent: Accent=Accent.JADE,strong: Boolean=false): Palette {
    val s=accent.shades
    val base=if(dark) Palette(Color(0xFF071715),Color(0xFF112521),Color(0xFFF6F4EC),Color(0xFFA9C0B6),Color(0xFF2D4840),s.nightAction,s.dark,Color(0xFFF0C787),
            if(accent==Accent.JADE) Color(0xFF1B3B32) else s.nightStart,Color(0xFF29483D),true,Color(0xFFFF9E6D),Color(0xFF3A2F14),Color(0xFFF0B85A),s)
        else Palette(Color(0xFFF5F3EB),Color(0xFFFEFDF7),Color(0xFF19352E),Color(0xFF536B60),Color(0xFFD8E0D4),s.light,s.light,Color(0xFF81551E),
            if(accent==Accent.JADE) Color(0xFFE6F1E8) else s.dayStart,Color(0xFFDCE7DE),false,Color(0xFFB4471B),Color(0xFFFAEEDA),Color(0xFF854F0B),s)
    return when {
        !strong->base
        dark->base.copy(secondary=Color(0xFFF6F4EC),border=Color(0xFFA9C0B6),track=Color(0xFF5F8274))
        else->base.copy(secondary=Color(0xFF19352E),border=Color(0xFF536B60),track=Color(0xFF8FA79B))
    }
}

/** The phone's own request for more contrast. */
fun wantsContrast(context: Context): Boolean = runCatching {
    when {
        Build.VERSION.SDK_INT>=36 && context.getSystemService(AccessibilityManager::class.java).let {it.javaClass.getMethod("isHighContrastTextEnabled").invoke(it)==true}->true
        Build.VERSION.SDK_INT>=34->context.getSystemService(android.app.UiModeManager::class.java).contrast>=.5f
        Build.VERSION.SDK_INT<31->Settings.Secure.getInt(context.contentResolver,"high_text_contrast_enabled",0)==1
        else->false
    }
}.getOrDefault(false)

/** "Remove animations" in the phone's accessibility settings. */
fun stillMotion(context: Context): Boolean = runCatching {Settings.Global.getFloat(context.contentResolver,Settings.Global.ANIMATOR_DURATION_SCALE,1f)==0f}.getOrDefault(false)
@Composable fun rememberStill(): Boolean {val context=LocalContext.current;return remember(context) {stillMotion(context)}}

/** The colour of a stage as ink on the app's own pages and cards. */
fun Palette.stage(s: Stage): Color = when(s) {
    Stage.ADHAN->mint
    Stage.SOON->if(dark) Color(0xFFFF9E6D) else Color(0xFFB4471B)
    Stage.IQAMA->if(dark) Color(0xFFF0C787) else Color(0xFF81551E)
    Stage.PRAYER->if(dark) Color(0xFF8FD0E6) else Color(0xFF1F6E8C)
}
/** Where the card's gradient begins at a stage. */
fun Palette.stageStart(s: Stage): Color = when(s) {
    Stage.ADHAN->if(dark) accent.nightStart else accent.dayStart
    Stage.SOON->if(dark) Color(0xFF43291E) else Color(0xFFFBE7DC)
    Stage.IQAMA->if(dark) Color(0xFF3A2E22) else Color(0xFFF8EBD3)
    Stage.PRAYER->if(dark) Color(0xFF163A48) else Color(0xFFDDEEF5)
}
fun Palette.cardStops(s: Stage): List<Color> = if(dark) listOf(stageStart(s),accent.nightMid,accent.nightEnd) else listOf(stageStart(s),Color(0xFFEFF8F3),Color(0xFFFBFDFC))
/** Words on the card of the next prayer. */
val Palette.cardText: Color get()=if(dark) Madar.ivory else Madar.ink
val Palette.cardDetail: Color get()=if(dark) Madar.sage else Color(0xFF536B60)

/** How a prayer was prayed: each has its own mark too, so the meaning never rests on colour alone. */
/** Signs and words on the colour of a prayer's status: those colours do not change with the night. */
val STATUS_INK=Color(0xFF081C19)
fun Palette.status(s: PrayerStatus): Color = when(s) {PrayerStatus.JAMAAH->Color(0xFFC89A4E);PrayerStatus.ON_TIME->accent.fill;PrayerStatus.LATE->Color(0xFF5AA9D6);PrayerStatus.MISSED->Color(0xFFD9744A)}
val PrayerStatus.glyph: String get()=when(this) {PrayerStatus.JAMAAH->"people";PrayerStatus.ON_TIME->"check";PrayerStatus.LATE->"clock";PrayerStatus.MISSED->"minus"}

/** The page behind everything: the identity's paper or ink with a breath of the chosen colour. */
fun Modifier.brandBackground(c: Palette)=drawWithCache {
    // Two wide gradients over the whole screen, in every frame of every scroll, are more than a modest phone can fill in time.
    // They are painted once, small, with the paper under them, and one picture is laid behind the page.
    val w=(size.width/BACKDROP).toInt().coerceAtLeast(1);val h=(size.height/BACKDROP).toInt().coerceAtLeast(1)
    val picture=ImageBitmap(w,h,hasAlpha=false)
    val unit=1.dp.toPx()/BACKDROP
    CanvasDrawScope().draw(this,layoutDirection,androidx.compose.ui.graphics.Canvas(picture),Size(w.toFloat(),h.toFloat())) {
        drawRect(c.bg)
        val a=Offset(size.width*.1f,-size.height*.05f);val b=Offset(size.width*1.05f,size.height*.75f)
        drawCircle(Brush.radialGradient(listOf(c.accent.fill.copy(alpha=.16f),Color.Transparent),a,460*unit),460*unit,a)
        drawCircle(Brush.radialGradient(listOf(Madar.gold.copy(alpha=.09f),Color.Transparent),b,420*unit),420*unit,b)
    }
    val whole=androidx.compose.ui.unit.IntSize(kotlin.math.ceil(size.width).toInt(),kotlin.math.ceil(size.height).toInt())
    onDrawBehind {drawImage(picture,dstSize=whole,filterQuality=androidx.compose.ui.graphics.FilterQuality.Low)}
}
private const val BACKDROP=4f

/** The orbits: wide quiet circles entering from the upper corner. */
fun DrawScope.orbits(accent: Color,fill: Color) {
    val rtl=layoutDirection==LayoutDirection.Rtl
    val center=Offset(if(rtl) size.width*.35f else size.width*.65f,0f);val r=maxOf(size.width*.65f,size.height*.72f)
    drawCircle(accent.copy(alpha=.035f),r+84.dp.toPx(),center)
    drawCircle(accent.copy(alpha=.035f),r+42.dp.toPx(),center)
    drawCircle(fill.copy(alpha=.24f),r,center)
    drawCircle(accent.copy(alpha=.14f),r,center,style=Stroke(1.dp.toPx()))
    val glow=Offset(if(rtl) 24.dp.toPx() else size.width-24.dp.toPx(),0f)
    drawCircle(Brush.radialGradient(listOf(accent.copy(alpha=.20f),Color.Transparent),glow,90.dp.toPx()),90.dp.toPx(),glow)
}
/** The surface of the next prayer's card: the stage's colour above, the identity's quiet below. */
fun Modifier.heroSurface(c: Palette,s: Stage)=drawBehind {
    drawRect(Brush.linearGradient(c.cardStops(s),if(layoutDirection==LayoutDirection.Rtl) Offset(size.width,0f) else Offset.Zero,if(layoutDirection==LayoutDirection.Rtl) Offset(0f,size.height) else Offset(size.width,size.height)))
    orbits(c.stage(s),c.stageStart(s))
}

/** How much of the wait has passed, brightest at its moving end. It fills from the reading side: from the right in Arabic. */
@Composable fun StageBar(value: Float,color: Color,modifier: Modifier=Modifier,track: Color=LocalPalette.current.track,height: Dp=4.dp,dot: Boolean=true,/** What has passed runs in a soft wave, and what is left lies straight. */ wave: Boolean=false) {
    val v by animateFloatAsState(value.coerceIn(0f,1f),label="stage")
    val path=remember {Path()}
    Canvas(modifier.fillMaxWidth().height(height).clearAndSetSemantics {}) {
        val rtl=layoutDirection==LayoutDirection.Rtl;val corner=CornerRadius(size.height/2)
        if(wave) {
            val end=size.width*v;val long=26.dp.toPx();val high=2.6.dp.toPx();val mid=size.height/2;val gap=9.dp.toPx();val pen=Stroke(height.toPx(),cap=StrokeCap.Round)
            fun at(x: Float)=if(rtl) size.width-x else x
            if(end+gap<size.width)drawLine(track,Offset(at(end+gap),mid),Offset(at(size.width),mid),height.toPx(),StrokeCap.Round)
            if(end>0f) {
                path.rewind();path.moveTo(at(0f),mid);var x=0f
                // It settles into the straight at both ends.
                while(x<end) {x=minOf(x+2f,end);val ease=minOf(x,end-x,long/2)/(long/2);path.lineTo(at(x),mid+high*ease*kotlin.math.sin(2*Math.PI*x/long).toFloat())}
                drawPath(path,color,style=pen)
            }
            drawCircle(color.copy(alpha=.22f),height.toPx()*2.2f,Offset(at(end),mid));drawCircle(color,height.toPx()*1.35f,Offset(at(end),mid))
            return@Canvas
        }
        drawRoundRect(track,cornerRadius=corner)
        val w=maxOf(size.width*v,if(v>0f) size.height else 0f);if(w<=0f) return@Canvas
        val left=if(rtl) size.width-w else 0f
        drawRoundRect(Brush.horizontalGradient(if(rtl) listOf(color,color.copy(alpha=.55f)) else listOf(color.copy(alpha=.55f),color),left,left+w),Offset(left,0f),Size(w,size.height),corner)
        if(dot) {
            val end=Offset(if(rtl) left.coerceAtLeast(0f) else w,size.height/2)
            drawCircle(color.copy(alpha=.25f),size.height*2.6f,end);drawCircle(color,size.height*1.5f,end)
        }
    }
}

/** A ring that fills from the top, clockwise in every language. */
@Composable fun Ring(value: Float,color: Color,modifier: Modifier=Modifier,width: Dp=10.dp,content: @Composable BoxScope.()->Unit={}) {
    val v by animateFloatAsState(value.coerceIn(0f,1f),label="ring")
    Box(modifier.drawBehind {
        val w=width.toPx();val box=Size(size.width-w,size.height-w);val at=Offset(w/2,w/2)
        drawArc(color.copy(alpha=.18f),0f,360f,false,at,box,style=Stroke(w))
        if(v>0f) drawArc(color,-90f,360f*v,false,at,box,style=Stroke(w,cap=StrokeCap.Round))
    },contentAlignment=Alignment.Center,content=content)
}

/** A white glyph on a full colour, as the settings and the new places are drawn. */
@Composable fun ColorBadge(glyph: String,color: Color,size: Int=34,modifier: Modifier=Modifier) {
    Box(modifier.size(size.dp).background(Brush.verticalGradient(listOf(color.copy(alpha=.86f),color)),RoundedCornerShape((size*.28f).dp)),contentAlignment=Alignment.Center) {
        Glyph(glyph,Color.White,Modifier.size((size*.54f).dp))
    }
}
/** A quiet tinted badge, as beside the day's times. */
@Composable fun SoftBadge(glyph: String,color: Color=LocalPalette.current.mint,size: Int=38,modifier: Modifier=Modifier) {
    Box(modifier.size(size.dp).background(color.copy(alpha=.13f),RoundedCornerShape((size*.36f).dp)),contentAlignment=Alignment.Center) {Glyph(glyph,color,Modifier.size((size*.5f).dp))}
}
