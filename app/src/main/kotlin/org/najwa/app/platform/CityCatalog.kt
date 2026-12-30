package org.najwa.app.platform

import android.content.Context
import org.najwa.core.City
import org.najwa.core.citySearchKey
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

internal data class CatalogCountry(val code: String, val arabicName: String? = null)

internal object CityCatalog {
    private val arabCountries = listOf(
        CatalogCountry("SA", "السعودية"), CatalogCountry("AE", "الإمارات"), CatalogCountry("BH", "البحرين"),
        CatalogCountry("KW", "الكويت"), CatalogCountry("OM", "عُمان"), CatalogCountry("QA", "قطر"),
        CatalogCountry("JO", "الأردن"), CatalogCountry("PS", "فلسطين"), CatalogCountry("LB", "لبنان"),
        CatalogCountry("SY", "سوريا"), CatalogCountry("IQ", "العراق"), CatalogCountry("YE", "اليمن"),
        CatalogCountry("EG", "مصر"), CatalogCountry("SD", "السودان"), CatalogCountry("LY", "ليبيا"),
        CatalogCountry("TN", "تونس"), CatalogCountry("DZ", "الجزائر"), CatalogCountry("MA", "المغرب"),
        CatalogCountry("MR", "موريتانيا"), CatalogCountry("SO", "الصومال"), CatalogCountry("DJ", "جيبوتي"),
        CatalogCountry("KM", "جزر القمر")
    )

    fun countries(context: Context): List<CatalogCountry> = arabCountries +
        context.assets.list("cities-world").orEmpty().mapNotNull { file ->
            file.removeSuffix(".tsv").takeIf { it.length == 2 }?.let { CatalogCountry(it) }
        }

    data class Place(val id: String, val name: String, val terms: String, val lat: Double, val lon: Double, val zone: String, val region: String, /** For who does not read the Arabic one. */ val latin: String? = null, /** Every name it is known by, as written. */ val names: String = "") {
        fun city(country: CatalogCountry,called: String = name) = City(called, lat, lon, catalogZone(country.code,zone),country.code,id)
    }

    /** The last opened country stays parsed, so each keystroke filters memory instead of re-reading the file. */
    @Volatile private var cached: Pair<String,List<Place>>? = null

    suspend fun search(context: Context, country: CatalogCountry, asked: String): List<Place> {
        val term = CityMatch.plain(asked)
        val job = currentCoroutineContext()
        val places = cached?.takeIf { it.first == country.code }?.second
            ?: return read(context,country,"",Int.MAX_VALUE) { job.ensureActive() }
                .also { cached = country.code to it }
                .let { all -> best(all,term) {} }
        return best(places,term) { job.ensureActive() }
    }

    /** What is called so comes before what only lies in a region called so; the larger place first within each. */
    private fun best(places: List<Place>,term: String,checkActive: ()->Unit): List<Place> {
        if(term.isEmpty())return places.take(100)
        return places.mapNotNull { checkActive(); val r=rank(it.terms,term); if(r<0) null else it to r }.sortedBy { it.second }.take(100).map { it.first }
    }
    private fun rank(terms: String,term: String): Int {
        val at=terms.indexOf(term)
        if(at<0)return -1
        val region=terms.lastIndexOf('|')
        if(at==0)return if(terms.getOrNull(term.length)=='|')0 else 1
        val begins=terms.indexOf("|$term")
        return if(begins in 0 until region)2 else if(at<region)3 else 4
    }

    data class Found(val country: CatalogCountry,val place: Place)
    /** Places called [term] in the other countries, for who does not wish to choose a country first. */
    suspend fun elsewhere(context: Context,asked: String,except: String,countries: List<CatalogCountry>): List<Found> {
        val term=CityMatch.plain(asked)
        val job=currentCoroutineContext()
        val found=ArrayList<Triple<Int,CatalogCountry,String>>()
        for(country in countries) {
            if(country.code==except)continue
            job.ensureActive()
            val here=ArrayList<Pair<Int,String>>();var line0=0
            val arabic=if(country.arabicName!=null)CityNames.arabicOf(context,country.code) else emptyMap()
            context.assets.open("${if(country.arabicName!=null)"cities" else "cities-world"}/${country.code}.tsv").bufferedReader().useLines { lines ->
                for(line in lines) {
                    if(line0++ and 1023==0)job.ensureActive()
                    val r=maxOf(CityMatch.named(line,term),if(arabic.isEmpty()) -1 else arabic[line.substringBefore('\t')]?.let {CityMatch.key(it)}?.let {if(it==term)0 else if(it.startsWith(term))1 else -1} ?: -1)
                    // The size of a place is its line in the file: a village of the same name does not come before a capital.
                    if(r>=0)here+=(r*4000+line0) to line
                }
            }
            // Villages that share one name are told apart by nothing on the page: the largest of them stands for them.
            here.sortedBy {it.first}.distinctBy {it.second.split('\t',limit=3)[1]}.take(3).mapTo(found) {Triple(it.first,country,it.second)}
        }
        return found.sortedBy {it.first}.take(30).mapNotNull {(_,country,line)->parse(context,country,line)?.let {Found(country,it)}}
    }
    private fun parse(context: Context,country: CatalogCountry,line: String): Place? {
        val f=line.split('\t',limit=7)
        if(f.size!=7)return null
        val known=if(country.arabicName!=null)CityNames.arabicOf(context,country.code)[f[0]] else null
        return Place(f[0],known ?: f[1],CityMatch.key("${f[1]}|${f[2]}|${f[6]}"),f[3].toDouble(),f[4].toDouble(),f[5],f[6],CityNames.latin(f[2]) ?: f[1].takeIf {known!=null},f[2])
    }

