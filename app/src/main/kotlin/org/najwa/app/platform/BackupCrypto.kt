package org.najwa.app.platform

import android.util.Base64
import org.json.JSONObject
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Optional password protection for the backup file: AES-256-GCM with a key from PBKDF2-HMAC-SHA256 (a random salt
 * and 600,000 rounds, as on the iPhone; a file says how many it was made with). Done entirely on the phone with the platform's own crypto; nothing is stored or sent.
 */
object BackupCrypto {
    const val ROUNDS=600_000
    /** What files and daily copies were made with before 1.13. */
    const val FIRST_ROUNDS=210_000
    fun isEncrypted(text: String)=runCatching {JSONObject(text).optInt("najwaEncrypted",0)==1}.getOrDefault(false)

    private fun key(password: CharArray,salt: ByteArray,rounds: Int): SecretKeySpec {
        val spec=PBEKeySpec(password,salt,rounds,256)
        try {
            return SecretKeySpec(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded,"AES")
        } finally {spec.clearPassword()}
    }

    fun salt()=ByteArray(16).also {SecureRandom().nextBytes(it)}
    /** The file key made from a password, for copies saved by themselves ([AutoBackup]). */
    fun derive(password: CharArray,salt: ByteArray): ByteArray=key(password,salt,ROUNDS).encoded

    fun encrypt(plain: String,password: CharArray): String=salt().let {encrypt(plain,it,derive(password,it))}
    fun encrypt(plain: String,salt: ByteArray,key: ByteArray,rounds: Int=ROUNDS): String {
        val iv=ByteArray(12).also {SecureRandom().nextBytes(it)}
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE,SecretKeySpec(key,"AES"),GCMParameterSpec(128,iv))
        val data=cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        fun b64(b: ByteArray)=Base64.encodeToString(b,Base64.NO_WRAP)
        return JSONObject().put("najwaEncrypted",1).put("kdf","PBKDF2WithHmacSHA256").put("rounds",rounds)
            .put("salt",b64(salt)).put("iv",b64(iv)).put("data",b64(data)).toString(2)
    }

    /** The plain backup text, or null when the password is wrong or the file is damaged. */
    fun decrypt(text: String,password: CharArray): String? = runCatching {
        val j=JSONObject(text)
        fun bytes(k: String)=Base64.decode(j.getString(k),Base64.NO_WRAP)
        val cipher=Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE,key(password,bytes("salt"),j.optInt("rounds",FIRST_ROUNDS).also {require(it in 10_000..2_000_000)}),GCMParameterSpec(128,bytes("iv")))
        String(cipher.doFinal(bytes("data")),Charsets.UTF_8)
    }.getOrNull()
}

/** What a backup file holds, shown before it replaces anything. */
data class BackupPreview(val city: String,val page: Int,val khatmas: Int,val logDays: Int,val mosques: Int,val children: Boolean=false,val tests: Int=0,val quizDays: Int=0,/** Older files hold the settings alone. */ val records: Boolean=true) {
    companion object {
        fun of(text: String): BackupPreview? = runCatching {
            val j=JSONObject(text)
            require(j.optInt("najwaBackup",0)==1)
            val data=j.optJSONObject("data")
            val quran=data?.optJSONObject("preferences")?.optJSONObject("quran")
            fun int(o: JSONObject?,k: String)=o?.optJSONObject(k)?.optInt("v",0) ?: 0
            val files=data?.optJSONObject("files")
            BackupPreview(j.optString("city"),int(quran,"page"),int(quran,"khatmas"),
                files?.optJSONObject("prayer-log.json")?.optJSONObject("days")?.length() ?: 0,
                files?.optJSONObject("mosques.json")?.optJSONArray("mosques")?.length() ?: 0,
                (files?.optJSONObject(TahfizStore.FILE)?.optJSONArray("students")?.length() ?: 0)>0,
                files?.optJSONObject(QuizStore.FILE)?.optJSONArray("results")?.length() ?: 0,files?.optJSONObject(QuizStore.FILE)?.optJSONObject("daily")?.length() ?: 0,data!=null)
        }.getOrNull()
    }
}
