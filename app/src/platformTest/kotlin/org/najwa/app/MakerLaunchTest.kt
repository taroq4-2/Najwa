package org.najwa.app

import android.content.Context
import android.provider.Settings
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.util.ReflectionHelpers

/** Phones that do not start a closed app by its own alarm, as an Honor phone was seen to do. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class MakerLaunchTest {
    private lateinit var app: NajwaApplication
    private val honor=MakerLaunch.Maker.HONOR
    @Before fun prepare() {app=RuntimeEnvironment.getApplication() as NajwaApplication;app.getSharedPreferences("maker_launch",Context.MODE_PRIVATE).edit().clear().commit()}
    @Test fun theMakerIsKnownByItsName() {
        assertEquals(honor,MakerLaunch.maker("HONOR HONOR"));assertEquals(MakerLaunch.Maker.HUAWEI,MakerLaunch.maker("HUAWEI HUAWEI"));assertEquals(MakerLaunch.Maker.XIAOMI,MakerLaunch.maker("Xiaomi POCO"))
        assertEquals(MakerLaunch.Maker.OPPO,MakerLaunch.maker("OnePlus OnePlus"));assertNull(MakerLaunch.maker("Google google"));assertNull(MakerLaunch.maker("samsung samsung"))
        assertEquals("com.hihonor.systemmanager",honor.pages.first().`package`)
        assertFalse(MakerLaunch.needed(app,null))
    }
    @Test fun onlyWhatHappensIsBelieved() {
        val now=10_000_000_000L;val on=now-86_400_000L
        assertTrue(MakerLaunch.needed(app,honor))
        MakerLaunch.given(app);assertFalse(MakerLaunch.needed(app,honor))
        // Nothing was due, or it is only a moment late, or the phone was off then.
        MakerLaunch.review(app,listOf(now+60_000,now-60_000,on-5),now,on,honor);assertFalse(MakerLaunch.needed(app,honor));assertFalse(MakerLaunch.lost(app))
        MakerLaunch.review(app,listOf(now-600_000),now,on,null);assertFalse(MakerLaunch.lost(app))
        MakerLaunch.review(app,listOf(now-600_000),now,on,honor);assertTrue(MakerLaunch.needed(app,honor));assertTrue(MakerLaunch.lost(app))
        MakerLaunch.given(app);assertFalse(MakerLaunch.lost(app))
    }
    @Test fun anHonorPhoneIsLedToTheListThatStaysOpen() {
        fun first()=AccessPages.intents(app,PhoneAccess.RINGER).first().action
        assertEquals(AccessPages.RINGER_DETAIL,first())
        val made=android.os.Build.MANUFACTURER
        try {
            ReflectionHelpers.setStaticField(android.os.Build::class.java,"MANUFACTURER","HONOR")
            assertEquals(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS,first())
            app.runtime.update(app.runtime.preferences.copy(autoSilent=true))
            val issues=healthIssues(app,app.runtime)
            assertTrue(HealthIssue.LAUNCH in issues);assertFalse("the battery list changes nothing there",HealthIssue.BATTERY in issues)
            MakerLaunch.arrived(app,running=60_000);assertTrue(MakerLaunch.needed(app))
            MakerLaunch.arrived(app,running=900);assertFalse(HealthIssue.LAUNCH in healthIssues(app,app.runtime))
        } finally {ReflectionHelpers.setStaticField(android.os.Build::class.java,"MANUFACTURER",made)}
    }
}
