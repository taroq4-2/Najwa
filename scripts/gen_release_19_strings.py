#!/usr/bin/env python3
"""Najwa 1.9 strings in all seven languages (ar, en, id, ur, bn, hi, tr): the same texts as the iPhone edition.

    python scripts/gen_release_19_strings.py app/src/main/res
"""
import os
import sys
from xml.sax.saxutils import escape

LANGS = ["", "en", "in", "ur", "bn", "hi", "tr"]

S = {
# The mushaf tab
"q19_tab_khatma": ["الختمة", "Khatma", "Khatam", "ختم", "খতম", "ख़त्म", "Hatim"],
"q19_tab_juz": ["الأجزاء", "Juz", "Juz", "پارے", "পারা", "पारे", "Cüzler"],
"q19_page_juz_hizb": ["صفحة %1$s · الجزء %2$s · الحزب %3$s", "Page %1$s · juz %2$s · hizb %3$s", "Halaman %1$s · juz %2$s · hizb %3$s", "صفحہ %1$s · پارہ %2$s · حزب %3$s", "পৃষ্ঠা %1$s · পারা %2$s · হিজব %3$s", "पृष्ठ %1$s · पारा %2$s · हिज़्ब %3$s", "Sayfa %1$s · cüz %2$s · hizb %3$s"],
"q19_stat_pages_left": ["صفحة متبقية", "pages left", "halaman tersisa", "باقی صفحات", "পৃষ্ঠা বাকি", "पृष्ठ शेष", "sayfa kaldı"],
"q19_stat_juz_left": ["جزءًا متبقيًا", "juz left", "juz tersisa", "باقی پارے", "পারা বাকি", "पारे शेष", "cüz kaldı"],
"q19_stat_finish": ["موعد الختم", "finish", "selesai", "ختم کا دن", "শেষ হবে", "समापन", "bitiş"],
"q19_map_title": ["خريطة الختمة", "Khatma map", "Peta khatam", "ختم کا نقشہ", "খতমের মানচিত্র", "ख़त्म का नक़्शा", "Hatim haritası"],
"q19_map_done": ["مقروء", "Read", "Dibaca", "پڑھا گیا", "পড়া হয়েছে", "पढ़ा गया", "Okundu"],
"q19_map_now": ["موضعك", "You are here", "Posisi Anda", "آپ یہاں ہیں", "আপনি এখানে", "आप यहाँ हैं", "Buradasınız"],
"q19_map_left": ["متبقٍ", "Left", "Tersisa", "باقی", "বাকি", "शेष", "Kalan"],
"q19_here": ["موضع ختمتك", "Where your khatma is", "Posisi khatam Anda", "آپ کے ختم کی جگہ", "আপনার খতমের স্থান", "आपके ख़त्म की जगह", "Hatminizin yeri"],
"q19_reward_title": ["أجر القراءة", "Reward of reading", "Pahala membaca", "تلاوت کا اجر", "তিলাওয়াতের সওয়াব", "तिलावत का सवाब", "Okumanın sevabı"],
"q19_reward_rule": ["«من قرأ حرفًا من كتاب الله فله به حسنة، والحسنة بعشر أمثالها» · الترمذي ٢٩١٠",
    "“Whoever reads a letter of the Book of Allah has a good deed for it, and a good deed is tenfold.” · At-Tirmidhi 2910",
    "“Siapa membaca satu huruf dari Kitab Allah, baginya satu kebaikan, dan kebaikan dilipatkan sepuluh.” · At-Tirmidzi 2910",
    "”جس نے کتاب اللہ کا ایک حرف پڑھا اس کے لیے ایک نیکی ہے، اور نیکی دس گنا ہے“ · ترمذی 2910",
    "“যে আল্লাহর কিতাবের একটি হরফ পড়ে, তার জন্য একটি নেকি, আর নেকি দশগুণ।” · তিরমিজি ২৯১০",
    "“जिसने अल्लाह की किताब का एक हर्फ़ पढ़ा उसके लिए एक नेकी है, और नेकी दस गुना है।” · तिर्मिज़ी 2910",
    "“Kim Allah'ın Kitabından bir harf okursa ona bir iyilik vardır, iyilik de on katıdır.” · Tirmizî 2910"],
"q19_reward_today": ["أجر قراءتك اليوم", "Today's reading", "Bacaan hari ini", "آج کی تلاوت", "আজকের তিলাওয়াত", "आज की तिलावत", "Bugünkü okuma"],
"q19_reward_khatma": ["ما قرأته من هذه الختمة", "Read of this khatma", "Yang dibaca dari khatam ini", "اس ختم میں سے پڑھا", "এই খতম থেকে পড়া", "इस ख़त्म में से पढ़ा", "Bu hatimden okunan"],
"q19_reward_left": ["ما يضيفه إتمامها", "What finishing it adds", "Tambahan jika diselesaikan", "مکمل کرنے سے مزید", "শেষ করলে আরও", "पूरा करने पर और", "Bitirince eklenen"],
"q19_reward_whole": ["ختمة كاملة", "A whole khatma", "Satu khatam penuh", "ایک مکمل ختم", "একটি পূর্ণ খতম", "एक पूरा ख़त्म", "Tam bir hatim"],
"q19_reward_note": ["أرقام نرجوها بعدد الحروف المكتوبة في المصحف، لا نجزم بها. والله يضاعف لمن يشاء، وفضله أوسع.",
    "Hoped-for figures, from the letters written in the mushaf, never certain. Allah multiplies for whom He wills, and His bounty is greater.",
    "Angka yang diharapkan, dari huruf yang tertulis dalam mushaf, bukan kepastian. Allah melipatgandakan bagi siapa yang Dia kehendaki.",
    "مصحف میں لکھے حروف سے امید کے اعداد، یقینی نہیں۔ اللہ جس کے لیے چاہے بڑھا دیتا ہے، اور اس کا فضل وسیع تر ہے۔",
    "মুসহাফে লেখা হরফ থেকে আশার সংখ্যা, নিশ্চিত নয়। আল্লাহ যাকে চান বহুগুণ দেন, তাঁর অনুগ্রহ আরও বিস্তৃত।",
    "मुसहफ़ में लिखे हर्फ़ों से उम्मीद के आँकड़े, यक़ीनी नहीं। अल्लाह जिसके लिए चाहे बढ़ा देता है, और उसका फ़ज़्ल बड़ा है।",
    "Mushafta yazılı harflerden umulan rakamlar, kesin değil. Allah dilediğine kat kat verir, lütfu daha geniştir."],
"q19_khatmas_done": ["ختمات أتممتها: %1$s", "Khatmas completed: %1$s", "Khatam selesai: %1$s", "مکمل ختم: %1$s", "সম্পন্ন খতম: %1$s", "पूरे ख़त्म: %1$s", "Tamamlanan hatim: %1$s"],
"q19_hasanat_n": ["%1$s حسنة", "%1$s hasanat", "%1$s kebaikan", "%1$s نیکیاں", "%1$s নেকি", "%1$s नेकियाँ", "%1$s sevap"],
"q19_letters_n": ["%1$s حرفًا", "%1$s letters", "%1$s huruf", "%1$s حروف", "%1$s হরফ", "%1$s हर्फ़", "%1$s harf"],
# The rites guide
"q19_man_progress": ["أتممت %1$s من %2$s", "%1$s of %2$s done", "%1$s dari %2$s selesai", "%2$s میں سے %1$s مکمل", "%2$sটির মধ্যে %1$sটি সম্পন্ন", "%2$s में से %1$s पूरे", "%2$s adımdan %1$s tamam"],
"q19_man_tap_ring": ["اضغط الدائرة عند كل شوط أو حصاة، دون أن تفتح صفحة أخرى.", "Tap the circle at each round or pebble, without opening another page.", "Ketuk lingkaran di setiap putaran atau kerikil, tanpa membuka halaman lain.", "ہر چکر یا کنکری پر دائرہ دبائیں، کوئی اور صفحہ کھولے بغیر۔", "প্রতিটি চক্কর বা কঙ্করে বৃত্তটি চাপুন, অন্য পাতা না খুলেই।", "हर चक्कर या कंकरी पर घेरा दबाएँ, दूसरा पेज खोले बिना।", "Her şavtta veya taşta daireye dokunun, başka sayfa açmadan."],
"q19_man_open_rite": ["كيفيته وما يُقال فيه", "How it is done and what is said", "Tata cara dan bacaannya", "طریقہ اور اس میں کیا کہا جائے", "পদ্ধতি ও যা বলা হয়", "तरीका और इसमें क्या कहा जाए", "Nasıl yapılır, ne söylenir"],
# Ruqyah
"q19_ruqyah": ["الرقية الشرعية", "Ruqyah", "Ruqyah", "شرعی رقیہ", "রুকইয়া", "रुक़्या", "Rukye"],
"q19_ruqyah_intro": ["اقرأها على نفسك أو على المريض بيقين، وانفث نفثًا خفيفًا كما ورد. كلها من القرآن أو من أحاديث صحيحة، مع رقم كل حديث.",
    "Read it over yourself or over the sick with certainty, blowing lightly as narrated. All of it is Quran or authentic hadith, each with its number.",
    "Bacakan untuk diri sendiri atau orang sakit dengan yakin, sambil meniup ringan seperti yang diriwayatkan. Semuanya dari Al-Qur'an atau hadis sahih, beserta nomornya.",
    "یقین کے ساتھ اپنے اوپر یا مریض پر پڑھیں، اور منقول طریقے سے ہلکا سا پھونکیں۔ سب قرآن یا صحیح احادیث سے ہے، ہر حدیث کے نمبر کے ساتھ۔",
    "দৃঢ় বিশ্বাসে নিজের বা রোগীর ওপর পড়ুন, বর্ণিত পদ্ধতিতে হালকা ফুঁ দিন। সবই কুরআন বা সহিহ হাদিস থেকে, প্রতিটির নম্বরসহ।",
    "यक़ीन के साथ अपने ऊपर या मरीज़ पर पढ़ें, और जैसा वर्णित है हल्का फूँकें। सब क़ुरआन या सहीह हदीसों से है, हर हदीस के नंबर के साथ।",
    "Kendinize veya hastaya yakînle okuyun, rivayet edildiği gibi hafifçe üfleyin. Hepsi Kur'an'dan veya sahih hadislerden, numaralarıyla."],
# Home
"q19_home_customize": ["تخصيص الرئيسية", "Customize home", "Atur beranda", "ہوم ترتیب دیں", "হোম সাজান", "होम अनुकूलित करें", "Ana ekranı düzenle"],
"q19_home_customize_help": ["أظهر ما تحتاجه وأخفِ الباقي، ورتّبه بالسهمين. الصلاة القادمة تبقى في الأعلى دائمًا.", "Show what you need, hide the rest, and order it with the arrows. The next prayer always stays on top.", "Tampilkan yang Anda perlukan, sembunyikan sisanya, dan urutkan dengan panah. Salat berikutnya selalu di atas.", "جو چاہیے دکھائیں، باقی چھپائیں، اور تیروں سے ترتیب دیں۔ اگلی نماز ہمیشہ اوپر رہتی ہے۔", "যা দরকার দেখান, বাকিটা লুকান, তীর দিয়ে সাজান। পরের নামাজ সবসময় ওপরে থাকে।", "जो चाहिए दिखाएँ, बाकी छिपाएँ, और तीरों से क्रम दें। अगली नमाज़ हमेशा ऊपर रहती है।", "İhtiyacınızı gösterin, gerisini gizleyin ve oklarla sıralayın. Sonraki namaz hep en üstte kalır."],
"q19_home_simple_note": ["الوضع المبسّط مفعّل: تظهر المواقيت والأدوات فقط حتى توقفه من الإعدادات.", "Simple mode is on: only the times and tools show until you turn it off in Settings.", "Mode sederhana aktif: hanya waktu dan alat yang tampil sampai Anda mematikannya di Pengaturan.", "سادہ موڈ آن ہے: ترتیبات سے بند کرنے تک صرف اوقات اور ٹولز دکھائی دیں گے۔", "সহজ মোড চালু: সেটিংস থেকে বন্ধ না করা পর্যন্ত শুধু সময় ও টুল দেখাবে।", "सरल मोड चालू है: सेटिंग्स से बंद करने तक केवल समय और टूल दिखेंगे।", "Basit mod açık: Ayarlardan kapatana kadar yalnızca vakitler ve araçlar görünür."],
"q19_home_reset": ["الترتيب الأصلي", "Original order", "Urutan asli", "اصل ترتیب", "মূল ক্রম", "मूल क्रम", "Orijinal sıra"],
"q19_home_tools": ["الأدوات السريعة", "Quick tools", "Alat cepat", "فوری ٹولز", "দ্রুত টুল", "त्वरित टूल", "Hızlı araçlar"],
"q19_home_ramadan": ["بطاقة رمضان", "Ramadan card", "Kartu Ramadan", "رمضان کارڈ", "রমজান কার্ড", "रमज़ान कार्ड", "Ramazan kartı"],
"q19_home_kahf": ["الكهف يوم الجمعة", "Al-Kahf on Friday", "Al-Kahfi hari Jumat", "جمعہ کو سورۃ الکہف", "শুক্রবারে সূরা কাহফ", "जुमे को सूरह कहफ़", "Cuma günü Kehf"],
"q19_home_day": ["ملخّص يومي", "My day", "Hari saya", "میرا دن", "আমার দিন", "मेरा दिन", "Günüm"],
"q19_home_extras": ["الضحى ومنتصف الليل وثلثه الأخير", "Duha, midnight and the last third", "Duha, tengah malam, dan sepertiga akhir", "چاشت، آدھی رات اور آخری تہائی", "দুহা, মধ্যরাত ও শেষ তৃতীয়াংশ", "चाश्त, आधी रात और आख़िरी तिहाई", "Kuşluk, gece yarısı ve son üçte bir"],
"q19_home_second": ["مدينة ثانية", "Second city", "Kota kedua", "دوسرا شہر", "দ্বিতীয় শহর", "दूसरा शहर", "İkinci şehir"],
"q19_move_up": ["نقل %1$s إلى الأعلى", "Move %1$s up", "Pindahkan %1$s ke atas", "%1$s اوپر کریں", "%1$s ওপরে নিন", "%1$s ऊपर करें", "%1$s yukarı taşı"],
"q19_move_down": ["نقل %1$s إلى الأسفل", "Move %1$s down", "Pindahkan %1$s ke bawah", "%1$s نیچے کریں", "%1$s নিচে নিন", "%1$s नीचे करें", "%1$s aşağı taşı"],
"q19_adhan": ["عند الأذان", "At the adhan", "Saat azan", "اذان کے وقت", "আজানের সময়", "अज़ान के समय", "Ezan okunurken"],
}

def esc(s):
    s = escape(s).replace("'", "\\'").replace('"', '\\"')
    if s[:1] in "@?":
        s = "\\" + s
    return s

if __name__ == "__main__":
    root = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/res"
    for i, lang in enumerate(LANGS):
        folder = os.path.join(root, "values" + (f"-{lang}" if lang else ""))
        lines = ['<?xml version="1.0" encoding="utf-8"?>', "<!-- Najwa 1.9: generated by scripts/gen_release_19_strings.py -->", "<resources>"]
        for key, values in S.items():
            assert len(values) == 7, key
            lines.append(f'    <string name="{key}">{esc(values[i])}</string>')
        lines.append("</resources>")
        with open(os.path.join(folder, "release_19_strings.xml"), "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
    print("wrote", len(S), "strings for", len(LANGS), "languages")
