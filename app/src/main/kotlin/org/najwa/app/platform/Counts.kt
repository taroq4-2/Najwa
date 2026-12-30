package org.najwa.app.platform

import android.content.Context
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.app.appLanguage
import org.najwa.core.Digits
import org.najwa.core.Phrases
import java.text.NumberFormat
import java.util.Locale

/**
 * One way of writing counts across the worship pages, the day widget and the reminders, chosen in Appearance:
 * Arabic-Indic digits (١٢٣) or Western digits (123), by default following the app language.
 */
object Counts {
    private fun preferences(context: Context)=
        (context.applicationContext as? NajwaApplication)?.runtime?.preferences ?: PreferencesStore(context).read()

    fun language(context: Context): String=appLanguage(context)

    /** The last answer of [arabicDigits], for formatting where no context is at hand. */
    @Volatile var lastArabic=true
    fun arabicDigits(context: Context): Boolean {
        val language=language(context);Digits.language=language
        return Phrases.arabicDigits(preferences(context).digits,language).also {lastArabic=it}
    }

    fun format(context: Context,n: Long): String=format(arabicDigits(context),n)
    /** [text] (a date, a time, a count) with its digits in the chosen style, and what is counted agreeing with its number. */
    fun digits(context: Context,text: String): String {
        if(text.none {it.isDigit()})return text
        val language=language(context);Digits.language=language
        return Phrases.agree(Phrases.render(text,preferences(context).digits,language),language)
    }
    fun digits(arabic: Boolean,text: String): String=Phrases.agree(Phrases.render(text,if(arabic) Digits.ARABIC else Digits.LATIN,""),Digits.language)
    fun format(arabic: Boolean,n: Long): String=
        NumberFormat.getIntegerInstance(if(arabic) Locale.forLanguageTag("ar-EG") else Locale.US).format(n)

    /**
     * "Pages" with the right number agreement: in Arabic صفحة واحدة، صفحتان، ٣ صفحات، ١١ صفحة;
     * other languages use their own string.
     */
    fun pages(context: Context,n: Int): String {
        val strings=context.prayerLanguage()
        if(language(context)!="ar")return strings.getString(if(n==1)R.string.count_page_one else R.string.day_unit_pages,format(context,n.toLong()))
        return arabicNoun(n,format(context,n.toLong()),"صفحة واحدة","صفحتان","صفحات","صفحة")
    }

    /** A number of adhkar: ذكر واحد، ذكران، ٣ أذكار، ١٣ ذكرًا. */
    fun adhkar(context: Context,n: Int): String {
        val strings=context.prayerLanguage()
        if(language(context)!="ar")return strings.getString(if(n==1)R.string.count_adhkar_one else R.string.count_adhkar,format(context,n.toLong()))
        return arabicNoun(n,format(context,n.toLong()),"ذكر واحد","ذكران","أذكار","ذكرًا")
    }

    /** Hoped-for hasanat: حسنة واحدة، حسنتان، ٣ حسنات، ١١ حسنة. */
    fun hasanat(context: Context,n: Long): String {
        if(language(context)!="ar")return context.prayerLanguage().getString(R.string.q19_hasanat_n,format(context,n))
        return arabicNoun((n%100).toInt().let {if(n>=100 && it<3) it+100 else it},format(context,n),"حسنة واحدة","حسنتان","حسنات","حسنة")
    }
    /** Letters of the Quran: حرف واحد، حرفان، ٣ أحرف، ١١ حرفًا. */
    fun letters(context: Context,n: Long): String {
        if(language(context)!="ar")return context.prayerLanguage().getString(R.string.q19_letters_n,format(context,n))
        return arabicNoun((n%100).toInt().let {if(n>=100 && it<3) it+100 else it},format(context,n),"حرف واحد","حرفان","أحرف","حرفًا")
    }

    /** Arabic number agreement: 0 takes the plural, 1 and 2 are written in words, 3–10 take the plural, 11 and above the singular. */
    fun arabicNoun(n: Int,digits: String,one: String,two: String,plural: String,singular: String)=when {
        n==0 -> "$digits $plural"
        n==1 -> one
        n==2 -> two
        n%100 in 3..10 -> "$digits $plural"
        else -> "$digits $singular"
    }
}
