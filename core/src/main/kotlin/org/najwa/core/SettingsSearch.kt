package org.najwa.core

/** What a person means when they ask the settings a question: "كيف أوقف صوت الأذان" looks for the sound and the adhan. */
object SettingsSearch {
    private val skip=listOf("كيف","حساب","اعرف","اريد","ابغى","وين","اين","في","من","على","الى","عن","ما","هل","اوقف","ايقاف","اطفي","اطفئ","تشغيل","شغل","تغيير","غير","اغير","تعديل","ضبط",
        "لا","لم","مو","مش","ليش","لماذا","ليه","يعمل","يشتغل","الجوال","جوالي","الهاتف","هاتفي","التلفون","phone","why","not","doesn","won","t","work","it",
        "how","do","i","to","the","a","my","turn","off","on","change","set","stop","is","where","of","for").map(::citySearchKey).toSet()
    private val between=Regex("[\\s\\p{Punct}؟،؛«»…]+")
    fun terms(query: String): List<String> {
        val all=query.split(between).filter {it.isNotEmpty()}.map(::citySearchKey)
        return all.filter {it !in skip}.ifEmpty {all}
            .map {w->listOf("وال","بال","ال").firstOrNull {w.startsWith(it) && w.length>=it.length+3}?.let {w.drop(it.length)} ?: w}.filter {it.length>=2}
    }
    /** The word itself, or a verb without its first letter: "يصمت" finds "صمت". */
    fun found(term: String,text: String)=text.contains(term) || term.length>=4 && term.first() in "يتنا" && text.contains(term.drop(1))
    fun matches(terms: List<String>,text: String)=terms.isNotEmpty() && terms.all {found(it,text)}
}
