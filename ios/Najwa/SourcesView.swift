import SwiftUI
import NajwaCore

/// Everything Najwa stands on: whose words they are, whose data, and what it is made with.
struct SourcesView: View {
    @State private var search = ""
    var body: some View {
        Form {
            if search.isEmpty {
                Section { Text(t: "sources_line").font(.subheadline).foregroundStyle(Ui.secondary) }
                Section(T("sources_quran")) {
                    row("book.closed.fill", "sources_kfgqpc", "sources_kfgqpc_line", "https://qurancomplex.gov.sa/fonts/hafs")
                    row("list.number", "sources_tanzil", "sources_tanzil_line", "https://tanzil.net/docs/quran_metadata")
                    row("text.book.closed.fill", "sources_jalalayn", "sources_jalalayn_line", "https://tanzil.net/trans/")
                }
                Section { names(SourceBooks.sunnah) } header: { Text(t: "sources_sunnah") } footer: { Text(t: "sources_sunnah_line") }
            }
            ForEach(SourceBooks.shelves, id: \.key) { shelf in
                let books = shelf.books.filter { search.isEmpty || $0.title.contains(search) || $0.author.contains(search) }
                if !books.isEmpty { Section(T(shelf.key)) { names(books) } }
            }
            if search.isEmpty {
                Section(T("sources_times")) {
                    row("clock.fill", "sources_methods", "sources_methods_line", nil)
                    row("mappin.and.ellipse", "sources_geonames", "sources_geonames_line", "https://www.geonames.org/export/")
                    row("speaker.wave.2.fill", "sources_adhan", "sources_adhan_line", nil)
                }
                Section { ForEach(SourceBooks.tools, id: \.self) { Text(verbatim: $0).environment(\.layoutDirection, .leftToRight) } } header: { Text(t: "sources_tools") } footer: { Text(t: "sources_tools_line") }
                Section(T("sources_open")) {
                    Text(t: "sources_open_line")
                    Link(destination: URL(string: "https://github.com/taroq4-2/Najwa")!) { Label(T("about_source_code_ios"), systemImage: "chevron.left.forwardslash.chevron.right") }
                    Link(destination: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")!) { Label("Apache License 2.0", systemImage: "doc.text") }
                    Link("CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                    Link("CC BY 3.0", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
                }
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: Text(t: "sources_find"))
        .navigationTitle(T("sources_title")).accessibilityIdentifier("sources.page")
    }
    private func names(_ books: [SourceBooks.Book]) -> some View {
        ForEach(books, id: \.self) { b in
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: b.title).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                Text(verbatim: b.author).font(.footnote).foregroundStyle(Ui.secondary)
            }
            .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
        }
    }
    private func row(_ symbol: String, _ title: String, _ line: String, _ link: String?) -> some View {
        HStack(alignment: .top, spacing: 14) {
            SoftBadge(symbol: symbol, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(t: title).font(.headline).foregroundStyle(Ui.text)
                Text(t: line).font(.footnote).foregroundStyle(Ui.secondary)
                if let link, let url = URL(string: link) { Link(url.host ?? link, destination: url).font(.footnote.weight(.medium)).frame(minHeight: 32) }
            }.fixedSize(horizontal: false, vertical: true)
        }.padding(.vertical, 3)
    }
}

/// The books the lessons, the questions and the adhkar cite, by name. A test holds every citation of the lessons to this list.
enum SourceBooks {
    struct Book: Hashable { let title: String, author: String; init(_ t: String, _ a: String) { title = t; author = a } }
    static let sunnah = [
        Book("صحيح البخاري", "محمد بن إسماعيل البخاري"), Book("صحيح مسلم", "مسلم بن الحجاج"), Book("سنن أبي داود", "أبو داود السجستاني"),
        Book("جامع الترمذي", "محمد بن عيسى الترمذي"), Book("سنن النسائي", "أحمد بن شعيب النسائي"), Book("سنن ابن ماجه", "ابن ماجه القزويني"),
        Book("الموطأ", "مالك بن أنس"), Book("حصن المسلم", "سعيد بن علي بن وهف القحطاني"),
    ]
    static let shelves: [(key: String, books: [Book])] = [
        ("sources_shelf_tafsir", [
            Book("جامع البيان (تفسير الطبري)", "ابن جرير الطبري"), Book("تفسير القرآن العظيم", "ابن كثير"), Book("معالم التنزيل", "البغوي"),
            Book("تيسير الكريم الرحمن (تفسير السعدي)", "عبد الرحمن السعدي"), Book("التفسير الميسر", "نخبة من العلماء، مجمع الملك فهد"),
            Book("التبيان في آداب حملة القرآن", "النووي"), Book("مباحث في علوم القرآن", "مناع القطان"), Book("مناهل العرفان في علوم القرآن", "محمد عبد العظيم الزرقاني"),
            Book("غاية المريد في علم التجويد", "عطية قابل نصر"), Book("قواعد التجويد على رواية حفص", "عبد العزيز القارئ"), Book("تحفة الأطفال", "سليمان الجمزوري"), Book("المقدمة الجزرية", "ابن الجزري"),
            Book("معجم المصطلحات القرآنية", "ف. عبد الرحيم"),
        ]),
        ("sources_shelf_hadith", [
            Book("فتح الباري بشرح صحيح البخاري", "ابن حجر العسقلاني"), Book("هدي الساري مقدمة فتح الباري", "ابن حجر العسقلاني"), Book("شرح صحيح البخاري", "ابن بطال"),
            Book("شرح صحيح مسلم", "النووي"), Book("معالم السنن", "الخطابي"), Book("مرقاة المفاتيح", "علي القاري"), Book("جامع العلوم والحكم", "ابن رجب الحنبلي"),
            Book("شرح الأربعين النووية", "محمد بن صالح العثيمين"), Book("رياض الصالحين", "النووي"), Book("شرح رياض الصالحين", "محمد بن صالح العثيمين"), Book("الأذكار", "النووي"),
            Book("الأدب المفرد", "البخاري"), Book("صحيح الأدب المفرد", "الألباني"), Book("سلسلة الأحاديث الضعيفة والموضوعة", "الألباني"), Book("الحكم على أحاديث السنن الأربعة", "الألباني"),
            Book("بلوغ المرام", "ابن حجر العسقلاني"), Book("نخبة الفكر في مصطلح أهل الأثر", "ابن حجر العسقلاني"), Book("نزهة النظر", "ابن حجر العسقلاني"),
            Book("مقدمة ابن الصلاح", "ابن الصلاح"), Book("تيسير مصطلح الحديث", "محمود الطحان"), Book("النهاية في غريب الحديث والأثر", "ابن الأثير"),
            Book("النجوم الزاهرات في فضائل الباقيات الصالحات", "عبد المنان التالبي"),
        ]),
        ("sources_shelf_creed", [
            Book("العقيدة الواسطية", "ابن تيمية"), Book("التدمرية", "ابن تيمية"), Book("العبودية", "ابن تيمية"), Book("الجواب الصحيح لمن بدّل دين المسيح", "ابن تيمية"),
            Book("لمعة الاعتقاد", "ابن قدامة المقدسي"), Book("القول المفيد على كتاب التوحيد", "محمد بن صالح العثيمين"),
            Book("القواعد المثلى في صفات الله وأسمائه الحسنى", "محمد بن صالح العثيمين"), Book("الموسوعة العقدية", "مجموعة من الباحثين"),
        ]),
        ("sources_shelf_fiqh", [
            Book("المغني", "ابن قدامة"), Book("الإجماع", "ابن المنذر"), Book("مراتب الإجماع", "ابن حزم"), Book("مجموع الفتاوى", "ابن تيمية"),
            Book("إعلام الموقعين عن رب العالمين", "ابن قيم الجوزية"), Book("تحفة المودود بأحكام المولود", "ابن قيم الجوزية"),
            Book("مجموع فتاوى ومقالات متنوعة", "عبد العزيز بن باز"), Book("فتاوى نور على الدرب", "عبد العزيز بن باز"), Book("موسوعة المفاهيم الإسلامية العامة", "مجموعة من المؤلفين"),
        ]),
        ("sources_shelf_seerah", [
            Book("السيرة النبوية", "ابن هشام"), Book("زاد المعاد في هدي خير العباد", "ابن قيم الجوزية"), Book("البداية والنهاية", "ابن كثير"),
            Book("سير أعلام النبلاء", "شمس الدين الذهبي"), Book("الاستيعاب في معرفة الأصحاب", "ابن عبد البر"), Book("تهذيب الكمال في أسماء الرجال", "المزي"),
            Book("صفة الصفوة", "ابن الجوزي"), Book("طبقات الشافعية الكبرى", "تاج الدين السبكي"),
        ]),
        ("sources_shelf_heart", [
            Book("مدارج السالكين", "ابن قيم الجوزية"), Book("الفوائد", "ابن قيم الجوزية"), Book("الداء والدواء", "ابن قيم الجوزية"), Book("الروح", "ابن قيم الجوزية"),
            Book("حادي الأرواح إلى بلاد الأفراح", "ابن قيم الجوزية"), Book("التخويف من النار", "ابن رجب الحنبلي"), Book("الزهد", "أحمد بن حنبل"),
            Book("الزهد والورع والعبادة", "ابن تيمية"), Book("البر والصلة", "ابن الجوزي"),
        ]),
    ]
    static var all: [Book] { sunnah + shelves.flatMap(\.books) }
    static let tools = ["Swift · SwiftUI", "WidgetKit · ActivityKit", "App Intents · Siri · Shortcuts", "UserNotifications · AlarmKit", "Core Location", "AVFoundation", "Core Text · Core Image · Swift Charts", "CryptoKit · Local Authentication", "WatchConnectivity", "SF Symbols", "Xcode · XcodeGen (MIT)"]
}
