package org.najwa.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.*
import org.najwa.core.*
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import kotlin.random.Random

/** What comes from outside may be broken, or made to break: it is refused or read for what is sound in it, and Najwa goes on. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[36],application=NajwaApplication::class,shadows=[WindowsAtomicFile::class])
class HostileFileTest {
    private val app get()=RuntimeEnvironment.getApplication() as NajwaApplication
    private val odd=listOf<Any>(JSONObject.NULL,-1,Long.MAX_VALUE,1e300,"","../../x","\u0000\u202E","٣",true,JSONArray(),JSONObject(),"x".repeat(5000))
    /** Every place in the file, one at a time, is given what does not belong there. */
    private fun spoil(o: Any?,r: Random) {
        when(o) {
            is JSONObject->{val k=o.keys().asSequence().toList();if(k.isEmpty())return;val at=k[r.nextInt(k.size)];val v=o.get(at)
                if(v is JSONObject && v.length()>0 && r.nextInt(6)>0 || v is JSONArray && v.length()>0 && r.nextInt(6)>0) spoil(v,r) else if(r.nextInt(5)==0) o.remove(at) else o.put(at,odd[r.nextInt(odd.size)])}
            is JSONArray->{if(o.length()==0)return;val i=r.nextInt(o.length());val v=o.get(i);if(v is JSONObject || v is JSONArray) spoil(v,r) else o.put(i,odd[r.nextInt(odd.size)])}
        }
    }
    private fun stillWorks(what: String) {
        val p=app.runtime.preferences
        try {
            assertTrue(what,PrayerCalculator().calculate(java.time.LocalDate.of(2026,12,28),p).events.size<=6)
            app.runtime.reconcile();DaySnapshot.get(app);LockWidget.update(app);PreferencesStore(app).read();app.runtime.exportSettings()
        } catch(e: Throwable) {throw AssertionError("$what · ${p.city}",e)}
    }
    @Test fun aSpoiltBackupNeverStopsNajwa() {
        val runtime=app.runtime
        runtime.update(runtime.preferences.copy(iqamaClock=mapOf(Prayer.FAJR to 330),quizReminder=true,wirdReminder=true,timerAdhan=true,lockDesigns=LockDesign.ready.take(2)))
        runtime.setPrayed(java.time.LocalDate.of(2026,12,27),Prayer.ISHA,true);TasbeehStore.tap(app)
        val whole=runtime.exportSettings();assertTrue(runtime.importSettings(whole))
        val r=Random(1448)
        repeat(400) {n->
            val j=JSONObject(whole);repeat(1+r.nextInt(4)) {spoil(j,r)}
            val text=j.toString();try {runtime.importSettings(text)} catch(e: Throwable) {throw AssertionError("file $n: ${text.take(400)}",e)}
            if(n%8==0)stillWorks("file $n")
        }
        for(text in listOf("","null","[]","{","{\"najwaBackup\":1}","[".repeat(200_000),"{\"najwaBackup\":1,\"data\":"+"{\"a\":".repeat(20_000)+"1"+"}".repeat(20_001),whole.take(whole.length/2),"\uFFFD".repeat(1000)))
            {runtime.importSettings(text);BackupPreview.of(text);stillWorks(text.take(30))}
        assertTrue("and a sound file is still taken",runtime.importSettings(whole))
    }
    @Test fun aSealedFileOpensOnlyWithItsWordAndOnlyWhole() {
        val sealed=BackupCrypto.encrypt("{\"najwaBackup\":1}","سر طويل".toCharArray());assertEquals("{\"najwaBackup\":1}",BackupCrypto.decrypt(sealed,"سر طويل".toCharArray()))
        assertNull(BackupCrypto.decrypt(sealed,"سر آخر".toCharArray()))
        for(k in listOf("data","iv","salt")) {val j=JSONObject(sealed);val v=j.getString(k);j.put(k,(if(v[0]=='A') 'B' else 'A')+v.drop(1));assertNull(k,BackupCrypto.decrypt(j.toString(),"سر طويل".toCharArray()))}
        // A file cannot ask the phone to work for an hour, nor weaken the key.
        for(n in listOf(1,9_999,2_000_001,Int.MAX_VALUE))assertNull(BackupCrypto.decrypt(JSONObject(sealed).put("rounds",n).toString(),"سر طويل".toCharArray()))
    }
    @Test fun whatIsSharedByOthersIsReadWithCare() {
        val r=Random(7);val abc="{}[]\":,0123456789abcXYZ|#=-_%/\\\u0000\u202Eعنے"
        repeat(3000) {val t=buildString {repeat(r.nextInt(1,160)) {append(abc[r.nextInt(abc.length)])}}
            for(s in listOf(t,"najwa://design#$t","najwa://khatma#$t","najwa://mosque#$t","najwa://$t")) {NajwaLink.parse(s);LockDesign.decode(s);FamilyKhatma.decode(s);MosqueCode.decode(s);TahfizStore.importText(s)}}
        TahfizStore.importText("[".repeat(100_000));assertNull(NajwaLink.parse("najwa://home/"+"a".repeat(50_000)))
    }
}
