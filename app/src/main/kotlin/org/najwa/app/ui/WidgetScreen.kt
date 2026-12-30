package org.najwa.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.semantics.Role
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.semantics.clearAndSetSemantics
import org.najwa.app.platform.WidgetKind
import org.najwa.app.platform.WidgetLook
import org.najwa.app.platform.WidgetLooks
import org.najwa.app.platform.say
import org.najwa.app.platform.PrayerWidget
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant

@Composable fun WidgetScreen(p: Preferences,now: Instant,onBack: ()->Unit,onBoards: ()->Unit={},onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    var message by remember {mutableStateOf<String?>(null)}
    WidgetContent(p,now,onBack,message,onBoards,onSave=onSave) {
        message=context.say(if(PrayerWidget.requestPin(context))R.string.widget_pin_complete else R.string.widget_pin_manual)
    }
}
@Composable fun WidgetContent(p: Preferences,now: Instant,onBack: ()->Unit,message: String?=null,onBoards: ()->Unit={},onSave: (Preferences)->Unit={},onAdd: ()->Unit) {
    val c=LocalPalette.current
    BackLink(uiText("الرجوع إلى الإعدادات"),onBack)
    PageHeading("ويدجت نجوى","مواقيتك أمامك على الشاشة الرئيسية")
    FormGroup {LinkRow(stringResource(R.string.canvas_title_23),help=stringResource(R.string.canvas_open_line_23),glyph="pencil",onClick=onBoards)}
    PlacedWidgets(p)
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
    Text(uiText("معاينة الويدجت الفعلي على خلفية للعرض · يتكيف عند سحب أطرافه"),color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(top=12.dp))
    Spacer(Modifier.height(18.dp))
    Action("إضافة إلى الشاشة الرئيسية",Modifier.fillMaxWidth(),true,onAdd)
    message?.let {Text(it,color=c.mint,modifier=Modifier.padding(vertical=12.dp))}
    Spacer(Modifier.height(14.dp))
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
    data class Item(val cls: Class<*>,val label: Int,val description: Int,val suggested: Boolean,val glyph: String)
    val items=listOf(
        Item(org.najwa.app.platform.DayWidget::class.java,R.string.widget_day_label,R.string.widget_desc_day,worship,"sun"),
        Item(org.najwa.app.platform.LockWidget::class.java,R.string.lock_widget_name_23,R.string.lock_widget_name_23,false,"palette"),
        Item(org.najwa.app.platform.CanvasWidget::class.java,R.string.canvas_widget_23,R.string.canvas_widget_23,false,"pencil"),
        Item(org.najwa.app.platform.DhikrWidget::class.java,R.string.dhikr_widget_name_23,R.string.dhikr_widget_name_23,false,"repeat"),
        Item(org.najwa.app.platform.HasanatWidget::class.java,R.string.lock_slot_hasanat_23,R.string.lock_slot_hasanat_23,false,"star"),
        Item(org.najwa.app.platform.NowWidget::class.java,R.string.widget_now_title,R.string.widget_now_desc,false,"clocktime"),
        Item(org.najwa.app.platform.AdhkarWidget::class.java,R.string.widget_adhkar_title,R.string.widget_adhkar_desc,false,"beads"),
        Item(org.najwa.app.platform.VerseWidget::class.java,R.string.widget_verse_title,R.string.widget_verse_desc,false,"quote"),
        Item(org.najwa.app.platform.PrayerWidget::class.java,R.string.widget_gallery_title_23,R.string.widget_desc_prayer,!worship,"mosque"),
        Item(org.najwa.app.platform.PrayerListWidget::class.java,R.string.widget_gallery_title_23,R.string.widget_desc_list,false,"list"),
        Item(org.najwa.app.platform.MinimalWidget::class.java,R.string.widget_gallery_title_23,R.string.widget_desc_minimal,false,"timer"),
        Item(org.najwa.app.platform.QuranWidget::class.java,R.string.widget_quran_label,R.string.widget_desc_quran,reading && !worship,"mushaf"),
        Item(org.najwa.app.platform.PrayerLogWidget::class.java,R.string.widget_gallery_title_23,R.string.widget_desc_log,false,"check"),
        Item(org.najwa.app.platform.TasbeehWidget::class.java,R.string.widget_tasbeeh_label,R.string.widget_desc_tasbeeh,counting,"target"))
    SettingsCard(stringResource(R.string.widget_gallery_title_23),stringResource(R.string.widget_gallery_help_23)) {
        // One list: its lines part the rows, with no more air than they need.
        Column {items.sortedByDescending {it.suggested}.forEachIndexed {i,item->
            if(i>0)RowLine()
            val said=stringResource(R.string.widget_add);val title=stringResource(item.description)
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).then(if(canPin)Modifier.clickable(role=Role.Button,onClickLabel=said) {
                runCatching {manager.requestPinAppWidget(android.content.ComponentName(context,item.cls),null,null)}} else Modifier).heightIn(min=56.dp).padding(vertical=6.dp),
                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                SoftBadge(item.glyph,if(item.suggested)c.amber else c.mint,40)
                Column(Modifier.weight(1f)) {
                    Text(title,color=c.text,fontSize=14.5.sp,lineHeight=21.sp,fontWeight=FontWeight.Medium)
                    if(item.suggested)Text(stringResource(R.string.widget_suggested),color=c.amber,fontSize=12.sp,fontWeight=FontWeight.Bold)
                }
                if(canPin)Box(Modifier.size(34.dp).background(c.mint.copy(alpha=.13f),CircleShape),contentAlignment=Alignment.Center) {Glyph("plus",c.mint,Modifier.size(17.dp))}
            }
        }}
    }
}

