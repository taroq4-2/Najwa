package org.najwa.app.platform

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Process
import android.os.SystemClock
import org.najwa.app.R
import java.util.Locale

/**
 * Some makers do not let an app that is not running be started, even by its own exact alarm, until the person allows it on a
 * page of the maker's: on an Honor phone the alarm goes off on its second and reaches no one. No app can read that choice, so
 * Najwa asks for it plainly, and believes only what happens: an alarm that woke it proves the page was set, and one that never
 * came proves that it was not.
 */
object MakerLaunch {
    private const val COLD_MS=8_000L
    /** Late enough to be lost, and not only slow. */
    private const val LOST_MS=3*60_000L
    /** [pages]: the maker's own, tried in order. [how]: what to do there. [batteryToo]: Android's battery list still matters beside it. */
    enum class Maker(private vararg val names: String,val how: Int,val batteryToo: Boolean,val pages: List<Intent>) {
        HONOR("honor",how=R.string.launch_honor_23,batteryToo=false,pages=listOf(Intent("hihonor.intent.action.HSM_STARTUPAPP_MANAGER").setPackage("com.hihonor.systemmanager"),
            page("com.hihonor.systemmanager","com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
            page("com.huawei.systemmanager","com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"))),
        HUAWEI("huawei",how=R.string.launch_honor_23,batteryToo=false,pages=listOf(Intent("huawei.intent.action.HSM_STARTUPAPP_MANAGER").setPackage("com.huawei.systemmanager"),
            page("com.huawei.systemmanager","com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),page("com.huawei.systemmanager","com.huawei.systemmanager.optimize.process.ProtectActivity"))),
        XIAOMI("xiaomi","redmi","poco",how=R.string.bg_xiaomi,batteryToo=true,pages=listOf(page("com.miui.securitycenter","com.miui.permcenter.autostart.AutoStartManagementActivity"))),
        OPPO("oppo","realme","oneplus",how=R.string.bg_oppo,batteryToo=true,pages=listOf(page("com.oplus.safecenter","com.oplus.safecenter.permission.startup.StartupAppListActivity"),
            page("com.coloros.safecenter","com.coloros.safecenter.permission.startup.StartupAppListActivity"))),
        VIVO("vivo","iqoo",how=R.string.bg_oppo,batteryToo=true,pages=listOf(page("com.vivo.permissionmanager","com.vivo.permissionmanager.activity.BgStartUpManagerActivity")));
        fun made(by: String)=names.any {it in by}
    }
    private fun page(pkg: String,name: String)=Intent().setComponent(ComponentName(pkg,name))
    fun maker(by: String=Build.MANUFACTURER+" "+Build.BRAND): Maker?=by.lowercase(Locale.ROOT).let {b->Maker.entries.firstOrNull {it.made(b)}}

    private fun store(context: Context)=context.getSharedPreferences("maker_launch",Context.MODE_PRIVATE)
    /** The maker asks for it, and nothing says yet that it was given. */
    fun needed(context: Context,maker: Maker?=maker())=maker!=null && !store(context).getBoolean("given",false)
    /** An alarm of Najwa's was lost since the last time it was open. */
    fun lost(context: Context)=store(context).getBoolean("lost",false)
    /** The person says so; an alarm that does not come takes it back. */
    fun given(context: Context) {store(context).edit().putBoolean("given",true).remove("lost").apply()}
    fun open(context: Context,maker: Maker?=maker()): Boolean = maker?.pages.orEmpty().any {p->runCatching {context.startActivity(Intent(p).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))}.isSuccess}
        || openSystemSettings(context,Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.parse("package:${context.packageName}")))

    /** An alarm has arrived. If it is what started Najwa, the phone lets it be started. */
    fun arrived(context: Context,running: Long=SystemClock.elapsedRealtime()-Process.getStartElapsedRealtime()) {
        if(running<COLD_MS && needed(context))given(context)
    }
    /** Najwa was opened by hand: an alarm in its plan whose time went by while the phone was on, and that never came, was withheld. */
    fun review(context: Context,due: List<Long>,now: Long,on: Long=now-SystemClock.elapsedRealtime(),maker: Maker?=maker()) {
        if(maker==null || due.none {it>on && it<now-LOST_MS})return
        store(context).edit().putBoolean("given",false).putBoolean("lost",true).apply()
    }
}
