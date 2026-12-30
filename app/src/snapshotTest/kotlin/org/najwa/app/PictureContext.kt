package org.najwa.app

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalContext
import java.io.File

/** The picture renderer has no storage of its own; this gives every picture an empty phone.
 * Cards that ask the running app (the day and the rawatib) are left out of the pictures. */
class PictureContext(base: Context): ContextWrapper(base) {
    private val folder=File(System.getProperty("java.io.tmpdir"),"najwa-pictures-${System.nanoTime()}").apply {mkdirs();deleteOnExit()}
    private val kept=mutableMapOf<String,SharedPreferences>()
    override fun getFilesDir()=folder
    override fun getCacheDir()=folder
    override fun getApplicationContext(): Context=this
    override fun createDeviceProtectedStorageContext(): Context=this
    override fun getSharedPreferences(name: String,mode: Int)=kept.getOrPut(name) {Kept()}
}

private class Kept: SharedPreferences {
    private val values=mutableMapOf<String,Any?>()
    @Suppress("UNCHECKED_CAST") private fun <T> read(key: String?,default: T): T=(values[key] ?: default) as T
    override fun getAll(): MutableMap<String,*> =values.toMutableMap()
    override fun getString(key: String?,default: String?)=read(key,default)
    override fun getStringSet(key: String?,default: MutableSet<String>?)=read(key,default)
    override fun getInt(key: String?,default: Int)=read(key,default)
    override fun getLong(key: String?,default: Long)=read(key,default)
    override fun getFloat(key: String?,default: Float)=read(key,default)
    override fun getBoolean(key: String?,default: Boolean)=read(key,default)
    override fun contains(key: String?)=key in values
    override fun registerOnSharedPreferenceChangeListener(l: SharedPreferences.OnSharedPreferenceChangeListener?) {}
    override fun unregisterOnSharedPreferenceChangeListener(l: SharedPreferences.OnSharedPreferenceChangeListener?) {}
    override fun edit()=object: SharedPreferences.Editor {
        private fun put(key: String?,value: Any?)=apply {key?.let {if(value==null) values.remove(it) else values[it]=value}}
        override fun putString(key: String?,value: String?)=put(key,value)
        override fun putStringSet(key: String?,value: MutableSet<String>?)=put(key,value)
        override fun putInt(key: String?,value: Int)=put(key,value)
        override fun putLong(key: String?,value: Long)=put(key,value)
        override fun putFloat(key: String?,value: Float)=put(key,value)
        override fun putBoolean(key: String?,value: Boolean)=put(key,value)
        override fun remove(key: String?)=put(key,null)
        override fun clear()=apply {values.clear()}
        override fun commit()=true
        override fun apply() {}
    }
}

@Composable fun Picture(content: @Composable ()->Unit) {
    val base=LocalContext.current
    CompositionLocalProvider(LocalContext provides androidx.compose.runtime.remember(base) {PictureContext(base)},
        androidx.activity.compose.LocalActivityResultRegistryOwner provides Nobody,content=content)
}

/** Nothing is asked of the phone while a picture is taken. */
private object Nobody: androidx.activity.result.ActivityResultRegistryOwner {
    override val activityResultRegistry=object: androidx.activity.result.ActivityResultRegistry() {
        override fun <I,O> onLaunch(requestCode: Int,contract: androidx.activity.result.contract.ActivityResultContract<I,O>,input: I,options: androidx.core.app.ActivityOptionsCompat?) {}
    }
}
