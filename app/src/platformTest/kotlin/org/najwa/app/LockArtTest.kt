package org.najwa.app

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.Instant
import java.util.Locale

/** The designs of the lock screen: each is drawn whole in its place, in every language, at any hour, with or without its details. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class LockArtTest {
    private lateinit var app: NajwaApplication
    private val languages=listOf("ar","en","ur","id","tr","bn","hi")
    @Before fun prepare() {app=RuntimeEnvironment.getApplication() as NajwaApplication}
    private fun at(hour: Int,minute: Int=0): Instant=app.runtime.preferences.city.zoneId.let {java.time.LocalDate.of(2026,12,27).atTime(hour,minute).atZone(it).toInstant()}
    private fun prefs(hidden: Boolean=false)=app.runtime.preferences.copy(hideDetails=hidden,showIqamaCountdown=true,prayerLog=true,dhikr=DhikrPlan())
    private fun speak(tag: String) {
        app.getSystemService(android.app.LocaleManager::class.java).applicationLocales=android.os.LocaleList.forLanguageTags(tag)
    }
    /** Ink found outside the place, by more than a hair. */
    private fun spill(b: Bitmap,margin: Int,scale: Int): Int {
        var n=0;val edge=margin*scale-scale
        for(y in 0 until b.height)for(x in 0 until b.width)if((x<edge || y<edge || x>=b.width-edge || y>=b.height-edge) && Color.alpha(b.getPixel(x,y))>40)n++
        return n
    }
    private fun drawn(w: Float,h: Float,draw: (Canvas)->Unit): Bitmap {
        val b=Bitmap.createBitmap(((w+16)*2).toInt(),((h+16)*2).toInt(),Bitmap.Config.ARGB_8888);val c=Canvas(b);c.scale(2f,2f);c.translate(8f,8f);draw(c);return b
    }
    private fun everyDesign()=LockDesign.ready+LockRect.entries.map {LockDesign(id="r$it",rect=it,slots=listOf(LockSlot.RAWATIB,LockSlot.HASANAT,LockSlot.LAST_THIRD,LockSlot.SILENCE))}+
        LockRound.entries.map {LockDesign(id="o$it",round=it,roundSlots=listOf(LockSlot.WEEKDAY,LockSlot.CITY),inline=listOf(LockSlot.PRAYED,LockSlot.WEEKDAY),scale=1.3)}

    @Test fun everyDesignStaysInsideItsPlaceInEveryLanguage() {
        val bad=mutableListOf<String>();val ink=LockInk(Color.WHITE)
        languages.forEach {l->
            speak(l)
            listOf(at(13,0),at(19,40)).forEach {now->
                everyDesign().forEach {d->
                    val data=LockData.of(app,d,now,prefs());val worn=data.worn(d)
                    val wide=drawn(172f,76f) {LockArt.wide(app,it,worn,data,0f,0f,172f,76f,ink)};if(spill(wide,8,2)>12)bad+="$l ${d.id} wide $now ${spill(wide,8,2)}"
                    val round=drawn(76f,76f) {LockArt.round(app,it,worn,data,0f,0f,76f,ink)};if(spill(round,8,2)>12)bad+="$l ${d.id} round $now ${spill(round,8,2)}"
                    val line=drawn(230f,24f) {LockArt.line(app,it,worn,data,0f,0f,230f,24f,14f,ink)};if(spill(line,8,2)>12)bad+="$l ${d.id} line $now ${spill(line,8,2)}"
                }
            }
        }
        assertTrue(bad.joinToString("\n"),bad.isEmpty())
    }
    @Test fun hiddenDetailsAreNotToldByWordsNorByThePage() {
        speak("ar");val d=LockDesign(id="x",rect=LockRect.COLUMNS,slots=listOf(LockSlot.PRAYED,LockSlot.HASANAT,LockSlot.TEXT),text="سر",roundSlots=listOf(LockSlot.STREAK,LockSlot.NONE))
        val data=LockData.of(app,d,at(13),prefs(true))
        listOf(LockSlot.PRAYED,LockSlot.HASANAT,LockSlot.TEXT,LockSlot.STREAK,LockSlot.PRAYER).forEach {assertEquals(data.brand,data.value(it).text)}
        assertEquals("najwa://home",data.link(d,true));assertEquals("najwa://home",data.link(d,false))
        assertFalse(data.spoken(d,true).contains("سر"))
    }
    @Test fun theGalaxyLockScreenWearsTheChosenDesign() {
        speak("ar");val m=android.appwidget.AppWidgetManager.getInstance(app)
        assertEquals("next",LockPlace.face(app));LockPlace.setFace(app,"arc");assertEquals("arc",LockPlace.face(app))
        val wide=org.robolectric.Shadows.shadowOf(m).createWidget(FaceWide::class.java,R.layout.lock_face_wide);val round=org.robolectric.Shadows.shadowOf(m).createWidget(FaceRound::class.java,R.layout.lock_face_round)
        assertEquals(listOf(wide to false,round to true),FaceWidget.ids(app));LockWidget.draw(app)
        listOf(wide to R.id.lock_wide_art,round to R.id.lock_round_art).forEach {(id,art)->
            val image=org.robolectric.Shadows.shadowOf(m).getViewFor(id).findViewById<android.widget.ImageView>(art);assertNotNull("$id",image.drawable)
        }
        // Every design, in the small, the medium and the round size.
        everyDesign().forEach {d->val data=LockData.of(app,d,at(13),prefs());val worn=data.worn(d).copy(ground=false)
            listOf(Triple(124f,56f,false),Triple(268f,56f,false),Triple(56f,56f,true)).forEach {(w,h,r)->FaceWidget.view(app,1,r,worn,data,w,h).apply(app,android.widget.FrameLayout(app))}}
    }
    @Test fun aTouchOpensThePageOfWhatIsShown() {
        speak("ar");val data=LockData.of(app,LockDesign(),at(13),prefs())
        fun link(s: LockSlot)=data.link(LockDesign(id="x",rect=LockRect.SOLO,slots=listOf(s,LockSlot.NONE)),true)
        assertEquals("najwa://log",link(LockSlot.PRAYED));assertEquals("najwa://quiet",link(LockSlot.SILENCE));assertEquals("najwa://surah/18",link(LockSlot.KAHF));assertEquals("najwa://timetable",link(LockSlot.HIJRI))
        LockSlot.entries.forEach {s->assertNotNull("$s",NajwaLink.parse(link(s)))}
    }
    @Test fun aRunningTimeLeavesItsPlaceEmpty() {
        speak("ar");val d=LockDesign.ready.first {it.id=="next"};val spots=mutableListOf<LiveSpot>();val data=LockData.of(app,d,at(13),prefs())
        drawn(172f,76f) {LockArt.wide(app,it,d,data,0f,0f,172f,76f,LockInk(Color.WHITE,live=spots))}
        assertEquals(1,spots.size);spots[0].let {assertTrue(it.x>=0 && it.x+it.width<=173 && it.y>=-1 && it.y+it.height<=80);assertEquals(data.countdown!!.time,it.until)}
    }
    /** What the system would show: its views laid out in the room it gives them. */
    private fun shown(v: android.widget.RemoteViews,w: Float,h: Float?): android.view.View {
        val themed=android.view.ContextThemeWrapper(app,android.R.style.Theme_DeviceDefault_Light);val m=app.resources.displayMetrics.density;val parent=android.widget.FrameLayout(themed)
        val view=v.apply(themed,parent);fun exact(x: Float)=android.view.View.MeasureSpec.makeMeasureSpec((x*m).toInt(),android.view.View.MeasureSpec.EXACTLY)
        view.measure(exact(w),h?.let(::exact) ?: android.view.View.MeasureSpec.makeMeasureSpec(0,android.view.View.MeasureSpec.UNSPECIFIED));view.layout(0,0,view.measuredWidth,view.measuredHeight);return view
    }
    private fun clocks(v: android.view.View): List<android.widget.Chronometer> = when(v) {is android.widget.Chronometer->if(v.isShown) listOf(v) else emptyList();is android.view.ViewGroup->(0 until v.childCount).flatMap {clocks(v.getChildAt(it))};else->emptyList()}
    private fun picture(name: String,v: android.view.View,ground: Int) {
        val out=System.getenv("NAJWA_SHEET") ?: return
        val b=Bitmap.createBitmap(v.width.coerceAtLeast(1),v.height.coerceAtLeast(1),Bitmap.Config.ARGB_8888);val c=Canvas(b);c.drawColor(ground);v.draw(c);File(out,"$name.png").outputStream().use {b.compress(Bitmap.CompressFormat.PNG,100,it)}
    }
    @Test fun theClocksOfTheWidgetAndTheNotificationStandInTheRoomLeftForThem() {
        val bad=mutableListOf<String>();val p=prefs()
        listOf("ar","en").forEach {l->speak(l);LockDesign.ready.forEach {d->
            val now=at(13);val data=LockData.of(app,d,now,p);val worn=data.worn(d)
            val all=listOf(Triple(330f,150f,LockPlace.Shape.AUTO),Triple(180f,80f,LockPlace.Shape.AUTO),Triple(80f,80f,LockPlace.Shape.AUTO),Triple(160f,160f,LockPlace.Shape.ROUND),Triple(330f,90f,LockPlace.Shape.WIDE)).map {(w,h,s)->
                "${w.toInt()}x${h.toInt()}" to shown(LockWidget.view(app,p,8000,s,worn,data,w,h),w,h)}+
                LockNotice.build(app,d,data).let {n->listOf("small" to shown(n.contentView,LockNotice.room(app),null),"large" to shown(n.bigContentView,LockNotice.room(app),null))}
            all.forEach {(name,v)->
                picture("w-$l-${d.id}-$name",v,if(name.contains("x")) 0xFF557766.toInt() else 0xFFE8E6F0.toInt())
                clocks(v).forEach {k->
                    val box=k.parent as android.view.View;val need=k.paint.measureText("00:00")
                    if(k.width<need*.95f || k.height<k.textSize || k.top+k.textSize>box.height || (k.currentTextColor ushr 24)<200)bad+="$l ${d.id} $name clock ${k.width}x${k.height} at ${k.left},${k.top} of ${box.width}x${box.height} needs $need color ${Integer.toHexString(k.currentTextColor)}"
                }
            }
        }}
        assertTrue(bad.joinToString("\n"),bad.isEmpty())
    }
    /** Pictures to look at, made only when asked for. */
    @Test fun sheet() {
        val out=System.getenv("NAJWA_SHEET") ?: return
        listOf("ar" to at(13),"ar" to at(19,40),"en" to at(13),"ur" to at(13),"bn" to at(13)).forEachIndexed {n,(l,now)->
            speak(l);val all=everyDesign();val b=Bitmap.createBitmap(1560,((all.size+2)/3)*112*2,Bitmap.Config.ARGB_8888);val c=Canvas(b);c.drawColor(0xFF1B3A3A.toInt());c.scale(2f,2f)
            all.forEachIndexed {i,d->
                val x=(i%3)*260f+4;val y=(i/3)*112f+2;val data=LockData.of(app,d,now,prefs(n==9));val worn=data.worn(d);val ink=LockInk(Color.WHITE)
                val g=android.graphics.Paint().apply {style=android.graphics.Paint.Style.STROKE;color=0x30FFFFFF};c.drawRect(x,y+26,x+172,y+102,g)
                LockArt.line(app,c,worn,data,x,y,250f,24f,14f,ink);LockArt.wide(app,c,worn,data,x,y+26,172f,76f,ink);LockArt.round(app,c,worn,data,x+178,y+26,76f,ink)
            }
            File(out,"lock$n-$l.png").outputStream().use {b.compress(Bitmap.CompressFormat.PNG,100,it)}
        }
    }
}
