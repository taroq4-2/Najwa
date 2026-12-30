package org.najwa.app

import android.view.View
import android.view.ViewGroup
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.semantics.*
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import app.cash.paparazzi.Paparazzi
import app.cash.paparazzi.DeviceConfig
import org.junit.Rule
import org.junit.Test
import org.junit.Assert.*
import org.najwa.app.ui.*
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.Instant

class NavigationSnapshotTest {
    @get:Rule val paparazzi=Paparazzi(deviceConfig=DeviceConfig.PIXEL_5.copy(locale="ar"),theme="android:Theme.Material.Light.NoActionBar",supportsRtl=true)
    private val now=Instant.parse("2026-11-07T09:00:00Z")
    /** The settings page opens every group it lists; the way back is tested in core (NavigationWidgetTest). */
    @Test fun settingsOpensWhatIsTapped() {
        val opened=mutableListOf<Screen>()
        var completed=false
        val view=ComposeView(paparazzi.context)
        view.setContent {
            LaunchedEffect(Unit) {
                repeat(3) {withFrameNanos {}}
                for(title in listOf(R.string.settings_appearance,R.string.times_page_23)) clickText(view,paparazzi.context.getString(title))
                repeat(3) {withFrameNanos {}}
                completed=true
            }
            Picture {NajwaTheme(true) {Column(Modifier.fillMaxSize().background(LocalPalette.current.bg)) {
                PageScroll(Screen.SETTINGS) {SettingsScreen(Preferences(),now,SettingsFacts(),emptyList(),{},{opened+=it},{})}
                BottomNavigation(4) {}
            }}}
        }
        paparazzi.gif(view,"settings_clicks",end=1000L,fps=30)
        assertTrue(completed)
        assertEquals(listOf(Screen.APPEARANCE,Screen.CALCULATION),opened)
        view.disposeComposition()
    }
    private fun allNodes(view: View): List<SemanticsNode> {
        fun owner(v: View): SemanticsOwner? {
            v.javaClass.methods.firstOrNull {it.name=="getSemanticsOwner" && it.parameterCount==0}?.let {return it.invoke(v) as SemanticsOwner}
            if(v is ViewGroup)for(i in 0 until v.childCount)owner(v.getChildAt(i))?.let {return it}
            return null
        }
        fun nodes(n: SemanticsNode): List<SemanticsNode> = listOf(n)+n.children.flatMap(::nodes)
        val semantics=owner(view) ?: error("No Compose semantics")
        return nodes(semantics.rootSemanticsNode)
    }
    private fun clickText(view: View,text: String) {
        val match=allNodes(view).firstOrNull {n->n.config.getOrNull(SemanticsProperties.Text)?.any {it.text==text}==true} ?: error("Missing text: $text")
        var target: SemanticsNode?=match
        while(target!=null) {
            target.config.getOrNull(SemanticsActions.OnClick)?.action?.let {assertTrue("Click: $text",it());return}
            target=target.parent
        }
        error("No click action: $text")
    }
    @Test fun onboardingDoesNotOfferActivationUntilCityIsConfirmed() {
        var confirmed by mutableStateOf(false)
        var completed=false
        val view=ComposeView(paparazzi.context)
        view.setContent {
            LaunchedEffect(Unit) {
                repeat(3) {withFrameNanos {}}
                val activation="تفعيل التنبيهات والمتابعة"
                assertFalse(allNodes(view).any {it.config.getOrNull(SemanticsProperties.Text)?.any {it.text==activation}==true})
                clickText(view,"تأكيد جدة")
                repeat(3) {withFrameNanos {}}
                assertTrue(allNodes(view).any {it.config.getOrNull(SemanticsProperties.Text)?.any {it.text==activation}==true})
                completed=true
            }
            Picture {NajwaTheme(true) {
                Column(Modifier.fillMaxSize().background(LocalPalette.current.bg).padding(horizontal=20.dp)) {
                    PermissionsContent(true,true,false,null,{},{},{},onBack={},firstRun=true,
                        city=Preferences().city,cityConfirmed=confirmed,onConfirmCity={confirmed=true})
                }
            }}
        }
        paparazzi.gif(view,"onboarding_city_confirmation",end=1000L,fps=30)
        assertTrue(completed)
        view.disposeComposition()
    }
    @Test fun setupShowsOnePermissionAndKeepsSilentModeOptional() {
        var notified by mutableStateOf(false)
        var exact by mutableStateOf(false)
        var completed=false
        val view=ComposeView(paparazzi.context)
        view.setContent {
            LaunchedEffect(Unit) {
                fun visible(label: String)=allNodes(view).any {node->
                    node.config.getOrNull(SemanticsProperties.Text)?.any {it.text==label}==true
                }
                repeat(3) {withFrameNanos {}}
                assertFalse(visible("فتح إعدادات المنبّهات"))
                clickText(view,"السماح بالإشعارات")
                repeat(3) {withFrameNanos {}}
                assertFalse(visible("السماح بالإشعارات"))
                clickText(view,"فتح إعدادات المنبّهات")
                repeat(3) {withFrameNanos {}}
                assertFalse(visible("فتح إعدادات الوصول"))
                assertTrue(visible("تفعيل التنبيهات والمتابعة"))
                completed=true
            }
            Picture {NajwaTheme(true) {
                Column(Modifier.fillMaxSize().background(LocalPalette.current.bg).padding(horizontal=20.dp)) {
                    PermissionsContent(false,exact,false,null,{if(it==1)exact=true},{},{},{},
                        firstRun=true,notificationsGranted=notified,onNotifications={notified=true})
                }
            }}
        }
        paparazzi.gif(view,"onboarding_single_permission",end=1000L,fps=30)
        assertTrue(completed)
        view.disposeComposition()
    }
    @Test fun allNewPagesInBothThemesAndLargeFont() {
        for(dark in listOf(true,false))for(large in listOf(false,true))for(screen in listOf(Screen.PERMISSIONS,Screen.INFORMATION,Screen.ABOUT,Screen.CONTACT,Screen.PRIVACY,Screen.APPEARANCE,Screen.CALCULATION)) {
            paparazzi.snapshot("${screen.name.lowercase()}_${if(dark)"dark" else "light"}${if(large)"_large" else ""}") {
                CompositionLocalProvider(LocalDensity provides androidx.compose.ui.unit.Density(LocalDensity.current.density,if(large)1.4f else 1f)) {
                    Picture {NajwaTheme(dark) {Column(Modifier.fillMaxSize().background(LocalPalette.current.bg)) {
                        PageScroll(screen) {when(screen) {
                            Screen.PERMISSIONS->PermissionsContent(false,false,false,null,{},{},{},{})
                            Screen.APPEARANCE->AppearanceScreen(Preferences(),{},{})
                            Screen.CALCULATION->CalculationScreen(Preferences(),{},{},{})
                            else->InformationContent(screen,{},{})
                        }}
                        BottomNavigation(screen.tab) {}
                    }}}
                }
            }
        }
    }
    @Test fun actualNativeWidgetInflatesWithItsRemoteActions() {
        paparazzi.unsafeUpdateConfig(deviceConfig=DeviceConfig.PIXEL_5.copy(locale="ar",screenWidth=780,screenHeight=480,density=com.android.resources.Density.XHIGH,orientation=com.android.resources.ScreenOrientation.LANDSCAPE))
        val parent=android.widget.FrameLayout(paparazzi.context)
        val widget=PrayerWidget.views(PictureContext(paparazzi.context),Preferences(),now).apply(paparazzi.context,parent)
        widget.layoutParams=ViewGroup.LayoutParams(780,480)
        // Stop the renderer's clock for a deterministic screenshot; the launcher runs it.
        widget.findViewById<android.widget.Chronometer>(R.id.widget_countdown).apply {stop();text="01:24:30"}
        paparazzi.snapshot(widget,"native_widget")
        assertEquals("نجوى",(widget as ViewGroup).let {findText(it,"نجوى")})
    }
    private fun findText(view: View,text: String): String? {
        if(view is android.widget.TextView && view.text.toString()==text)return text
        if(view is ViewGroup)for(i in 0 until view.childCount)findText(view.getChildAt(i),text)?.let {return it}
        return null
    }
}
