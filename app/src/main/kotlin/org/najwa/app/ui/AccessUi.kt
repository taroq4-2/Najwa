package org.najwa.app.ui

import androidx.compose.runtime.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import org.najwa.app.NajwaRuntime
import org.najwa.app.platform.AccessState

/**
 * The phone permissions, read again as soon as the page is visible and twice a second while it stays so:
 * a permission granted in the system settings shows as granted the moment the person is back.
 */
@Composable fun rememberAccess(runtime: NajwaRuntime): AccessState {
    val owner=LocalLifecycleOwner.current
    val state=produceState(AccessState.read(runtime),runtime,owner) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while(true) {
                value=AccessState.read(runtime)
                delay(500)
            }
        }
    }
    return state.value
}
