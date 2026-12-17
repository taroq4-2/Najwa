#!/usr/bin/env python3
"""Najwa 1.11 strings (the family hifz circle, renewed) in all seven languages: ar, en, id, ur, bn, hi, tr.
The five after English are machine-drafted; a native speaker's review is welcome.

    python scripts/gen_release_21_strings.py app/src/main/res
"""
import os
import sys
from xml.sax.saxutils import escape

LANGS = ["", "en", "in", "ur", "bn", "hi", "tr"]

S = {
# ── The Quran tab: the hifz part ──
"h21_tab": ["الحفظ", "Hifz", "Hafalan", "حفظ", "হিফজ", "हिफ़्ज़", "Hafızlık"],
"h21_landing_title": ["حلقة البيت لتحفيظ الأبناء", "The family hifz circle", "Halaqah hafalan keluarga", "بچوں کے حفظ کا گھر حلقہ", "সন্তানদের হিফজের পারিবারিক হালাকা", "बच्चों के हिफ़्ज़ का घर हल्क़ा", "Çocuklar için aile hafızlık halkası"],
"h21_landing_text": ["تابع حفظ أبنائك كما يتابعه المعلم في الحلقة: تسميع والآيات محجوبة، ومراجعة تأتي في موعدها، ووصل للآيات، وأوسمة على كل سورة وجزء. كل شيء على هاتفك.",
    "Follow your children's memorization the way a teacher does in the circle: veiled recitation, review that comes on time, ayah links, and a badge for every surah and juz. All of it on your phone.",
    "Ikuti hafalan anak seperti guru di halaqah: setoran dengan ayat tertutup, murajaah tepat waktu, sambung ayat, dan lencana untuk tiap surah dan juz. Semuanya di ponsel Anda.",
    "بچوں کا حفظ ویسے دیکھیں جیسے استاد حلقے میں دیکھتا ہے: چھپی آیات کے ساتھ سننا، وقت پر دہرائی، آیات کا ربط، اور ہر سورت اور پارے پر تمغہ۔ سب کچھ آپ کے فون پر۔",
    "শিক্ষক যেভাবে হালাকায় দেখেন, সেভাবে সন্তানের হিফজ অনুসরণ করুন: ঢাকা আয়াতে শোনা, সময়মতো পুনরাবৃত্তি, আয়াতের সংযোগ, আর প্রতিটি সূরা ও পারায় পদক। সবকিছু আপনার ফোনে।",
    "बच्चों का हिफ़्ज़ वैसे देखें जैसे उस्ताद हल्क़े में देखता है: छिपी आयतों के साथ सुनना, समय पर दोहराई, आयतों का जोड़, और हर सूरह और पारे पर तमग़ा। सब कुछ आपके फ़ोन पर।",
    "Çocuklarınızın ezberini halkadaki hoca gibi izleyin: ayetler örtülü dinleme, zamanında tekrar, ayet bağlama ve her sure ile cüz için bir rozet. Hepsi telefonunuzda."],
"h21_start": ["ابدأ حلقة البيت", "Start the family circle", "Mulai halaqah keluarga", "گھر کا حلقہ شروع کریں", "পারিবারিক হালাকা শুরু করুন", "घर का हल्क़ा शुरू करें", "Aile halkasını başlat"],
"h21_open": ["إدارة الحلقة", "Manage the circle", "Kelola halaqah", "حلقے کا انتظام", "হালাকা পরিচালনা", "हल्क़े का प्रबंधन", "Halkayı yönet"],
"h21_add_first": ["أضف أول طالب", "Add the first child", "Tambah anak pertama", "پہلا بچہ شامل کریں", "প্রথম সন্তান যোগ করুন", "पहला बच्चा जोड़ें", "İlk çocuğu ekle"],
"h21_f_veil": ["تسميع والآيات محجوبة", "Recitation with the ayat veiled", "Setoran dengan ayat tertutup", "چھپی آیات کے ساتھ سننا", "ঢাকা আয়াতে শোনা", "छिपी आयतों के साथ सुनना", "Ayetler örtülü dinleme"],
"h21_f_veil_help": ["لا يظهر إلا أول كلمة من كل آية، وتعلّم أنت ما تعثّر فيه", "Only each ayah's first word shows; you mark where they stumble", "Hanya kata pertama tiap ayat yang tampak; Anda menandai yang tersendat", "ہر آیت کا صرف پہلا لفظ دکھتا ہے؛ اٹکنے پر آپ نشان لگاتے ہیں", "প্রতি আয়াতের শুধু প্রথম শব্দ দেখা যায়; আটকালে আপনি চিহ্ন দেন", "हर आयत का सिर्फ़ पहला शब्द दिखता है; अटकने पर आप निशान लगाते हैं", "Her ayetin yalnız ilk kelimesi görünür; takıldığı yeri siz işaretlersiniz"],
"h21_f_links": ["وصل الآيات", "Ayah links", "Sambung ayat", "آیات کا ربط", "আয়াতের সংযোগ", "आयतों का जोड़", "Ayet bağlama"],
"h21_f_links_help": ["تقرأ آخر آية من محفوظه، فيكمل التي بعدها، كما يختبر الشيخ", "You read the end of an ayah they know; they carry on with the next, as a sheikh tests", "Anda membaca akhir ayat yang dihafal; ia melanjutkan ayat berikutnya, seperti ujian syekh", "آپ اس کی حفظ کی آیت کا آخر پڑھیں، وہ اگلی آیت جاری رکھے، جیسے شیخ امتحان لیتے ہیں", "আপনি তার মুখস্থ আয়াতের শেষ পড়ুন, সে পরেরটি বলবে, শায়খের পরীক্ষার মতো", "आप उसकी याद आयत का आख़िर पढ़ें, वह अगली आयत आगे बढ़ाए, जैसे शैख़ इम्तिहान लेते हैं", "Ezberindeki bir ayetin sonunu okursunuz; o bir sonrakini sürdürür, hocanın sınavı gibi"],
"h21_f_badges": ["أوسمة وشهادات", "Badges and certificates", "Lencana dan sertifikat", "تمغے اور سندیں", "পদক ও সনদ", "तमग़े और सनदें", "Rozetler ve belgeler"],
"h21_f_badges_help": ["وسام لكل سورة وجزء يتمّه، وشهادة إتمام تشاركها مع الأسرة", "A badge for every surah and juz completed, and a certificate to share with the family", "Lencana untuk tiap surah dan juz yang selesai, dan sertifikat untuk dibagikan ke keluarga", "ہر مکمل سورت اور پارے پر تمغہ، اور خاندان کے ساتھ شیئر کرنے کو سند", "প্রতিটি সম্পূর্ণ সূরা ও পারায় পদক, আর পরিবারের সঙ্গে ভাগ করার সনদ", "हर पूरी सूरह और पारे पर तमग़ा, और परिवार के साथ साझा करने को सनद", "Tamamlanan her sure ve cüz için rozet ve aileyle paylaşılacak belge"],
"h21_f_forecast": ["موعد الإتمام المتوقع", "When they will finish", "Perkiraan selesai", "تکمیل کا متوقع وقت", "শেষ হওয়ার সম্ভাব্য সময়", "पूरा होने का अनुमानित समय", "Tahmini bitiş"],
"h21_f_forecast_help": ["من سرعة حفظه الفعلية: متى يتم جزءه الحالي، ومتى يتم المصحف", "From their real pace: when the current juz and the whole mushaf will be done", "Dari kecepatan nyata: kapan juz saat ini dan seluruh mushaf selesai", "اصل رفتار سے: موجودہ پارہ اور پورا مصحف کب مکمل ہوگا", "আসল গতি থেকে: বর্তমান পারা ও পুরো মুসহাফ কবে শেষ হবে", "असली रफ़्तार से: मौजूदा पारा और पूरा मुसहफ़ कब पूरा होगा", "Gerçek hızından: mevcut cüz ve tüm mushaf ne zaman biter"],

# ── Ayah links ──
"h21_links_task": ["%1$d أسئلة من محفوظه", "%1$d questions from what they know", "%1$d pertanyaan dari hafalannya", "اس کے حفظ سے %1$d سوال", "তার মুখস্থ থেকে %1$d প্রশ্ন", "उसके हिफ़्ज़ से %1$d सवाल", "Ezberinden %1$d soru"],
"h21_links_help": ["اقرأ على %1$s آخر الآية الظاهرة، ثم يكمل الآية التي بعدها من حفظه. اكشف الجواب وعلّم كيف كان.",
    "Read %1$s the end of the ayah shown; they carry on with the next one from memory. Reveal the answer and mark how it went.",
    "Bacakan kepada %1$s akhir ayat yang tampak; ia melanjutkan ayat berikutnya dari hafalan. Buka jawabannya dan tandai hasilnya.",
    "%1$s کو دکھائی گئی آیت کا آخر پڑھ کر سنائیں؛ وہ اگلی آیت زبانی جاری رکھے۔ جواب کھولیں اور نشان لگائیں۔",
    "%1$s-কে দেখানো আয়াতের শেষ পড়ে শোনান; সে মুখস্থ থেকে পরের আয়াত বলবে। উত্তর খুলে চিহ্ন দিন।",
    "%1$s को दिखाई गई आयत का आख़िर पढ़कर सुनाएँ; वह अगली आयत ज़ुबानी आगे बढ़ाए। जवाब खोलें और निशान लगाएँ।",
    "%1$s'e gösterilen ayetin sonunu okuyun; o bir sonraki ayeti ezberden sürdürsün. Cevabı açıp nasıl gittiğini işaretleyin."],
"h21_question": ["السؤال %1$d من %2$d", "Question %1$d of %2$d", "Pertanyaan %1$d dari %2$d", "سوال %1$d از %2$d", "প্রশ্ন %1$d / %2$d", "सवाल %1$d / %2$d", "Soru %1$d / %2$d"],
"h21_cue": ["آخر الآية", "The end of the ayah", "Akhir ayat", "آیت کا آخر", "আয়াতের শেষ", "आयत का आख़िर", "Ayetin sonu"],
"h21_answer": ["الآية التالية", "The next ayah", "Ayat berikutnya", "اگلی آیت", "পরের আয়াত", "अगली आयत", "Sonraki ayet"],
"h21_show_answer": ["اكشف الجواب", "Reveal the answer", "Buka jawaban", "جواب کھولیں", "উত্তর খুলুন", "जवाब खोलें", "Cevabı aç"],
"h21_links_done": ["انتهى وصل الآيات", "The links are done", "Sambung ayat selesai", "ربط مکمل", "সংযোগ শেষ", "जोड़ पूरा", "Bağlama bitti"],
"h21_links_result": ["%1$d من %2$d وصلات سليمة", "%1$d of %2$d joins clean", "%1$d dari %2$d sambungan lancar", "%2$d میں سے %1$d ربط درست", "%2$d এর মধ্যে %1$d সংযোগ সঠিক", "%2$d में से %1$d जोड़ सही", "%2$d bağlantıdan %1$d temiz"],
"h21_links_healed": ["خفّ التعثر في %1$d من مواضعه", "%1$d stumbling places eased", "%1$d titik tersendat berkurang", "%1$d اٹکنے کی جگہیں ہلکی ہوئیں", "%1$d আটকানোর জায়গা কমেছে", "%1$d अटकने की जगहें हल्की हुईं", "%1$d takılma yeri hafifledi"],
"h21_links_none": ["يحتاج صفحتين محفوظتين على الأقل", "Needs two memorized pages at least", "Perlu minimal dua halaman hafalan", "کم از کم دو حفظ شدہ صفحے چاہییں", "কমপক্ষে দুই পৃষ্ঠা মুখস্থ লাগবে", "कम से कम दो याद पृष्ठ चाहिए", "En az iki ezber sayfa gerekir"],
"h21_links_today": ["وصل اليوم تم", "Today's links are done", "Sambung ayat hari ini selesai", "آج کا ربط ہو گیا", "আজকের সংযোগ হয়েছে", "आज का जोड़ हो गया", "Bugünün bağlaması tamam"],

# ── Forecast, calendar, badges ──
"h21_forecast": ["موعد الإتمام المتوقع", "When they will finish", "Perkiraan selesai", "تکمیل کا متوقع وقت", "শেষ হওয়ার সম্ভাব্য সময়", "पूरा होने का अनुमानित समय", "Tahmini bitiş"],
"h21_pace": ["بمعدل %1$s صفحة في الأسبوع", "At %1$s pages a week", "Dengan %1$s halaman per minggu", "ہفتے میں %1$s صفحے کی رفتار سے", "সপ্তাহে %1$s পৃষ্ঠা হারে", "हफ़्ते में %1$s पृष्ठ की रफ़्तार से", "Haftada %1$s sayfa hızıyla"],
"h21_finish_juz": ["يتم الجزء %1$s", "Juz %1$s done", "Juz %1$s selesai", "پارہ %1$s مکمل", "পারা %1$s শেষ", "पारा %1$s पूरा", "Cüz %1$s biter"],
"h21_finish_all": ["يتم المصحف كاملًا", "The whole mushaf done", "Seluruh mushaf selesai", "پورا مصحف مکمل", "পুরো মুসহাফ শেষ", "पूरा मुसहफ़ पूरा", "Tüm mushaf biter"],
"h21_finish_done": ["أتمّ حفظ المصحف كاملًا، بارك الله فيه", "The whole mushaf is memorized, may Allah bless them", "Seluruh mushaf telah dihafal, semoga Allah memberkahinya", "پورا مصحف حفظ ہو گیا، اللہ برکت دے", "পুরো মুসহাফ মুখস্থ হয়েছে, আল্লাহ বরকত দিন", "पूरा मुसहफ़ याद हो गया, अल्लाह बरकत दे", "Tüm mushaf ezberlendi, Allah mübarek eylesin"],
"h21_calendar": ["تقويم الحلقة", "The circle's calendar", "Kalender halaqah", "حلقے کا کیلنڈر", "হালাকার ক্যালেন্ডার", "हल्क़े का कैलेंडर", "Halka takvimi"],
"h21_calendar_days": ["أيام التسميع في آخر ٢٨ يومًا: %1$d", "%1$d days with a recitation in the last 28", "%1$d hari dengan setoran dalam 28 hari terakhir", "آخری 28 میں سے %1$d دن سنایا", "শেষ ২৮ দিনের %1$d দিনে শোনানো", "आख़िरी 28 में से %1$d दिन सुनाया", "Son 28 günün %1$d gününde okuma"],
"h21_badges": ["الأوسمة", "Badges", "Lencana", "تمغے", "পদক", "तमग़े", "Rozetler"],
"h21_badges_empty": ["أول وسام مع أول صفحة يحفظها", "The first badge comes with the first page memorized", "Lencana pertama datang dengan halaman pertama yang dihafal", "پہلا تمغہ پہلے حفظ شدہ صفحے کے ساتھ", "প্রথম পদক আসে প্রথম মুখস্থ পৃষ্ঠার সঙ্গে", "पहला तमग़ा पहले याद पृष्ठ के साथ", "İlk rozet ilk ezberlenen sayfayla gelir"],
"h21_badges_help": ["المس وسام السورة أو الجزء لمشاركة شهادته", "Touch a surah or juz badge to share its certificate", "Sentuh lencana surah atau juz untuk membagikan sertifikatnya", "سند شیئر کرنے کے لیے سورت یا پارے کے تمغے کو چھوئیں", "সনদ শেয়ার করতে সূরা বা পারার পদক স্পর্শ করুন", "सनद साझा करने के लिए सूरह या पारे के तमग़े को छुएँ", "Belgesini paylaşmak için sure veya cüz rozetine dokunun"],
"h21_m_first": ["الصفحة الأولى", "First page", "Halaman pertama", "پہلا صفحہ", "প্রথম পৃষ্ঠা", "पहला पृष्ठ", "İlk sayfa"],
"h21_m_surah": ["سورة %1$s", "Surah %1$s", "Surah %1$s", "سورۃ %1$s", "সূরা %1$s", "सूरह %1$s", "%1$s suresi"],
"h21_m_juz": ["الجزء %1$s", "Juz %1$s", "Juz %1$s", "پارہ %1$s", "পারা %1$s", "पारा %1$s", "Cüz %1$s"],
"h21_m_pages": ["%1$d صفحة", "%1$d pages", "%1$d halaman", "%1$d صفحے", "%1$d পৃষ্ঠা", "%1$d पृष्ठ", "%1$d sayfa"],
"h21_m_half": ["نصف المصحف", "Half the mushaf", "Separuh mushaf", "آدھا مصحف", "অর্ধেক মুসহাফ", "आधा मुसहफ़", "Mushafın yarısı"],
"h21_m_khatm": ["حافظ القرآن", "Hafiz of the Quran", "Hafiz Al-Qur'an", "حافظِ قرآن", "কুরআনের হাফেজ", "हाफ़िज़-ए-क़ुरआन", "Kur'an hafızı"],
"h21_m_streak": ["%1$d يومًا متتالية", "%1$d days in a row", "%1$d hari berturut-turut", "مسلسل %1$d دن", "টানা %1$d দিন", "लगातार %1$d दिन", "Üst üste %1$d gün"],
"h21_m_excellent": ["%1$d تسميعات ممتازة", "%1$d excellent recitations", "%1$d setoran istimewa", "%1$d ممتاز تلاوتیں", "%1$d চমৎকার শোনানো", "%1$d बेहतरीन तिलावतें", "%1$d mükemmel okuma"],
"h21_new_badge": ["وسام جديد: %1$s", "New badge: %1$s", "Lencana baru: %1$s", "نیا تمغہ: %1$s", "নতুন পদক: %1$s", "नया तमग़ा: %1$s", "Yeni rozet: %1$s"],
"h21_share_cert": ["شارك الشهادة", "Share the certificate", "Bagikan sertifikat", "سند شیئر کریں", "সনদ শেয়ার করুন", "सनद साझा करें", "Belgeyi paylaş"],
"h21_cert": ["شهادة إتمام\n\nبحمد الله أتمّ %1$s حفظ %2$s\nبتاريخ %3$s\n\nاللهم اجعله من أهل القرآن الذين هم أهلك وخاصتك\n\nحلقة البيت · نجوى",
    "Certificate\n\nBy the grace of Allah, %1$s has memorized %2$s\non %3$s\n\nO Allah, make them among the people of the Quran, Your people and Your own\n\nThe family circle · Najwa",
    "Sertifikat\n\nDengan karunia Allah, %1$s telah menghafal %2$s\npada %3$s\n\nYa Allah, jadikan ia ahli Al-Qur'an, keluarga-Mu dan orang pilihan-Mu\n\nHalaqah keluarga · Najwa",
    "سندِ تکمیل\n\nاللہ کے فضل سے %1$s نے %2$s حفظ کر لیا\nبتاریخ %3$s\n\nاے اللہ، اسے اہلِ قرآن میں سے بنا جو تیرے اہل اور خاص ہیں\n\nگھر کا حلقہ · نجویٰ",
    "সমাপনী সনদ\n\nআল্লাহর অনুগ্রহে %1$s %2$s মুখস্থ করেছে\nতারিখ %3$s\n\nহে আল্লাহ, তাকে কুরআনের ধারকদের অন্তর্ভুক্ত করুন, যারা আপনার আপনজন ও বিশেষ\n\nপারিবারিক হালাকা · নাজওয়া",
    "सनद-ए-तकमील\n\nअल्लाह के फ़ज़्ल से %1$s ने %2$s याद कर लिया\nतारीख़ %3$s\n\nऐ अल्लाह, उसे अहले क़ुरआन में से बना जो तेरे अहल और ख़ास हैं\n\nघर का हल्क़ा · नजवा",
    "Tamamlama belgesi\n\nAllah'ın lütfuyla %1$s, %2$s ezberini tamamladı\nTarih: %3$s\n\nAllah'ım, onu Senin ehlin ve has kulların olan Kur'an ehlinden eyle\n\nAile halkası · Najwa"],

# ── What's new ──
"new21_0": ["تبويب «الحفظ» في قسم القرآن: حلقة البيت بخيار واضح", "A Hifz tab in the Quran section: the family circle, easy to find", "Tab Hafalan di bagian Al-Qur'an: halaqah keluarga mudah ditemukan", "قرآن کے حصے میں «حفظ» ٹیب: گھر کا حلقہ واضح انتخاب کے ساتھ", "কুরআন অংশে «হিফজ» ট্যাব: পারিবারিক হালাকা সহজে পাওয়া যায়", "क़ुरआन हिस्से में «हिफ़्ज़» टैब: घर का हल्क़ा साफ़ विकल्प के साथ", "Kur'an bölümünde Hafızlık sekmesi: aile halkası kolayca bulunur"],
"new21_1": ["وصل الآيات: يكمل الطفل الآية التالية كما يختبر الشيخ، ويخفّ التعثر كلما أصاب", "Ayah links: the child carries on with the next ayah as a sheikh tests, and stumbles ease with every right answer", "Sambung ayat: anak melanjutkan ayat berikutnya seperti ujian syekh, dan tersendat berkurang tiap jawaban benar", "آیات کا ربط: بچہ اگلی آیت جاری رکھے جیسے شیخ امتحان لیتے ہیں، اور ہر درست جواب سے اٹکنا کم ہو", "আয়াতের সংযোগ: শায়খের পরীক্ষার মতো শিশু পরের আয়াত বলে, আর প্রতিটি সঠিক উত্তরে আটকানো কমে", "आयतों का जोड़: बच्चा अगली आयत आगे बढ़ाए जैसे शैख़ इम्तिहान लेते हैं, और हर सही जवाब से अटकना कम हो", "Ayet bağlama: çocuk hocanın sınavı gibi sonraki ayeti sürdürür, her doğru cevapta takılmalar azalır"],
"new21_2": ["أوسمة لكل سورة وجزء، وشهادة إتمام تشاركها، وموعد الإتمام المتوقع من سرعته الفعلية", "A badge for every surah and juz, a certificate to share, and a finishing date from their real pace", "Lencana tiap surah dan juz, sertifikat untuk dibagikan, dan perkiraan selesai dari kecepatan nyata", "ہر سورت اور پارے پر تمغہ، شیئر کرنے کو سند، اور اصل رفتار سے تکمیل کا وقت", "প্রতি সূরা ও পারায় পদক, ভাগ করার সনদ, আর আসল গতি থেকে শেষের তারিখ", "हर सूरह और पारे पर तमग़ा, साझा करने को सनद, और असली रफ़्तार से पूरा होने का समय", "Her sure ve cüz için rozet, paylaşılacak belge ve gerçek hızdan bitiş tarihi"],
"new21_3": ["تقويم الحلقة: آخر ٢٨ يومًا بلون كل تسميع", "The circle's calendar: the last 28 days, coloured by each recitation", "Kalender halaqah: 28 hari terakhir, diwarnai tiap setoran", "حلقے کا کیلنڈر: آخری 28 دن، ہر تلاوت کے رنگ میں", "হালাকার ক্যালেন্ডার: শেষ ২৮ দিন, প্রতিটি শোনানোর রঙে", "हल्क़े का कैलेंडर: आख़िरी 28 दिन, हर तिलावत के रंग में", "Halka takvimi: son 28 gün, her okumanın rengiyle"],
}


def esc(s):
    s = escape(s).replace("'", "\\'").replace('"', '\\"').replace("\n", "\\n")
    if s[:1] in "@?":
        s = "\\" + s
    return s


if __name__ == "__main__":
    root = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/res"
    for i, lang in enumerate(LANGS):
        folder = os.path.join(root, "values" + (f"-{lang}" if lang else ""))
        lines = ['<?xml version="1.0" encoding="utf-8"?>', "<!-- Najwa 1.11: generated by scripts/gen_release_21_strings.py -->", "<resources>"]
        for key, values in S.items():
            assert len(values) == 7, key
            lines.append(f'    <string name="{key}">{esc(values[i])}</string>')
        lines.append("</resources>")
        with open(os.path.join(folder, "release_21_strings.xml"), "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
    print("wrote", len(S), "strings for", len(LANGS), "languages")
