package org.najwa.app.platform

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.najwa.app.NajwaRuntime
import java.security.KeyStore
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * A copy each day in a folder the person chose, always encrypted under their password. The password itself is never
 * kept: only the key made from it, and that locked by this phone's Keystore, so it goes into no backup and to no
 * other phone. Najwa sends the copies nowhere.
 */
object AutoBackup {
    private const val ALIAS="najwa-auto-backup"
    private const val PREFIX="najwa-auto-"
    private const val KEPT=7
    private const val MIME="application/json"
    private const val ACCESS=Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private fun prefs(context: Context)=context.getSharedPreferences("auto-backup",Context.MODE_PRIVATE)
    /** Two phones sharing a folder each keep, and clear, their own copies. */
    private fun mark(context: Context)=prefs(context).getString("mark",null) ?: java.util.UUID.randomUUID().toString().take(6).also {prefs(context).edit().putString("mark",it).apply()}
    fun on(context: Context)=prefs(context).contains("folder")
    fun last(context: Context): Instant?=prefs(context).getLong("last",0).takeIf {it>0}?.let(Instant::ofEpochMilli)

    private fun keystoreKey(): SecretKey {
        val store=KeyStore.getInstance("AndroidKeyStore").apply {load(null)}
        (store.getKey(ALIAS,null) as? SecretKey)?.let {return it}
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    private fun text(b: ByteArray)=Base64.encodeToString(b,Base64.NO_WRAP)
    private fun bytes(s: String)=Base64.decode(s,Base64.NO_WRAP)

    /** Keeps the folder and the key made from [password]; false when the phone refuses either. */
    fun start(context: Context,folder: Uri,password: CharArray): Boolean = runCatching {
        val salt=BackupCrypto.salt()
        val cipher=Cipher.getInstance("AES/GCM/NoPadding").apply {init(Cipher.ENCRYPT_MODE,keystoreKey())}
        val locked=cipher.doFinal(BackupCrypto.derive(password,salt))
        context.contentResolver.takePersistableUriPermission(folder,ACCESS)
        prefs(context).edit().putString("folder",folder.toString()).putInt("rounds",BackupCrypto.ROUNDS).putString("salt",text(salt)).putString("iv",text(cipher.iv))
            .putString("key",text(locked)).remove("last").commit()
    }.getOrDefault(false)

    fun stop(context: Context) {
        prefs(context).getString("folder",null)?.let {runCatching {context.contentResolver.releasePersistableUriPermission(Uri.parse(it),ACCESS)}}
        prefs(context).edit().clear().apply()
        runCatching {KeyStore.getInstance("AndroidKeyStore").apply {load(null)}.deleteEntry(ALIAS)}
    }

    /** Once a day, when Najwa is opened. A failure is tried again the next time, and the page shows how old the last copy is. */
    fun runIfDue(runtime: NajwaRuntime,context: Context) {
        if(!on(context) || last(context)?.atZone(ZoneId.systemDefault())?.toLocalDate()==LocalDate.now())return
        run(runtime,context)
    }

    fun run(runtime: NajwaRuntime,context: Context): Boolean = runCatching {
        val p=prefs(context)
        // The last good copies stay as they are while a record here cannot be read.
        check(WorshipBackup.health(context)!=WorshipBackup.Health.UNREADABLE)
        fun kept(name: String)=bytes(p.getString(name,null)!!)
        val unlock=Cipher.getInstance("AES/GCM/NoPadding").apply {init(Cipher.DECRYPT_MODE,keystoreKey(),GCMParameterSpec(128,kept("iv")))}
        val data=BackupCrypto.encrypt(runtime.exportSettings(),kept("salt"),unlock.doFinal(kept("key")),p.getInt("rounds",BackupCrypto.FIRST_ROUNDS))
        write(context,Uri.parse(p.getString("folder",null)!!),"$PREFIX${LocalDate.now()}-${mark(context)}.json",data,WorshipBackup.damagedOn(context))
        p.edit().putLong("last",System.currentTimeMillis()).apply()
    }.isSuccess

    /**
     * Najwa's own copies from this phone that are more than a week's worth once [today] is saved, oldest last. After a record
     * was [damaged], the seven that came before it may be the only ones that hold it whole: they stay beside the new seven.
     */
    internal fun surplus(names: List<String>,today: String,damaged: LocalDate?=null): List<String> {
        val own=today.substringAfterLast('-')
        fun before(name: String)=damaged!=null && name.removePrefix(PREFIX).take(10)<=damaged.toString()
        val (old,new)=(names.filter {it.startsWith(PREFIX) && it.endsWith("-$own")}+today).distinct().sortedDescending().partition(::before)
        return (new.drop(KEPT)+old.drop(KEPT)).filter {it!=today}
    }

    private fun write(context: Context,tree: Uri,name: String,data: String,damaged: LocalDate?) {
        val resolver=context.contentResolver
        val root=DocumentsContract.getTreeDocumentId(tree)
        val there=buildMap {
            resolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree,root),
                arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID,DocumentsContract.Document.COLUMN_DISPLAY_NAME),null,null,null)?.use {c->
                while(c.moveToNext())c.getString(1)?.let {put(it,DocumentsContract.buildDocumentUriUsingTree(tree,c.getString(0)))}
            }
        }
        // The day's second copy takes the place of its first.
        val file=there[name] ?: DocumentsContract.createDocument(resolver,DocumentsContract.buildDocumentUriUsingTree(tree,root),MIME,name) ?: error("folder")
        resolver.openOutputStream(file,"wt")!!.use {it.write(data.toByteArray(Charsets.UTF_8))}
        // Only Najwa's own files go, and only once the new one is in place.
        surplus(there.keys.toList(),name,damaged).forEach {old->runCatching {DocumentsContract.deleteDocument(resolver,there.getValue(old))}}
    }
}
