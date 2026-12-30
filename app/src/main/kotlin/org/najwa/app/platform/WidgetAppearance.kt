package org.najwa.app.platform

import android.app.WallpaperColors
import android.app.WallpaperManager
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import androidx.compose.ui.graphics.toArgb
import org.najwa.app.R
import org.najwa.app.ui.shades
import org.najwa.core.Accent
import org.najwa.core.Preferences
import org.najwa.core.WidgetTheme

/** [prayer] colours the "prayer in progress" stage. [soon] marks the last minutes before adhan: warm coral, distinct from emerald (adhan) and gold (iqama). */
data class WidgetColors(val light: Boolean,val text: Int,val secondary: Int,val adhan: Int,val iqama: Int,val soon: Int,val prayer: Int,
    /** The card and the cell of the coming prayer, in the colour chosen for Najwa. */ val card: Int,val cell: Int)

fun widgetColors(context: Context,p: Preferences): WidgetColors {
    val light=when(p.widgetTheme) {
        WidgetTheme.LIGHT->true
        WidgetTheme.DARK->false
        WidgetTheme.AUTO-> {
            val hint=if(Build.VERSION.SDK_INT>=27)runCatching {
                context.getSystemService(WallpaperManager::class.java)?.getWallpaperColors(WallpaperManager.FLAG_SYSTEM)?.let {
                    if(Build.VERSION.SDK_INT>=31)it.colorHints and WallpaperColors.HINT_SUPPORTS_DARK_TEXT != 0
                    else androidx.core.graphics.ColorUtils.calculateLuminance(it.primaryColor.toArgb())>.55
                }
            }.getOrNull() else null
            hint ?: (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK != Configuration.UI_MODE_NIGHT_YES)
        }
    }
    fun color(hex: String)=Color.parseColor(hex)
    val a=p.accent.shades
    val (card,cellLight,cell)=when(p.accent) {
        Accent.JADE->Triple(R.drawable.widget_background,R.drawable.widget_cell_adhan_light,R.drawable.widget_cell_adhan)
        Accent.SKY->Triple(R.drawable.widget_background_sky,R.drawable.widget_cell_adhan_sky_light,R.drawable.widget_cell_adhan_sky)
        Accent.GOLD->Triple(R.drawable.widget_background_gold,R.drawable.widget_cell_adhan_gold_light,R.drawable.widget_cell_adhan_gold)
        Accent.VIOLET->Triple(R.drawable.widget_background_violet,R.drawable.widget_cell_adhan_violet_light,R.drawable.widget_cell_adhan_violet)
        Accent.ROSE->Triple(R.drawable.widget_background_rose,R.drawable.widget_cell_adhan_rose_light,R.drawable.widget_cell_adhan_rose)
    }
    return if(light)WidgetColors(true,color("#19352E"),color("#405C50"),a.light.toArgb(),color("#81551E"),color("#B4471B"),color("#1F6E8C"),R.drawable.widget_background_light,cellLight)
        else WidgetColors(false,color("#F6F4EC"),color("#B8CBC0"),a.dark.toArgb(),color("#F0C787"),color("#FF9E6D"),color("#8FD0E6"),card,cell)
}
