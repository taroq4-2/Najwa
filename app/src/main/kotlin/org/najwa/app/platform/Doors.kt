package org.najwa.app.platform

import android.content.Context
import android.content.Intent
import org.najwa.core.*
import java.time.Instant

// Every way into the app from outside: links, notifications, widgets, tiles and shortcuts. Each names a page; the app decides.

/** The adhkar that fit this moment, as home names them. */
fun remembranceNow(context: Context,p: Preferences,now: Instant=Instant.now()): DhikrCategory {
    val phase=widgetPrayer(now,p)?.phase
    val day=DaySnapshot.get(context)
    return NajwaLink.remembranceNow(phase,day.next.kind,day.adhkarNow==StepKind.MORNING_ADHKAR)
}

/** The page an intent asks for: a "najwa://" link, or one of Najwa's own actions. Null: only the app itself. */
fun doorOf(context: Context,intent: Intent): Door? = when(intent.action) {
    Intent.ACTION_VIEW -> NajwaLink.parse(runCatching {intent.dataString}.getOrNull())
    // A tile that is held down opens its page.
    android.service.quicksettings.TileService.ACTION_QS_TILE_PREFERENCES -> NajwaLink.parse("najwa://"+(NajwaTile.pageOf(androidx.core.content.IntentCompat.getParcelableExtra(intent,Intent.EXTRA_COMPONENT_NAME,android.content.ComponentName::class.java)) ?: "home"))
    ACTION_SILENCE_NOW -> Door.Quiet
    ACTION_QIBLA -> Door.Page(Screen.QIBLA)
    ACTION_CHOOSE_CITY -> Door.ChooseCity
    ACTION_HEALTH -> Door.Page(Screen.SETTINGS)
    ACTION_PRAYER_LOG -> Door.Page(Screen.PRAYER_LOG)
    ACTION_TASBEEH -> Door.Page(Screen.TASBEEH)
    ACTION_ZAKAT -> Door.Page(Screen.ZAKAT)
    ACTION_RAWATIB -> Door.Page(Screen.RAWATIB)
    ACTION_ADHKAR -> Door.Remembrance(if(intent.getBooleanExtra("now",false)) null else DhikrCategory.entries.getOrElse(intent.getIntExtra("adhkar",0)) {DhikrCategory.MORNING})
    // A page opens the mushaf there (the wird reminder at the bookmark, Al-Kahf on Friday).
    ACTION_QURAN -> (if(intent.getBooleanExtra("bookmark",false)) (QuranStore.read(context).page+1).coerceIn(1,QuranStore.PAGES) else intent.getIntExtra("page",0))
        .takeIf {it in 1..QuranStore.PAGES}?.let(Door::MushafPage) ?: Door.Page(Screen.QURAN)
    else -> if(intent.getBooleanExtra("open_home",false)) Door.Page(Screen.HOME) else null
}

/** The adhkar pages of this hour, the nearest first: before the iqama, after the prayer or at bedtime, then the morning or the evening. */
fun adhkarHere(context: Context,p: Preferences,now: Instant=Instant.now()): List<DhikrCategory> {
    val day=DaySnapshot.get(context)
    return listOfNotNull(if(widgetPrayer(now,p)?.phase==CountdownPhase.IQAMA) DhikrCategory.MOSQUE else null,
        when(day.next.kind) {StepKind.AFTER_PRAYER_ADHKAR->DhikrCategory.AFTER;StepKind.SLEEP_ADHKAR->DhikrCategory.SLEEP;else->null},
        if(day.adhkarNow==StepKind.MORNING_ADHKAR) DhikrCategory.MORNING else DhikrCategory.EVENING).distinct()
}
