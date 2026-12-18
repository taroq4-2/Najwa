#!/usr/bin/env python3
"""Najwa 1.12 strings (zakat, tafsir, the circle shared and taught, recitations recorded) in all seven languages:
ar, en, id, ur, bn, hi, tr. The five after English are machine-drafted; a native speaker's review is welcome.

    python scripts/gen_release_22_strings.py app/src/main/res
"""
import os
import sys
from xml.sax.saxutils import escape

LANGS = ["", "en", "in", "ur", "bn", "hi", "tr"]

S = {
# ── Zakat ──
"z22_title": ["الزكاة", "Zakat", "Zakat", "زکوٰۃ", "যাকাত", "ज़कात", "Zekât"],
"z22_intro": ["احسب زكاة مالك: النقد والذهب والفضة وعروض التجارة. الأرقام تبقى على هاتفك.", "Work out the zakat on your wealth: cash, gold, silver and trade goods. The figures stay on your phone.", "Hitung zakat harta Anda: uang, emas, perak, dan barang dagangan. Angka tetap di ponsel Anda.", "اپنے مال کی زکوٰۃ نکالیں: نقدی، سونا، چاندی اور مالِ تجارت۔ اعداد آپ کے فون پر ہی رہتے ہیں۔", "আপনার সম্পদের যাকাত হিসাব করুন: নগদ, সোনা, রুপা ও ব্যবসার পণ্য। সংখ্যাগুলো আপনার ফোনেই থাকে।", "अपने माल की ज़कात निकालें: नक़दी, सोना, चाँदी और तिजारत का माल। आँकड़े आपके फ़ोन पर ही रहते हैं।", "Malınızın zekâtını hesaplayın: nakit, altın, gümüş ve ticaret malları. Rakamlar telefonunuzda kalır."],
"z22_due": ["الزكاة الواجبة", "Zakat due", "Zakat wajib", "واجب زکوٰۃ", "প্রদেয় যাকাত", "वाजिब ज़कात", "Ödenecek zekât"],
"z22_need_price": ["أدخل سعر غرام الذهب أو الفضة اليوم ليُعرف النصاب", "Enter today's price of a gram of gold or silver to know the nisab", "Masukkan harga per gram emas atau perak hari ini untuk mengetahui nisab", "نصاب جاننے کے لیے آج سونے یا چاندی کے ایک گرام کی قیمت درج کریں", "নিসাব জানতে আজ এক গ্রাম সোনা বা রুপার দাম লিখুন", "निसाब जानने के लिए आज सोने या चाँदी के एक ग्राम की क़ीमत लिखें", "Nisabı bilmek için bugünkü altın ya da gümüşün gram fiyatını girin"],
"z22_below": ["لم يبلغ مالك النصاب، فلا زكاة عليه الآن", "Your wealth is below the nisab, so no zakat is due now", "Harta Anda di bawah nisab, jadi belum wajib zakat", "آپ کا مال نصاب سے کم ہے، اس لیے ابھی زکوٰۃ واجب نہیں", "আপনার সম্পদ নিসাবের কম, তাই এখন যাকাত নেই", "आपका माल निसाब से कम है, इसलिए अभी ज़कात वाजिब नहीं", "Malınız nisabın altında, şu an zekât gerekmez"],
"z22_total": ["المال الخاضع للزكاة", "Zakatable wealth", "Harta wajib zakat", "قابلِ زکوٰۃ مال", "যাকাতযোগ্য সম্পদ", "ज़कात वाला माल", "Zekâta tabi mal"],
"z22_nisab": ["النصاب", "Nisab", "Nisab", "نصاب", "নিসাব", "निसाब", "Nisab"],
"z22_left_to_nisab": ["يبقى %1$s ليبلغ النصاب", "%1$s more reaches the nisab", "Kurang %1$s untuk mencapai nisab", "نصاب تک %1$s باقی", "নিসাবে পৌঁছাতে আরও %1$s", "निसाब तक %1$s बाक़ी", "Nisaba %1$s kaldı"],
"z22_prices": ["أسعار اليوم", "Today's prices", "Harga hari ini", "آج کی قیمتیں", "আজকের দাম", "आज की क़ीमतें", "Bugünkü fiyatlar"],
"z22_prices_help": ["من محل الذهب أو موقع تثق به. نجوى لا يتصل بالإنترنت.", "From a gold shop or a source you trust. Najwa does not go online.", "Dari toko emas atau sumber tepercaya. Najwa tidak terhubung ke internet.", "سنار سے یا کسی قابلِ اعتماد ذریعے سے۔ نجوى انٹرنیٹ استعمال نہیں کرتا۔", "সোনার দোকান বা বিশ্বস্ত সূত্র থেকে। নাজওয়া ইন্টারনেটে যায় না।", "सुनार से या किसी भरोसेमंद ज़रिये से। नजवा इंटरनेट इस्तेमाल नहीं करता।", "Kuyumcudan ya da güvendiğiniz bir kaynaktan. Najwa internete bağlanmaz."],
"z22_gold_price": ["سعر غرام الذهب عيار ٢٤", "Price of a gram of 24-karat gold", "Harga per gram emas 24 karat", "24 قیراط سونے کے ایک گرام کی قیمت", "২৪ ক্যারেট সোনার প্রতি গ্রামের দাম", "24 कैरेट सोने के एक ग्राम की क़ीमत", "24 ayar altının gram fiyatı"],
"z22_silver_price": ["سعر غرام الفضة", "Price of a gram of silver", "Harga per gram perak", "چاندی کے ایک گرام کی قیمت", "প্রতি গ্রাম রুপার দাম", "चाँदी के एक ग्राम की क़ीमत", "Gümüşün gram fiyatı"],
"z22_currency": ["العملة (اختياري)", "Currency (optional)", "Mata uang (opsional)", "کرنسی (اختیاری)", "মুদ্রা (ঐচ্ছিক)", "मुद्रा (वैकल्पिक)", "Para birimi (isteğe bağlı)"],
"z22_money": ["أموالك", "Your wealth", "Harta Anda", "آپ کا مال", "আপনার সম্পদ", "आपका माल", "Malınız"],
"z22_money_help": ["ما حال عليه الحول وهو في ملكك", "What has been yours for a full lunar year", "Yang telah Anda miliki selama satu tahun hijriah", "جو پورا قمری سال آپ کی ملکیت میں رہا", "যা পূর্ণ এক চান্দ্র বছর আপনার মালিকানায় ছিল", "जो पूरा क़मरी साल आपकी मिल्कियत में रहा", "Tam bir kamerî yıl boyunca sizde kalan"],
"z22_cash": ["النقد في اليد والحسابات", "Cash in hand and in accounts", "Uang tunai dan di rekening", "ہاتھ اور اکاؤنٹ میں نقدی", "হাতে ও হিসাবে নগদ", "हाथ और खातों में नक़दी", "Eldeki ve hesaplardaki nakit"],
"z22_trade": ["عروض التجارة بسعر اليوم", "Trade goods at today's value", "Barang dagangan dengan nilai hari ini", "مالِ تجارت آج کی قیمت پر", "আজকের দামে ব্যবসার পণ্য", "तिजारत का माल आज की क़ीमत पर", "Ticaret malları bugünkü değeriyle"],
"z22_receivable": ["ديون لك مرجوّة السداد", "Money owed to you that you expect back", "Piutang yang diharapkan kembali", "آپ کا قرض جس کی واپسی متوقع ہے", "আপনার পাওনা যা ফেরত আশা করেন", "आपका क़र्ज़ जिसकी वापसी की उम्मीद है", "Geri ödenmesini beklediğiniz alacaklar"],
"z22_gold": ["الذهب والفضة", "Gold and silver", "Emas dan perak", "سونا اور چاندی", "সোনা ও রুপা", "सोना और चाँदी", "Altın ve gümüş"],
"z22_gold_help": ["بالغرام. حلي الاستعمال اختلف العلماء في زكاته؛ أدخله إن كنت تأخذ بوجوبها.", "In grams. Scholars differ on jewellery worn in use; include it if you follow the view that it is due.", "Dalam gram. Ulama berbeda soal perhiasan yang dipakai; masukkan jika Anda mengikuti pendapat wajib.", "گرام میں۔ استعمال کے زیور میں علما کا اختلاف ہے؛ اگر آپ وجوب کے قائل ہیں تو شامل کریں۔", "গ্রামে। ব্যবহারের অলংকারে আলেমদের মতভেদ আছে; ওয়াজিব মনে করলে যোগ করুন।", "ग्राम में। इस्तेमाल के ज़ेवर में उलमा का इख़्तिलाफ़ है; अगर आप वुजूब के क़ायल हैं तो शामिल करें।", "Gram olarak. Kullanılan ziynette âlimler farklı görüştedir; zekâtı gerektiği görüşündeyseniz ekleyin."],
"z22_karat": ["ذهب عيار %1$d", "%1$d-karat gold", "Emas %1$d karat", "%1$d قیراط سونا", "%1$d ক্যারেট সোনা", "%1$d कैरेट सोना", "%1$d ayar altın"],
"z22_pure_gold": ["ما يعادل %1$s غرامًا من الذهب الخالص", "Equal to %1$s grams of pure gold", "Setara %1$s gram emas murni", "%1$s گرام خالص سونے کے برابر", "%1$s গ্রাম খাঁটি সোনার সমান", "%1$s ग्राम ख़ालिस सोने के बराबर", "%1$s gram saf altına eşit"],
"z22_silver": ["الفضة بالغرام", "Silver in grams", "Perak dalam gram", "چاندی گرام میں", "গ্রামে রুপা", "चाँदी ग्राम में", "Gram olarak gümüş"],
"z22_debts": ["ما عليك", "What you owe", "Kewajiban Anda", "آپ پر واجب", "আপনার দেনা", "आप पर वाजिब", "Borçlarınız"],
"z22_debts_help": ["الديون الحالّة التي ستسددها الآن تُخصم من المال", "Debts due now that you will pay are taken off", "Utang jatuh tempo yang akan dibayar sekarang dikurangkan", "ابھی واجب الادا قرض جو آپ ادا کریں گے، منہا ہوں گے", "এখন পরিশোধযোগ্য দেনা যা আপনি দেবেন, বাদ যাবে", "अभी वाजिब क़र्ज़ जो आप चुकाएँगे, घटा दिए जाएँगे", "Şimdi ödeyeceğiniz vadesi gelmiş borçlar düşülür"],
"z22_debts_now": ["الديون الحالّة", "Debts due now", "Utang jatuh tempo", "واجب الادا قرض", "এখন পরিশোধযোগ্য দেনা", "वाजिब क़र्ज़", "Vadesi gelmiş borçlar"],
"z22_basis": ["النصاب على أساس", "Nisab measured by", "Nisab berdasarkan", "نصاب کی بنیاد", "নিসাবের ভিত্তি", "निसाब की बुनियाद", "Nisab ölçüsü"],
"z22_basis_help": ["نصاب الذهب ٨٥ غرامًا، والفضة ٥٩٥ غرامًا. في النقد يأخذ كثير من أهل العلم بالأقل منهما لأنه أنفع للفقراء.", "The gold nisab is 85 g, the silver 595 g. For cash many scholars take the lower of the two, as it serves the poor better.", "Nisab emas 85 g, perak 595 g. Untuk uang banyak ulama mengambil yang lebih rendah karena lebih bermanfaat bagi fakir.", "سونے کا نصاب 85 گرام اور چاندی کا 595 گرام ہے۔ نقدی میں بہت سے علما کم والا لیتے ہیں کیونکہ وہ فقرا کے لیے زیادہ مفید ہے۔", "সোনার নিসাব ৮৫ গ্রাম, রুপার ৫৯৫ গ্রাম। নগদে অনেক আলেম কমটি নেন, কারণ তা গরিবদের জন্য বেশি উপকারী।", "सोने का निसाब 85 ग्राम और चाँदी का 595 ग्राम है। नक़दी में बहुत से उलमा कम वाला लेते हैं क्योंकि वह फ़क़ीरों के लिए ज़्यादा फ़ायदेमंद है।", "Altın nisabı 85 g, gümüş 595 g. Nakitte birçok âlim fakirlere daha yararlı olduğu için düşük olanı alır."],
"z22_basis_lower": ["الأقل منهما", "The lower of the two", "Yang lebih rendah", "دونوں میں کم", "দুটির কমটি", "दोनों में कम", "Düşük olanı"],
"z22_basis_gold": ["الذهب", "Gold", "Emas", "سونا", "সোনা", "सोना", "Altın"],
"z22_basis_silver": ["الفضة", "Silver", "Perak", "چاندی", "রুপা", "चाँदी", "Gümüş"],
"z22_hawl": ["موعد الحول", "Your zakat year", "Haul zakat Anda", "زکوٰۃ کا سال", "আপনার যাকাতের বছর", "ज़कात का साल", "Zekât yılınız"],
"z22_hawl_help": ["يوم بلغ مالك النصاب بالتاريخ الهجري. تذكّرك نجوى به كل عام.", "The Hijri day your wealth reached the nisab. Najwa reminds you of it each year.", "Hari hijriah harta Anda mencapai nisab. Najwa mengingatkan setiap tahun.", "وہ ہجری دن جب آپ کا مال نصاب کو پہنچا۔ نجوى ہر سال یاد دلائے گا۔", "যে হিজরি দিনে আপনার সম্পদ নিসাবে পৌঁছেছিল। নাজওয়া প্রতি বছর মনে করিয়ে দেবে।", "वह हिजरी दिन जब आपका माल निसाब तक पहुँचा। नजवा हर साल याद दिलाएगा।", "Malınızın nisaba ulaştığı hicri gün. Najwa her yıl hatırlatır."],
"z22_hawl_today": ["اجعل اليوم بداية الحول", "Start the year today", "Mulai haul hari ini", "سال آج سے شروع کریں", "আজ থেকে বছর শুরু", "साल आज से शुरू करें", "Yılı bugün başlat"],
"z22_hawl_on": ["يحين حولك في %1$s %2$s", "Your year comes round on %1$s %2$s", "Haul Anda jatuh pada %1$s %2$s", "آپ کا سال %1$s %2$s کو پورا ہوتا ہے", "আপনার বছর পূর্ণ হয় %1$s %2$s", "आपका साल %1$s %2$s को पूरा होता है", "Yılınız %1$s %2$s tarihinde dolar"],
"z22_hawl_next": ["القادم: %1$s، بعد %2$s يومًا", "Next: %1$s, in %2$s days", "Berikutnya: %1$s, %2$s hari lagi", "اگلا: %1$s، %2$s دن بعد", "পরবর্তী: %1$s, %2$s দিন পর", "अगला: %1$s, %2$s दिन बाद", "Sonraki: %1$s, %2$s gün sonra"],
"z22_hawl_day": ["اليوم من الشهر", "Day of the month", "Tanggal", "مہینے کا دن", "মাসের দিন", "महीने का दिन", "Ayın günü"],
"z22_hawl_reset": ["اجعله اليوم", "Make it today", "Jadikan hari ini", "آج کر دیں", "আজ করুন", "आज कर दें", "Bugün yap"],
"z22_hawl_off": ["إيقاف التذكير", "Turn the reminder off", "Matikan pengingat", "یاد دہانی بند", "স্মরণ বন্ধ", "याद दिलाना बंद", "Hatırlatmayı kapat"],
"z22_hawl_reminder": ["تصلك رسالة صباح ذلك اليوم من كل عام.", "A reminder arrives that morning every year.", "Pengingat datang pagi hari itu setiap tahun.", "ہر سال اس دن صبح یاد دہانی آئے گی۔", "প্রতি বছর সেই দিনের সকালে স্মরণ আসবে।", "हर साल उस दिन सुबह याद दिलाया जाएगा।", "Her yıl o sabah bir hatırlatma gelir."],
"z22_share": ["شارك النتيجة", "Share the result", "Bagikan hasil", "نتیجہ شیئر کریں", "ফলাফল শেয়ার করুন", "नतीजा साझा करें", "Sonucu paylaş"],
"z22_note": ["حساب يُعين ولا يُغني عن سؤال أهل العلم فيما يُشكل عليك. ومن العلماء من يرى غير ذلك في بعض المسائل.", "A help with the sums, not a replacement for asking scholars where you are unsure. Some scholars hold other views on some points.", "Bantuan berhitung, bukan pengganti bertanya kepada ulama bila ragu. Sebagian ulama berpendapat lain dalam beberapa hal.", "حساب میں مدد ہے، شبہ ہو تو اہلِ علم سے پوچھنے کا بدل نہیں۔ بعض مسائل میں بعض علما کی رائے مختلف ہے۔", "হিসাবে সাহায্য, সন্দেহ হলে আলেমদের জিজ্ঞেস করার বিকল্প নয়। কিছু বিষয়ে কিছু আলেমের ভিন্ন মত আছে।", "हिसाब में मदद है, शक हो तो उलमा से पूछने का बदल नहीं। कुछ मसलों में कुछ उलमा की राय अलग है।", "Hesapta yardımcıdır; emin olmadığınızda âlimlere sormanın yerini tutmaz. Bazı konularda farklı görüşler vardır."],
"z22_reminder_title": ["حان حول زكاتك", "Your zakat year has come round", "Haul zakat Anda telah tiba", "آپ کی زکوٰۃ کا سال پورا ہو گیا", "আপনার যাকাতের বছর পূর্ণ হয়েছে", "आपकी ज़कात का साल पूरा हो गया", "Zekât yılınız doldu"],
"z22_reminder_text": ["افتح الحاسبة وأدخل أموالك وأسعار اليوم", "Open the calculator with today's figures and prices", "Buka kalkulator dengan angka dan harga hari ini", "آج کے اعداد اور قیمتوں کے ساتھ حساب کھولیں", "আজকের অঙ্ক ও দাম দিয়ে হিসাব খুলুন", "आज के आँकड़ों और क़ीमतों के साथ हिसाब खोलें", "Bugünkü rakam ve fiyatlarla hesaplayıcıyı açın"],
"z22_hm_1": ["محرم", "Muharram", "Muharram", "محرم", "মুহাররম", "मुहर्रम", "Muharrem"],
"z22_hm_2": ["صفر", "Safar", "Safar", "صفر", "সফর", "सफ़र", "Safer"],
"z22_hm_3": ["ربيع الأول", "Rabi' al-Awwal", "Rabiul Awal", "ربیع الاول", "রবিউল আউয়াল", "रबीउल अव्वल", "Rebiülevvel"],
"z22_hm_4": ["ربيع الآخر", "Rabi' al-Akhir", "Rabiul Akhir", "ربیع الآخر", "রবিউস সানি", "रबीउल आख़िर", "Rebiülahir"],
"z22_hm_5": ["جمادى الأولى", "Jumada al-Ula", "Jumadil Awal", "جمادی الاولیٰ", "জমাদিউল আউয়াল", "जमादिउल ऊला", "Cemaziyelevvel"],
"z22_hm_6": ["جمادى الآخرة", "Jumada al-Akhirah", "Jumadil Akhir", "جمادی الآخرہ", "জমাদিউস সানি", "जमादिउल आख़िरह", "Cemaziyelahir"],
"z22_hm_7": ["رجب", "Rajab", "Rajab", "رجب", "রজব", "रजब", "Recep"],
"z22_hm_8": ["شعبان", "Sha'ban", "Syakban", "شعبان", "শাবান", "शाबान", "Şaban"],
"z22_hm_9": ["رمضان", "Ramadan", "Ramadan", "رمضان", "রমজান", "रमज़ान", "Ramazan"],
"z22_hm_10": ["شوال", "Shawwal", "Syawal", "شوال", "শাওয়াল", "शव्वाल", "Şevval"],
"z22_hm_11": ["ذو القعدة", "Dhu al-Qa'dah", "Zulkaidah", "ذوالقعدہ", "জিলকদ", "ज़ुलक़ादा", "Zilkade"],
"z22_hm_12": ["ذو الحجة", "Dhu al-Hijjah", "Zulhijah", "ذوالحجہ", "জিলহজ", "ज़ुलहिज्जा", "Zilhicce"],
# ── Tafsir ──
"f22_title": ["التفسير المنسوج", "The woven tafsir", "Tafsir terjalin", "بُنی ہوئی تفسیر", "গাঁথা তাফসির", "बुनी हुई तफ़सीर", "Örülmüş tefsir"],
"f22_open": ["افهم الآية: التفسير", "Understand the ayah: tafsir", "Pahami ayat: tafsir", "آیت سمجھیں: تفسیر", "আয়াত বুঝুন: তাফসির", "आयत समझें: तफ़सीर", "Ayeti anla: tefsir"],
"f22_keys": ["مفاتيح الآية", "Keys of the ayah", "Kunci ayat", "آیت کی کنجیاں", "আয়াতের চাবি", "आयत की कुंजियाँ", "Ayetin anahtarları"],
"f22_whole": ["النص كاملًا", "The whole text", "Teks lengkap", "پورا متن", "পুরো লেখা", "पूरा मतन", "Metnin tamamı"],
"f22_missing": ["لا يوجد تفسير لهذه الآية", "No tafsir for this ayah", "Tidak ada tafsir untuk ayat ini", "اس آیت کی تفسیر موجود نہیں", "এই আয়াতের তাফসির নেই", "इस आयत की तफ़सीर मौजूद नहीं", "Bu ayetin tefsiri yok"],
"f22_credit": ["تفسير الجلالين لجلال الدين المحلي وجلال الدين السيوطي، والنص من Tanzil.net. المس عبارة لتضيء في الآية.", "Tafsir al-Jalalayn by Jalal ad-Din al-Mahalli and Jalal ad-Din as-Suyuti; text from Tanzil.net (in Arabic). Touch a phrase to light it in the ayah.", "Tafsir al-Jalalayn oleh Jalaluddin al-Mahalli dan Jalaluddin as-Suyuthi; teks dari Tanzil.net (bahasa Arab). Sentuh frasa untuk menyorotnya di ayat.", "تفسیر جلالین از جلال الدین محلی و جلال الدین سیوطی؛ متن Tanzil.net سے (عربی میں)۔ عبارت چھوئیں تو آیت میں روشن ہو۔", "তাফসিরে জালালাইন, জালালুদ্দিন মহল্লি ও জালালুদ্দিন সুয়ুতি; লেখা Tanzil.net থেকে (আরবিতে)। আয়াতে আলো দিতে বাক্যাংশ ছুঁয়ে দিন।", "तफ़सीर-ए-जलालैन, जलालुद्दीन महल्ली और जलालुद्दीन सुयूती; मतन Tanzil.net से (अरबी में)। आयत में रोशन करने को इबारत छुएँ।", "Celâleyn tefsiri, Celâleddin el-Mahallî ve Celâleddin es-Suyûtî; metin Tanzil.net'ten (Arapça). Ayette parlatmak için bir ifadeye dokunun."],
"f22_source": ["تفسير الجلالين", "Tafsir al-Jalalayn", "Tafsir al-Jalalayn", "تفسیر جلالین", "তাফসিরে জালালাইন", "तफ़सीर-ए-जलालैन", "Celâleyn tefsiri"],
"f22_previous": ["الآية السابقة", "Previous ayah", "Ayat sebelumnya", "پچھلی آیت", "আগের আয়াত", "पिछली आयत", "Önceki ayet"],
"f22_next": ["الآية التالية", "Next ayah", "Ayat berikutnya", "اگلی آیت", "পরের আয়াত", "अगली आयत", "Sonraki ayet"],
"f22_share": ["مشاركة", "Share", "Bagikan", "شیئر", "শেয়ার", "साझा करें", "Paylaş"],
"f22_open_mushaf": ["افتحها في المصحف", "Open it in the mushaf", "Buka di mushaf", "مصحف میں کھولیں", "মুসহাফে খুলুন", "मुसहफ़ में खोलें", "Mushafta aç"],
"f22_ponder": ["تدبّر آية من وردك", "Ponder an ayah from your reading", "Renungkan ayat dari bacaan Anda", "اپنے ورد کی ایک آیت پر تدبر", "আপনার পাঠের একটি আয়াতে চিন্তা", "अपने विर्द की एक आयत पर तदब्बुर", "Okumanızdan bir ayet üzerine tefekkür"],
"f22_understand": ["افهم ما تحفظ", "Understand what you memorise", "Pahami yang dihafal", "جو حفظ کریں اسے سمجھیں", "যা মুখস্থ করছ তা বোঝো", "जो याद करें उसे समझें", "Ezberlediğini anla"],
# ── The circle shared, taught and recorded ──
"c22_send": ["انقل سجلّه إلى هاتف آخر", "Send the record to another phone", "Kirim catatan ke ponsel lain", "ریکارڈ دوسرے فون پر بھیجیں", "রেকর্ড অন্য ফোনে পাঠান", "रिकॉर्ड दूसरे फ़ोन पर भेजें", "Kaydı başka bir telefona gönder"],
"c22_send_help": ["ملف صغير ترسله بأي تطبيق، فيفتحه الأب أو الأم أو المعلم في نجوى ويُدمج مع ما عندهم دون أن يضيع تسميع.", "A small file sent with any app; the other parent or the teacher opens it in Najwa and it is joined with theirs, no session lost.", "Berkas kecil dikirim lewat aplikasi apa pun; orang tua lain atau guru membukanya di Najwa dan digabung tanpa ada setoran hilang.", "ایک چھوٹی فائل جو کسی بھی ایپ سے جائے؛ دوسرا والد یا استاد اسے نجوى میں کھولے تو ان کے ریکارڈ سے مل جائے، کوئی تلاوت ضائع نہ ہو۔", "যেকোনো অ্যাপে পাঠানো ছোট ফাইল; অন্য অভিভাবক বা শিক্ষক নাজওয়ায় খুললে তাদেরটার সঙ্গে মিলে যায়, কোনো শোনানো হারায় না।", "एक छोटी फ़ाइल जो किसी भी ऐप से जाए; दूसरे वालिद या उस्ताद इसे नजवा में खोलें तो उनके रिकॉर्ड से मिल जाए, कोई तिलावत ज़ाया न हो।", "Herhangi bir uygulamayla gönderilen küçük bir dosya; diğer ebeveyn ya da hoca Najwa'da açınca kendi kaydıyla birleşir, hiçbir okuma kaybolmaz."],
"c22_send_text": ["سجلّ حفظ %1$s من حلقة البيت في نجوى. افتحه في نجوى: القرآن ← الحفظ ← استقبل سجلًا.", "%1$s's hifz record from Najwa's family circle. Open it in Najwa: Quran → Hifz → Receive a record.", "Catatan hafalan %1$s dari halaqah keluarga Najwa. Buka di Najwa: Al-Qur'an → Hafalan → Terima catatan.", "نجوى کے گھر حلقے سے %1$s کا حفظ ریکارڈ۔ نجوى میں کھولیں: قرآن ← حفظ ← ریکارڈ وصول کریں۔", "নাজওয়ার পারিবারিক হালাকা থেকে %1$s-এর হিফজ রেকর্ড। নাজওয়ায় খুলুন: কুরআন → হিফজ → রেকর্ড গ্রহণ।", "नजवा के घर हल्क़े से %1$s का हिफ़्ज़ रिकॉर्ड। नजवा में खोलें: क़ुरआन → हिफ़्ज़ → रिकॉर्ड लें।", "Najwa aile halkasından %1$s'in hafızlık kaydı. Najwa'da açın: Kur'an → Hafızlık → Kayıt al."],
"c22_receive": ["استقبل سجلًا من هاتف آخر", "Receive a record from another phone", "Terima catatan dari ponsel lain", "دوسرے فون سے ریکارڈ وصول کریں", "অন্য ফোন থেকে রেকর্ড নিন", "दूसरे फ़ोन से रिकॉर्ड लें", "Başka telefondan kayıt al"],
"c22_received_new": ["أُضيف %1$s إلى الحلقة", "%1$s joined the circle", "%1$s ditambahkan ke halaqah", "%1$s حلقے میں شامل ہوا", "%1$s হালাকায় যুক্ত হলো", "%1$s हल्क़े में शामिल हुआ", "%1$s halkaya eklendi"],
"c22_received_joined": ["دُمج سجلّ %1$s مع ما عندك", "%1$s's record was joined with yours", "Catatan %1$s digabung dengan milik Anda", "%1$s کا ریکارڈ آپ کے ریکارڈ سے مل گیا", "%1$s-এর রেকর্ড আপনারটার সঙ্গে মিলল", "%1$s का रिकॉर्ड आपके रिकॉर्ड से मिल गया", "%1$s'in kaydı sizinkiyle birleştirildi"],
"c22_bad_file": ["هذا الملف ليس سجلّ حفظ من نجوى", "This file is not a Najwa hifz record", "Berkas ini bukan catatan hafalan Najwa", "یہ فائل نجوى کا حفظ ریکارڈ نہیں", "এই ফাইলটি নাজওয়ার হিফজ রেকর্ড নয়", "यह फ़ाइल नजवा का हिफ़्ज़ रिकॉर्ड नहीं", "Bu dosya bir Najwa hafızlık kaydı değil"],
"c22_view_family": ["البيت", "Family", "Keluarga", "گھر", "পরিবার", "घर", "Aile"],
"c22_view_teacher": ["وضع المعلّم", "Teacher mode", "Mode guru", "استاد موڈ", "শিক্ষক মোড", "उस्ताद मोड", "Hoca modu"],
"c22_due_reviews": ["%1$d مراجعة", "%1$d reviews", "%1$d murajaah", "%1$d دہرائی", "%1$d পুনরাবৃত্তি", "%1$d दोहराई", "%1$d tekrar"],
"c22_nothing_due": ["لا مراجعة اليوم", "No review today", "Tidak ada murajaah hari ini", "آج دہرائی نہیں", "আজ পুনরাবৃত্তি নেই", "आज दोहराई नहीं", "Bugün tekrar yok"],
"c22_wants_new": ["صفحة جديدة", "a new page", "halaman baru", "نیا صفحہ", "নতুন পৃষ্ঠা", "नया सफ़्हा", "yeni sayfa"],
"c22_memorized": ["%1$d صفحة محفوظة", "%1$d pages memorized", "%1$d halaman dihafal", "%1$d صفحے حفظ", "%1$d পৃষ্ঠা মুখস্থ", "%1$d सफ़्हे याद", "%1$d sayfa ezber"],
"c22_late_days": ["متأخر %1$d يوم", "%1$d days late", "terlambat %1$d hari", "%1$d دن تاخیر", "%1$d দিন দেরি", "%1$d दिन देर", "%1$d gün gecikti"],
"c22_circle_report": ["تقرير الحلقة لهذا الأسبوع", "This week's circle report", "Laporan halaqah pekan ini", "اس ہفتے حلقے کی رپورٹ", "এই সপ্তাহের হালাকা প্রতিবেদন", "इस हफ़्ते हल्क़े की रिपोर्ट", "Bu haftanın halka raporu"],
"c22_report_title": ["تقرير حلقة التحفيظ لهذا الأسبوع", "The hifz circle's report for this week", "Laporan halaqah hafalan pekan ini", "حفظ حلقے کی اس ہفتے کی رپورٹ", "এই সপ্তাহের হিফজ হালাকার প্রতিবেদন", "हिफ़्ज़ हल्क़े की इस हफ़्ते की रिपोर्ट", "Hafızlık halkasının bu haftaki raporu"],
"c22_report_line": ["%1$s صفحات جديدة، %2$s مراجعة، %3$s وصل، المعدل %4$s، المحفوظ %5$s صفحة، حضر %6$s أيام", "%1$s new pages, %2$s reviews, %3$s links, average %4$s, %5$s pages memorized, %6$s days", "%1$s halaman baru, %2$s murajaah, %3$s sambung, rata-rata %4$s, %5$s halaman hafal, %6$s hari", "%1$s نئے صفحے، %2$s دہرائی، %3$s ربط، اوسط %4$s، %5$s صفحے حفظ، %6$s دن", "%1$s নতুন পৃষ্ঠা, %2$s পুনরাবৃত্তি, %3$s সংযোগ, গড় %4$s, %5$s পৃষ্ঠা মুখস্থ, %6$s দিন", "%1$s नए सफ़्हे, %2$s दोहराई, %3$s जोड़, औसत %4$s, %5$s सफ़्हे याद, %6$s दिन", "%1$s yeni sayfa, %2$s tekrar, %3$s bağlama, ortalama %4$s, %5$s sayfa ezber, %6$s gün"],
"c22_report_footer": ["حلقة البيت · نجوى", "Family circle · Najwa", "Halaqah keluarga · Najwa", "گھر کا حلقہ · نجوى", "পারিবারিক হালাকা · নাজওয়া", "घर का हल्क़ा · नजवा", "Aile halkası · Najwa"],
"c22_record": ["● سجّل التسميع", "● Record", "● Rekam", "● ریکارڈ", "● রেকর্ড", "● रिकॉर्ड", "● Kaydet"],
"c22_recording": ["■ إيقاف %1$d:%2$02d", "■ Stop %1$d:%2$02d", "■ Berhenti %1$d:%2$02d", "■ روکیں %1$d:%2$02d", "■ থামান %1$d:%2$02d", "■ रोकें %1$d:%2$02d", "■ Durdur %1$d:%2$02d"],
"c22_saved": ["✓ حُفظ التسجيل", "✓ Saved", "✓ Tersimpan", "✓ محفوظ", "✓ সংরক্ষিত", "✓ सहेजा गया", "✓ Kaydedildi"],
"c22_recordings": ["تسجيلات التسميع", "Recorded recitations", "Rekaman setoran", "تلاوت کی ریکارڈنگ", "শোনানোর রেকর্ডিং", "तिलावत की रिकॉर्डिंग", "Kayıtlı okumalar"],
"c22_seconds": ["%1$d ثانية", "%1$d s", "%1$d dtk", "%1$d سیکنڈ", "%1$d সেকেন্ড", "%1$d सेकंड", "%1$d sn"],
"c22_recordings_private": ["التسجيلات على هذا الهاتف فقط: لا تُرسل ولا تدخل النسخة الاحتياطية، ويُبقى آخر ٣٠ تسجيلًا لكل طفل.", "Recordings stay on this phone only: never sent, not in backups; the last 30 per child are kept.", "Rekaman hanya di ponsel ini: tidak dikirim, tidak dicadangkan; 30 terakhir per anak disimpan.", "ریکارڈنگ صرف اسی فون پر: نہ بھیجی جاتی ہے نہ بیک اپ میں؛ ہر بچے کی آخری 30 رکھی جاتی ہیں۔", "রেকর্ডিং শুধু এই ফোনে: পাঠানো হয় না, ব্যাকআপে নেই; প্রতি শিশুর শেষ ৩০টি রাখা হয়।", "रिकॉर्डिंग सिर्फ़ इसी फ़ोन पर: न भेजी जाती है न बैकअप में; हर बच्चे की आख़िरी 30 रखी जाती हैं।", "Kayıtlar yalnız bu telefonda: gönderilmez, yedeğe girmez; her çocuk için son 30 kayıt tutulur."],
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
        lines = ['<?xml version="1.0" encoding="utf-8"?>', "<!-- Najwa 1.12: generated by scripts/gen_release_22_strings.py -->", "<resources>"]
        for key, values in S.items():
            assert len(values) == 7, key
            lines.append(f'    <string name="{key}">{esc(values[i])}</string>')
        lines.append("</resources>")
        with open(os.path.join(folder, "release_22_strings.xml"), "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
    print("wrote", len(S), "strings for", len(LANGS), "languages")
