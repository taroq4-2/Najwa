package org.najwa.core

/** How the app writes its numbers: the digits of one line are all of one kind, and a counted word agrees with its number. */
object Phrases {
    /** Arabic-Indic digits: as chosen, or by the app's language when automatic. */
    fun arabicDigits(digits: Digits, language: String) = digits == Digits.ARABIC || digits == Digits.AUTO && language == "ar"

    fun render(text: String, digits: Digits, language: String): String = when {
        arabicDigits(digits,language) -> keepingLatinNames(western(text))
        digits == Digits.LATIN || language == "ar" -> western(text)
        // Counts and times come as 0–9 in Bengali and Urdu: the digits in their own sentences join them, and a quoted Arabic number stays.
        language == "bn" -> western(text,'০'..'৯')
        language == "ur" -> western(text,'۰'..'۹')
        else -> text
    }
    /** Any script's digits as 0–9. */
    private fun western(text: String, only: CharRange = '\u0080'..'\uFFFF') = if(text.none {it in only && it.isDigit()}) text else buildString(text.length) {
        text.forEach {append(if(it in only && it.isDigit()) '0'+Character.digit(it,10) else it)}
    }
    private fun arabic(text: String) = buildString(text.length) {text.forEach {append(if(it in '0'..'9') '٠'+(it-'0') else it)}}
    private val latinName = Regex("\\b(?:iOS|iPadOS|macOS|watchOS|iPhone|iPad|Android|AES|SHA|Apache|MIT|SIL|OFL|GPL|BY|MP|M|v)[ -]?[0-9][0-9.\\-]*")
    /** "Android 16" and "AES-256" stay as they are. */
    private fun keepingLatinNames(text: String): String {
        if(text.none {it in 'A'..'z'}) return arabic(text)
        val out = StringBuilder(); var last = 0
        latinName.findAll(text).forEach {out.append(arabic(text.substring(last,it.range.first))).append(it.value); last = it.range.last+1}
        return out.append(arabic(text.substring(last))).toString()
    }

    private val counted = Regex("([0-9٠-٩]+(?:[,٬][0-9٠-٩]{3})*) (دقيقة|دقائق|صفحات|صفحة|أيام|يومًا|يوم|مرات|مرة|ثوانٍ|ثوان|ثانية|نتائج|نتيجة|ذكرًا|أذكار|درسًا|دروس|آية|آيات|حسنة|حسنات|pages|results|lessons|days|minutes|times|seconds)(?![\\p{L}\\p{M}])")
    private val alone = mapOf("دقيقة" to ("دقيقة واحدة" to "دقيقتين"),"دقائق" to ("دقيقة واحدة" to "دقيقتين"),"ثانية" to ("ثانية واحدة" to "ثانيتين"),"ثوانٍ" to ("ثانية واحدة" to "ثانيتين"),
        "درسًا" to ("درس واحد" to "درسان"),"دروس" to ("درس واحد" to "درسان"),"مرة" to ("مرة واحدة" to "مرتين"),"مرات" to ("مرة واحدة" to "مرتين"),
        "صفحة" to ("صفحة واحدة" to "صفحتان"),"صفحات" to ("صفحة واحدة" to "صفحتان"),"نتيجة" to ("نتيجة واحدة" to "نتيجتان"),"نتائج" to ("نتيجة واحدة" to "نتيجتان"),
        "يومًا" to ("يوم واحد" to "يومان"),"يوم" to ("يوم واحد" to "يومان"),"أيام" to ("يوم واحد" to "يومان"),"ذكرًا" to ("ذكر واحد" to "ذكران"),"أذكار" to ("ذكر واحد" to "ذكران"),
        "آية" to ("آية واحدة" to "آيتان"),"آيات" to ("آية واحدة" to "آيتان"),"حسنة" to ("حسنة واحدة" to "حسنتان"),"حسنات" to ("حسنة واحدة" to "حسنتان"))
    /** After these the two of a thing end in ين: «بعد يومين», and «يومان» elsewhere. */
    private val governs = setOf("بعد","قبل","منذ","خلال","كل","في","من","على","إلى","أقل","كلَّ","قرأت","راجعت","حفظت","سجّلت")
    /** 5 دقائق and 20 دقيقة; one minute is «دقيقة واحدة» and two «دقيقتين», never «1 دقيقة». Urdu writes صفحات too, by its own rules. */
    fun agree(text: String, language: String? = null): String = if(language == "ur") text else counted.replace(text) {m->
        val n = western(m.groupValues[1]).filter {it in '0'..'9'}.toIntOrNull() ?: return@replace m.value
        val word = m.groupValues[2]; val few = n%100 in 3..10
        if(n in 1..2) alone[word]?.let {
            if(n==1) return@replace it.first
            val before = text.substring(0,m.range.first).trimEnd().substringAfterLast(' ')
            return@replace if(it.second.endsWith("ان") && before in governs) it.second.dropLast(2)+"ين" else it.second
        }
        m.groupValues[1]+" "+when(word) {
            "دقيقة","دقائق" -> if(few) "دقائق" else "دقيقة"
            "صفحات","صفحة" -> if(few) "صفحات" else "صفحة"
            "أيام","يومًا","يوم" -> if(few) "أيام" else if(n%100<3) "يوم" else "يومًا"
            "مرة","مرات" -> if(few) "مرات" else "مرة"
            "ثانية","ثوانٍ","ثوان" -> if(few) "ثوانٍ" else "ثانية"
            "نتيجة","نتائج" -> if(few) "نتائج" else "نتيجة"
            "ذكرًا","أذكار" -> if(few) "أذكار" else if(n%100<3) "ذكر" else "ذكرًا"
            "آية","آيات" -> if(few) "آيات" else "آية"
            "حسنة","حسنات" -> if(few) "حسنات" else "حسنة"
            "درسًا","دروس" -> if(few) "دروس" else if(n%100<3) "درس" else "درسًا"
            else -> if(n==1) word.dropLast(1) else word
        }
    }
}
