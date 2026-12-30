package org.najwa.core

import java.text.Normalizer

/** Accept Arabic and Persian digits without changing stored numeric formats. */
fun normalizedNumber(value: String): String = value.trim().map { c ->
    when (c) {
        in '٠'..'٩' -> '0' + (c - '٠')
        in '۰'..'۹' -> '0' + (c - '۰')
        '٫', ',' -> '.'
        '−' -> '-'
        else -> c
    }
}.joinToString("")

// The scripts by their letters: Android 8 does not know them by name, and closed the app instead.
private val optionalMarks = Regex("([A-Za-z\\u00C0-\\u02AF\\u1E00-\\u1EFF\\u0600-\\u06FF\\u0750-\\u077F\\u08A0-\\u08FF\\uFB50-\\uFDFF\\uFE70-\\uFEFC])\\p{M}+")

fun citySearchKey(value: String): String = Normalizer.normalize(value.trim(), Normalizer.Form.NFD)
    .replace(optionalMarks, "$1").replace("ـ", "")
    .replace('ى', 'ي').replace('ة', 'ه').lowercase(java.util.Locale.ROOT)

fun searchCities(query: String): List<City> {
    val key = citySearchKey(query)
    return Cities.all.filter { citySearchKey(it.name).contains(key) || it.zone.lowercase(java.util.Locale.ROOT).contains(key) }
}
