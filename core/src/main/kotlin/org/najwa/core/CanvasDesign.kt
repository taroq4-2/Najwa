package org.najwa.core

import java.util.UUID
import kotlin.math.cos
import kotlin.math.sin

// A widget made from nothing: an empty board, and whatever the person puts on it, wherever they put it.

/** What a piece on the board is. */
enum class CanvasKind { VALUE, TEXT, SIGN, SHAPE, BAR, RING, DRAW, PICTURE }

/** What a [CanvasKind.VALUE] tells. The five prayers and sunrise by name; the rest as in the other designs. */
enum class CanvasValue(val slot: LockSlot = LockSlot.NONE, val prayer: Prayer? = null) {
    PRAYER(LockSlot.PRAYER), COUNTDOWN(LockSlot.COUNTDOWN), CLOCK, ADHAN(LockSlot.ADHAN), IQAMA(LockSlot.IQAMA), AFTER(LockSlot.AFTER),
    FAJR(prayer = Prayer.FAJR), SUNRISE(prayer = Prayer.SUNRISE), DHUHR(prayer = Prayer.DHUHR), ASR(prayer = Prayer.ASR), MAGHRIB(prayer = Prayer.MAGHRIB), ISHA(prayer = Prayer.ISHA),
    LAST_THIRD(LockSlot.LAST_THIRD), HIJRI(LockSlot.HIJRI), WEEKDAY(LockSlot.WEEKDAY), CITY(LockSlot.CITY), SILENCE(LockSlot.SILENCE), DHIKR(LockSlot.DHIKR),
    PRAYED(LockSlot.PRAYED), RAWATIB(LockSlot.RAWATIB), HASANAT(LockSlot.HASANAT), PAGES(LockSlot.PAGES), ADHKAR(LockSlot.ADHKAR), TASBEEH(LockSlot.TASBEEH), STREAK(LockSlot.STREAK);
    /** Moves by itself on the screen: it stands upright, in the phone's own letters. */
    val live get() = this == COUNTDOWN || this == CLOCK
    companion object {
        /** Those that have a part done and a part left, for a line or a ring. */
        val shares = listOf(PRAYER, PRAYED, PAGES, ADHKAR, TASBEEH, RAWATIB, HASANAT)
    }
}
/** The value itself, what it is called, or both together. */
enum class CanvasSay { VALUE, NAME, BOTH }
enum class CanvasShape { RECT, CIRCLE, STAR, CRESCENT, ARCH, PETALS, HEX, DIAMOND, TRIANGLE, DROP, HEART, LINE }
enum class CanvasAlign { START, CENTER, END }
enum class CanvasPattern { NONE, STARS, DOTS, LINES, GRID, ORBITS, WAVES }
/** The proportion of the board. [cells]: how many places of a home screen it asks for. */
enum class CanvasFrame(val ratio: Double, val cells: Pair<Int, Int>) {
    SQUARE(1.0, 2 to 2), WIDE(2.0, 4 to 2), BANNER(4.0, 4 to 1), CARD(1.3, 4 to 3), TALL(.62, 2 to 4)
}

/** One line of a drawing by hand: x and y in turn, each from 0 to 1 of the piece's own box. */
data class CanvasStroke(val points: List<Float>)

/**
 * One piece. The board is [CanvasDesign.WIDTH] units wide whatever the phone; [x] and [y] are the middle of the piece, [w] and [h]
 * its box before it is turned. Colours are ARGB.
 */
