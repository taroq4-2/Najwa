package org.najwa.app.platform

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import org.najwa.core.LockDesign
import org.najwa.core.LockRect
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** One hand draws a design for the widget, the lock screen's notification and the pages of the app: what is seen in the editor is what comes out. */
object LockArt {
    const val WIDE=172f
    const val TALL=76f
    private const val MOST_PIXELS=900_000f

    /** The wide place in [w]×[h] dp at ([x], [y]). [d]: the design as it is worn now. [lit]: the place an editor's row speaks of. */
    fun wide(context: Context,c: Canvas,d: LockDesign,data: LockData,x: Float,y: Float,w: Float,h: Float,ink: LockInk,lit: Int?=null) {
        if(w<8 || h<8)return
        val side=if(d.ground) (if(d.rect==LockRect.TIMES) 5f else 9f) else 0f;val edge=if(d.ground) 6f else 0f
        c.save();c.translate(x,y)
        if(d.ground)c.drawRoundRect(0f,0f,w,h,16f,16f,android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {color=ink.color.alpha(.14f)})
        c.translate(side,edge);LockWide.draw(LockPen(context,c,d,data,w-side*2,h-edge*2,ink,x+side,y+edge,lit=lit));c.restore()
    }
    fun round(context: Context,c: Canvas,d: LockDesign,data: LockData,x: Float,y: Float,side: Float,ink: LockInk) {
        if(side<8)return
        c.save();c.translate(x,y);LockRoundArt(LockPen(context,c,d,data,side,side,ink,x,y)).draw();c.restore()
    }
    fun line(context: Context,c: Canvas,d: LockDesign,data: LockData,x: Float,y: Float,w: Float,h: Float,size: Float,ink: LockInk,center: Boolean=true) {
        if(w<8)return
        c.save();c.translate(x,y);LockLine.draw(LockPen(context,c,d,data,w,h,ink,x,y),size,center);c.restore()
    }
    fun bitmap(w: Float,h: Float,density: Float,draw: (Canvas)->Unit): Bitmap {
        val scale=min(density,sqrt(MOST_PIXELS/(w*h)))
        val b=Bitmap.createBitmap(max((w*scale).roundToInt(),1),max((h*scale).roundToInt(),1),Bitmap.Config.ARGB_8888)
        val c=Canvas(b);c.scale(b.width/w,b.height/h);draw(c);return b
    }
}
