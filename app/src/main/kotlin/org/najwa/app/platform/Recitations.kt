package org.najwa.app.platform

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import java.io.File
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/**
 * A child's recitations, recorded during a session and kept on this phone only (never in a backup,
 * never sent anywhere). The latest [KEEP] per child are kept; older ones go.
 */
object Recitations {
    const val KEEP=30
    data class Take(val file: File,val at: LocalDateTime,val page: Int)
    private val NAME=DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss")
    private fun dir(context: Context,student: String)=File(context.filesDir,"recitations/"+student.filter {it.isLetterOrDigit() || it=='-'}).apply {mkdirs()}

    fun list(context: Context,student: String): List<Take> = dir(context,student).listFiles().orEmpty().mapNotNull {f->
        val m=Regex("""(\d{8}-\d{6})_p(\d+)\.m4a""").matchEntire(f.name) ?: return@mapNotNull null
        runCatching {Take(f,LocalDateTime.parse(m.groupValues[1],NAME),m.groupValues[2].toInt())}.getOrNull()
    }.sortedByDescending {it.at}
    fun delete(context: Context,student: String): Boolean {
        val own=dir(context,student)
        // Without an id of its own this would be the folder of every child.
        return own.name!="recitations" && own.deleteRecursively()
    }

    /** A recording in progress; [stop] keeps it, [cancel] throws it away. */
    class Recording internal constructor(private val recorder: MediaRecorder,val file: File) {
        fun stop(): Boolean = runCatching {recorder.stop();true}.getOrElse {file.delete();false}.also {recorder.release()}
        fun cancel() {runCatching {recorder.stop()};recorder.release();file.delete()}
    }

    fun start(context: Context,student: String,page: Int): Recording? {
        val file=File(dir(context,student),"${LocalDateTime.now().format(NAME)}_p$page.m4a")
        @Suppress("DEPRECATION")
        val r=if(Build.VERSION.SDK_INT>=31) MediaRecorder(context) else MediaRecorder()
        return runCatching {
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioEncodingBitRate(64_000); r.setAudioSamplingRate(22_050)
            r.setOutputFile(file.absolutePath)
            r.prepare(); r.start()
            prune(context,student)
            Recording(r,file)
        }.getOrElse {r.release();file.delete();null}
    }
    private fun prune(context: Context,student: String)=list(context,student).drop(KEEP).forEach {it.file.delete()}

    /** One player for the whole app: starting a take stops the one before. */
    private var player: MediaPlayer?=null
    var playing: File?=null; private set
    fun play(context: Context,file: File,onEnd: ()->Unit) {
        stopPlaying()
        // Whatever else is playing gives way, and comes back after it.
        val audio=context.getSystemService(android.media.AudioManager::class.java)
        val request=android.media.AudioFocusRequest.Builder(android.media.AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).setAudioAttributes(SPEECH)
            .setOnAudioFocusChangeListener {if(it==android.media.AudioManager.AUDIOFOCUS_LOSS || it==android.media.AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {stopPlaying();onEnd()}}.build()
        audio.requestAudioFocus(request);letGo={audio.abandonAudioFocusRequest(request)}
        player=runCatching {MediaPlayer().apply {setAudioAttributes(SPEECH);setDataSource(file.absolutePath);setOnCompletionListener {stopPlaying();onEnd()};prepare();start()}}.getOrNull()
        playing=if(player!=null) file else null
    }
    fun stopPlaying() {runCatching {player?.release()};player=null;playing=null;letGo?.invoke();letGo=null}
    private var letGo: (()->Unit)?=null
    private val SPEECH=android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH).build()
}
