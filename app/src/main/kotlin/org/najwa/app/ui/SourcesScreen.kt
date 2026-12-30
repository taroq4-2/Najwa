package org.najwa.app.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.launchExternal
import org.najwa.core.MushafText

/** The books the lessons, the questions and the adhkar cite, by name; the same list as docs/SOURCES.md. */
object SourceBooks {
    data class Book(val title: String,val author: String)
    val sunnah=listOf(
        Book("صحيح البخاري","محمد بن إسماعيل البخاري"),
        Book("صحيح مسلم","مسلم بن الحجاج"),
        Book("سنن أبي داود","أبو داود السجستاني"),
        Book("جامع الترمذي","محمد بن عيسى الترمذي"),
        Book("سنن النسائي","أحمد بن شعيب النسائي"),
        Book("سنن ابن ماجه","ابن ماجه القزويني"),
        Book("الموطأ","مالك بن أنس"),
        Book("المسند","أحمد بن حنبل"),
        Book("السنن الكبرى","أحمد بن شعيب النسائي"),
        Book("صحيح ابن حبان","ابن حبان"),
        Book("المستدرك على الصحيحين","الحاكم النيسابوري"),
        Book("حصن المسلم","سعيد بن علي بن وهف القحطاني"))
    val shelves=listOf(
        R.string.sources_shelf_tafsir_23 to listOf(
        Book("جامع البيان (تفسير الطبري)","ابن جرير الطبري"),
        Book("تفسير القرآن العظيم","ابن كثير"),
        Book("معالم التنزيل","البغوي"),
        Book("تيسير الكريم الرحمن (تفسير السعدي)","عبد الرحمن السعدي"),
        Book("التفسير الميسر","نخبة من العلماء، مجمع الملك فهد"),
        Book("التبيان في آداب حملة القرآن","النووي"),
        Book("مباحث في علوم القرآن","مناع القطان"),
        Book("مناهل العرفان في علوم القرآن","محمد عبد العظيم الزرقاني"),
        Book("غاية المريد في علم التجويد","عطية قابل نصر"),
        Book("قواعد التجويد على رواية حفص","عبد العزيز القارئ"),
        Book("تحفة الأطفال","سليمان الجمزوري"),
        Book("المقدمة الجزرية","ابن الجزري"),
        Book("معجم المصطلحات القرآنية","ف. عبد الرحيم")),
        R.string.sources_shelf_hadith_23 to listOf(
        Book("فتح الباري بشرح صحيح البخاري","ابن حجر العسقلاني"),
        Book("هدي الساري مقدمة فتح الباري","ابن حجر العسقلاني"),
        Book("شرح صحيح البخاري","ابن بطال"),
        Book("شرح صحيح مسلم","النووي"),
        Book("معالم السنن","الخطابي"),
        Book("مرقاة المفاتيح","علي القاري"),
        Book("جامع العلوم والحكم","ابن رجب الحنبلي"),
        Book("شرح الأربعين النووية","محمد بن صالح العثيمين"),
        Book("رياض الصالحين","النووي"),
        Book("شرح رياض الصالحين","محمد بن صالح العثيمين"),
        Book("الأذكار","النووي"),
        Book("الأدب المفرد","البخاري"),
        Book("صحيح الأدب المفرد","الألباني"),
        Book("سلسلة الأحاديث الضعيفة والموضوعة","الألباني"),
        Book("الحكم على أحاديث السنن الأربعة","الألباني"),
        Book("بلوغ المرام","ابن حجر العسقلاني"),
        Book("نخبة الفكر في مصطلح أهل الأثر","ابن حجر العسقلاني"),
        Book("نزهة النظر","ابن حجر العسقلاني"),
        Book("مقدمة ابن الصلاح","ابن الصلاح"),
        Book("تيسير مصطلح الحديث","محمود الطحان"),
        Book("النهاية في غريب الحديث والأثر","ابن الأثير"),
        Book("النجوم الزاهرات في فضائل الباقيات الصالحات","عبد المنان التالبي")),
        R.string.sources_shelf_creed_23 to listOf(
        Book("العقيدة الواسطية","ابن تيمية"),
        Book("التدمرية","ابن تيمية"),
        Book("العبودية","ابن تيمية"),
        Book("الجواب الصحيح لمن بدّل دين المسيح","ابن تيمية"),
        Book("لمعة الاعتقاد","ابن قدامة المقدسي"),
        Book("القول المفيد على كتاب التوحيد","محمد بن صالح العثيمين"),
        Book("القواعد المثلى في صفات الله وأسمائه الحسنى","محمد بن صالح العثيمين"),
        Book("الموسوعة العقدية","مجموعة من الباحثين")),
        R.string.sources_shelf_fiqh_23 to listOf(
        Book("المغني","ابن قدامة"),
        Book("الإجماع","ابن المنذر"),
        Book("مراتب الإجماع","ابن حزم"),
        Book("مجموع الفتاوى","ابن تيمية"),
        Book("إعلام الموقعين عن رب العالمين","ابن قيم الجوزية"),
        Book("تحفة المودود بأحكام المولود","ابن قيم الجوزية"),
        Book("مجموع فتاوى ومقالات متنوعة","عبد العزيز بن باز"),
        Book("فتاوى نور على الدرب","عبد العزيز بن باز"),
        Book("صفة الحج والعمرة","محمد بن صالح العثيمين"),
        Book("موسوعة المفاهيم الإسلامية العامة","مجموعة من المؤلفين")),
        R.string.sources_shelf_seerah_23 to listOf(
        Book("السيرة النبوية","ابن هشام"),
        Book("زاد المعاد في هدي خير العباد","ابن قيم الجوزية"),
        Book("البداية والنهاية","ابن كثير"),
        Book("سير أعلام النبلاء","شمس الدين الذهبي"),
        Book("الاستيعاب في معرفة الأصحاب","ابن عبد البر"),
        Book("تهذيب الكمال في أسماء الرجال","المزي"),
        Book("صفة الصفوة","ابن الجوزي"),
        Book("طبقات الشافعية الكبرى","تاج الدين السبكي")),
        R.string.sources_shelf_heart_23 to listOf(
        Book("مدارج السالكين","ابن قيم الجوزية"),
        Book("الفوائد","ابن قيم الجوزية"),
        Book("الداء والدواء","ابن قيم الجوزية"),
        Book("الروح","ابن قيم الجوزية"),
        Book("حادي الأرواح إلى بلاد الأفراح","ابن قيم الجوزية"),
        Book("التخويف من النار","ابن رجب الحنبلي"),
        Book("الزهد","أحمد بن حنبل"),
        Book("الزهد والورع والعبادة","ابن تيمية"),
        Book("البر والصلة","ابن الجوزي"))
    )
    /** Other names people look for a book or its author by; what is on the page stays as it is. */
    private val alsoAuthor=mapOf("ابن قيم الجوزية" to "ابن القيم ibn qayyim","محمد بن صالح العثيمين" to "ابن عثيمين uthaymeen","عبد العزيز بن باز" to "ابن باز baz","محمد بن إسماعيل البخاري" to "bukhari","البخاري" to "bukhari","مسلم بن الحجاج" to "muslim",
        "أبو داود السجستاني" to "ابو داود abu dawud","محمد بن عيسى الترمذي" to "سنن الترمذي tirmidhi","أحمد بن شعيب النسائي" to "nasai","ابن ماجه القزويني" to "ibn majah","مالك بن أنس" to "malik muwatta","أحمد بن حنبل" to "مسند احمد ahmad","النووي" to "nawawi","ابن كثير" to "ibn kathir",
        "ابن تيمية" to "ibn taymiyyah","الألباني" to "albani","ابن حجر العسقلاني" to "ibn hajar","سعيد بن علي بن وهف القحطاني" to "hisn fortress qahtani","ابن جرير الطبري" to "tabari","عبد الرحمن السعدي" to "saadi","البغوي" to "baghawi","ابن رجب الحنبلي" to "ibn rajab","الحاكم النيسابوري" to "مستدرك الحاكم hakim","ابن حبان" to "ibn hibban")
    /** Whether [b] answers [query]: every word of it, in any order, by any of its names. */
    fun answers(b: Book,query: String)=says(b.title+" "+b.author+" "+alsoAuthor[b.author].orEmpty(),query)
    fun says(text: String,query: String): Boolean {
        val latin=text.lowercase();val arabic=MushafText.key(text)
        return query.trim().split(Regex("\\s+")).filter {it.isNotEmpty()}.all {w->val k=MushafText.key(w);if(k.isNotBlank()) k in arabic else w.lowercase() in latin}
    }
    /** Where the pages of the books were opened; the source is the book. */
    val sites=listOf("المكتبة الشاملة" to "https://shamela.ws/","مشروع المصحف الإلكتروني، جامعة الملك سعود" to "https://quran.ksu.edu.sa/","موقع الشيخ عبد العزيز بن باز" to "https://binbaz.org.sa/","الإسلام سؤال وجواب" to "https://islamqa.info/",
        "Usul" to "https://usul.ai/","Quran.com" to "https://quran.com/","hadith-api" to "https://github.com/fawazahmed0/hadith-api")
    val all get()=sunnah+shelves.flatMap {it.second}
    val tools=listOf("Kotlin · Jetpack Compose","AndroidX","AlarmManager · NotificationManager","AppWidgetManager · TileService","LocationManager · SensorManager","MediaPlayer · MediaRecorder","Canvas · PdfDocument · PrintManager","javax.crypto","ZXing","Android Studio · Gradle")
}

