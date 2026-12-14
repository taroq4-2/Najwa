package org.najwa.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import org.najwa.app.platform.PrayerWidget
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant

@Composable fun WidgetScreen(p: Preferences,now: Instant,onBack: ()->Unit,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    var message by remember {mutableStateOf<String?>(null)}
    WidgetContent(p,now,onBack,message,onSave=onSave) {
        message=context.getString(if(PrayerWidget.requestPin(context))R.string.widget_pin_complete else R.string.widget_pin_manual)
    }
}
@Composable fun WidgetContent(p: Preferences,now: Instant,onBack: ()->Unit,message: String?=null,onSave: (Preferences)->Unit={},onAdd: ()->Unit) {
    val c=LocalPalette.current
    TextButton(onClick=onBack) {Text(uiText("الرجوع إلى الإعدادات"))}
    PageHeading("ويدجت نجوى","مواقيتك أمامك على الشاشة الرئيسية")
    WidgetGallery()
    var previewSize by rememberSaveable {mutableIntStateOf(1)}
    var background by rememberSaveable {mutableIntStateOf(0)}
    var opacity by remember(p.widgetOpacity) {mutableFloatStateOf(p.widgetOpacity.toFloat())}
    SettingsCard("المظهر والشفافية","طبقة خفيفة فوق خلفيتك، مع بقاء العداد واضحًا") {
        OptionGrid(WidgetTheme.entries.toList(),p.widgetTheme,{it.label}) {onSave(p.copy(widgetTheme=it))}
        Text(uiText("التلقائي يختار لونًا مناسبًا لإضاءة خلفية الهاتف عند توفرها، وإلا يتبع سمة النظام."),color=c.secondary,fontSize=12.sp)
        val transparencyLabel=stringResource(R.string.widget_transparency_label)
        val transparencyState=numberText(R.string.widget_transparency_value,100-opacity.toInt())
        Text(numberText(R.string.widget_transparency_display,100-opacity.toInt()),color=c.text,fontSize=14.sp)
        Slider(value=opacity,onValueChange={opacity=it},onValueChangeFinished={onSave(p.copy(widgetOpacity=opacity.toInt()))},valueRange=0f..100f,steps=19,modifier=Modifier.semantics {contentDescription=transparencyLabel;stateDescription=transparencyState})
        Text(uiText("من خلفية كاملة حتى شفافة تمامًا. عند الشفافية العالية اختر المظهر الذي يناسب لون خلفية هاتفك ليبقى النص واضحًا."),color=c.secondary,fontSize=12.sp)
    }
    SectionLabel("معاينة مظهر الويدجت")
    OptionGrid(listOf(0,1,2),background,{listOf("ليلية","فاتحة","ملونة")[it]}) {background=it}
    Spacer(Modifier.height(12.dp))
    val sizes=listOf(110 to 100,180 to 210,280 to 110,180 to 300,360 to 240,110 to 280,340 to 390)
    OptionGrid(sizes.indices.toList(),previewSize.coerceIn(sizes.indices),{listOf("مصغّر","صغير","عريض","طولي","كبير","طولي نحيف","يومي")[it]},3) {previewSize=it}
    Spacer(Modifier.height(16.dp))
    val (width,height)=sizes[previewSize.coerceIn(sizes.indices)]
    val wallpapers=listOf(listOf(Color(0xFF081629),Color(0xFF38546C)),listOf(Color(0xFFEAD5AA),Color(0xFFF9F4E9)),listOf(Color(0xFF735DA5),Color(0xFFD3978F),Color(0xFF537E87)))
    BoxWithConstraints(Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp)).background(Brush.linearGradient(wallpapers[background])).padding(12.dp),contentAlignment=Alignment.Center) {
        val actualWidth=minOf(width,maxWidth.value.toInt())
        val context=LocalContext.current
        val previewTheme=if(p.widgetTheme!=WidgetTheme.AUTO)p.widgetTheme
            else if(background==1)WidgetTheme.LIGHT else WidgetTheme.DARK
        val preview=p.copy(widgetOpacity=opacity.toInt(),widgetTheme=previewTheme)
        val remote=remember(preview,now.epochSecond/60,actualWidth,height,previewSize) {
            // The last size is the "My day" card, rendered exactly as on the home screen.
            if(previewSize==sizes.lastIndex) org.najwa.app.platform.DayWidget.render(context,preview,now,height)
            else PrayerWidget.views(context,preview,now,actualWidth,height)
        }
        androidx.compose.ui.viewinterop.AndroidView(
            factory={android.widget.FrameLayout(it)},
            modifier=Modifier.width(actualWidth.dp).height(height.dp),
            update={container->
                // The page clock recomposes each second; only inflate a changed preview.
                if(container.tag!==remote) {
                    val rendered=remote.apply(context,container)
                    container.removeAllViews()
                    container.addView(rendered)
                    container.tag=remote
                }
            })
    }
    Text(uiText("معاينة الويدجت الفعلي على خلفية تجريبية · يتكيف عند سحب أطرافه"),color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(top=12.dp))
    Spacer(Modifier.height(18.dp))
    Action("إضافة إلى الشاشة الرئيسية",Modifier.fillMaxWidth(),true,onAdd)
    message?.let {Text(it,color=c.mint,modifier=Modifier.padding(vertical=12.dp))}
    SettingsCard("طريقة الإضافة") {
        Text(uiText("اضغط زر الإضافة ووافق في نافذة الهاتف. إذا لم يدعم مشغّل الشاشة هذه الطريقة، اضغط مطولًا على الشاشة الرئيسية ثم اختر الأدوات وابحث عن نجوى."),color=c.secondary)
        Text(uiText("الويدجت يتبع المدينة وطريقة الحساب في التطبيق. اضغط عليه لفتح نجوى، أو على ↻ للتحديث، واسحب أطرافه لتغيير الحجم."),color=c.secondary)
        Text(uiText("قد يؤخر الهاتف تحديث الصلاة التالية أثناء السكون. فتح الشاشة أو تحديث الويدجت يعيد عرض المواقيت؛ لا يغيّر ذلك جدولة الصمت وتنبيهات الصلاة."),color=c.secondary,fontSize=12.sp)
    }
}