    fun load(context: Context,country: CatalogCountry): List<Place> =
        cached?.takeIf { it.first == country.code }?.second
            ?: read(context,country,"",Int.MAX_VALUE) {}.also { cached = country.code to it }

    private fun read(context: Context,country: CatalogCountry,term: String,limit: Int,checkActive: ()->Unit): List<Place> {
        val directory=if(country.arabicName!=null)"cities" else "cities-world"
        val arabic=if(country.arabicName!=null)CityNames.arabicOf(context,country.code) else emptyMap()
        return context.assets.open("$directory/${country.code}.tsv").bufferedReader().useLines { lines ->
            lines.mapNotNull { line ->
                checkActive()
                val fields = line.split('\t', limit = 7)
                if(fields.size != 7)return@mapNotNull null
                val (id, name, terms, lat, lon) = fields
                val region = fields[6]
                val known=arabic[id];val shown=known ?: name
                val searchable=CityMatch.key(if(known==null)"$name|$terms|$region" else "$known|$name|$terms|$region")
                if(term.isNotEmpty() && term !in searchable)return@mapNotNull null
                Place(id, shown, searchable, lat.toDouble(), lon.toDouble(), fields[5], region, CityNames.latin(terms) ?: name.takeIf { known!=null }, terms)
            }.take(limit).toList()
        }
    }

    /** The Latin name of one place of the lists; the largest places are written first, so the search is short. */
    fun latinName(context: Context,code: String,id: String): String? =
        context.assets.open(if(forArab(code)) "cities/$code.tsv" else "cities-world/$code.tsv").bufferedReader().useLines {lines->
            lines.firstOrNull {it.startsWith(id+"\t")}?.split('\t',limit=4)?.let {f->f.getOrNull(1)?.let(CityNames::latin) ?: f.getOrNull(2)?.let(CityNames::latin)}
        }
    private fun forArab(code: String)=arabCountries.any {it.code==code}

    /** Nearest catalogue place to a point across every country (used when the phone's time zone
     * does not identify the country). Reads only coordinates, so a full scan stays fast. */
    fun nearestAnywhere(context: Context, lat: Double, lon: Double, countries: List<CatalogCountry>): Pair<CatalogCountry,Place>? {
        var best: Triple<CatalogCountry,String,Double>? = null
        val cos = Math.cos(Math.toRadians(lat))
        for (country in countries) {
            val directory = if (country.arabicName != null) "cities" else "cities-world"
            runCatching {
                context.assets.open("$directory/${country.code}.tsv").bufferedReader().useLines { lines ->
                    for (line in lines) {
                        val a = line.indexOf('\t', line.indexOf('\t', line.indexOf('\t') + 1) + 1)
                        val b = line.indexOf('\t', a + 1); val c = line.indexOf('\t', b + 1)
                        if (a < 0 || b < 0 || c < 0) continue
                        val pLat = line.substring(a + 1, b).toDoubleOrNull() ?: continue
                        val pLon = line.substring(b + 1, c).toDoubleOrNull() ?: continue
                        val dx = (pLon - lon) * cos; val dy = pLat - lat
                        val d = dx * dx + dy * dy
                        if (best == null || d < best!!.third) best = Triple(country, line, d)
                    }
                }
            }
        }
        val (country, line) = best?.let { it.first to it.second } ?: return null
        return parse(context,country,line)?.let { country to it }
    }

    /** The main city of the phone's time zone, before any location is known: Cairo for Africa/Cairo. */
    fun guess(context: Context,zone: String): City? {
        val country=countryForZone(context,zone,countries(context)) ?: return null
        // The files list the largest places first.
        val places=load(context,country)
        return (places.firstOrNull {it.zone==zone || catalogZone(country.code,it.zone)==zone} ?: places.firstOrNull())?.city(country)
    }