/** The widgets that stand on the phone's screens now: each opens its own look. */
@Composable private fun PlacedWidgets(p: Preferences) {
    val context=LocalContext.current;var round by remember {mutableIntStateOf(0)}
    // Placed, taken off or dressed anew while Najwa was behind.
    val owner=androidx.compose.ui.platform.LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val watch=androidx.lifecycle.LifecycleEventObserver {_,e->if(e==androidx.lifecycle.Lifecycle.Event.ON_RESUME)round++};owner.lifecycle.addObserver(watch);onDispose {owner.lifecycle.removeObserver(watch)}
    }
    val placed=remember(round) {WidgetKind.placed(context).map {(id,k)->Triple(id,k,WidgetLooks.read(context,id))}};if(placed.isEmpty())return
    SettingsCard(stringResource(R.string.widget_placed_title_23),stringResource(R.string.widget_placed_help_23)) {
        Column {placed.forEachIndexed {i,(id,k,look)->
            if(i>0)RowLine()
            val city=p.secondCity?.takeIf {k.city && look.second}?.shown()
            LinkRow(stringResource(k.title),help=listOfNotNull(city,stringResource(if(look.theme!=null)R.string.widget_look_own_23 else R.string.widget_look_same_23)).joinToString(" · "),glyph=k.glyph) {
                runCatching {context.startActivity(android.content.Intent(context,if(k==WidgetKind.BOARD) org.najwa.app.CanvasChoiceActivity::class.java else org.najwa.app.WidgetLookActivity::class.java).putExtra(android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_ID,id))}
            }
        }}
    }
}