private data class Origin(val glyph: String,val title: Int,val line: Int,val link: String?=null,/** A text people read, or something the app counts, shows or plays with. */ val text: Boolean=true)
private val origins=listOf(
    Origin("mushaf",R.string.sources_kfgqpc_23,R.string.sources_kfgqpc_line_23,"https://qurancomplex.gov.sa/fonts/hafs"),
    Origin("list",R.string.sources_tanzil_23,R.string.sources_tanzil_line_23,"https://tanzil.net/docs/quran_metadata"),
    Origin("tafsir",R.string.sources_jalalayn_23,R.string.sources_jalalayn_line_23,"https://tanzil.net/trans/"),
    Origin("beads",R.string.src_adhkar_23,R.string.src_adhkar_line_23),Origin("learn",R.string.src_lessons_23,R.string.about_src_lessons_line_23),Origin("check",R.string.src_grades_23,R.string.src_grades_line_23),
    Origin("mosque",R.string.man_title,R.string.man_sources),Origin("clock",R.string.sources_methods_23,R.string.sources_methods_line_23,text=false),
    Origin("pin",R.string.sources_geonames_23,R.string.sources_geonames_line_23,"https://www.geonames.org/export/",text=false),Origin("speaker",R.string.sources_adhan_23,R.string.sources_adhan_line_23,text=false),Origin("note",R.string.src_fonts_23,R.string.src_fonts_line_23,text=false))

