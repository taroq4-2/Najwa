package org.najwa.app.ui

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// Android's expressive language in Najwa's own colours: shapes that answer the finger, groups that hold together, and springs
// rather than curves. Drawn here, with nothing added to the app, so that Android 8 has it as the newest phone does.

/** A round shape with soft petals, for the few things that are doors: a tool, a step. */
class PetalShape(private val petals: Int=8,private val depth: Float=.055f): Shape {
    override fun createOutline(size: Size,layoutDirection: LayoutDirection,density: Density)=Outline.Generic(Path().apply {
        val cx=size.width/2;val cy=size.height/2;val mid=1f-depth;val steps=petals*18
        for(i in 0 until steps) {
            val a=2*PI*i/steps;val r=mid+depth*cos(petals*a).toFloat()
            val x=cx+cx*r*sin(a).toFloat();val y=cy-cy*r*cos(a).toFloat()
            if(i==0)moveTo(x,y) else lineTo(x,y)
        }
        close()
    })
}
val Petals=PetalShape()

/** The corners of what is pressed draw in, and spring back when it is let go. A phone asked to keep still keeps them. */
@Composable fun Modifier.morph(source: InteractionSource,rest: Dp,pressed: Dp): Modifier {
    val down=source.collectIsPressedAsState();val still=rememberStill()
    val corner=animateFloatAsState(if(down.value && !still) pressed.value else rest.value,spring(dampingRatio=.62f,stiffness=Spring.StiffnessMediumLow),label="corner")
    // Read by the layer alone, so that corners in motion lay nothing out again.
    return graphicsLayer {shape=Corners(corner.value);clip=true}
}
private data class Corners(private val corner: Float): Shape {
    override fun createOutline(size: Size,layoutDirection: LayoutDirection,density: Density): Outline {
        val r=(corner*density.density).coerceIn(0f,size.minDimension/2)
        return Outline.Rounded(androidx.compose.ui.geometry.RoundRect(0f,0f,size.width,size.height,androidx.compose.ui.geometry.CornerRadius(r)))
    }
}

/** One row of a list that holds together: round at the list's two ends, close to its neighbours between them.
 *  The one that is chosen, or under the finger, rounds itself and stands out of the line. */
@Composable fun ListRow(index: Int,count: Int,modifier: Modifier=Modifier,chosen: Boolean=false,minHeight: Dp=68.dp,/** On or off, where the row is a switch. */ on: Boolean?=null,onClick: (()->Unit)?=null,content: @Composable RowScope.()->Unit) {
    val c=LocalPalette.current;val still=rememberStill();val touch=remember {MutableInteractionSource()};val down by touch.collectIsPressedAsState()
    val spec=spring<Float>(dampingRatio=.7f,stiffness=Spring.StiffnessMediumLow);val out=chosen || down && !still
    val top by animateFloatAsState(if(out || index==0) 24f else 5f,spec,label="top");val bottom by animateFloatAsState(if(out || index==count-1) 24f else 5f,spec,label="bottom")
    Row(modifier.fillMaxWidth().padding(bottom=if(index<count-1) 2.dp else 0.dp).clip(RoundedCornerShape(top.dp,top.dp,bottom.dp,bottom.dp)).background(if(chosen) c.selected else c.surface)
        .then(if(on!=null) Modifier.toggleable(on,touch,LocalIndication.current,enabled=onClick!=null,role=Role.Switch) {onClick?.invoke()} else if(onClick!=null) Modifier.clickable(touch,LocalIndication.current,role=Role.Button,onClick=onClick).semantics {if(chosen)selected=true} else Modifier.semantics(mergeDescendants=true) {})
        .heightIn(min=minHeight).padding(horizontal=16.dp,vertical=11.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(16.dp),content=content)
}
/** The sign at the head of a row, in the row's own colour. */
@Composable fun RowSign(glyph: String,color: Color=LocalPalette.current.mint,size: Dp=40.dp) {
    val dark=LocalPalette.current.dark
    Box(Modifier.size(size).background(color.copy(alpha=if(dark).24f else .14f),CircleShape),contentAlignment=Alignment.Center) {Glyph(glyph,if(dark) lerp(color,Color.White,.45f) else color,Modifier.size(size*.52f))}
}
/** A name, and under it a line that says more. */
@Composable fun RowScope.RowWords(title: String,line: String?=null,ink: Color=LocalPalette.current.secondary,most: Int=2) {
    val c=LocalPalette.current
    Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(1.dp)) {
        Text(title,color=c.text,fontSize=16.sp,lineHeight=23.sp,fontWeight=FontWeight.Medium)
        if(!line.isNullOrEmpty())Text(line,color=ink,fontSize=13.sp,lineHeight=19.sp,maxLines=most,overflow=TextOverflow.Ellipsis)
    }
}
/** What a list is about, above it; and at its end, something to do with it. */
@Composable fun ListTitle(text: String,modifier: Modifier=Modifier,action: String?=null,onAction: ()->Unit={}) {
    val c=LocalPalette.current
    Row(modifier.fillMaxWidth().heightIn(min=if(action!=null) 48.dp else 0.dp).padding(start=8.dp),verticalAlignment=Alignment.CenterVertically) {
        Text(text,Modifier.weight(1f).padding(vertical=if(action!=null) 0.dp else 8.dp).semantics {heading()},color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)
        if(action!=null)androidx.compose.material3.TextButton(onClick=onAction) {Text(action,color=c.mint,fontSize=14.sp,fontWeight=FontWeight.Bold)}
    }
}

