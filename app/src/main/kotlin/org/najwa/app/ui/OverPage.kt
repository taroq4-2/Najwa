package org.najwa.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R

// Whole pages over the page that is open: they are drawn in the app's own window, from edge to edge, above the bars.

class OverHost internal constructor() {
    internal class Entry {var body: @Composable ()->Unit by mutableStateOf({})}
    internal val pages: SnapshotStateList<Entry> = mutableStateListOf()
    val busy get()=pages.isNotEmpty()
}
val LocalOver=staticCompositionLocalOf<OverHost?> {null}
@Composable fun rememberOverHost()=remember {OverHost()}

/** What lies under an open page is not read out. */
fun Modifier.underOver(host: OverHost)=if(host.busy) clearAndSetSemantics {} else this
@Composable fun OverPages(host: OverHost) {host.pages.forEach {e->key(e) {e.body()}}}

/** A whole page over the one that is open, closed from its top corner or with «back». */
@Composable fun OverPage(title: String,onClose: ()->Unit,action: (@Composable ()->Unit)?=null,content: @Composable ColumnScope.()->Unit) {
    val host=LocalOver.current
    val page: @Composable ()->Unit={
        val c=LocalPalette.current;val still=rememberStill();val rise=remember {Animatable(if(still) 1f else 0f)}
        LaunchedEffect(Unit) {rise.animateTo(1f,tween(220))}
        BackHandler(onBack=onClose)
        Column(Modifier.fillMaxSize().graphicsLayer {alpha=rise.value;translationY=(1f-rise.value)*40.dp.toPx()}.brandBackground(c).pointerInput(Unit) {}.semantics {isTraversalGroup=true;paneTitle=title}
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal+WindowInsetsSides.Top)).imePadding(),horizontalAlignment=Alignment.CenterHorizontally) {
            Row(Modifier.widthIn(max=720.dp).fillMaxWidth().padding(horizontal=8.dp,vertical=4.dp),verticalAlignment=Alignment.CenterVertically) {
                RoundButton(stringResource(R.string.close),onClose,plain=true) {Glyph("close",c.mint)}
                Text(title,Modifier.weight(1f).semantics {heading()},color=c.text,fontSize=18.sp,fontWeight=FontWeight.Bold,textAlign=TextAlign.Center)
                if(action!=null)action() else Spacer(Modifier.size(48.dp))
            }
            Column(Modifier.widthIn(max=720.dp).fillMaxWidth().weight(1f)) {content()}
        }
    }
    if(host==null)return Box {page()}
    val entry=remember {OverHost.Entry()}
    SideEffect {entry.body=page}
    DisposableEffect(host) {host.pages+=entry;onDispose {host.pages-=entry}}
}
/** The room of the system's own bar under the last thing of such a page. */
@Composable fun overBottom()=WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()+24.dp
