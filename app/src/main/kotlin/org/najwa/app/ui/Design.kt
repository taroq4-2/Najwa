package org.najwa.app.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.material3.*
import androidx.compose.ui.text.style.TextAlign

data class Palette(val bg: Color,val surface: Color,val text: Color,val secondary: Color,val border: Color,
    /** What can be tapped: the deep shade by day, the bright one by night. */
    val green: Color,
    /** The chosen colour as ink. */
    val mint: Color,val amber: Color,val selected: Color,val track: Color,val dark: Boolean=false,
    val coral: Color=Color(0xFFFF9E6D),val goldTint: Color=Color(0xFF3A2F14),val goldInk: Color=Color(0xFFF0B85A),val accent: Shades=org.najwa.core.Accent.JADE.shades) {
    /** The fill under white words, in both appearances. */
    val solid: Color get()=accent.light
}
// Madar Al-Sakeenah: ink, jade and dawn-gold (see Madar.kt).
val Dark=palette(true)
val Light=palette(false)
val LocalPalette=staticCompositionLocalOf { Dark }
@Composable fun Panel(modifier: Modifier=Modifier, radius: Int=26, selected: Boolean=false, content: @Composable ColumnScope.()->Unit) {
    val c=LocalPalette.current; val shape=RoundedCornerShape(radius.dp)
    Column(modifier.clip(shape).background(if(selected) c.selected else c.surface,shape).border(1.dp,if(selected)c.green else c.border,shape),content=content)
}
@Composable fun Action(label: String,modifier: Modifier=Modifier,primary: Boolean=false,onClick: ()->Unit) {
    val c=LocalPalette.current
    val touch=remember {androidx.compose.foundation.interaction.MutableInteractionSource()}
    if(primary) Button(onClick=onClick,modifier=modifier.heightIn(min=52.dp).morph(touch,26.dp,13.dp),shape=androidx.compose.ui.graphics.RectangleShape,colors=solidColors(),interactionSource=touch) {
        Text(uiText(label),fontSize=15.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
    } else OutlinedButton(onClick=onClick,modifier=modifier.heightIn(min=50.dp),shape=RoundedCornerShape(25.dp),border=androidx.compose.foundation.BorderStroke(1.dp,c.border)) {
        Text(uiText(label),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Medium,textAlign=TextAlign.Center)
    }
}

/** White words on the deep shade of the chosen colour, in both appearances. */
@Composable fun solidColors(color: Color=LocalPalette.current.solid)=ButtonDefaults.buttonColors(containerColor=color,contentColor=Color.White,disabledContainerColor=LocalPalette.current.track,disabledContentColor=LocalPalette.current.secondary)

/** [accent]: the colour the person chose; [dynamic]: the wallpaper's own colour instead (Material You, Android 12+). The rest of the identity stays. */
@Composable fun NajwaTheme(dark: Boolean,dynamic: Boolean=false,accent: org.najwa.core.Accent=org.najwa.core.Accent.JADE,content: @Composable ()->Unit) {
    val context=androidx.compose.ui.platform.LocalContext.current
    val strong=remember(context) {wantsContrast(context)}
    val base0=remember(dark,accent,strong) {palette(dark,accent,strong)}
    val c=if(dynamic && android.os.Build.VERSION.SDK_INT>=31) {
        val day=dynamicLightColorScheme(context);val night=dynamicDarkColorScheme(context);val system=if(dark)night else day
        base0.copy(green=system.primary,mint=system.primary,selected=system.primaryContainer.copy(alpha=if(dark)1f else .7f),
            accent=Shades(if(dark)night.primary else day.primary,day.primary,night.primary,day.primaryContainer,night.primaryContainer,base0.accent.nightMid,base0.accent.nightEnd))
    } else base0
    val base=if(dark)darkColorScheme() else lightColorScheme()
    val scheme=base.copy(primary=if(dark)c.green else c.mint,onPrimary=if(dark)Color(0xFF071715) else Color.White,
        primaryContainer=c.selected,onPrimaryContainer=c.mint,secondary=c.mint,onSecondary=c.bg,
        secondaryContainer=c.selected,onSecondaryContainer=c.text,background=c.bg,onBackground=c.text,
        surface=c.surface,onSurface=c.text,surfaceVariant=c.selected,onSurfaceVariant=c.secondary,
        surfaceContainerHigh=c.surface,surfaceContainer=c.surface,surfaceContainerLow=c.surface,
        outline=c.border,outlineVariant=c.border,error=c.amber)
    val locale=androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    val direction=if(android.text.TextUtils.getLayoutDirectionFromLocale(locale)==android.view.View.LAYOUT_DIRECTION_RTL)
        androidx.compose.ui.unit.LayoutDirection.Rtl else androidx.compose.ui.unit.LayoutDirection.Ltr
    CompositionLocalProvider(LocalPalette provides c,androidx.compose.ui.platform.LocalLayoutDirection provides direction) {
        // Where one writes is rounded as everything round it is.
        MaterialTheme(colorScheme=scheme,typography=najwaTypography(),shapes=FIELDS) {
            // A line is as high as its own words ask, not as the body's size asks. Said here and not in the type scale: a field's
            // label moves between two sizes of that scale, and both must speak the same unit.
            ProvideTextStyle(LocalTextStyle.current.copy(lineHeight=androidx.compose.ui.unit.TextUnit(1.5f,androidx.compose.ui.unit.TextUnitType.Em)),content)
        }
    }
}
private val FIELDS=Shapes(extraSmall=RoundedCornerShape(15.dp))
/** A soft colour family for each settings section and adhkar category, readable in both themes. */
data class Tone(val tint: Color,val ink: Color)
@Composable fun accent(name: String): Tone {
    val c=LocalPalette.current
    val d=c.dark
    return when(name) {
        // Najwa's own colour: when another was chosen for the app, that one.
        "teal"->if(c.accent!=org.najwa.core.Accent.JADE.shades) Tone(c.selected,c.mint) else if(d) Tone(Color(0xFF123A33),Color(0xFF5DCAA5)) else Tone(Color(0xFFE1F5EE),Color(0xFF0F6E56))
        "amber"->if(d) Tone(Color(0xFF3A2F14),Color(0xFFF0B85A)) else Tone(Color(0xFFFAEEDA),Color(0xFF854F0B))
        "blue"->if(d) Tone(Color(0xFF1C2A45),Color(0xFF8DBCEE)) else Tone(Color(0xFFE6F1FB),Color(0xFF185FA5))
        "violet"->if(d) Tone(Color(0xFF2A2546),Color(0xFFB4AEF0)) else Tone(Color(0xFFEEEDFE),Color(0xFF534AB7))
        "pink"->if(d) Tone(Color(0xFF3A2230),Color(0xFFEE9DB9)) else Tone(Color(0xFFFBEAF0),Color(0xFF993556))
        "coral"->if(d) Tone(Color(0xFF3A2219),Color(0xFFF2A588)) else Tone(Color(0xFFFAECE7),Color(0xFF993C1D))
        else->Tone(c.selected,c.mint)
    }
}
/** A rounded tinted square holding a glyph. */
@Composable fun IconBadge(glyph: String,a: Tone,size: Int=42,modifier: Modifier=Modifier) {
    Box(modifier.size(size.dp).background(a.tint,RoundedCornerShape((size/3).dp)),contentAlignment=Alignment.Center) {Glyph(glyph,a.ink,Modifier.size((size*0.5f).dp))}
}

@Composable fun Mark(modifier: Modifier=Modifier) {
    androidx.compose.foundation.Image(
        androidx.compose.ui.res.painterResource(org.najwa.app.R.drawable.ic_najwa_mark), null,
        modifier.size(36.dp), colorFilter=androidx.compose.ui.graphics.ColorFilter.tint(LocalPalette.current.mint)
    )
}
@Composable fun Glyph(name: String,color: Color=LocalPalette.current.secondary,modifier: Modifier=Modifier) {
    val rtl=androidx.compose.ui.platform.LocalLayoutDirection.current==androidx.compose.ui.unit.LayoutDirection.Rtl
    Canvas(modifier.size(22.dp)) {
        val unit=size.width/24; val stroke=1.8f*unit
        fun line(x: Float,y: Float,x2: Float,y2: Float) = drawLine(color,Offset(x*unit,y*unit),Offset(x2*unit,y2*unit),stroke,StrokeCap.Round)
        fun path(vararg points: Pair<Float,Float>) { val p=Path(); points.forEachIndexed { i,v -> if(i==0)p.moveTo(v.first*unit,v.second*unit) else p.lineTo(v.first*unit,v.second*unit) }; drawPath(p,color,style=Stroke(stroke,cap=StrokeCap.Round)) }
        when(name) {
            "home"->{path(3f to 11f,12f to 3f,21f to 11f); path(6f to 10f,6f to 21f,18f to 21f,18f to 10f)}
            "sound"->{path(3f to 9f,7f to 9f,12f to 5f,12f to 19f,7f to 15f,3f to 15f,3f to 9f); line(17f,9f,21f,15f);line(21f,9f,17f,15f)}
            "check"->path(5f to 12f,10f to 17f,20f to 7f)
            "back","chevron"->{
                val pointsRight=if(name=="back")rtl else !rtl
                val outer=if(pointsRight)9f else 15f
                val tip=24f-outer
                path(outer to 6f,tip to 12f,outer to 18f)
            }
            "up"->path(6f to 15f,12f to 9f,18f to 15f)
            "close"->{line(6f,6f,18f,18f);line(18f,6f,6f,18f)}
            "chart"->{line(5f,20f,5f,13f);line(12f,20f,12f,4f);line(19f,20f,19f,9f)}
            "people"->{drawCircle(color,3.4f*unit,Offset(9*unit,8*unit),style=Stroke(stroke));drawArc(color,180f,180f,false,Offset(3*unit,14*unit),Size(12*unit,12*unit),style=Stroke(stroke,cap=StrokeCap.Round))
                drawCircle(color,2.6f*unit,Offset(17*unit,9*unit),style=Stroke(stroke));drawArc(color,-80f,80f,false,Offset(12.5f*unit,14.5f*unit),Size(9*unit,10*unit),style=Stroke(stroke,cap=StrokeCap.Round))}
            "flame"->{val p=Path();p.moveTo(12*unit,2.5f*unit);p.cubicTo(13*unit,7*unit,19*unit,9*unit,18.5f*unit,15*unit);p.cubicTo(18*unit,19*unit,15*unit,21.5f*unit,12*unit,21.5f*unit)
                p.cubicTo(9*unit,21.5f*unit,5.5f*unit,19*unit,5.5f*unit,15*unit);p.cubicTo(5.5f*unit,12*unit,7.5f*unit,10.5f*unit,8.5f*unit,8.5f*unit);p.cubicTo(9*unit,11*unit,11.5f*unit,9*unit,12*unit,2.5f*unit);drawPath(p,color,style=Stroke(stroke,join=androidx.compose.ui.graphics.StrokeJoin.Round))}
            "pushpin"->{path(9f to 3f,15f to 3f,15f to 10f,18f to 14f,6f to 14f,9f to 10f,9f to 3f);line(12f,14f,12f,21f)}
            "bookmark"->path(6f to 3f,18f to 3f,18f to 21f,12f to 16f,6f to 21f,6f to 3f)
            "note"->{path(5f to 3f,19f to 3f,19f to 21f,5f to 21f,5f to 3f);line(8.5f,8f,15.5f,8f);line(8.5f,12f,15.5f,12f);line(8.5f,16f,12.5f,16f)}
            "filter"->{line(4f,7f,20f,7f);line(7f,12f,17f,12f);line(10f,17f,14f,17f)}
            "sort"->{line(8f,4f,8f,20f);path(4f to 8f,8f to 4f,12f to 8f);line(16f,4f,16f,20f);path(12f to 16f,16f to 20f,20f to 16f)}
            "down"->path(6f to 9f,12f to 15f,18f to 9f)
            "needle"->path(12f to 3f,18.6f to 20.4f,12f to 16.8f,5.4f to 20.4f,12f to 3f)
            "dot"->drawCircle(color,4.5f*unit)
            "widget"->{path(3f to 3f,10f to 3f,10f to 10f,3f to 10f,3f to 3f);path(14f to 3f,21f to 3f,21f to 10f,14f to 10f,14f to 3f);path(3f to 14f,10f to 14f,10f to 21f,3f to 21f,3f to 14f);path(14f to 14f,21f to 14f,21f to 21f,14f to 21f,14f to 14f)}
            "bell"->{path(5f to 17f,7f to 14f,7f to 8f,9f to 5f,15f to 5f,17f to 8f,17f to 14f,19f to 17f,5f to 17f);drawArc(color,0f,180f,false,Offset(10*unit,18*unit),Size(4*unit,3*unit),style=Stroke(stroke))}
            "palette"->{drawCircle(color,9*unit,style=Stroke(stroke));drawCircle(color,2*unit,Offset(9*unit,8*unit));drawCircle(color,2*unit,Offset(16*unit,10*unit));drawCircle(color,2*unit,Offset(10*unit,16*unit))}
            "settings"->{drawCircle(color,6.2f*unit,Offset(12*unit,12*unit),style=Stroke(stroke));drawCircle(color,2.4f*unit,Offset(12*unit,12*unit),style=Stroke(stroke))
                repeat(8) {i->val a=i*Math.PI/4+Math.PI/8;line((12+6.2*kotlin.math.cos(a)).toFloat(),(12+6.2*kotlin.math.sin(a)).toFloat(),(12+9.4*kotlin.math.cos(a)).toFloat(),(12+9.4*kotlin.math.sin(a)).toFloat())}}
            "moon"->{val p=Path();p.moveTo(16*unit,3.5f*unit);p.cubicTo(8*unit,3*unit,3*unit,8.5f*unit,3.5f*unit,13*unit);p.cubicTo(4*unit,18.5f*unit,10*unit,22*unit,17*unit,19.5f*unit)
                p.cubicTo(11.5f*unit,18*unit,8.5f*unit,14*unit,9.5f*unit,9.5f*unit);p.cubicTo(10.3f*unit,6.5f*unit,12.8f*unit,4.3f*unit,16*unit,3.5f*unit);drawPath(p,color,style=Stroke(stroke,join=androidx.compose.ui.graphics.StrokeJoin.Round))}
            "speaker"->{path(3f to 9f,7f to 9f,12f to 5f,12f to 19f,7f to 15f,3f to 15f,3f to 9f);drawArc(color,-50f,100f,false,Offset(9*unit,7*unit),Size(10*unit,10*unit),style=Stroke(stroke,cap=StrokeCap.Round))
                drawArc(color,-55f,110f,false,Offset(7*unit,3.5f*unit),Size(17*unit,17*unit),style=Stroke(stroke,cap=StrokeCap.Round))}
            "mosque"->{drawArc(color,180f,180f,false,Offset(5*unit,6*unit),Size(12*unit,12*unit),style=Stroke(stroke));path(5f to 12f,5f to 21f,17f to 21f,17f to 12f);line(11f,3f,11f,6f)
                line(20.5f,6f,20.5f,21f);line(2f,21f,22f,21f);path(9f to 21f,9f to 16f,13f to 16f,13f to 21f)}
            "mushaf"->{path(5f to 3f,18f to 3f,18f to 21f,5f to 21f,5f to 3f);line(8f,3f,8f,21f);path(13f to 9f,15.5f to 12f,13f to 15f,10.5f to 12f,13f to 9f)}
            "data"->{drawOval(color,Offset(5*unit,3*unit),Size(14*unit,5*unit),style=Stroke(stroke));line(5f,5.5f,5f,18.5f);line(19f,5.5f,19f,18.5f)
                drawArc(color,0f,180f,false,Offset(5*unit,9.5f*unit),Size(14*unit,5*unit),style=Stroke(stroke));drawArc(color,0f,180f,false,Offset(5*unit,16*unit),Size(14*unit,5*unit),style=Stroke(stroke))}
            "undo"->{drawArc(color,200f,250f,false,Offset(5*unit,5*unit),Size(14*unit,14*unit),style=Stroke(stroke,cap=StrokeCap.Round));path(3f to 7f,5.4f to 11.2f,9.6f to 9.4f)}
            "vibrate"->{path(8f to 4f,16f to 4f,16f to 20f,8f to 20f,8f to 4f);line(4f,9f,4f,15f);line(20f,9f,20f,15f);line(1.5f,10.5f,1.5f,13.5f);line(22.5f,10.5f,22.5f,13.5f)}
            "sparkle"->{val p=Path();p.moveTo(12*unit,3*unit);p.quadraticTo(13*unit,11*unit,21*unit,12*unit);p.quadraticTo(13*unit,13*unit,12*unit,21*unit);p.quadraticTo(11*unit,13*unit,3*unit,12*unit);p.quadraticTo(11*unit,11*unit,12*unit,3*unit);drawPath(p,color,style=Stroke(stroke,join=androidx.compose.ui.graphics.StrokeJoin.Round))}
            "bed"->{line(3f,6f,3f,19f);path(3f to 15f,21f to 15f,21f to 19f);path(3f to 11f,9f to 11f,9f to 15f);path(9f to 11f,18f to 11f,21f to 13.5f,21f to 15f);drawCircle(color,1.8f*unit,Offset(6*unit,8*unit))}
            "sunrise"->{drawArc(color,180f,180f,false,Offset(7*unit,10*unit),Size(10*unit,10*unit),style=Stroke(stroke));line(2f,18f,22f,18f);line(12f,3f,12f,6.5f);line(4.5f,8f,6.5f,10f);line(19.5f,8f,17.5f,10f);line(7f,21f,17f,21f)}
            "plus"->{line(12f,5f,12f,19f);line(5f,12f,19f,12f)}
            "minus"->line(5f,12f,19f,12f)
            "sun"->{drawCircle(color,4*unit,style=Stroke(stroke)); repeat(8) { i->val a=i*Math.PI/4; line((12+7*kotlin.math.cos(a)).toFloat(),(12+7*kotlin.math.sin(a)).toFloat(),(12+10*kotlin.math.cos(a)).toFloat(),(12+10*kotlin.math.sin(a)).toFloat()) }}
            "pin"->{val p=Path();p.moveTo(12*unit,22*unit);p.cubicTo(1*unit,11*unit,5*unit,3*unit,12*unit,3*unit);p.cubicTo(19*unit,3*unit,23*unit,11*unit,12*unit,22*unit);drawPath(p,color,style=Stroke(stroke));drawCircle(color,2.5f*unit,Offset(12*unit,10*unit),style=Stroke(stroke))}
            "shield"->{path(12f to 3f,20f to 7f,19f to 15f,12f to 22f,5f to 15f,4f to 7f,12f to 3f);path(8f to 12f,11f to 15f,16f to 10f)}
            "home"->{path(3f to 11f,12f to 4f,21f to 11f);path(6f to 10f,6f to 20f,18f to 20f,18f to 10f);path(10f to 20f,10f to 14f,14f to 14f,14f to 20f)}
            "globe"->{drawCircle(color,9*unit,style=Stroke(stroke));line(3f,12f,21f,12f);drawOval(color,Offset(8*unit,3*unit),Size(8*unit,18*unit),style=Stroke(stroke))}
            "star"->path(12f to 3f,14.6f to 9f,21f to 9.5f,16f to 13.8f,17.6f to 20.5f,12f to 17f,6.4f to 20.5f,8f to 13.8f,3f to 9.5f,9.4f to 9f,12f to 3f)
            "share"->{drawCircle(color,2.6f*unit,Offset(18*unit,5*unit),style=Stroke(stroke));drawCircle(color,2.6f*unit,Offset(6*unit,12*unit),style=Stroke(stroke));drawCircle(color,2.6f*unit,Offset(18*unit,19*unit),style=Stroke(stroke));line(8.3f,10.8f,15.7f,6.2f);line(8.3f,13.2f,15.7f,17.8f)}
            "search"->{drawCircle(color,6.5f*unit,Offset(10.5f*unit,10.5f*unit),style=Stroke(stroke));line(15.5f,15.5f,21f,21f)}
            "beads"->{for(i in 0 until 9){val a=i*Math.PI*2/9;drawCircle(color,1.6f*unit,Offset((12+7*kotlin.math.cos(a)).toFloat()*unit,(11+7*kotlin.math.sin(a)).toFloat()*unit))};line(12f,18f,12f,22f)}
            "book"->{path(12f to 6f,6f to 4f,3f to 5f,3f to 19f,6f to 18f,12f to 20f,18f to 18f,21f to 19f,21f to 5f,18f to 4f,12f to 6f);line(12f,6f,12f,20f)}
            "calendar"->{path(4f to 6f,20f to 6f,20f to 20f,4f to 20f,4f to 6f);line(4f,10f,20f,10f);line(8f,3f,8f,7f);line(16f,3f,16f,7f);drawCircle(color,1.2f*unit,Offset(8*unit,14*unit));drawCircle(color,1.2f*unit,Offset(12*unit,14*unit));drawCircle(color,1.2f*unit,Offset(16*unit,14*unit))}
            // A stack of coins: three flat rings, one over the other.
            "coins"->{for(y in listOf(4f,9.5f,15f))drawOval(color,Offset(4*unit,y*unit),Size(16*unit,5.5f*unit),style=Stroke(stroke))}
            // An open book with a line of writing: the tafsir.
            "tafsir"->{path(12f to 6f,4f to 4f,4f to 18f,12f to 20f,20f to 18f,20f to 4f,12f to 6f);line(12f,6f,12f,20f);line(14.5f,9f,18f,8.2f);line(14.5f,12.5f,18f,11.7f)}
            "restore"->{drawArc(color,-40f,300f,false,Offset(3*unit,3*unit),Size(18*unit,18*unit),style=Stroke(stroke,cap=StrokeCap.Round));path(3f to 21f,3f to 14f,10f to 14f)}
            else->{val drawn=strokes(name)
                if(drawn!=null)withTransform({scale(unit,unit,Offset.Zero)}) {drawPath(drawn,color,style=Stroke(1.8f,cap=StrokeCap.Round,join=androidx.compose.ui.graphics.StrokeJoin.Round))}
                else {drawCircle(color,9*unit,style=Stroke(stroke));line(12f,6f,12f,12f);line(12f,12f,16f,15f)}}
        }
    }
}
/** One sign for one meaning, drawn on a field of 24 by 24. */
private val strokeText=mapOf(
    // The doors of «بصيرة».
    "signpost" to "M12 3 V21 M8 21 H16 M12 5 H18.500 L21 7.500 L18.500 10 H12 M12 11.500 H5.500 L3 14 L5.500 16.500 H12",
    "map" to "M3.500 6 L9 4 L15 6 L20.500 4 V18 L15 20 L9 18 L3.500 20 Z M9 4 V18 M15 6 V20",
    "drop" to "M12 3 C15 7.500 18 10.800 18 14.500 A6 6 0 0 1 6 14.500 C6 10.800 9 7.500 12 3 Z",
    "walk" to "M13 2.800 A1.700 1.700 0 1 0 13 6.200 A1.700 1.700 0 1 0 13 2.800 M12.500 8.500 L10.500 14 L13.500 16.500 L14.500 21.500 M10.500 14 L7.500 21 M12.500 8.500 L8.500 10.500 L7.500 13.500 M12.500 8.500 L15.500 11.500 L18.500 12",
    "bag" to "M5 8 H19 L20 20.500 H4 Z M8.500 10.500 V7 A3.500 3.500 0 0 1 15.500 7 V10.500",
    "hourglass" to "M6 3 H18 M6 21 H18 M7.500 3 V6.500 C7.500 9.500 12 10.500 12 12 C12 13.500 7.500 14.500 7.500 17.500 V21 M16.500 3 V6.500 C16.500 9.500 12 10.500 12 12 C12 13.500 16.500 14.500 16.500 17.500 V21",
    "tree" to "M12 13 V21 M9 21 H15 M12 3 C8.500 3 6.500 5.500 7 8 C4.500 9 4.500 13 7.500 13.500 H16.500 C19.500 13 19.500 9 17 8 C17.500 5.500 15.500 3 12 3 Z",
    "flower" to "M12 6.500 A2.500 2.500 0 1 0 12 11.500 A2.500 2.500 0 1 0 12 6.500 M12 6.500 C10 2.500 14 2.500 12 6.500 M14.500 9 C18.500 7 18.500 11 14.500 9 M12 11.500 C14 15.500 10 15.500 12 11.500 M9.500 9 C5.500 11 5.500 7 9.500 9 M12 14.500 V21 M12 19 C14.500 19 16 17.500 16.500 15.500",
    "child" to "M8.500 3.500 A2.300 2.300 0 1 0 8.500 8.100 A2.300 2.300 0 1 0 8.500 3.500 M4.500 21 V13.500 C4.500 9.500 12.500 9.500 12.500 13.500 L15.500 15 M8.500 14.500 V21 M17 10.500 A1.800 1.800 0 1 0 17 14.100 A1.800 1.800 0 1 0 17 10.500 M14.500 21 V18 C14.500 15.500 19.500 15.500 19.500 18 V21",
    "hands" to "M12 21 V14.500 C12 12 9.500 11.500 8.500 13 L6.500 6.500 C6 4.800 4 5.300 4.300 7 L6 15.500 L9 21 M12 14.500 C12 12 14.500 11.500 15.500 13 L17.500 6.500 C18 4.800 20 5.300 19.700 7 L18 15.500 L15 21",
    "seal" to "M12 2.800 L14.400 4.700 L17.500 4.500 L18.400 7.500 L21 9.200 L20 12 L21 14.800 L18.400 16.500 L17.500 19.500 L14.400 19.300 L12 21.200 L9.600 19.300 L6.500 19.500 L5.600 16.500 L3 14.800 L4 12 L3 9.200 L5.600 7.500 L6.500 4.500 L9.600 4.700 Z M8.500 12 L11 14.500 L15.500 9.500",
    "web" to "M14 4 H20 V10 M20 4 L11.500 12.500 M10 5 H4.500 V19.500 H19 V14",
    "flag" to "M5.500 21 V4 M5.500 4.500 C9 2.800 12 6.500 18.500 4.500 L16.500 9 L18.500 13.500 C12 15.500 9 11.800 5.500 13.500",
    "ringed" to "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M12 9 A3 3 0 1 0 12 15 A3 3 0 1 0 12 9",
    "learn" to "M12 4 L22 9 L12 14 L2 9 Z M6 11.2 V16 C6 18.2 9 19.6 12 19.6 C15 19.6 18 18.2 18 16 V11.2 M22 9 V15",
    "trophy" to "M7 4 H17 V10 C17 13.2 14.8 15 12 15 C9.2 15 7 13.2 7 10 Z M7 6 H3.5 C3.5 9 5 10.8 7.2 11 M17 6 H20.5 C20.5 9 19 10.8 16.8 11 M12 15 V18.5 M8 20.5 H16 M9.5 18.5 H14.5",
    "bolt" to "M13 3 L5.5 13.5 H11.5 L11 21 L18.5 10.5 H12.5 Z",
    "timer" to "M12 7 A7 7 0 1 0 12 21 A7 7 0 1 0 12 7 M10 3 H14 M12 3 V7 M12 14 V10.5 M18 7.2 L19.4 5.8",
    "alarm" to "M12 6 A7 7 0 1 0 12 20 A7 7 0 1 0 12 6 M12 9.5 V13 L14.5 14.8 M3.2 7 L6.4 4 M20.8 7 L17.6 4 M7 19 L5.2 21 M17 19 L18.8 21",
    "belloff" to "M7 14 V8.6 M9.2 5 C10 4.6 11 4.4 12 4.4 C15 4.4 17 6.4 17 9 V13 M7 14 L5 17 H15.5 M10.4 19.6 C11.2 20.7 12.8 20.7 13.6 19.6 M4 4 L20 20",
    "sleep" to "M4 6 H10 L4 13 H10 M13 11 H19 L13 18.5 H19",
    "lock" to "M6 11 H18 V20.5 H6 Z M8.5 11 V8 C8.5 5.6 10 4 12 4 C14 4 15.5 5.6 15.5 8 V11 M12 14.5 V17",
    "phone" to "M7 2.8 H17 V21.2 H7 Z M10.5 18.4 H13.5",
    "lockscreen" to "M7 2.8 H17 V21.2 H7 Z M9.5 7 H14.5 M9 10 H15 M10.5 18.4 H13.5",
    "plane" to "M21 4 L3 11 L9.5 13.5 L12 20 Z M21 4 L9.5 13.5",
    "leaf" to "M5 19 C4 10 10 4.5 20 4 C20 14 14.5 19.5 8 17.5 M5 20.5 C7 15 10.5 11.5 15 9",
    "link" to "M10 14 L14 10 M8.5 11 L6 13.5 C4.4 15.1 4.4 16.9 5.8 18.2 C7.1 19.6 8.9 19.6 10.5 18 L13 15.5 M15.5 13 L18 10.5 C19.6 8.9 19.6 7.1 18.2 5.8 C16.9 4.4 15.1 4.4 13.5 6 L11 8.5",
    "sliders" to "M4 7 H13 M19 7 H20 M4 17 H6 M12 17 H20 M16 4.6 A2.4 2.4 0 1 0 16 9.4 A2.4 2.4 0 1 0 16 4.6 M9 14.6 A2.4 2.4 0 1 0 9 19.4 A2.4 2.4 0 1 0 9 14.6",
    "eye" to "M2.5 12 C5 7.5 8.3 5.5 12 5.5 C15.7 5.5 19 7.5 21.5 12 C19 16.5 15.7 18.5 12 18.5 C8.3 18.5 5 16.5 2.5 12 Z M12 9 A3 3 0 1 0 12 15 A3 3 0 1 0 12 9",
    "eyeoff" to "M4 4 L20 20 M9.5 5.9 C10.3 5.6 11.1 5.5 12 5.5 C15.7 5.5 19 7.5 21.5 12 C20.6 13.6 19.6 14.9 18.5 15.9 M6 8 C4.700 9 3.500 10.300 2.500 12 C5 16.500 8.300 18.500 12 18.500 C13.300 18.500 14.500 18.250 15.600 17.800",
    "copy" to "M9 9 H20 V20 H9 Z M15 9 V4 H4 V15 H9",
    "image" to "M4 5 H20 V19 H4 Z M4 16 L9 11 L13 15 L15.5 12.5 L20 17 M15.500 8 A1.300 1.300 0 1 0 15.500 10.600 A1.300 1.300 0 1 0 15.500 8",
    "trash" to "M4 7 H20 M9.500 7 V4 H14.500 V7 M6 7 L7 20.500 H17 L18 7 M10 11 V16.500 M14 11 V16.500",
    "play" to "M7 4.500 L19 12 L7 19.500 Z","pause" to "M8 5 V19 M16 5 V19","stop" to "M6 6 H18 V18 H6 Z",
    "next" to "M6 5 L15 12 L6 19 Z M18 5 V19","repeat" to "M5 11 V10 C5 7.800 6.800 6 9 6 H18 M15.500 3 L18.500 6 L15.500 9 M19 13 V14 C19 16.200 17.200 18 15 18 H6 M8.500 15 L5.500 18 L8.500 21",
    "medal" to "M12 9 A6 6 0 1 0 12 21 A6 6 0 1 0 12 9 M8.500 10 L5 3 H10 L12 7 L14 3 H19 L15.500 10 M12 12.500 V17.500",
    "question" to "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M9.400 9.500 C9.400 7.900 10.600 7 12 7 C13.500 7 14.600 7.900 14.600 9.300 C14.600 11.200 12 11.400 12 13.600 M12 16.800 V17",
    "info" to "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M12 11 V16.500 M12 7.400 V7.600",
    "warning" to "M12 4 L21.500 20 H2.500 Z M12 10 V14.500 M12 17.200 V17.400",
    "bulb" to "M9 17 C9 14.500 6 13.200 6 9.500 C6 6 8.700 3.500 12 3.500 C15.300 3.500 18 6 18 9.500 C18 13.200 15 14.500 15 17 Z M9.500 20.500 H14.500",
    "tap" to "M9.500 13 V6.200 C9.500 4.200 12.500 4.200 12.500 6.200 V11 L16.800 11.900 C18.300 12.200 19.200 13.300 19 14.900 L18.400 18.700 C18.200 20.200 17.200 21.200 15.700 21.200 H12.300 C11 21.200 10.100 20.700 9.300 19.700 L6.200 15.800 C5.200 14.400 6.900 13 8.200 14 L9.500 15.200 M6.700 8.300 C5.700 4.800 8.200 2.300 11 2.300 C13.800 2.300 16.300 4.800 15.300 8.300",
    "family" to "M8.500 4.500 A3 3 0 1 0 8.500 10.500 A3 3 0 1 0 8.500 4.500 M3 19.500 C3.300 15.500 5.500 13.500 8.500 13.500 C11.500 13.500 13.700 15.500 14 19.500 M17 9.500 A2.200 2.200 0 1 0 17 13.900 A2.200 2.200 0 1 0 17 9.500 M15.800 16.500 C18.800 15.800 20.600 17.200 21 19.500",
    "list" to "M9 6 H20 M9 12 H20 M9 18 H20 M4.500 6 V6.100 M4.500 12 V12.100 M4.500 18 V18.100",
    "person" to "M12 4 A4 4 0 1 0 12 12 A4 4 0 1 0 12 4 M4.500 20.500 C5 16.800 8 15 12 15 C16 15 19 16.800 19.500 20.500",
    "language" to "M3 6 H13 M8 4 V6 M11 6 C10 10.500 7 13.500 3.500 15 M5.500 9 C7 12 9.500 14 12 15 M12.500 20.500 L16.500 10.500 L20.500 20.500 M14 17 H19",
    "mail" to "M3.500 5.500 H20.500 V18.500 H3.500 Z M3.500 7 L12 13.500 L20.500 7",
    "download" to "M12 3.500 V15 M7 10.500 L12 15.500 L17 10.500 M4 20 H20","upload" to "M12 15.500 V4 M7 9 L12 4 L17 9 M4 20 H20",
    "quote" to "M9.500 7 C6.500 8 5 10 5 13 V17 H10 V12.500 H7.300 M18.500 7 C15.500 8 14 10 14 13 V17 H19 V12.500 H16.300",
    "headphones" to "M4 15 V12.500 C4 8 7.500 4.500 12 4.500 C16.500 4.500 20 8 20 12.500 V15 M4 14 H7.500 V20 H5.500 C4.600 20 4 19.400 4 18.500 Z M20 14 H16.500 V20 H18.500 C19.400 20 20 19.400 20 18.500 Z",
    "target" to "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M12 7.500 A4.500 4.500 0 1 0 12 16.500 A4.500 4.500 0 1 0 12 7.500 M12 11.500 V12.500",
    "sunset" to "M2 18 H22 M7 18 C7 12 17 12 17 18 M12 3 V8 M9.500 6 L12 8.500 L14.500 6 M4 11 L5.500 12.500 M20 11 L18.500 12.500",
    "dawn" to "M3 15 H21 M6 19 H18 M7.500 15 C7.500 9.500 16.500 9.500 16.500 15 M12 5 V7 M5 8.500 L6.300 9.800 M19 8.500 L17.700 9.800",
    "afternoon" to "M12 8 A4 4 0 1 0 12 16 A4 4 0 1 0 12 8 M12 3.500 V3.600 M12 20.400 V20.500 M3.500 12 H3.600 M20.400 12 H20.500 M6 6 V6.100 M18 6 V6.100 M6 18 V17.900 M18 18 V17.900",
    "night" to "M14.500 4 C9 4 5 8 5 12.700 C5 17.400 9 20.500 13 20.500 C15.500 20.500 17.500 19.500 19 17.800 C13 18 9.700 14.500 9.900 10.500 C10 7.800 11.800 5.200 14.500 4 Z M18 5 V8 M16.500 6.500 H19.500 M20.500 11 V12.600",
    "timetable" to "M4 5 H20 V20 H4 Z M4 9.500 H20 M9.300 9.500 V20 M14.600 9.500 V20 M4 14.700 H20",
    "memorise" to "M12 5.500 C10 4 7 4.500 6.500 7 C4 7.500 3.500 11 5.500 12.500 C4 15 6 18 8.500 17.500 C9.500 20 12 19.500 12 17.500 Z M12 5.500 C14 4 17 4.500 17.500 7 C20 7.500 20.500 11 18.500 12.500 C20 15 18 18 15.500 17.500 C14.500 20 12 19.500 12 17.500",
    "ruler" to "M3 15 L15 3 L21 9 L9 21 Z M7 11 L9.500 13.500 M10.500 7.500 L12.500 9.500 M14 4 L16.500 6.500",
    "camera" to "M3.500 7.500 H7.500 L9 5 H15 L16.500 7.500 H20.500 V19 H3.500 Z M12 9.500 A3.700 3.700 0 1 0 12 16.900 A3.700 3.700 0 1 0 12 9.500",
    "pencil" to "M4 20 L5 15.500 L16 4.500 L19.500 8 L8.500 19 Z M13.500 7 L17 10.500",
    "more" to "M5 12 V12.100 M12 12 V12.100 M19 12 V12.100","qada" to "M12 4 A8 8 0 1 1 4.500 9.300 M4 4.500 V9.500 H9 M8.500 12.500 L11 15 L15.500 10",
    "gift" to "M4 9 H20 V13 H4 Z M5.500 13 V20.500 H18.500 V13 M12 9 V20.500 M12 9 C8 9 7 4.500 9.500 4.500 C11.500 4.500 12 7 12 9 C12 7 12.500 4.500 14.500 4.500 C17 4.500 16 9 12 9",
    "battery" to "M3 8 H18 V16 H3 Z M21 11 V13 M6 11 V13 M9.500 11 V13","clocktime" to "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M12 7 V12 L15.500 14",
    "words" to "M4 6 H20 M4 11 H15 M4 16 H18 M4 21 H11","layers" to "M12 3 L21 8 L12 13 L3 8 Z M3 12 L12 17 L21 12 M3 16 L12 21 L21 16",
    "heart" to "M12 20 C7 16.500 3.500 13 3.500 9 C3.500 6.300 5.500 4.500 8 4.500 C9.700 4.500 11.200 5.400 12 7 C12.800 5.400 14.300 4.500 16 4.500 C18.500 4.500 20.500 6.300 20.500 9 C20.500 13 17 16.500 12 20 Z",
    "shuffle" to "M3 7 H7 L16 17 H20.500 M18 14.500 L20.500 17 L18 19.500 M3 17 H7 L9.500 14.200 M13 10.200 L16 7 H20.500 M18 4.500 L20.500 7 L18 9.500",
    "book2" to "M5 4 H17 C18 4 19 5 19 6 V20 H7 C5.800 20 5 19.200 5 18 Z M5 18 C5 16.800 5.800 16 7 16 H19 M9 8 H15","mic" to "M12 3 C10.300 3 9 4.300 9 6 V11 C9 12.700 10.300 14 12 14 C13.700 14 15 12.700 15 11 V6 C15 4.300 13.700 3 12 3 Z M5.500 11 C5.500 14.800 8.300 17 12 17 C15.700 17 18.500 14.800 18.500 11 M12 17 V21",
)
private val strokePaths=HashMap<String,Path?>()
/** The same signs for what is drawn outside the pages. */
internal fun signText(name: String): String?=strokeText[name]
private fun strokes(name: String): Path? = strokePaths.getOrPut(name) {strokeText[name]?.let {androidx.compose.ui.graphics.vector.PathParser().parsePathString(it).toPath()}}
/** Kaaba with a direction marker, for the qibla entry points. */
@Composable fun QiblaGlyph(color: Color,modifier: Modifier=Modifier) {
    Canvas(modifier.size(22.dp)) {
        val u=size.width/24
        drawRect(color,Offset(7*u,9*u),Size(10*u,10*u),style=Stroke(1.8f*u))
        drawLine(color,Offset(7*u,12.5f*u),Offset(17*u,12.5f*u),1.8f*u)
        val p=Path();p.moveTo(12*u,2*u);p.lineTo(15*u,6.5f*u);p.lineTo(9*u,6.5f*u);p.close()
        drawPath(p,color)
    }
}