/** Everything Najwa stands on: where each kind of thing in it comes from, then the books by name, then what it is made with. */
@Composable internal fun SourcesPage(onNavigate: (org.najwa.core.Screen)->Unit={}) {
    val context=LocalContext.current
    var search by rememberSaveable {mutableStateOf("")}
    var licence by rememberSaveable {mutableStateOf<String?>(null)}
    var open by rememberSaveable {mutableStateOf("")}
    var part by rememberSaveable {mutableIntStateOf(0)}
    val asked=search.isNotBlank();val c=LocalPalette.current
    Text(stringResource(R.string.sources_title_23),Modifier.padding(top=8.dp).semantics {heading()},color=c.text,fontSize=32.sp,lineHeight=44.sp,fontWeight=FontWeight.Bold)
    Text(stringResource(R.string.src_line_23),Modifier.padding(top=2.dp,bottom=16.dp),color=c.secondary,fontSize=15.sp,lineHeight=25.sp)
    SearchField(search,stringResource(R.string.sources_find_23),Modifier.padding(bottom=12.dp)) {search=it.take(60)}
    fun go(url: String)=launchExternal(context,Intent(Intent.ACTION_VIEW,Uri.parse(url)))
    fun RowListScope.origin(o: Origin)=row(onClick=o.link?.let {{go(it)}}) {
        RowSign(o.glyph)
        Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(2.dp)) {
            Text(stringResource(o.title),color=c.text,fontSize=16.sp,lineHeight=24.sp,fontWeight=FontWeight.Bold)
            Text(stringResource(o.line),color=c.secondary,fontSize=14.sp,lineHeight=23.sp)
            o.link?.let {Text(Uri.parse(it).host.orEmpty(),Modifier.padding(top=2.dp),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Medium)}
        }
        if(o.link!=null)Glyph("web",c.mint,Modifier.size(18.dp))
    }
    val shelves=listOf(R.string.sources_sunnah_23 to SourceBooks.sunnah)+SourceBooks.shelves
    if(asked) {
        val from=origins.filter {SourceBooks.says(context.getString(it.title)+" "+context.getString(it.line),search)}
        val books=shelves.map {(t,l)->t to l.filter {SourceBooks.answers(it,search)}}.filter {it.second.isNotEmpty()}
        RowList(stringResource(R.string.src_where_23)) {from.forEach {origin(it)}}
        books.forEach {(title,l)->FormGroup(stringResource(title)) {Books(l)}}
        if(books.isEmpty() && from.isEmpty())EmptyNote("search",stringResource(R.string.sources_none_23))
        return
    }
    Segments(listOf(0,1,2,3),part,{stringResource(listOf(R.string.src_tab_texts_23,R.string.src_books_23,R.string.src_tab_data_23,R.string.src_tab_licences_23)[it])},Modifier.padding(bottom=14.dp)) {part=it}
    when(part) {
        0->{
            RowList(note=stringResource(R.string.sources_sunnah_line_23)) {origins.filter {it.text}.forEach {origin(it)}}
        }
        // The shelves are closed, each with how many it holds: what is looked for is one touch away.
        1->{
            RowList(numberText(R.string.src_count_books_23,SourceBooks.all.size)) {shelves.forEach {(title,l)->
                row(chosen=open==title.toString(),onClick={open=if(open==title.toString()) "" else title.toString()}) {Column(Modifier.weight(1f)) {
                    val on=open==title.toString()
                    Row(Modifier.heightIn(min=46.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(16.dp)) {
                        RowSign("book");RowWords(stringResource(title));Text(org.najwa.app.platform.Counts.format(context,l.size.toLong()),color=c.mint,fontSize=15.sp,fontWeight=FontWeight.Bold)
                        val turn by androidx.compose.animation.core.animateFloatAsState(if(on) 180f else 0f,label="shelf");Glyph("down",c.secondary,Modifier.size(18.dp).graphicsLayer {rotationZ=turn})
                    }
                    androidx.compose.animation.AnimatedVisibility(on) {Column(Modifier.padding(top=6.dp)) {Books(l)}}
                }}
            }}
            RowList(stringResource(R.string.src_sites_23),stringResource(R.string.src_sites_line_23)) {SourceBooks.sites.forEach {(name,url)->row(minHeight=60.dp,onClick={go(url)}) {RowWords(name,Uri.parse(url).host.orEmpty(),most=1);Glyph("web",c.mint,Modifier.size(18.dp))}}}
        }
        2->RowList {origins.filter {!it.text}.forEach {origin(it)}}
        else->{
            RowList(stringResource(R.string.sources_open_23)) {
                row {Text(stringResource(R.string.sources_open_line_23),color=c.text,fontSize=15.sp,lineHeight=26.sp)}
                row(onClick={go("https://github.com/taroq4-2/Najwa")}) {RowSign("web");RowWords(stringResource(R.string.about_source_code_23),"github.com/taroq4-2/Najwa",most=1)}
            }
            // The full text of every licence is inside the app: none of them needs the internet.
            RowList(stringResource(R.string.src_licence_texts_23)) {
                listOf("Najwa · Third-party notices" to "THIRD_PARTY_NOTICES.md","Apache License 2.0" to "Apache-2.0.txt","KFGQPC Hafs · font licence" to "KFGQPC-Hafs-font.txt","Noto Sans Arabic · SIL OFL 1.1" to "Noto-OFL.txt","Noto Naskh Arabic · SIL OFL 1.1" to "NotoNaskhArabic-OFL.txt","Amiri · SIL OFL 1.1" to "Amiri-OFL.txt","Markazi Text · SIL OFL 1.1" to "MarkaziText-OFL.txt","Boost Software License 1.0" to "Boost-1.0.txt")
                    .forEach {(name,file)->row(minHeight=56.dp,onClick={licence=file}) {RowWords(name);Glyph("chevron",c.secondary,Modifier.size(15.dp))}}
                listOf("CC BY 4.0" to "https://creativecommons.org/licenses/by/4.0/","CC BY 3.0" to "https://creativecommons.org/licenses/by/3.0/").forEach {(name,url)->row(minHeight=56.dp,onClick={go(url)}) {RowWords(name);Glyph("web",c.mint,Modifier.size(18.dp))}}
            }
            RowList(stringResource(R.string.src_built_with_23),stringResource(R.string.sources_tools_note_23)) {SourceBooks.tools.forEach {t->row(minHeight=48.dp) {Text(t,color=c.text,fontSize=14.sp)}}}
        }
    }
    RowList {row(onClick={onNavigate(org.najwa.core.Screen.CONTACT)}) {RowSign("mail",androidx.compose.ui.graphics.Color(0xFF2F7BD6));RowWords(stringResource(R.string.src_mistake_23),stringResource(R.string.src_mistake_line_23),most=4)}}
    licence?.let {file->LicenceDialog(file) {licence=null}}
}
/** The books keep their Arabic names, read from the right, in every language. */
@Composable private fun Books(books: List<SourceBooks.Book>)=CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
    val c=LocalPalette.current
    Column(Modifier.fillMaxWidth(),horizontalAlignment=Alignment.Start) {
        books.forEachIndexed {i,b->
            if(i>0)RowLine()
            Column(Modifier.fillMaxWidth().padding(vertical=9.dp).semantics(mergeDescendants=true) {},verticalArrangement=Arrangement.spacedBy(2.dp)) {
                Text(b.title,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Medium)
                Text(b.author,color=c.secondary,fontSize=12.5.sp)
            }
        }
    }
}
@Composable private fun LicenceDialog(file: String,onDismiss: ()->Unit) {
    val context=LocalContext.current
    val text by produceState("",file) {value=kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {runCatching {context.assets.open("licenses/$file").bufferedReader().use {it.readText()}}.getOrDefault("")}}
    AlertDialog(onDismissRequest=onDismiss,confirmButton={TextButton(onClick=onDismiss) {Text(stringResource(R.string.whats_new_ok))}},text={
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            androidx.compose.foundation.lazy.LazyColumn(Modifier.fillMaxWidth().heightIn(max=520.dp)) {items(text.split("\n\n").size) {i->Text(text.split("\n\n")[i],Modifier.padding(bottom=10.dp),fontSize=12.sp,lineHeight=18.sp)}}
        }
    })
}