/** A row that is a switch: all of it is touched, and it says how it stands. */
@Composable fun RowSwitch(on: Boolean,enabled: Boolean=true) {
    val c=LocalPalette.current
    androidx.compose.material3.Switch(on,null,Modifier.clearAndSetSemantics {},enabled=enabled,colors=silenceSwitchColors(),
        thumbContent={if(on)Glyph("check",c.green,Modifier.size(14.dp))})
}
class RowListScope internal constructor() {
    internal class Entry(val chosen: Boolean,val on: Boolean?,val minHeight: Dp,val onClick: (()->Unit)?,val content: @Composable RowScope.()->Unit)
    internal val rows=ArrayList<Entry>()
    fun row(chosen: Boolean=false,on: Boolean?=null,minHeight: Dp=68.dp,onClick: (()->Unit)?=null,content: @Composable RowScope.()->Unit) {rows+=Entry(chosen,on,minHeight,onClick,content)}
}
/** Rows that belong together, under one name. */
@Composable fun RowList(title: String?=null,note: String?=null,modifier: Modifier=Modifier,action: String?=null,onAction: ()->Unit={},rows: RowListScope.()->Unit)=Part {
    val c=LocalPalette.current;val list=RowListScope().apply(rows).rows
    if(list.isNotEmpty())Column(modifier.fillMaxWidth().padding(bottom=18.dp)) {
        if(title!=null)ListTitle(title,action=action,onAction=onAction)
        list.forEachIndexed {i,r->ListRow(i,list.size,chosen=r.chosen,minHeight=r.minHeight,on=r.on,onClick=r.onClick,content=r.content)}
        if(note!=null)Text(note,Modifier.padding(start=8.dp,end=8.dp,top=8.dp),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)
    }
}
/** How far along, as a wave that is still ahead a straight line. */
@Composable fun WaveProgress(part: Float,modifier: Modifier=Modifier) {
    val c=LocalPalette.current;val rtl=androidx.compose.ui.platform.LocalLayoutDirection.current==LayoutDirection.Rtl
    val at by animateFloatAsState(part.coerceIn(0f,1f),spring(dampingRatio=.8f,stiffness=Spring.StiffnessLow),label="wave")
    androidx.compose.foundation.Canvas(modifier.fillMaxWidth().height(14.dp).graphicsLayer {scaleX=if(rtl) -1f else 1f}) {
        val w=4.dp.toPx();val y=size.height/2;val end=(size.width*at).coerceAtLeast(w);val gap=8.dp.toPx();val long=26.dp.toPx();val high=3.2f.dp.toPx()
        if(end+gap<size.width)drawLine(c.track,androidx.compose.ui.geometry.Offset(end+gap,y),androidx.compose.ui.geometry.Offset(size.width-w/2,y),w,androidx.compose.ui.graphics.StrokeCap.Round)
        val wave=Path();var x=w/2;wave.moveTo(x,y)
        while(x<end-w/2) {x=minOf(x+2f,end-w/2);wave.lineTo(x,y+high*sin((x-w/2)/long*2*PI).toFloat())}
        drawPath(wave,c.mint,style=androidx.compose.ui.graphics.drawscope.Stroke(w,cap=androidx.compose.ui.graphics.StrokeCap.Round,join=androidx.compose.ui.graphics.StrokeJoin.Round))
    }
}
