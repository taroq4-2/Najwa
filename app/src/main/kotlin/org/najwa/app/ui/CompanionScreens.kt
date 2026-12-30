package org.najwa.app.ui

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import org.najwa.app.R
import org.najwa.core.*
import java.io.File

internal fun shareImage(context: Context,file: File,text: String) {
    val uri=FileProvider.getUriForFile(context,"${context.packageName}.adhan.files",file)
    val send=Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM,uri).putExtra(Intent.EXTRA_TEXT,text)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    runCatching {context.startActivity(Intent.createChooser(send,null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))}
}

// ───────────────────────────── Prayer log ─────────────────────────────

/** How a prayer was prayed; null clears its mark. */
@Composable fun StatusDialog(prayer: Prayer,current: PrayerStatus?,onDismiss: ()->Unit,name: String=localizedPrayerName(prayer),onPick: (PrayerStatus?)->Unit) {
    val c=LocalPalette.current
    AlertDialog(onDismissRequest=onDismiss,title={Text(stringResource(R.string.log_how,name))},text={
        Column(verticalArrangement=Arrangement.spacedBy(8.dp)) {
            PrayerStatus.entries.forEach {status->
                Surface(onClick={onPick(status)},shape=RoundedCornerShape(14.dp),color=if(status==current)c.selected else c.surface,
                    border=BorderStroke(1.dp,if(status==current)c.green else c.border),modifier=Modifier.fillMaxWidth()) {
                    Row(Modifier.padding(12.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
                        StatusDot(status,30)
                        Text(stringResource(statusText(status)),color=c.text,fontSize=15.sp)
                    }
                }
            }
        }
    },confirmButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.close))}},
        dismissButton={if(current!=null)TextButton(onClick={onPick(null)}) {Text(stringResource(R.string.log_clear),color=c.amber)}})
}

internal fun statusText(s: PrayerStatus?)=when(s) {
    null->R.string.log_status_none
    PrayerStatus.JAMAAH->R.string.log_status_jamaah
    PrayerStatus.ON_TIME->R.string.log_status_on_time
    PrayerStatus.LATE->R.string.log_status_late
    PrayerStatus.MISSED->R.string.log_status_missed
}
internal fun sunnahText(s: SunnahPrayer)=when(s) {
    SunnahPrayer.RAWATIB->R.string.log_sunnah_rawatib
    SunnahPrayer.DUHA->R.string.log_sunnah_duha
    SunnahPrayer.WITR->R.string.log_sunnah_witr
    SunnahPrayer.QIYAM->R.string.log_sunnah_qiyam
}
/** How a prayer was prayed, as one mark: its own sign as well as its colour. */
@Composable internal fun StatusDot(status: PrayerStatus?,size: Int) {
    val c=LocalPalette.current
    val color=status?.let {c.status(it)} ?: c.border
    val hollow=status==null || status==PrayerStatus.MISSED
    Box(Modifier.size(size.dp).clip(CircleShape).background(if(hollow) Color.Transparent else color).border(1.8.dp,color,CircleShape),contentAlignment=Alignment.Center) {
        if(status!=null)Glyph(status.glyph,if(hollow) color else STATUS_INK,Modifier.size((size*.54f).dp))
    }
}