data class CanvasPart(
    val id: String = UUID.randomUUID().toString(), val kind: CanvasKind = CanvasKind.TEXT,
    val x: Double = 500.0, val y: Double = 250.0, val w: Double = 400.0, val h: Double = 120.0, val turn: Double = 0.0,
    val color: Int = -1, /** The other end of a gradient. */ val color2: Int? = null, /** 5 to 100. */ val alpha: Int = 100,
    val value: CanvasValue = CanvasValue.PRAYER, val say: CanvasSay = CanvasSay.VALUE, val text: String = "", val sign: String = "mosque", val shape: CanvasShape = CanvasShape.RECT,
    /** A file of this phone, for a picture. */ val picture: String = "",
    val font: LockFont = LockFont.ROUNDED, val bold: Boolean = false, val align: CanvasAlign = CanvasAlign.CENTER,
    /** 0: filled; else the width of the line that draws it. */ val line: Double = 0.0, /** 0 to 100 of the shorter side's half. */ val round: Int = 20,
    val shadow: Int = 0, /** The rest of a line or a ring, 0 to 100. */ val track: Int = 22, val strokes: List<CanvasStroke> = emptyList(),
    val locked: Boolean = false, val hidden: Boolean = false,
) {
    /** The value in the phone's own clock: it cannot be turned. */
    val live get() = kind == CanvasKind.VALUE && value.live && say == CanvasSay.VALUE
    fun sanitized(height: Double): CanvasPart {
        fun Double.of(a: Double, b: Double, or: Double) = if(isFinite()) coerceIn(a,b) else or
        val turned = if(live || !turn.isFinite()) 0.0 else ((turn+180)%360+360)%360-180
        return copy(id = id.ifEmpty {UUID.randomUUID().toString()}.take(60), x = x.of(0.0,CanvasDesign.WIDTH,500.0), y = y.of(0.0,height,height/2), w = w.of(MIN,CanvasDesign.WIDTH*1.5,400.0), h = h.of(MIN,CanvasDesign.WIDTH*1.5,120.0),
            turn = turned, alpha = alpha.coerceIn(5,100), text = if(text.codePointCount(0,text.length) <= MAX_TEXT) text else text.substring(0,text.offsetByCodePoints(0,MAX_TEXT)),
            line = line.of(0.0,80.0,0.0), round = round.coerceIn(0,100), shadow = shadow.coerceIn(0,100), track = track.coerceIn(0,100), sign = sign.take(40), picture = picture.filter {it.isLetterOrDigit() || it in "-_."}.take(80),
            strokes = strokes.take(MAX_STROKES).map {CanvasStroke(it.points.take(MAX_POINTS*2).map {v->if(v.isFinite()) v.coerceIn(-.5f,1.5f) else 0f}.let {p->if(p.size%2 == 0) p else p.dropLast(1)})}.filter {it.points.size >= 2})
    }
    /** Whether a touch at ([px], [py]) falls on the piece, with [slack] around it for a finger. */
    fun holds(px: Double, py: Double, slack: Double = 0.0): Boolean {
        val a = Math.toRadians(-turn); val dx = px-x; val dy = py-y
        return kotlin.math.abs(dx*cos(a)-dy*sin(a)) <= w/2+slack && kotlin.math.abs(dx*sin(a)+dy*cos(a)) <= h/2+slack
    }
    companion object { const val MIN = 16.0; const val MAX_TEXT = 300; const val MAX_STROKES = 80; const val MAX_POINTS = 600 }
}

/** What lies under the pieces. */
data class CanvasGround(
    val color: Int = 0xFF114A40.toInt(), val color2: Int? = 0xFF07171D.toInt(), /** Of the gradient, in degrees. */ val angle: Int = 90, val alpha: Int = 100, val round: Int = 24,
    val line: Double = 0.0, val lineColor: Int = 0x55FFFFFF, val pattern: CanvasPattern = CanvasPattern.NONE, val patternColor: Int = 0x33FFFFFF, /** 30 to 300. */ val patternSize: Int = 100,
    val picture: String = "", /** How far a picture is darkened, for the words over it. */ val shade: Int = 25,
) {
    fun sanitized() = copy(angle = ((angle%360)+360)%360, alpha = alpha.coerceIn(0,100), round = round.coerceIn(0,100), line = if(line.isFinite()) line.coerceIn(0.0,40.0) else 0.0, patternSize = patternSize.coerceIn(30,300),
        shade = shade.coerceIn(0,90), picture = picture.filter {it.isLetterOrDigit() || it in "-_."}.take(80))
}