    /** The catalogue country whose civil time zone is [zone], or null. */
    fun countryForZone(context: Context, zone: String, countries: List<CatalogCountry>): CatalogCountry? {
        val code=forZone(zone) ?: context.assets.open("cities-world/zones.tsv").bufferedReader().useLines { lines ->
            lines.firstOrNull { it.startsWith(zone+"\t") }?.substringAfter('\t')
        }
        return countries.firstOrNull {it.code==code}
    }

    fun forCity(context: Context, city: City, countries: List<CatalogCountry>): CatalogCountry {
        countries.firstOrNull {it.code==city.countryCode}?.let {return it}
        val code=forZone(city.zone) ?: context.assets.open("cities-world/zones.tsv").bufferedReader().useLines { lines ->
            lines.firstOrNull { it.startsWith(city.zone+"\t") }?.substringAfter('\t')
        }
        return countries.firstOrNull {it.code==code} ?: arabCountries.first()
    }

    // IANA zone.tab lists one national civil zone for each of these countries.
    private fun catalogZone(countryCode: String, sourceZone: String) = when(countryCode) {
        "DZ" -> "Africa/Algiers"
        "SD" -> "Africa/Khartoum"
        "AE" -> "Asia/Dubai"
        else -> sourceZone
    }

    fun forZone(zone: String): String? = when (zone) {
        "Asia/Riyadh" -> "SA"
        "Asia/Dubai" -> "AE"; "Asia/Bahrain" -> "BH"; "Asia/Kuwait" -> "KW"; "Asia/Muscat" -> "OM"
        "Asia/Qatar" -> "QA"; "Asia/Amman" -> "JO"; "Asia/Gaza", "Asia/Hebron" -> "PS"; "Asia/Beirut" -> "LB"
        "Asia/Damascus" -> "SY"; "Asia/Baghdad" -> "IQ"; "Asia/Aden" -> "YE"; "Africa/Cairo" -> "EG"
        "Africa/Khartoum" -> "SD"; "Africa/Tripoli" -> "LY"; "Africa/Tunis" -> "TN"; "Africa/Algiers" -> "DZ"
        "Africa/Casablanca" -> "MA"; "Africa/Nouakchott" -> "MR"; "Africa/Mogadishu" -> "SO"
        "Africa/Djibouti" -> "DJ"; "Indian/Comoro" -> "KM"; else -> null
    }
}

/** Compares names as they stand in the files, letter by letter, without making a key of each: there are hundreds of thousands. */
internal object CityMatch {
    private const val MARKS="'’‘`ʼʿʾ"
    /** Taif is Ta’if in the lists, and Al Masayel is Al-Masayel: such marks are nobody's reason not to find a city. */
    fun plain(key: String)=if(key.none {it in MARKS || it=='-'}) key else buildString(key.length) {for(ch in key)if(ch=='-')append(' ') else if(ch !in MARKS)append(ch)}
    fun key(names: String)=plain(citySearchKey(names))
    private fun fold(ch: Char): Char = when(ch) {
        'أ','إ','آ','ٱ' -> 'ا'; '-' -> ' '; 'ؤ' -> 'و'; 'ئ','ى' -> 'ي'; 'ة' -> 'ه'
        'é','è','ê','ë' -> 'e'; 'á','à','â','ä','ã','å' -> 'a'; 'í','ì','î','ï','İ' -> 'i'; 'ó','ò','ô','ö','õ' -> 'o'; 'ú','ù','û','ü' -> 'u'; 'ç' -> 'c'; 'ş' -> 's'; 'ğ' -> 'g'; 'ñ' -> 'n'
        else -> ch.lowercaseChar()
    }
    private fun silent(ch: Char)=ch=='ـ' || ch in MARKS || ch in '\u064B'..'\u0652'
    /** 0: one of its names is [term] itself; 1: one begins with it; -1: none. */
    fun named(line: String,term: String): Int {
        if(term.isEmpty())return -1
        val from=line.indexOf('\t')+1;val end=line.indexOf('\t',line.indexOf('\t',from)+1).let {if(it<0) line.length else it}
        var best=-1;var at=from
        while(at<end) {
            var i=at;var k=0
            while(i<end && k<term.length) {
                val ch=line[i]
                if(silent(ch)) {i++;continue}
                if(fold(ch)!=term[k])break
                i++;k++
            }
            if(k==term.length) {
                while(i<end && silent(line[i]))i++
                if(i==end || line[i]=='|' || line[i]=='\t')return 0
                best=1
            }
            while(at<end && line[at]!='|' && line[at]!='\t')at++
            at++
        }
        return best
    }
}
