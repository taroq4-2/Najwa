package org.najwa.app.platform

import android.content.Context
import android.graphics.*
import androidx.core.content.ContextCompat
import org.najwa.app.R
import org.najwa.app.ui.shades
import org.najwa.core.Accent
import org.najwa.core.Prayer
import kotlin.math.cos
import kotlin.math.sin

/** The small picture beside a prayer's alert: the light of its hour in the person's colour, gold for the iqama. */
object AlertArt {
    private val made=android.util.LruCache<String,Bitmap>(6)
    fun bitmap(context: Context,prayer: Prayer,iqama: Boolean,accent: Accent,side: Int=256): Bitmap {
        val key="$prayer:$iqama:$accent:$side"
        made.get(key)?.let {return it}
        val s=side.toFloat();val image=Bitmap.createBitmap(side,side,Bitmap.Config.ARGB_8888);val canvas=Canvas(image)
        fun argb(c: androidx.compose.ui.graphics.Color)=android.graphics.Color.argb((c.alpha*255).toInt(),(c.red*255).toInt(),(c.green*255).toInt(),(c.blue*255).toInt())
        val top=if(iqama) 0xFFF3D39B.toInt() else argb(accent.shades.fill);val end=if(iqama) 0xFF9A6A20.toInt() else argb(accent.shades.nightEnd);val ink=if(iqama) 0xFF2A1D08.toInt() else 0xFFF6F4EC.toInt()
        val paint=Paint(Paint.ANTI_ALIAS_FLAG)
        paint.shader=LinearGradient(0f,0f,s,s,top,end,Shader.TileMode.CLAMP);canvas.drawRect(0f,0f,s,s,paint);paint.shader=null
        listOf(.92f to .10f,.70f to .14f,.48f to .20f).forEach {(r,a)->
            paint.style=Paint.Style.FILL;paint.color=android.graphics.Color.argb((a*.35f*255).toInt(),255,255,255);canvas.drawCircle(s,0f,s*r,paint)
            paint.style=Paint.Style.STROKE;paint.strokeWidth=s*.008f;paint.color=android.graphics.Color.argb((a*255).toInt(),255,255,255);canvas.drawCircle(s,0f,s*r,paint)
        }
        paint.color=ink;paint.strokeCap=Paint.Cap.ROUND;paint.strokeWidth=s*.045f
        val x=s/2;val y=s*.47f
        fun rays(r: Float,length: Float,from: Int,to: Int) {paint.style=Paint.Style.STROKE;(from..to step 45).forEach {d->val a=Math.toRadians(d.toDouble());canvas.drawLine(x+(r*cos(a)).toFloat(),y+(r*sin(a)).toFloat(),x+((r+length)*cos(a)).toFloat(),y+((r+length)*sin(a)).toFloat(),paint)}}
        when(prayer) {
            Prayer.DHUHR,Prayer.ASR -> {paint.style=Paint.Style.FILL;canvas.drawCircle(x,y,s*.13f,paint);rays(s*.20f,if(prayer==Prayer.DHUHR)s*.07f else s*.025f,0,315)}
            Prayer.ISHA -> {
                val moon=Path().apply {addCircle(x,y,s*.20f,Path.Direction.CW)};moon.op(Path().apply {addCircle(x+s*.10f,y-s*.07f,s*.17f,Path.Direction.CW)},Path.Op.DIFFERENCE)
                paint.style=Paint.Style.FILL;canvas.drawPath(moon,paint);canvas.drawCircle(x+s*.15f,y-s*.10f,s*.022f,paint);canvas.drawCircle(x+s*.22f,y+s*.03f,s*.016f,paint)
            }
            else -> {
                // The sun on the horizon: rising at fajr and sunrise, setting at maghrib.
                paint.style=Paint.Style.FILL;canvas.drawArc(RectF(x-s*.15f,y-s*.11f,x+s*.15f,y+s*.19f),180f,180f,true,paint)
                canvas.save();canvas.translate(0f,s*.04f);rays(s*.21f,s*.06f,180,360);canvas.restore()
                paint.style=Paint.Style.STROKE;canvas.drawLine(x-s*.27f,y+s*.10f,x+s*.27f,y+s*.10f,paint)
                if(prayer==Prayer.MAGHRIB)canvas.drawLine(x-s*.13f,y+s*.18f,x+s*.13f,y+s*.18f,paint)
            }
        }
        ContextCompat.getDrawable(context,R.drawable.ic_najwa_mark)?.mutate()?.apply {
            setTint(ink);setBounds((s*.05f).toInt(),(s*.72f).toInt(),(s*.27f).toInt(),(s*.94f).toInt());draw(canvas)
        }
        made.put(key,image)
        return image
    }
}