data class CanvasDesign(val id: String = UUID.randomUUID().toString(), val name: String = "", val frame: CanvasFrame = CanvasFrame.WIDE, val ground: CanvasGround = CanvasGround(), val parts: List<CanvasPart> = emptyList(),
                        /** The page a touch opens, as in najwa://; empty: the first thing shown that has one. */ val door: String = "") {
    val height get() = WIDTH/frame.ratio
    fun sanitized(): CanvasDesign = copy(id = id.ifEmpty {UUID.randomUUID().toString()}.take(60), name = name.take(MAX_NAME), ground = ground.sanitized(),
        parts = parts.take(MAX_PARTS).map {it.sanitized(height)}.distinctBy {it.id}, door = door.filter {it.isLetterOrDigit() || it in "/-_"}.take(40))
    val shown get() = parts.filterNot {it.hidden}
    fun part(id: String?) = parts.firstOrNull {it.id == id}
    fun with(p: CanvasPart) = copy(parts = parts.map {if(it.id == p.id) p else it})
    fun without(id: String) = copy(parts = parts.filterNot {it.id == id})
    /** One step towards the front ([by] 1) or the back (-1); all the way with a large number. */
    fun raised(id: String, by: Int): CanvasDesign {
        val i = parts.indexOfFirst {it.id == id}; if(i < 0) return this
        return copy(parts = parts.toMutableList().apply {val p = removeAt(i); add((i+by).coerceIn(0,size),p)})
    }
    /** The topmost piece under a finger; touched again on [now], the one beneath it. */
    fun at(px: Double, py: Double, now: String?): CanvasPart? {
        val under = shown.asReversed().filter {!it.locked && it.holds(px,py,14.0)}
        val i = under.indexOfFirst {it.id == now}
        return if(under.isEmpty()) null else if(i < 0) under.first() else under[(i+1)%under.size]
    }
    /** Another proportion: everything keeps its place from the middle, and nothing falls off the board. */
    fun framed(f: CanvasFrame): CanvasDesign {
        val tall = WIDTH/f.ratio; val k = tall/height
        return copy(frame = f, parts = parts.map {p->
            val s = if(k < 1) k else 1.0
            p.copy(y = p.y*k, x = 500+(p.x-500)*(if(k < 1) .5+s/2 else 1.0), w = p.w*(if(k < 1) .5+s/2 else 1.0), h = p.h*(if(k < 1) .5+s/2 else 1.0))
        })
    }
    /** What it tells, for the hour at which it must be drawn again. */
    val slots: Set<LockSlot> get() = shown.filter {it.kind == CanvasKind.VALUE || it.kind == CanvasKind.BAR || it.kind == CanvasKind.RING}.map {it.value.slot}.filter {it != LockSlot.NONE}.toSet()
    val runs get() = shown.any {(it.kind == CanvasKind.BAR || it.kind == CanvasKind.RING) && it.value == CanvasValue.PRAYER}
    val pictures: Set<String> get() = (parts.map {it.picture}+ground.picture).filter {it.isNotEmpty()}.toSet()

    companion object {
        const val WIDTH = 1000.0; const val MAX_PARTS = 40; const val MAX_NAME = 40; const val MAX_DESIGNS = 30
        private const val WHITE = -1; private val GOLD = 0xFFF0C787.toInt(); private val MINT = 0xFFA5E8C4.toInt(); private val SOFT = 0xFFB8CBC0.toInt(); private val DEEP = 0xFF193C30.toInt()
        private fun value(v: CanvasValue, x: Double, y: Double, w: Double, h: Double, color: Int = WHITE, bold: Boolean = false, say: CanvasSay = CanvasSay.VALUE, font: LockFont = LockFont.ROUNDED, align: CanvasAlign = CanvasAlign.CENTER) =
            CanvasPart(kind = CanvasKind.VALUE, value = v, x = x, y = y, w = w, h = h, color = color, bold = bold, say = say, font = font, align = align)
        private fun sign(s: String, x: Double, y: Double, side: Double, color: Int) = CanvasPart(kind = CanvasKind.SIGN, sign = s, x = x, y = y, w = side, h = side, color = color)
        /** Boards to begin from, each different from the others; everything on them can be moved, changed or taken away. */
        fun starts(): List<Pair<String, CanvasDesign>> = listOf(
            "blank" to CanvasDesign(),
            "next" to CanvasDesign(parts = listOf(
                CanvasPart(kind = CanvasKind.SHAPE, shape = CanvasShape.CRESCENT, x = 855.0, y = 130.0, w = 190.0, h = 190.0, color = GOLD, alpha = 30, turn = -20.0),
                value(CanvasValue.PRAYER,500.0,75.0,420.0,46.0,SOFT,say = CanvasSay.NAME), value(CanvasValue.PRAYER,500.0,165.0,560.0,110.0,bold = true), value(CanvasValue.COUNTDOWN,500.0,300.0,520.0,120.0,MINT),
                CanvasPart(kind = CanvasKind.BAR, value = CanvasValue.PRAYER, x = 500.0, y = 415.0, w = 760.0, h = 14.0, color = MINT, round = 100))),
            "ring" to CanvasDesign(frame = CanvasFrame.SQUARE, ground = CanvasGround(0xFFFBFAF4.toInt(),0xFFE5ECDF.toInt(),90,100,50), parts = listOf(
                CanvasPart(kind = CanvasKind.RING, value = CanvasValue.PRAYER, x = 500.0, y = 500.0, w = 820.0, h = 820.0, color = 0xFF126D53.toInt(), line = 46.0),
                sign("mosque",500.0,275.0,120.0,0xFF126D53.toInt()), value(CanvasValue.PRAYER,500.0,425.0,460.0,130.0,DEEP,true), value(CanvasValue.COUNTDOWN,500.0,580.0,480.0,130.0,0xFF126D53.toInt()),
                value(CanvasValue.ADHAN,500.0,700.0,360.0,70.0,0xFF5E7A6E.toInt()))),
            "times" to CanvasDesign(ground = CanvasGround(0xFF1B2447.toInt(),0xFF3B2C5A.toInt(),60,100,24,pattern = CanvasPattern.STARS,patternColor = 0x1FFFFFFF), parts = listOf(
                value(CanvasValue.HIJRI,300.0,70.0,480.0,54.0,GOLD), value(CanvasValue.CITY,760.0,70.0,400.0,54.0,0xFFC9C6E8.toInt()))+
                listOf(CanvasValue.FAJR,CanvasValue.DHUHR,CanvasValue.ASR,CanvasValue.MAGHRIB,CanvasValue.ISHA).flatMapIndexed {i,v->val x = 900.0-i*200
                    listOf(CanvasPart(kind = CanvasKind.SHAPE, shape = CanvasShape.RECT, x = x, y = 300.0, w = 182.0, h = 300.0, color = 0x18FFFFFF, round = 40),
                        value(v,x,235.0,166.0,62.0,0xFFC9C6E8.toInt(),say = CanvasSay.NAME), value(v,x,345.0,166.0,72.0,WHITE,true))}),
            "dhikr" to CanvasDesign(ground = CanvasGround(0xFFFAF4E6.toInt(),0xFFF0E4C8.toInt(),90,100,24,8.0,0x66B08A46), parts = listOf(
                CanvasPart(kind = CanvasKind.SHAPE, shape = CanvasShape.PETALS, x = 90.0, y = 90.0, w = 110.0, h = 110.0, color = 0xFFB08A46.toInt(), alpha = 45, line = 6.0),
                CanvasPart(kind = CanvasKind.SHAPE, shape = CanvasShape.PETALS, x = 910.0, y = 410.0, w = 110.0, h = 110.0, color = 0xFFB08A46.toInt(), alpha = 45, line = 6.0),
                value(CanvasValue.DHIKR,500.0,225.0,800.0,310.0,0xFF3A2E1A.toInt(),font = LockFont.NASKH), value(CanvasValue.DHIKR,500.0,440.0,560.0,46.0,0xFF8A6D3B.toInt(),say = CanvasSay.NAME))),
            "day" to CanvasDesign(frame = CanvasFrame.CARD, ground = CanvasGround(0xFF0E3B34.toInt(),0xFF1B6A58.toInt(),45,100,20,pattern = CanvasPattern.ORBITS,patternColor = 0x22FFFFFF), parts = listOf(
                value(CanvasValue.CLOCK,500.0,150.0,620.0,190.0,WHITE), value(CanvasValue.WEEKDAY,500.0,290.0,620.0,60.0,SOFT), CanvasPart(kind = CanvasKind.SHAPE, shape = CanvasShape.LINE, x = 500.0, y = 360.0, w = 700.0, h = 16.0, color = 0x33FFFFFF, line = 4.0),
                sign("check",180.0,470.0,80.0,GOLD), CanvasPart(kind = CanvasKind.RING, value = CanvasValue.PRAYED, x = 180.0, y = 470.0, w = 170.0, h = 170.0, color = GOLD, line = 14.0), value(CanvasValue.PRAYED,180.0,625.0,240.0,56.0),
                sign("book",500.0,470.0,80.0,MINT), CanvasPart(kind = CanvasKind.RING, value = CanvasValue.PAGES, x = 500.0, y = 470.0, w = 170.0, h = 170.0, color = MINT, line = 14.0), value(CanvasValue.PAGES,500.0,625.0,240.0,56.0),
                sign("moon",820.0,470.0,80.0,0xFFC9C6E8.toInt()), CanvasPart(kind = CanvasKind.RING, value = CanvasValue.ADHKAR, x = 820.0, y = 470.0, w = 170.0, h = 170.0, color = 0xFFC9C6E8.toInt(), line = 14.0), value(CanvasValue.ADHKAR,820.0,625.0,240.0,56.0))))
    }
}