/**
 * Every Najwa widget in one list, each with what it shows and a button that places it on the home screen (the
 * launcher shows its live preview before adding). The one that fits how you use Najwa is marked as suggested.
 */
@Composable fun WidgetGallery() {
    val c=LocalPalette.current
    val context=LocalContext.current
    val manager=remember {android.appwidget.AppWidgetManager.getInstance(context)}
    val canPin=remember {android.os.Build.VERSION.SDK_INT>=26 && manager.isRequestPinAppWidgetSupported}
    val worship=remember {org.najwa.app.platform.WorshipSettingsStore.read(context).enabled}
    val reading=remember {org.najwa.app.platform.QuranStore.days(context).isNotEmpty()}
    val counting=remember {org.najwa.app.platform.TasbeehStore.read(context).total>0}
    data class Item(val cls: Class<*>,val label: Int,val description: Int,val suggested: Boolean)
    val items=listOf(
        Item(org.najwa.app.platform.DayWidget::class.java,R.string.widget_day_label,R.string.widget_desc_day,worship),
        Item(org.najwa.app.platform.NowWidget::class.java,R.string.widget_now_title,R.string.widget_now_desc,false),
        Item(org.najwa.app.platform.AdhkarWidget::class.java,R.string.widget_adhkar_title,R.string.widget_adhkar_desc,false),
        Item(org.najwa.app.platform.VerseWidget::class.java,R.string.widget_verse_title,R.string.widget_verse_desc,false),
        Item(org.najwa.app.platform.PrayerWidget::class.java,R.string.widget_gallery_title,R.string.widget_desc_prayer,!worship),
        Item(org.najwa.app.platform.PrayerListWidget::class.java,R.string.widget_gallery_title,R.string.widget_desc_list,false),
        Item(org.najwa.app.platform.MinimalWidget::class.java,R.string.widget_gallery_title,R.string.widget_desc_minimal,false),
        Item(org.najwa.app.platform.QuranWidget::class.java,R.string.widget_quran_label,R.string.widget_desc_quran,reading && !worship),
        Item(org.najwa.app.platform.PrayerLogWidget::class.java,R.string.widget_gallery_title,R.string.widget_desc_log,false),
        Item(org.najwa.app.platform.TasbeehWidget::class.java,R.string.widget_tasbeeh_label,R.string.widget_desc_tasbeeh,counting))
    SettingsCard(stringResource(R.string.widget_gallery_title),stringResource(R.string.widget_gallery_help)) {
        items.sortedByDescending {it.suggested}.forEach {item->
            Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(item.description),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                    if(item.suggested)Text(stringResource(R.string.widget_suggested),color=c.mint,fontSize=12.sp)
                }
                if(canPin)TextButton(onClick={runCatching {manager.requestPinAppWidget(android.content.ComponentName(context,item.cls),null,null)}}) {
                    Text(stringResource(R.string.widget_add),color=c.mint,fontWeight=FontWeight.Bold)
                }
            }
        }
    }
}
