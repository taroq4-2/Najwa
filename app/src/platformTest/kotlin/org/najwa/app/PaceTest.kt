package org.najwa.app

import android.hardware.Sensor
import android.hardware.SensorManager
import androidx.activity.compose.setContent
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.core.*
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.SensorEventBuilder

/** What keeps the pages quick must not keep an old answer; and what stops the adhan stops it only when it is meant to. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class PaceTest {
    private val app get()=RuntimeEnvironment.getApplication() as NajwaApplication
    @Test fun theLanguageIsFollowedAtOnce() {
        val kept=app.getSharedPreferences("interface-language",0)
        for((tag,word) in listOf("ar" to "نجوى","en" to "Najwa","ar" to "نجوى")) {
            kept.edit().putString("language",tag).commit()
            assertEquals(tag,appLanguage(app));assertEquals(word,app.prayerLanguage().getString(R.string.system_brand))
        }
        assertSame("the same words are not made again",app.prayerLanguage(),app.prayerLanguage())
    }
    @Test fun aPhoneTurnedOverStopsTheSoundAndOneAlreadyOnItsFaceDoesNot() {
        val player=Robolectric.buildService(AdhanPlayer::class.java).create().get()
        val sensor=app.getSystemService(SensorManager::class.java).let {m->org.robolectric.shadows.ShadowSensor.newInstance(Sensor.TYPE_ACCELEROMETER).also {shadowOf(m).addSensor(it)}}
        fun lie(z: Float,times: Int=6)=repeat(times) {player.onSensorChanged(SensorEventBuilder.newBuilder().setSensor(sensor).setValues(floatArrayOf(0f,0f,z)).build())}
        fun stopped()=shadowOf(player).isStoppedBySelf
        lie(-9.8f);assertFalse("it was lying so when the adhan began",stopped())
        lie(9.8f);lie(-9.8f,3);assertFalse("a passing turn",stopped())
        lie(-9.8f,2);assertTrue(stopped())
    }
    @Test fun theIqamaWithASoundOfItsOwnIsPlayedByNajwaAndCanBeStopped() {
        val n=app.runtime.notifications;val p=Preferences(iqamaNotifications=true,enhancedAdhan=true)
        shadowOf(app).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS)
        val at=java.time.Instant.parse("2026-11-07T15:00:00Z");val task=ScheduledPrayer(PrayerEvent(Prayer.MAGHRIB,at),PrayerAction.IQAMA,at)
        fun played()=generateSequence {shadowOf(app).nextStartedService}.filter {it.component?.className==AdhanPlayer::class.java.name}.toList()
        played();n.show(task,p,true);assertTrue("a silent iqama is only a card",played().isEmpty())
        n.iqamaSounds.builtIn(1);n.show(task,p,true)
        val sound=played().single();assertTrue(sound.getBooleanExtra("flip",false))
        n.show(task,p.copy(enhancedAdhan=false),true);assertTrue(played().isEmpty())
    }
    /** With no purpose given, Android drops the short pulse wherever the phone's touch vibration is off. */
    @Test fun everyCountIsFeltWhateverThePhoneSaysOfTouches() {
        val felt=shadowOf(app.getSystemService(android.os.Vibrator::class.java))
        for(done in listOf(false,true)) {
            CountTouch.felt(app,done)
            assertTrue(felt.isVibrating)
            assertEquals(android.os.VibrationAttributes.USAGE_ALARM,(felt.vibrationAttributesFromLastVibration as android.os.VibrationAttributes).usage)
        }
    }
    /** While its sound plays the card belongs to the player: only the player can take an answered one away. */
    @Test fun anAnsweredCardGoesWithItsSound() {
        val n=app.runtime.notifications;val p=Preferences(iqamaNotifications=true,enhancedAdhan=true)
        shadowOf(app).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS)
        val at=java.time.Instant.parse("2026-11-07T15:00:00Z");n.iqamaSounds.builtIn(1)
        n.show(ScheduledPrayer(PrayerEvent(Prayer.MAGHRIB,at),PrayerAction.IQAMA,at),p,true)
        val ask=generateSequence {shadowOf(app).nextStartedService}.first {it.component?.className==AdhanPlayer::class.java.name};val card=ask.getIntExtra("id",-1)
        val player=Robolectric.buildService(AdhanPlayer::class.java,ask.putExtra("silent",true)).create().startCommand(0,1)
        fun asked()=generateSequence {shadowOf(app).nextStartedService}.lastOrNull {it.component?.className==AdhanPlayer::class.java.name}
        AdhanPlayer.stop(app,done=listOf(card+1));assertEquals("another's answer leaves this one",false,asked()?.getBooleanExtra("done",true))
        AdhanPlayer.stop(app,done=listOf(card));assertEquals(true,asked()?.getBooleanExtra("done",false))
        player.destroy();AdhanPlayer.stop(app,done=listOf(card));assertNull("nothing plays any more",asked())
    }
    /** A field's label moves between two sizes of the type scale: written in two units, they closed the app. */
    @Test fun aFieldWithALabelOpensInThePagesType() {
        val activity=Robolectric.buildActivity(androidx.activity.ComponentActivity::class.java).setup().get();val label=androidx.compose.runtime.mutableStateOf("")
        activity.setContent {org.najwa.app.ui.NajwaTheme(false) {
            androidx.compose.material3.OutlinedTextField(label.value,{label.value=it},label={androidx.compose.material3.Text("الاسم")})}}
        shadowOf(android.os.Looper.getMainLooper()).idle()
        label.value="نجوى";shadowOf(android.os.Looper.getMainLooper()).idle()
        assertFalse(activity.isFinishing)
    }
}
