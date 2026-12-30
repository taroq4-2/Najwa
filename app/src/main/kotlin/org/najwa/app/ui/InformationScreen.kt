package org.najwa.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.unit.*
import org.najwa.app.BuildConfig
import org.najwa.app.R
import org.najwa.app.platform.*
import org.najwa.core.Screen

@Composable fun InformationScreen(screen: Screen,onNavigate: (Screen)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val labels=listOf("مشكلة تقنية","اقتراح تحسين","استفسار").associateWith {uiText(it)}
    val letter=listOf(stringResource(R.string.en_app_name),uiText("نوع الطلب"),uiText("نوع الهاتف وإصدار النظام"),uiText("تفاصيل الرسالة"))
    var message by remember {mutableStateOf<String?>(null)}
    InformationContent(screen,onNavigate,onBack,message,onEmail={category,device,details->
        if(!launchExternal(context,contactEmailIntent(labels[category] ?: category,device,details,letter)))message=context.say(R.string.contact_no_email_app)
    },onCopy={
        message=if(runCatching {(context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("Najwa contact",CONTACT_EMAIL))}.isSuccess)context.say(R.string.contact_email_copied) else context.say(R.string.contact_copy_failed,CONTACT_EMAIL)
    })
}

@Composable fun InformationContent(screen: Screen,onNavigate: (Screen)->Unit,onBack: ()->Unit,message: String?=null,onEmail: (String,String,String)->Unit={_,_,_->},onCopy: ()->Unit={}) {
    val c=LocalPalette.current
    BackLink(if(screen==Screen.SOURCES) stringResource(R.string.about_title_page) else "الرجوع إلى الإعدادات",onBack)
    when(screen) {
        // «معلومات التطبيق» was a page of links to this one and its sisters; old ways to it lead here.
        Screen.ABOUT,Screen.INFORMATION -> AboutPage(onNavigate)
        Screen.CONTACT -> {
            val focus=LocalFocusManager.current
            PageHeading("تواصل معنا","نسعد بملاحظاتك واقتراحاتك لتحسين نجوى")
            val categories=listOf("مشكلة تقنية","اقتراح تحسين","استفسار")
            var category by rememberSaveable {mutableStateOf(categories.first())}
            val brand=stringResource(R.string.en_app_name)
            var device by rememberSaveable {
                mutableStateOf("${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} · Android ${android.os.Build.VERSION.RELEASE} · $brand ${BuildConfig.VERSION_NAME}")
            }
            var details by rememberSaveable {mutableStateOf("")}
            var invalid by rememberSaveable {mutableStateOf(false)}
            SettingsCard("رسالة إلى فريق نجوى",CONTACT_EMAIL) {
                SectionLabel("نوع الطلب")
                Choice(category,categories,{it}) {category=it}
                OutlinedTextField(device,{device=it.take(200)},label={Text(uiText("نوع الهاتف وإصدار النظام"))},modifier=Modifier.fillMaxWidth())
                OutlinedTextField(details,{details=it.take(2000);invalid=false},label={Text(uiText("تفاصيل الرسالة"))},minLines=3,maxLines=6,
                    isError=invalid,supportingText={Text(if(invalid)uiText("أدخل تفاصيل رسالتك.") else numberText(R.string.contact_character_count,details.length,2000))},modifier=Modifier.fillMaxWidth())
                Action("إرسال بالبريد",Modifier.fillMaxWidth(),true) {
                    if(details.isBlank())invalid=true else {
                        focus.clearFocus()
                        onEmail(category,device.trim(),details.trim())
                    }
                }
                Text(uiText("تُفتح الرسالة جاهزة في تطبيق البريد لتراجعها وترسلها."),color=c.secondary,fontSize=12.sp)
                TextButton(onClick=onCopy) {Text(uiText("نسخ عنوان البريد"))}
                message?.let {Text(it,color=c.secondary,fontSize=13.sp)}
            }
        }
        Screen.PRIVACY -> {
            PageHeading(stringResource(R.string.privacy_title_page),stringResource(R.string.privacy_subtitle))
            Text(stringResource(R.string.privacy_updated,java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.LONG).withLocale(androidx.compose.ui.platform.LocalConfiguration.current.locales[0]).format(java.time.LocalDate.of(2026,12,28)),BuildConfig.VERSION_NAME),
                color=c.secondary,fontSize=12.sp,modifier=Modifier.padding(bottom=12.dp))
            InfoSection(R.string.privacy_short_title,R.string.privacy_short_body,highlight=true)
            InfoSection(R.string.privacy_stored_title,R.string.privacy_stored_body_23,extra=R.string.privacy_stored_more_23)
            InfoSection(R.string.privacy_location_title,R.string.privacy_location_23,extra=R.string.qibla_location_note)
            InfoSection(R.string.privacy_permissions_title,R.string.privacy_permissions_23)
            InfoSection(R.string.privacy_leaves_title,R.string.privacy_leaves_body)
            InfoSection(R.string.privacy_control_title,R.string.privacy_control_body)
            Text(stringResource(R.string.contact_privacy_email,CONTACT_EMAIL),color=c.mint,modifier=Modifier.padding(top=4.dp))
        }
        Screen.SOURCES -> SourcesPage(onNavigate)
        else -> Unit
    }
}

