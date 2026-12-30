package org.najwa.app.platform

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.widget.Toast
import org.najwa.app.MainActivity
import org.najwa.app.NajwaRuntime
import org.najwa.app.R

/** The three phone permissions Najwa may need, each with its own system page. */
enum class PhoneAccess {NOTIFICATIONS,EXACT_ALARMS,RINGER}

/** What is granted right now. */
data class AccessState(val notifications: Boolean,val exact: Boolean,val ringer: Boolean) {
    operator fun get(access: PhoneAccess)=when(access) {
        PhoneAccess.NOTIFICATIONS->notifications
        PhoneAccess.EXACT_ALARMS->exact
        PhoneAccess.RINGER->ringer
    }
    companion object {
        fun read(runtime: NajwaRuntime)=AccessState(runtime.notifications.granted,runtime.alarms.exactAccess,runtime.audio.policyAccess)
    }
}

object AccessPages {
    /** Najwa's own page of the notification-policy list (Android 10+; missing on some phones). */
    const val RINGER_DETAIL="android.settings.NOTIFICATION_POLICY_ACCESS_DETAIL_SETTINGS"
    private const val CLOSED_AT_ONCE_MS=1_000L
    private const val HIGHLIGHT=":settings:fragment_args_key"

    /** System pages for [access], best first: Najwa's own page, then the general list (which may highlight Najwa's row). */
    fun intents(context: Context,access: PhoneAccess): List<Intent> {
        val pkg=context.packageName
        val uri=Uri.parse("package:$pkg")
        return when(access) {
            PhoneAccess.NOTIFICATIONS -> listOf(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,pkg))
            PhoneAccess.EXACT_ALARMS -> listOf(if(Build.VERSION.SDK_INT>=31)Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,uri)
                else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,uri))
            PhoneAccess.RINGER -> listOf(Intent(RINGER_DETAIL,uri),
                Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).putExtra(HIGHLIGHT,pkg)
                    .putExtra(":settings:show_fragment_args",Bundle().apply {putString(HIGHLIGHT,pkg)}))
                // On Honor's phones the page of one app closes the moment it opens.
                .let {if(MakerLaunch.maker()==MakerLaunch.Maker.HONOR) it.reversed() else it}
        }
    }

    /**
     * Opens the page for [access]. With [runtime] and an activity, it opens on top of Najwa and Najwa comes back by
     * itself as soon as the access is granted. Returns false when no page could be opened.
     */
    fun open(context: Context,access: PhoneAccess,runtime: NajwaRuntime?=null): Boolean {
        val activity=context.activity()
        val pages=intents(context,access)
        pages.forEachIndexed {i,page->
            val opened=runCatching {
                // In Najwa's own task, so Back (and the automatic return) lead straight to Najwa.
                if(activity!=null)activity.startActivity(page) else context.startActivity(Intent(page).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }.isSuccess
            if(opened) {
                sayWhere(context,page)
                if(activity!=null && runtime!=null && !AccessState.read(runtime)[access])returnWhenGranted(activity,access,runtime,pages.drop(i+1))
                return true
            }
        }
        return openSystemSettings(context,Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:${context.packageName}")))
    }

    /** The general list: say what to look for in it. */
    private fun sayWhere(context: Context,page: Intent) {
        if(page.action==Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)runCatching {Toast.makeText(context,R.string.access_find_najwa,Toast.LENGTH_LONG).show()}
    }
    private val handler by lazy {Handler(Looper.getMainLooper())}
    private var watch: Runnable?=null

    /** Watches for the grant while the system page is open (three minutes at most) and brings Najwa back once. */
    private fun returnWhenGranted(activity: Activity,access: PhoneAccess,runtime: NajwaRuntime,others: List<Intent>) {
        stop()
        val began=SystemClock.elapsedRealtime();val until=began+180_000
        var looked=others.isEmpty()
        val task=object: Runnable {
            override fun run() {
                if(watch!==this)return
                if(activity.isFinishing || activity.isDestroyed || SystemClock.elapsedRealtime()>until) {stop();return}
                if(AccessState.read(runtime)[access]) {
                    stop()
                    // Already back in Najwa (Back was pressed): nothing to do.
                    if(!activity.hasWindowFocus())runCatching {
                        activity.startActivity(Intent(activity,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
                    }
                    return
                }
                // A page that some phones close the moment it opens leaves Najwa in front again at once: the next one takes its place.
                if(!looked && SystemClock.elapsedRealtime()-began>=CLOSED_AT_ONCE_MS) {
                    looked=true
                    if(activity.hasWindowFocus())others.firstOrNull {runCatching {activity.startActivity(it)}.isSuccess}?.let {sayWhere(activity,it)}
                }
                handler.postDelayed(this,400)
            }
        }
        watch=task
        handler.postDelayed(task,400)
    }
    fun stop() {watch?.let(handler::removeCallbacks);watch=null}
}

private tailrec fun Context.activity(): Activity? = when(this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}
