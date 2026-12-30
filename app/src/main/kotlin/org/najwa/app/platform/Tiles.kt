package org.najwa.app.platform

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import org.najwa.app.MainActivity
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.app.prayerExecutor

/** Najwa's buttons in Quick Settings. Each is drawn when the panel opens, so it speaks of the present. */
abstract class NajwaTile(private val title: Int,private val link: String): TileService() {
    protected class Look(val label: String,val more: String?,val on: Boolean=false)
    protected val prefs get()=(application as NajwaApplication).runtime.preferences
    /** Read away from the main thread. */
    protected open fun look(strings: Context)=Look(strings.say(title),null)
    override fun onStartListening() {super.onStartListening();draw()}
    protected fun draw() = prayerExecutor.execute {
        val look=runCatching {look(prayerLanguage())}.getOrNull() ?: return@execute
        Handler(mainLooper).post {
            val tile=qsTile ?: return@post
            tile.label=look.label;tile.state=if(look.on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
            if(Build.VERSION.SDK_INT>=29)tile.subtitle=look.more else if(look.more!=null)tile.label=look.label+" · "+look.more
            tile.contentDescription=listOfNotNull(look.label,look.more).joinToString(" · ");tile.updateTile()
        }
    }
    override fun onClick() {super.onClick();openPage()}
    protected fun openPage(to: String=link) {
        val go=Runnable {
            val intent=Intent(this,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse("najwa://$to")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if(Build.VERSION.SDK_INT>=34)startActivityAndCollapse(PendingIntent.getActivity(this,705,intent,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            else @Suppress("DEPRECATION","StartActivityAndCollapseDeprecated") startActivityAndCollapse(intent)
        }
        if(isLocked)unlockAndRun(go) else go.run()
    }
    protected fun touch() {CountTouch.felt(this,false)}

    companion object {
        /** In the order they are offered. */
        val all: List<Triple<Class<out TileService>,Int,Int>> =listOf(
            Triple(PrayedTile::class.java,R.string.action_prayed,R.drawable.ic_tile_prayed),Triple(TasbeehTile::class.java,R.string.tasbeeh_title,R.drawable.ic_tile_tasbeeh),
            Triple(ReadingTile::class.java,R.string.mushaf_continue,R.drawable.ic_tile_reading),Triple(QiblaTile::class.java,R.string.qibla_title,R.drawable.ic_tile_qibla),
            Triple(AdhkarTile::class.java,R.string.tab_adhkar,R.drawable.ic_tile_adhkar),Triple(SilenceTileService::class.java,R.string.tile_label,R.drawable.ic_tile_silence))
        /** The page behind a tile that is held down. */
        fun pageOf(tile: ComponentName?)=when(tile?.className) {
            PrayedTile::class.java.name->"log";TasbeehTile::class.java.name->"tasbeeh";ReadingTile::class.java.name->"reading";QiblaTile::class.java.name->"qibla";AdhkarTile::class.java.name->"adhkar";SilenceTileService::class.java.name->"silence";else->null
        }
        /** What changed elsewhere is seen by a panel that is open. */
        fun refresh(context: Context) {listOf(PrayedTile::class.java,TasbeehTile::class.java).forEach {runCatching {requestListeningState(context,ComponentName(context,it))}}}
    }
}

/** Records the prayer whose time it is now: the one whose name the tile shows. */
class PrayedTile: NajwaTile(R.string.action_prayed,"log") {
    override fun look(strings: Context): Look {
        val now=PrayerAnswers.now(this)
        // «Hide details»: neither the prayer nor whether it was prayed.
        return if(now==null || prefs.hideDetails) Look(strings.say(R.string.action_prayed),null) else Look(strings.say(R.string.action_prayed),now.name,now.done)
    }
    override fun onClick() {
        // What stands on the button under the finger, whoever drew it.
        val seen=qsTile?.let {if(Build.VERSION.SDK_INT>=29) it.subtitle else it.label}?.toString().orEmpty()
        // A locked phone may be in another's hand.
        if(isLocked) {unlockAndRun {record(seen)}} else record(seen)
    }
    private fun record(seen: String) = prayerExecutor.execute {
        val now=PrayerAnswers.now(this)
        when {
            now==null || now.done->Handler(mainLooper).post {openPage("log")}
            // The time turned while the panel stood open: the new name is shown first, and nothing is recorded.
            !prefs.hideDetails && !seen.endsWith(now.name)->draw()
            else->{PrayerAnswers.mark(this,now.prayer);touch();draw()}
        }
    }
}
/** Counts one, as the widget does. */
class TasbeehTile: NajwaTile(R.string.tasbeeh_title,"tasbeeh") {
    override fun look(strings: Context): Look {val s=TasbeehStore.read(this);return Look(strings.say(R.string.tasbeeh_title),if(prefs.hideDetails) null else Counts.format(this,s.count.toLong()))}
    override fun onClick() {prayerExecutor.execute {if(TasbeehStore.tap(this).first.haptics)touch();TasbeehWidget.update(this);draw()}}
}
class ReadingTile: NajwaTile(R.string.mushaf_continue,"reading")
class QiblaTile: NajwaTile(R.string.qibla_title,"qibla")
class AdhkarTile: NajwaTile(R.string.tab_adhkar,"adhkar")
