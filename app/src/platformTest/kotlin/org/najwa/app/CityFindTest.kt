package org.najwa.app

import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.najwa.app.platform.CityCatalog
import org.najwa.app.platform.CityMatch
import org.najwa.app.platform.CityNames
import org.najwa.app.ui.NajwaFigures
import org.najwa.app.ui.SourceBooks
import org.najwa.core.citySearchKey
import org.robolectric.RobolectricTestRunner

/** Finding a city: by its Arabic name, in any country, the city before the villages that share its name. */
@RunWith(RobolectricTestRunner::class)
@org.robolectric.annotation.Config(sdk=[35],shadows=[WindowsAtomicFile::class])
class CityFindTest {
    private val app=org.robolectric.RuntimeEnvironment.getApplication()
    private val countries=CityCatalog.countries(app)
    private fun country(code: String)=countries.first {it.code==code}
    private fun inside(code: String,q: String)=runBlocking {CityCatalog.search(app,country(code),citySearchKey(q))}
    private fun beyond(q: String,from: String="SA")=runBlocking {CityCatalog.elsewhere(app,citySearchKey(q),from,countries)}

    @Test fun wellKnownPlacesAreFoundByTheirArabicNames() {
        for((code,q) in listOf("SA" to "الدوادمي","SA" to "الطائف","SA" to "رابغ","SA" to "تيماء","EG" to "كوم أمبو","AE" to "كلباء","KW" to "الصوابر","LY" to "تاجوراء","TN" to "المرسى","DZ" to "العلمة","MA" to "تمارة","SD" to "ود مدني","OM" to "صور","JO" to "الكرك","QA" to "لوسيل")) {
            val first=inside(code,q).first();assertEquals(code,citySearchKey(q),citySearchKey(first.name))
            assertTrue(q,first.latin!!.any {it in 'A'..'Z'})
        }
    }
    @Test fun theLatinNameStillFindsThem() {assertEquals("الطائف",inside("SA","Taif").first().name);assertEquals("تمارة",inside("MA","temara").first().name);assertEquals("المسايل",inside("KW","al masayel").first().name);assertEquals("SA",beyond("taif","TR").first().country.code)}
    @Test fun aNameComesBeforeARegionOfThatName() {
        assertEquals("مكة المكرمة",inside("SA","مكة").first().name);assertEquals("الرياض",inside("SA","الرياض").first().name)
    }
    @Test fun anyCountryIsSearchedWithoutChoosingIt() {
        for((q,code) in listOf("Istanbul" to "TR","اسطنبول" to "TR","أنقرة" to "TR","Paris" to "FR","London" to "GB","لندن" to "GB","القاهرة" to "EG","Karachi" to "PK","Jakarta" to "ID","العلمة" to "DZ")) {
            val found=beyond(q);assertEquals(q,code,found.first().country.code);assertTrue(found.size<=30)
            assertTrue(found.none {it.country.code=="SA"})
        }
        assertTrue(beyond("zzzzqqq").isEmpty())
    }
    @Test fun aFarCityIsNamedAsThePersonWroteIt() {
        val ankara=beyond("أنقرة").first().place
        assertEquals("أنقرة",CityNames.written(ankara.name,ankara.names,"أنقرة"));assertEquals("أنقرة",CityNames.written(ankara.name,ankara.names,"أنق"));assertEquals("Ankara",CityNames.written(ankara.name,ankara.names,"ank"))
    }
    @Test fun lettersAreComparedAsTheKeyWritesThem() {
        val line="1\tFès\tFès|فاس|فَاس\t34\t-5\tAfrica/Casablanca\tX"
        assertEquals(0,CityMatch.named(line,citySearchKey("Fès")));assertEquals(0,CityMatch.named(line,"فاس"));assertEquals(1,CityMatch.named(line,"فا"));assertEquals(-1,CityMatch.named(line,"اس"));assertEquals(-1,CityMatch.named(line,"34"));assertEquals(-1,CityMatch.named(line,""))
    }
    @Test fun everyArabicNameBelongsToAPlaceOfItsCountry() {
        val rows=app.assets.open("cities-ar.tsv").bufferedReader().readLines().map {it.split('\t')};assertEquals(rows.size,rows.map {it[0]+it[1]}.toSet().size)
        rows.groupBy {it[0]}.forEach {(code,l)->val ids=app.assets.open("cities/$code.tsv").bufferedReader().useLines {x->x.map {it.substringBefore('\t')}.toSet()};l.forEach {assertTrue(it.toString(),it[1] in ids && it[2].isNotBlank())}}
    }
    @Test fun theFiguresOfTheAboutPageAreTheFiles() {
        fun lines(dir: String)=app.assets.list(dir)!!.filter {it.length==6 && it.endsWith(".tsv")}.sumOf {f->app.assets.open("$dir/$f").bufferedReader().useLines {it.count()}}
        assertEquals(NajwaFigures.CITIES,lines("cities")+lines("cities-world"))
        val learn=org.json.JSONObject(app.assets.open("learn/learn.json").bufferedReader().readText()).getJSONArray("doors");var n=0
        for(i in 0 until learn.length()) {val b=learn.getJSONObject(i).getJSONArray("branches");for(j in 0 until b.length())n+=b.getJSONObject(j).getJSONArray("lessons").length()}
        assertEquals(NajwaFigures.LESSONS,n);assertEquals(NajwaFigures.QUESTIONS,org.json.JSONArray(app.assets.open("learn/quiz.json").bufferedReader().readText()).length());assertEquals(82,SourceBooks.all.size)
    }
}
