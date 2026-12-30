package org.najwa.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import java.time.Instant

/*
 * What keeps the pages quick on every phone, the slowest too: a page is drawn again only when something on it has changed, and a
 * long page is not built in one breath while the person waits for it.
 */

/**
 * The passing second. A page is given the time by the minute; only the few words that count seconds follow this, each by itself.
 * Where there is none, as in the pictures of the tests, the page's own time stands for it.
 */
internal val LocalSecond=staticCompositionLocalOf<State<Instant>?> {null}

/** Something worked out from the passing second: whoever reads it is drawn again only when the answer changes. Read it in the smallest piece that shows it. */
@Composable internal fun <T> eachSecond(now: Instant,read: (Instant)->T): T {
    val second=LocalSecond.current ?: return read(now)
    val current by rememberUpdatedState(read)
    val answer by remember(second) {derivedStateOf {current(second.value)}}
    return answer
}

/**
 * A page that has just been opened: the parts in sight come at once, and those below follow on the next frames, a few at a time.
 * [whole]: the page is returned to at a place further down, so it is needed whole from the first moment.
 */
internal class Arrival(val whole: Boolean) {
    private var parts=0
    var here by mutableIntStateOf(if(whole) Int.MAX_VALUE else FIRST);private set
    fun part(below: Boolean): Int {if(below)parts=maxOf(parts,FIRST);return parts++}
    suspend fun bring() {
        while(here<parts) {withFrameNanos {};here+=STEP}
        here=Int.MAX_VALUE
    }
    private companion object {const val FIRST=4;const val STEP=2}
}
internal val LocalArrival=staticCompositionLocalOf<Arrival?> {null}

/** One part of a page. Until its turn comes it only keeps a place under what is in sight. [below]: there is already enough above it to fill the screen. */
@Composable internal fun Part(below: Boolean=false,content: @Composable ()->Unit) {
    val arrival=LocalArrival.current
    if(arrival==null) {content();return}
    val number=remember(arrival) {arrival.part(below)}
    val here by remember(arrival) {derivedStateOf {number<arrival.here}}
    // What is inside a part comes with it.
    if(here)CompositionLocalProvider(LocalArrival provides null,content=content) else Spacer(Modifier.fillMaxWidth().height(180.dp))
}

/** What comes to a page after it was opened, when its text has been read from the phone: it too arrives by parts. */
@Composable internal fun Arriving(content: @Composable ()->Unit) {
    val page=LocalArrival.current
    if(page==null) {content();return}
    val arrival=remember {Arrival(page.whole)}
    LaunchedEffect(arrival) {arrival.bring()}
    CompositionLocalProvider(LocalArrival provides arrival,content=content)
}
