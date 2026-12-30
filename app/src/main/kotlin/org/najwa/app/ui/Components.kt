package org.najwa.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import org.najwa.app.R
import androidx.compose.animation.animateContentSize
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.*

@Composable fun PageHeading(title: String, subtitle: String) {
    Spacer(Modifier.height(8.dp))
    Text(uiText(title), Modifier.semantics {heading()}, color=LocalPalette.current.text, fontSize=27.sp, lineHeight=36.sp, fontWeight=FontWeight.Bold)
    Text(uiText(subtitle), color=LocalPalette.current.secondary, fontSize=14.sp, lineHeight=22.sp, modifier=Modifier.padding(top=4.dp,bottom=18.dp))
}

@Composable fun SettingsCard(title: String, subtitle: String?=null, content: @Composable ColumnScope.()->Unit) {
    val c=LocalPalette.current
    Part {Panel(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(18.dp), verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Text(uiText(title),Modifier.semantics {heading()},color=c.text,fontWeight=FontWeight.Bold,fontSize=17.sp,lineHeight=25.sp)
            if(subtitle!=null)Text(uiText(subtitle),color=c.secondary,fontSize=13.sp)
            content()
        }
    }}
    Spacer(Modifier.height(14.dp))
}

@Composable fun OptionButton(label: String, selected: Boolean, modifier: Modifier=Modifier, onClick: ()->Unit) {
    val c=LocalPalette.current
    Surface(onClick=onClick,modifier=modifier.heightIn(min=48.dp).semantics { this.selected=selected },
        shape=RoundedCornerShape(14.dp), color=if(selected)c.selected else c.surface,
        border=BorderStroke(1.dp,if(selected)c.green else c.border)) {
        FitText(uiText(label),Modifier.padding(horizontal=8.dp,vertical=13.dp),color=if(selected)c.mint else c.text,size=14f,bold=selected,align=TextAlign.Center)
    }
}

/** One of several in the tray every page shares, so many to a line. */
@Composable fun <T> OptionGrid(items: List<T>,value: T,label: (T)->String,columns: Int=3,onChange: (T)->Unit)=
    Segments(items,value,{uiText(label(it))},most=if(columns>2 && androidx.compose.ui.platform.LocalDensity.current.fontScale>1.25f)2 else columns,onChange=onChange)

@Composable fun <T> Choice(value: T,items: List<T>,label: (T)->String,onChange: (T)->Unit) {
    var open by remember {mutableStateOf(false)}
    val c=LocalPalette.current
    Surface(onClick={open=true},shape=RoundedCornerShape(14.dp),border=BorderStroke(1.dp,c.border),color=c.surface) {
        Row(Modifier.fillMaxWidth().heightIn(min=52.dp).padding(14.dp),verticalAlignment=Alignment.CenterVertically) {
            Text(uiText(label(value)),Modifier.weight(1f),color=c.text,fontSize=15.sp)
            Glyph("down",c.secondary)
        }
    }
    if(open) AlertDialog(onDismissRequest={open=false},title={Text(uiText("اختر الخيار المناسب"))},text={
        Column(Modifier.heightIn(max=440.dp).verticalScroll(rememberScrollState()),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            items.forEach { item -> OptionButton(label(item),item==value,Modifier.fillMaxWidth()) {onChange(item);open=false} }
        }
    },confirmButton={TextButton(onClick={open=false}) {Text(uiText("إغلاق"))}})
}

@Composable fun SectionLabel(text: String) {
    Text(uiText(text),color=LocalPalette.current.secondary,fontWeight=FontWeight.Bold,fontSize=13.sp,modifier=Modifier.padding(start=6.dp,top=6.dp,bottom=8.dp))
}
@Composable fun SettingsDivider() {HorizontalDivider(Modifier.padding(horizontal=18.dp),color=LocalPalette.current.border.copy(alpha=.55f))}
/** The page was opened over another than its usual one: the way back then has no name of its own. */
internal val LocalBackElsewhere=staticCompositionLocalOf {false}
@Composable fun BackLink(name: String,onBack: ()->Unit) {
    val label=if(LocalBackElsewhere.current) stringResource(org.najwa.app.R.string.setup_back) else name
    TextButton(onClick=onBack,contentPadding=PaddingValues(vertical=8.dp)) {Glyph("back",modifier=Modifier.size(16.dp));Spacer(Modifier.width(6.dp));Text(uiText(label))}
}
@Composable fun PreferenceSwitch(title: String,subtitle: String,checked: Boolean,onChange: (Boolean)->Unit) {
    val c=LocalPalette.current
    val label=uiText(title)
    // The whole row toggles (not only the small switch), and reads as one switch to TalkBack.
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).toggleable(checked,role=Role.Switch,onValueChange=onChange).padding(vertical=4.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Column(Modifier.weight(1f)) {Text(label,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold);Text(uiText(subtitle),color=c.secondary,fontSize=12.sp)}
        Switch(checked,null,colors=silenceSwitchColors(),modifier=Modifier.clearAndSetSemantics {})
    }
}
@Composable fun ExpandableSettings(title: String,subtitle: String,initiallyExpanded: Boolean=false,content: @Composable ColumnScope.()->Unit) {
    var expanded by rememberSaveable {mutableStateOf(initiallyExpanded)}
    Panel(Modifier.fillMaxWidth().animateContentSize()) {
        val c=LocalPalette.current
        val turn by androidx.compose.animation.core.animateFloatAsState(if(expanded)180f else 0f,androidx.compose.animation.core.tween(if(rememberStill())0 else 200),label="fold")
        val state=stringResource(if(expanded) R.string.fold_open else R.string.fold_closed)
        Row(Modifier.fillMaxWidth().clickable(role=androidx.compose.ui.semantics.Role.Button) {expanded=!expanded}.semantics(mergeDescendants=true) {stateDescription=state}.heightIn(min=64.dp).padding(horizontal=18.dp,vertical=12.dp),
            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
                Text(uiText(title),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                if(subtitle.isNotEmpty())Text(uiText(subtitle),color=c.secondary,fontSize=12.sp,lineHeight=18.sp)
            }
            Glyph("down",c.secondary,Modifier.size(18.dp).graphicsLayer {rotationZ=turn})
        }
        if(expanded)Column(Modifier.padding(start=18.dp,end=18.dp,bottom=18.dp),verticalArrangement=Arrangement.spacedBy(12.dp),content=content)
    }
    Spacer(Modifier.height(14.dp))
}
