package org.najwa.app.platform

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.res.ResourcesCompat
import java.io.File
import org.najwa.app.R

/** What a child finished, as a picture to send: Najwa's night, its mark, and a thin gold frame. */
object HifzCertificate {
    private const val WIDTH=1080
    private const val EDGE=84f
    fun draw(context: Context,text: String): Bitmap {
        val face=runCatching {ResourcesCompat.getFont(context,R.font.noto_sans_arabic_regular)}.getOrNull() ?: Typeface.DEFAULT
        val paint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply {typeface=face;textSize=45f;color=0xFFFFFFFF.toInt()}
        val words=StaticLayout.Builder.obtain(text,0,text.length,paint,(WIDTH-2*EDGE).toInt()).setAlignment(Layout.Alignment.ALIGN_CENTER).setLineSpacing(16f,1f).setIncludePad(true).build()
        val top=EDGE+78+46
        val height=(top+words.height+EDGE).toInt()
        val bitmap=Bitmap.createBitmap(WIDTH,height,Bitmap.Config.ARGB_8888)
        val c=Canvas(bitmap)
        c.drawRect(0f,0f,WIDTH.toFloat(),height.toFloat(),Paint().apply {shader=LinearGradient(0f,0f,WIDTH*.6f,height.toFloat(),intArrayOf(0xFF1E4B3C.toInt(),0xFF102E27.toInt(),0xFF081C19.toInt()),null,Shader.TileMode.CLAMP)})
        c.drawRoundRect(30f,30f,WIDTH-30f,height-30f,42f,42f,Paint(Paint.ANTI_ALIAS_FLAG).apply {style=Paint.Style.STROKE;strokeWidth=3f;color=0xB3F0C787.toInt()})
        DhikrArt.mark(c,WIDTH/2f,EDGE+39,78f,0xFFA5E8C4.toInt())
        c.save();c.translate(EDGE,top);words.draw(c);c.restore()
        return bitmap
    }
    fun file(context: Context,text: String): File {
        val dir=File(context.cacheDir,"shared").apply {mkdirs()}
        val bitmap=draw(context,text)
        return File(dir,"najwa-hifz.png").also {f->f.outputStream().use {bitmap.compress(Bitmap.CompressFormat.PNG,100,it)};bitmap.recycle()}
    }
}
