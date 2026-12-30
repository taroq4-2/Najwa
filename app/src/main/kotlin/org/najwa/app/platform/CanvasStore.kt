package org.najwa.app.platform

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.core.*
import java.io.File
import java.util.UUID

/** The boards the person made. They travel with the backup; their pictures stay on the phone. */
object CanvasStore {
    const val FILE="widget-boards.json"
    private const val PLACES="canvas_place"
    private fun file(context: Context)=JsonFile(context,FILE)
    @Synchronized fun all(context: Context): List<CanvasDesign> = runCatching {
        val a=file(context).read()?.optJSONArray("boards") ?: return emptyList()
        (0 until a.length()).mapNotNull {i->runCatching {decode(a.getJSONObject(i))}.getOrNull()}.distinctBy {it.id}.take(CanvasDesign.MAX_DESIGNS)
    }.getOrDefault(emptyList())
    @Synchronized fun save(context: Context,list: List<CanvasDesign>) {
        val kept=list.take(CanvasDesign.MAX_DESIGNS).map {it.sanitized()}
        file(context).write(JSONObject().put("version",1).put("boards",JSONArray(kept.map(::encode))))
        // A picture no board uses any more is not kept.
        val used=kept.flatMap {it.pictures}.toSet();folder(context).listFiles()?.filter {it.name !in used && it.lastModified()<System.currentTimeMillis()-3_600_000}?.forEach {it.delete()}
        CanvasWidget.update(context)
    }
    fun find(context: Context,id: String?): CanvasDesign?=all(context).let {l->l.firstOrNull {it.id==id}}

    // ── Which board each widget wears ──
    private fun places(context: Context)=context.applicationContext.getSharedPreferences(PLACES,Context.MODE_PRIVATE)
    fun widget(context: Context,id: Int): String?=places(context).getString("w$id",null)
    fun setWidget(context: Context,id: Int,design: String)=places(context).edit().putString("w$id",design).commit()
    fun forget(context: Context,ids: IntArray)=places(context).edit().also {e->ids.forEach {e.remove("w$it")}}.apply()
    /** The board that the widget being placed from its own page is to wear. */
    fun next(context: Context,id: String)=places(context).edit().putString("next",id).commit()
    /** A widget not told of a board takes the one it was placed for, or the first there is. */
    fun worn(context: Context,id: Int): CanvasDesign? {
        val boards=all(context);widget(context,id)?.let {w->boards.firstOrNull {it.id==w}?.let {return it}}
        val d=places(context).getString("next",null)?.let {n->boards.firstOrNull {it.id==n}} ?: boards.firstOrNull() ?: return null
        setWidget(context,id,d.id);return d
    }