/** What Najwa is, why it was made, what it keeps to, and what it stands on. */
@Composable private fun AboutPage(onNavigate: (Screen)->Unit) {
    val c=LocalPalette.current;val context=LocalContext.current
    var news by rememberSaveable {mutableStateOf(false)};var guide by rememberSaveable {mutableStateOf(false)}
    val white=Color.White;val soft=white.copy(alpha=.88f)
    // Who it is, in one breath.
    Column(Modifier.fillMaxWidth().padding(top=10.dp,bottom=22.dp),horizontalAlignment=androidx.compose.ui.Alignment.CenterHorizontally) {
        Box(Modifier.size(104.dp).background(Brush.linearGradient(listOf(c.accent.light,c.accent.nightStart)),PetalShape(10,.08f)),contentAlignment=androidx.compose.ui.Alignment.Center) {
            androidx.compose.foundation.Image(androidx.compose.ui.res.painterResource(R.drawable.ic_najwa_mark),null,Modifier.size(58.dp),colorFilter=androidx.compose.ui.graphics.ColorFilter.tint(white))
        }
        Text(stringResource(R.string.en_app_name),Modifier.padding(top=12.dp).semantics {heading()},color=c.text,fontSize=34.sp,lineHeight=46.sp,fontWeight=FontWeight.Bold)
        Text(stringResource(R.string.about_tagline_23),color=c.secondary,fontSize=16.sp,lineHeight=25.sp,textAlign=androidx.compose.ui.text.style.TextAlign.Center)
        Text(stringResource(R.string.app_version_label,BuildConfig.VERSION_NAME),Modifier.padding(top=12.dp).background(c.selected,androidx.compose.foundation.shape.CircleShape).padding(horizontal=16.dp,vertical=6.dp),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
        Text(context.getString(R.string.about_made_by),Modifier.padding(top=8.dp),color=c.secondary,fontSize=13.sp)
    }
    // Why it was made.
    Box(Modifier.fillMaxWidth().padding(bottom=20.dp).clip(RoundedCornerShape(30.dp)).background(Brush.linearGradient(listOf(c.accent.nightStart,c.accent.light)))) {
        Column(Modifier.padding(horizontal=22.dp,vertical=24.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
            Text(stringResource(R.string.about_why_23),color=soft,fontSize=14.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.about_story_line_23),Modifier.semantics {heading()},color=white,fontSize=23.sp,lineHeight=38.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(R.string.about_story_23),color=soft,fontSize=15.sp,lineHeight=27.sp)
        }
    }
    // What it keeps to.
    RowList(stringResource(R.string.about_keep_title_23)) {
        listOf(Triple("shield",0xFF1F9E74,R.string.about_p5_title_23 to R.string.about_private_23),Triple("globe",0xFF2F7BD6,R.string.about_p4_title_23 to R.string.about_open_23),
            Triple("book",0xFFC8893A,R.string.about_keep3_23 to R.string.about_keep3_line_23),Triple("settings",0xFF7C6BD6,R.string.about_keep4_23 to R.string.about_keep4_line_23))
            .forEach {(glyph,color,words)->row {RowSign(glyph,Color(color));RowWords(stringResource(words.first),stringResource(words.second),most=6)}}
    }
    // What it stands on: the four that matter most by name, the rest on its own page.
    RowList(stringResource(R.string.about_sources_23)) {
        listOf(Triple("mushaf",R.string.about_src_quran_23,R.string.about_src_quran_line_23),Triple("beads",R.string.about_src_sunnah_23,R.string.about_src_sunnah_line_23),
            Triple("learn",R.string.src_lessons_23,R.string.about_src_lessons_line_23),Triple("clock",R.string.about_src_times_23,R.string.about_src_times_line_23))
            .forEach {(glyph,title,line)->row {RowSign(glyph);RowWords(stringResource(title),stringResource(line),most=5)}}
        row(chosen=true,onClick={onNavigate(Screen.SOURCES)}) {Text(stringResource(R.string.about_all_sources_23),Modifier.weight(1f),color=c.mint,fontSize=16.sp,fontWeight=FontWeight.Bold);Glyph("chevron",c.mint,Modifier.size(16.dp))}
    }
    // The times are worked out, not given by any mosque: said in plain sight.
    RowList(stringResource(R.string.about_note_title)) {row {RowSign("warning",c.amber);Text(stringResource(R.string.about_note_body),Modifier.weight(1f),color=c.text,fontSize=14.sp,lineHeight=24.sp)}}
    // What is in it, counted.
    val figures=listOf(NajwaFigures.LESSONS to R.string.about_n_lessons_23,NajwaFigures.QUESTIONS to R.string.about_n_questions_23,SourceBooks.all.size to R.string.about_n_books_23,NajwaFigures.CITIES to R.string.about_n_cities_23)
    ListTitle(stringResource(R.string.about_inside_23))
    Column(Modifier.fillMaxWidth().padding(bottom=20.dp).clip(RoundedCornerShape(24.dp)),verticalArrangement=Arrangement.spacedBy(2.dp)) {
        figures.chunked(2).forEach {pair->Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max),horizontalArrangement=Arrangement.spacedBy(2.dp)) {pair.forEach {(n,label)->
            Column(Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(5.dp)).background(c.surface).padding(horizontal=18.dp,vertical=16.dp).semantics(mergeDescendants=true) {}) {
                Text(org.najwa.app.platform.Counts.format(context,n.toLong()),color=c.mint,fontSize=27.sp,lineHeight=36.sp,fontWeight=FontWeight.Bold)
                Text(stringResource(label),color=c.secondary,fontSize=14.sp,lineHeight=20.sp)
            }
        }}}
    }
    RowList(stringResource(R.string.about_contact_us_23)) {
        row(onClick={onNavigate(Screen.CONTACT)}) {RowSign("mail",Color(0xFF2F7BD6));RowWords(stringResource(R.string.about_missing_23),stringResource(R.string.about_missing_line_23))}
    }
    RowList(stringResource(R.string.about_the_app_23)) {
        row(onClick={news=true}) {RowSign("sparkle",Color(0xFF1F9E74));RowWords(stringResource(R.string.whats_new_title),stringResource(R.string.whats_new_summary,BuildConfig.VERSION_NAME))}
        row(onClick={guide=true}) {RowSign("learn",Color(0xFFC8893A));RowWords(uiText("دليل الاستخدام"),uiText("خطوات البداية وضبط التنبيهات"))}
        row(onClick={onNavigate(Screen.PRIVACY)}) {RowSign("shield",Color(0xFF7A7F87));RowWords(stringResource(R.string.privacy_title_page),stringResource(R.string.settings_privacy_line_23))}
        fun web(title: @Composable ()->String,url: String)=row(onClick={launchExternal(context,android.content.Intent(android.content.Intent.ACTION_VIEW,android.net.Uri.parse(url)))}) {RowSign("web",Color(0xFF7A7F87));RowWords(title(),android.net.Uri.parse(url).let {it.host.orEmpty()+it.path.orEmpty().trimEnd('/')},most=1)}
        web({stringResource(R.string.settings_website_23)},"https://taroq4-2.github.io/Najwa/")
        web({stringResource(R.string.about_source_code_23)},"https://github.com/taroq4-2/Najwa")
        web({stringResource(R.string.about_maker_23)},"https://os73.com/")
    }
    if(news)WhatsNewPage {news=false}
    if(guide)AlertDialog(onDismissRequest={guide=false},title={Text(uiText("دليل الاستخدام"))},text={
        Text(stringResource(R.string.info_guide_body_23,stringResource(R.string.times_page_23),stringResource(R.string.system_iqama),stringResource(R.string.silence_phone_23),stringResource(R.string.section_widget)),color=c.text,fontSize=15.sp,lineHeight=26.sp)
    },confirmButton={TextButton(onClick={guide=false}) {Text(uiText("إغلاق"))}})
}
/** What the app holds, as it is in its files; the tests count them again. */
internal object NajwaFigures {const val LESSONS=367;const val QUESTIONS=1261;const val CITIES=459995}

/** One titled section of the About and Privacy pages; bullet lines keep comfortable spacing. */
@Composable private fun InfoSection(title: Int,body: Int,highlight: Boolean=false,extra: Int?=null) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth().padding(bottom=12.dp),radius=22,selected=highlight) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(stringResource(title),color=c.text,fontSize=16.sp,fontWeight=androidx.compose.ui.text.font.FontWeight.Bold)
            Text(stringResource(body),color=if(highlight)c.text else c.secondary,fontSize=14.sp,lineHeight=24.sp)
            if(extra!=null)Text(stringResource(R.string.qibla_title)+": "+stringResource(extra),color=c.secondary,fontSize=14.sp,lineHeight=24.sp)
        }
    }
}