/** How one widget looks and, where it tells the times, of which city: seen at once on the widget itself. */
@Composable fun WidgetLookPage(p: Preferences,kind: WidgetKind,id: Int,was: WidgetLook,onClose: ()->Unit,onDone: (WidgetLook)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    var own by rememberSaveable {mutableStateOf(was.theme!=null)}
    var theme by rememberSaveable {mutableStateOf(was.theme ?: p.widgetTheme.let {if(kind.card) it else WidgetTheme.DARK})}
    var opacity by rememberSaveable {mutableFloatStateOf((was.opacity ?: p.widgetOpacity).toFloat())}
    var accent by rememberSaveable {mutableStateOf(was.accent ?: p.accent)}
    var second by rememberSaveable {mutableStateOf(was.second && p.secondCity!=null)}
    val look=WidgetLook(theme.takeIf {own},opacity.toInt().takeIf {own && kind.card},accent.takeIf {own && kind.card},second)
    OverPage(stringResource(kind.title),onClose) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal=20.dp)) {
            val height=when(kind) {WidgetKind.DAY->360;WidgetKind.PRAYER->210;WidgetKind.TASBEEH->180;else->150}
            val now=remember {Instant.now()};val seen=remember(look) {look.on(p)}
            val bright=remember(seen) {if(kind.card) org.najwa.app.platform.widgetColors(context,seen).light else seen.widgetTheme==WidgetTheme.LIGHT && own}
            BoxWithConstraints(Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp)).background(Brush.linearGradient(if(bright) listOf(Color(0xFFEAD5AA),Color(0xFFF9F4E9)) else listOf(Color(0xFF081629),Color(0xFF38546C)))).padding(12.dp),contentAlignment=Alignment.Center) {
                val width=minOf(340,maxWidth.value.toInt())
                val remote=remember(seen,width,own) {runCatching {kind.draw(context,id,if(!own && !kind.card) seen.copy(widgetTheme=WidgetTheme.DARK) else seen,now,width,height)}.getOrNull()}
                androidx.compose.ui.viewinterop.AndroidView(factory={android.widget.FrameLayout(it).apply {importantForAccessibility=android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS}},
                    modifier=Modifier.width(width.dp).height(height.dp),update={box->if(remote!=null && box.tag!==remote) {box.removeAllViews();box.addView(remote.apply(context,box));box.tag=remote}})
                // It is only to be seen here: a touch on it neither counts nor opens anything.
                Box(Modifier.matchParentSize().clickable(remember {androidx.compose.foundation.interaction.MutableInteractionSource()},null,enabled=true) {}.clearAndSetSemantics {})
            }
            Spacer(Modifier.height(14.dp))
            if(kind.city)SettingsCard(stringResource(R.string.widget_look_city_23),stringResource(if(p.secondCity==null)R.string.widget_look_city_none_23 else R.string.widget_look_city_help_23)) {
                p.secondCity?.let {other->val names=mapOf(false to p.city.shown(),true to other.shown());Segments(listOf(false,true),second,{names.getValue(it)}) {second=it}}
            }
            SettingsCard(stringResource(R.string.widget_look_title_23),if(own) null else stringResource(R.string.widget_look_same_help_23)) {
                Segments(listOf(false,true),own,{stringResource(if(it)R.string.widget_look_own_23 else R.string.widget_look_same_23)}) {own=it}
                if(own && !kind.card)Segments(listOf(WidgetTheme.DARK,WidgetTheme.LIGHT),theme,{stringResource(if(it==WidgetTheme.LIGHT)R.string.widget_look_words_dark_23 else R.string.widget_look_words_light_23)}) {theme=it}
                if(own && kind.card) {
                    OptionGrid(WidgetTheme.entries.toList(),theme,{it.label}) {theme=it}
                    Row(Modifier.fillMaxWidth().padding(vertical=4.dp)) {Accent.entries.forEach {a->AccentDot(a,a==accent,Modifier.weight(1f)) {accent=a}}}
                    val said=stringResource(R.string.widget_transparency_label);val state=numberText(R.string.widget_transparency_value,100-opacity.toInt())
                    Text(numberText(R.string.widget_transparency_display,100-opacity.toInt()),color=c.text,fontSize=14.sp)
                    Slider(value=opacity,onValueChange={opacity=it},valueRange=0f..100f,steps=19,modifier=Modifier.semantics {contentDescription=said;stateDescription=state})
                }
            }
            Spacer(Modifier.height(8.dp))
        }
        Column(Modifier.padding(horizontal=20.dp).navigationBarsPadding()) {MainButton(stringResource(R.string.action_save),"check") {onDone(look)}}
    }
}
