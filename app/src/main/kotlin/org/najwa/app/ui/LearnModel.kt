package org.najwa.app.ui

import android.content.Context
import android.util.Log
import androidx.compose.runtime.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.LocalDate
import java.util.concurrent.atomic.AtomicReference

/** Writes only the latest of what is to be kept, away from the page. */
internal class Later<T: Any>(private val write: (Context,T)->Unit) {
    private val next=AtomicReference<T?>()
    fun save(context: Context,value: T) {
        val app=context.applicationContext
        if(next.getAndSet(value)==null)learnExecutor.execute {next.getAndSet(null)?.let {v->runCatching {write(app,v)}.onFailure {Log.w("Najwa","learn",it)}}}
    }
}

/** «بصيرة»: the lessons, what has been read of them, and where the person is among them. One for its pages and for home. */
object LearnModel {
    var state by mutableStateOf(LearnState());private set
    var library by mutableStateOf<LearnLibrary?>(null);private set
    /** What was read before is known. */
    var known by mutableStateOf(false);private set
    private val later=Later(LearnStore::save)

    suspend fun know(context: Context) {
        if(known)return
        val s=withContext(Dispatchers.IO) {LearnStore.load(context)}
        if(!known) {state=s;known=true}
    }
    /** The lessons are read once, away from the page. */
    suspend fun load(context: Context) {
        know(context)
        if(library!=null)return
        val l=withContext(Dispatchers.IO) {runCatching {LearnStore.library(context)}.onFailure {Log.e("Najwa","lessons",it)}.getOrNull()}
        if(library==null)library=l
    }
    fun change(context: Context,f: (LearnState)->LearnState) {
        if(!known)return
        val n=f(state)
        if(n!=state) {state=n;later.save(context,n)}
    }
    fun finish(context: Context,id: String,day: LocalDate)=change(context) {it.finish(id,day)}
    /** After a backup wrote the file itself. */
    suspend fun reread(context: Context) {val s=withContext(Dispatchers.IO) {LearnStore.load(context)};state=s;known=true}
}
