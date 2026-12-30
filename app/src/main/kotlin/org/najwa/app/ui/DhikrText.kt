package org.najwa.app.ui

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.AdhkarLook
import org.najwa.app.platform.DhikrType
import org.najwa.core.Dhikr
import org.najwa.core.LockFont
import org.najwa.core.occasionKey

// The words of a dhikr in the pages of the app: the face, the size and the room between lines the person chose.

private val Naskh=FontFamily(Font(R.font.noto_naskh_arabic))
private val Amiri=FontFamily(Font(R.font.amiri_regular),Font(R.font.amiri_bold,FontWeight.Bold))
private val Markazi=FontFamily(Font(R.font.markazi_text))
private val Sans=FontFamily(Font(R.font.noto_sans_arabic_regular),Font(R.font.noto_sans_arabic_bold,FontWeight.Bold))

fun familyOf(font: LockFont): FontFamily=when(font) {
    LockFont.ROUNDED->Sans
    LockFont.PLAIN->FontFamily.SansSerif
    LockFont.SERIF->FontFamily.Serif
    LockFont.NASKH->QuranFont
    LockFont.GEEZA->Naskh
    LockFont.DAMASCUS->Amiri
    LockFont.NILE->Markazi
}
/** The names people know these faces by on Android. */
@Composable fun fontName(font: LockFont)=stringResource(when(font) {
    LockFont.ROUNDED->R.string.lock_font_rounded
    LockFont.PLAIN->R.string.lock_font_plain
    LockFont.SERIF->R.string.lock_font_serif
    LockFont.NASKH->R.string.lock_font_naskh
    LockFont.GEEZA->R.string.lock_font_geeza
    LockFont.DAMASCUS->R.string.lock_font_damascus
    LockFont.NILE->R.string.lock_font_nile
})

/** The words, their family and how much of the letter size their lines take: measured on the words themselves, so that no mark is lost. */
private data class Setting(val text: AnnotatedString,val family: FontFamily,val even: Float,val pitch: Float)
private fun setting(context: Context,text: String,font: LockFont): Setting {
    // Quranic passages keep the Complex's own font, whatever the adhkar around them are written in.
    val type=DhikrType(context,if('ٱ' in text) LockFont.NASKH else font,text)
    val words=if(type.font!=LockFont.NASKH) AnnotatedString(text) else buildAnnotatedString {
        DhikrType.runs(text).forEach {(part,borrowed)->if(borrowed) withStyle(SpanStyle(fontFamily=Naskh,fontSize=.9f.em)) {append(part)} else append(part)}
    }
    return Setting(words,familyOf(type.font),type.even,type.pitch)
}

/** [size] is as the naskh would be written; the other faces are evened with it. [spacing] is the room chosen between lines. */
@Composable fun DhikrWords(text: String,font: LockFont,size: Float,modifier: Modifier=Modifier,spacing: Float=1f,color: Color=LocalPalette.current.text,align: TextAlign=TextAlign.Start,bold: Boolean=false) {
    val context=LocalContext.current
    val s=remember(text,font) {setting(context,text,font)}
    val letters=size*s.even/1.08f
    val line=letters*maxOf(s.pitch,1.5f)+size*.5f*spacing
    Text(s.text,modifier,color=color,fontSize=letters.sp,lineHeight=line.sp,fontFamily=s.family,fontWeight=if(bold) FontWeight.Bold else null,
        style=LocalTextStyle.current.copy(textDirection=if(DhikrType.isRtl(text)) TextDirection.Rtl else TextDirection.Ltr,textAlign=align,localeList=LocaleList("ar")))
}

/** When or how a dhikr is said, in the reader's language. */
fun occasionText(d: Dhikr): Int? = when(d.occasionKey) {
    "occasion_after_adhan"->R.string.occasion_after_adhan_23
    "occasion_to_mosque"->R.string.occasion_to_mosque_23
    "occasion_enter_mosque"->R.string.occasion_enter_mosque_23
    "occasion_leave_mosque"->R.string.occasion_leave_mosque_23
    "occasion_hand_pain"->R.string.occasion_hand_pain_23
    "occasion_at_sick"->R.string.occasion_at_sick_23
    "occasion_sleep_three"->R.string.occasion_sleep_three_23
    "occasion_woke_night"->R.string.occasion_woke_night_23
    else->null
}

/** A picture drawn off the main thread; the one before it stays until it is ready, so nothing blinks. [keys]: what it depends on. */
@Composable fun DrawnImage(width: Float,height: Float,label: String?,modifier: Modifier=Modifier,vararg keys: Any?,draw: ()->Bitmap) {
    var image by remember {mutableStateOf<ImageBitmap?>(null)}
    LaunchedEffect(*keys) {image=withContext(Dispatchers.Default) {draw()}.asImageBitmap()}
    Box(modifier.aspectRatio(width/height).then(if(label!=null) Modifier.clearAndSetSemantics {contentDescription=label} else Modifier.clearAndSetSemantics {})) {
        image?.let {Image(it,null,Modifier.fillMaxSize())}
    }
}