    // ── Pictures: made small, and kept inside the app ──
    private const val MOST=1200
    private fun folder(context: Context)=File(context.filesDir,"boards").apply {mkdirs()}
    fun keepPicture(context: Context,from: Uri): String?=runCatching {
        val whole=if(Build.VERSION.SDK_INT>=28) ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver,from)) {d,info,_->
            val k=maxOf(info.size.width,info.size.height)/MOST.toFloat();if(k>1)d.setTargetSize((info.size.width/k).toInt().coerceAtLeast(1),(info.size.height/k).toInt().coerceAtLeast(1));d.allocator=ImageDecoder.ALLOCATOR_SOFTWARE
        } else {
            val size=android.graphics.BitmapFactory.Options().apply {inJustDecodeBounds=true};context.contentResolver.openInputStream(from)!!.use {android.graphics.BitmapFactory.decodeStream(it,null,size)}
            var part=1;while(maxOf(size.outWidth,size.outHeight)/part>MOST)part*=2
            context.contentResolver.openInputStream(from)!!.use {android.graphics.BitmapFactory.decodeStream(it,null,android.graphics.BitmapFactory.Options().apply {inSampleSize=part})}!!
        }
        val name=UUID.randomUUID().toString()+".png"
        File(folder(context),name).outputStream().use {whole.compress(if(whole.hasAlpha()) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG,88,it)};name
    }.getOrNull()
    private val read=android.util.LruCache<String,Bitmap>(3)
    fun picture(context: Context,name: String): Bitmap?=if(name.isEmpty()) null else read.get(name) ?: runCatching {android.graphics.BitmapFactory.decodeFile(File(folder(context),name).path)}.getOrNull()?.also {read.put(name,it)}

    // ── In words, for the file ──
    private inline fun <reified E: Enum<E>> JSONObject.of(key: String,default: E)=enumValues<E>().firstOrNull {it.name==optString(key)} ?: default
    fun encode(d: CanvasDesign): JSONObject=JSONObject().put("id",d.id).put("name",d.name).put("frame",d.frame.name).put("door",d.door)
        .put("ground",d.ground.let {g->JSONObject().put("color",g.color).put("angle",g.angle).put("alpha",g.alpha).put("round",g.round).put("line",g.line).put("lineColor",g.lineColor).put("pattern",g.pattern.name)
            .put("patternColor",g.patternColor).put("patternSize",g.patternSize).put("picture",g.picture).put("shade",g.shade).apply {g.color2?.let {put("color2",it)}}})
        .put("parts",JSONArray(d.parts.map {p->JSONObject().put("id",p.id).put("kind",p.kind.name).put("x",p.x).put("y",p.y).put("w",p.w).put("h",p.h).put("turn",p.turn).put("color",p.color).put("alpha",p.alpha)
            .put("value",p.value.name).put("say",p.say.name).put("text",p.text).put("sign",p.sign).put("shape",p.shape.name).put("picture",p.picture).put("font",p.font.name).put("bold",p.bold).put("align",p.align.name)
            .put("line",p.line).put("round",p.round).put("shadow",p.shadow).put("track",p.track).put("locked",p.locked).put("hidden",p.hidden).apply {
                p.color2?.let {put("color2",it)};if(p.strokes.isNotEmpty())put("strokes",JSONArray(p.strokes.map {s->JSONArray(s.points.map {(it*10_000).toInt()})}))
            }}))
    fun decode(j: JSONObject): CanvasDesign {
        val g=j.optJSONObject("ground") ?: JSONObject();val o=CanvasGround();val e=CanvasPart();val a=j.optJSONArray("parts") ?: JSONArray()
        fun JSONObject.colour(key: String)=if(has(key)) optInt(key) else null
        return CanvasDesign(j.optString("id"),j.optString("name"),j.of("frame",CanvasFrame.WIDE),
            CanvasGround(g.optInt("color",o.color),g.colour("color2"),g.optInt("angle",o.angle),g.optInt("alpha",o.alpha),g.optInt("round",o.round),g.optDouble("line",o.line),g.optInt("lineColor",o.lineColor),g.of("pattern",o.pattern),
                g.optInt("patternColor",o.patternColor),g.optInt("patternSize",o.patternSize),g.optString("picture"),g.optInt("shade",o.shade)),
            (0 until minOf(a.length(),CanvasDesign.MAX_PARTS)).mapNotNull {i->a.optJSONObject(i)?.let {p->
                val s=p.optJSONArray("strokes") ?: JSONArray()
                CanvasPart(p.optString("id"),p.of("kind",e.kind),p.optDouble("x",e.x),p.optDouble("y",e.y),p.optDouble("w",e.w),p.optDouble("h",e.h),p.optDouble("turn",0.0),p.optInt("color",e.color),p.colour("color2"),p.optInt("alpha",100),
                    p.of("value",e.value),p.of("say",e.say),p.optString("text"),p.optString("sign",e.sign),p.of("shape",e.shape),p.optString("picture"),p.of("font",e.font),p.optBoolean("bold"),p.of("align",e.align),
                    p.optDouble("line",0.0),p.optInt("round",e.round),p.optInt("shadow"),p.optInt("track",e.track),
                    (0 until minOf(s.length(),CanvasPart.MAX_STROKES)).mapNotNull {k->s.optJSONArray(k)?.let {q->CanvasStroke((0 until minOf(q.length(),CanvasPart.MAX_POINTS*2)).map {q.optInt(it)/10_000f})}},p.optBoolean("locked"),p.optBoolean("hidden"))
            }},j.optString("door")).sanitized()
    }
}
