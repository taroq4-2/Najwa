package org.najwa.app.platform

import android.content.Context
import org.najwa.core.Tafsir

/** Tafsir al-Jalalayn, bundled with the app, read once and kept in memory. */
object TafsirStore {
    @Volatile private var cache: Map<Int,String>?=null
    @Synchronized fun load(context: Context): Map<Int,String> {
        cache?.let {return it}
        val m=context.assets.open("quran/tafsir-jalalayn.txt").bufferedReader(Charsets.UTF_8).useLines {Tafsir.parseFile(it)}
        cache=m; return m
    }
    fun of(context: Context,sura: Int,aya: Int): String?=load(context)[Tafsir.key(sura,aya)]
}
