#!/usr/bin/env python3
"""What a widget looks like in the phone's own list, before it is placed: the live layout with an example day written in it, in the
seven languages. Run it after a live widget layout changes.

    python scripts/gen_widget_previews.py
"""
import pathlib
import re

RES = pathlib.Path(__file__).resolve().parents[1] / "app/src/main/res"
FOLDERS = ["values", "values-en", "values-in", "values-ur", "values-bn", "values-hi", "values-tr"]


def same(ar, other):
    return [ar] + [other] * 6


# The example day. Only what has numbers or a name in it is written here; every other word is one Najwa already says.
WORDS = {
    "pv_time_0": same("٥:١٩ ص", "5:19"), "pv_time_1": same("١٢:٠٨ م", "12:08"), "pv_time_2": same("٣:١٦ م", "15:16"),
    "pv_time_3": same("٥:٣٧ م", "17:37"), "pv_time_4": same("٧:٠٧ م", "19:07"), "pv_left": same("١:٢٤:٠٥", "1:24:05"), "pv_soon": same("٣:٢٨", "3:28"),
    "pv_n_quran": same("١٬٣٩٠", "1,390"), "pv_n_adhkar": same("٧٬٧٩٠", "7,790"), "pv_n_prayers": same("٥٬٥٦٠", "5,560"), "pv_n_hasanat": same("١٬٢٥٠", "1,250"),
    "pv_count": same("٢١", "21"), "pv_done": same("٣/٥", "3/5"),
    "pv_city": ["مكة المكرمة", "Makkah", "Makkah", "مکہ مکرمہ", "মক্কা", "मक्का", "Mekke"],
    "pv_hijri": ["١٧ جمادى الآخرة", "17 Jumada II", "17 Jumadil Akhir", "17 جمادی الثانی", "17 জমাদিউস সানি", "17 जुमादा अल-सानी", "17 Cemaziyelahir"],
    "pv_wird": ["٨ من ٢١", "8 of 21", "8 dari 21", "21 میں سے 8", "21-এর মধ্যে 8", "21 में से 8", "8 / 21"],
    "pv_wird_left": ["بقي ١٣ صفحة", "13 pages left", "Sisa 13 halaman", "13 صفحات باقی", "13 পৃষ্ঠা বাকি", "13 पृष्ठ बाकी", "13 sayfa kaldı"],
    "pv_prayed": ["٢ من ٥", "2 of 5", "2 dari 5", "5 میں سے 2", "5-এর মধ্যে 2", "5 में से 2", "2 / 5"],
    "pv_dhikr_left": ["بقي ١٣ ذكرًا", "13 adhkar left", "Sisa 13 zikir", "13 اذکار باقی", "13টি জিকির বাকি", "13 अज़कार बाकी", "13 zikir kaldı"],
    "pv_dhikr_day": ["١٢ ذكرًا", "12 adhkar", "12 zikir", "12 اذکار", "12টি জিকির", "12 अज़कार", "12 zikir"],
    "pv_where": ["الجزء ٢ · صفحة ٢٤", "Juz 2 · Page 24", "Juz 2 · Halaman 24", "پارہ 2 · صفحہ 24", "পারা 2 · পৃষ্ঠা 24", "पारा 2 · पृष्ठ 24", "2. cüz · 24. sayfa"],
    "pv_of": ["من ٣٣", "of 33", "dari 33", "33 میں سے", "33-এর মধ্যে", "33 में से", "/ 33"],
}
PRAYERS = ["fajr", "dhuhr", "asr", "maghrib", "isha"]
TIMES = {f"widget_p{i}_name": f"@string/en_prayer_{q}" for i, q in enumerate(PRAYERS)}
TIMES.update({f"widget_p{i}_time": f"@string/pv_time_{i}" for i in range(5)})
NEXT = {"widget_phase": "@string/system_next", "widget_prayer": "@string/en_prayer_asr", "widget_time": "@string/pv_time_2", "widget_countdown_label": "@string/system_to_adhan",
        "widget_countdown": "@string/pv_left", "widget_city": "@string/pv_city", "widget_hijri": "@string/pv_hijri", "widget_brand": "@string/en_app_name"}
LOG = {"log_title": "@string/widget_log_title", "log_count": "@string/pv_done", "log_footer": "@string/widget_log_hint"}
LOG.update({f"name_{i}": f"@string/en_prayer_{q}" for i, q in enumerate(PRAYERS)})
LOG.update({"mark_0": "✓✓", "mark_1": "✓", "mark_2": "✓"})
MARKS = {"mark_0": "log_cell_jamaah", "mark_1": "log_cell_done", "mark_2": "log_cell_done", "mark_3": "log_cell_now"}
# The live layout, and what stands in its places.
SHEETS = {
    "prayer_widget_large": {**NEXT, **TIMES}, "prayer_widget_list": {**NEXT, **TIMES}, "prayer_widget_minimal": NEXT, "prayer_log_widget": LOG,
    "quran_widget": {"quran_label": "@string/mushaf_khatma_mark", "quran_surah": "سورة البقرة", "quran_where": "@string/pv_where", "quran_note": "@string/pv_wird_left"},
    "tasbeeh_widget": {"tasbeeh_phrase": "سُبْحَانَ اللَّهِ", "tasbeeh_count": "@string/pv_count", "tasbeeh_target": "@string/pv_of", "tasbeeh_open": "@string/widget_tasbeeh_open"},
}
BARS = {"widget_progress": 60, "quran_bar": 380}
# Previews drawn by hand: their fixed Arabic words become the same words in every language.
FIXED = {
    "نجوى": "@string/en_app_name", "العصر": "@string/en_prayer_asr", "الفجر": "@string/en_prayer_fajr", "الظهر": "@string/en_prayer_dhuhr", "المغرب": "@string/en_prayer_maghrib",
    "العشاء": "@string/en_prayer_isha", "الصلاة القادمة": "@string/system_next", "إلى الأذان": "@string/system_to_adhan", "وِرد اليوم": "@string/day_wird_title",
    "القرآن": "@string/day_src_quran", "الأذكار": "@string/day_src_adhkar", "الصلوات": "@string/day_src_prayers", "صلوات اليوم": "@string/day_prayers_title",
    "المساء": "@string/adhkar_evening", "أذكار اليوم": "@string/day_adhkar_today",
}
FIXED.update({v[0]: "@string/" + k for k, v in WORDS.items()})


def element(text, name):
    """The tag that carries this id."""
    m = re.search(r'<\w+(?:[^<>"]|"[^"]*")*android:id="@\+id/' + name + r'"(?:[^<>"]|"[^"]*")*>', text)
    return m and m.group(0)


def put(tag, key, value):
    if re.search(r'android:' + key + r'="[^"]*"', tag):
        return re.sub(r'android:' + key + r'="[^"]*"', lambda _: f'android:{key}="{value}"', tag, count=1)
    return re.sub(r'\s*(/?>)$', lambda m: f' android:{key}="{value}" ' + m.group(1).strip(), tag)


def write(path, text):
    path.write_text(text, encoding="utf-8", newline="\n")


for live, words in SHEETS.items():
    text = (RES / "layout" / f"{live}.xml").read_text(encoding="utf-8")
    # A counter that is not running shows zeros: here its time is only written.
    text = re.sub(r"<Chronometer\b", "<TextView", text).replace(' android:countDown="true"', "").replace("</Chronometer>", "</TextView>")
    for name, value in words.items():
        tag = element(text, name)
        if tag:
            text = text.replace(tag, put(tag, "text", value), 1)
    for name, back in MARKS.items() if live == "prayer_log_widget" else ():
        tag = element(text, name)
        text = text.replace(tag, put(tag, "background", "@drawable/" + back), 1)
    for name, part in BARS.items():
        tag = element(text, name)
        if tag:
            text = text.replace(tag, put(tag, "progress", part), 1)
    head, rest = text.split("\n", 1) if text.startswith("<?xml") else ("", text)
    write(RES / "layout" / f"{live}_preview.xml", (head + "\n" if head else "") + "<!-- Written by scripts/gen_widget_previews.py from " + live + ".xml -->\n" + rest)
    for info in [*RES.glob("xml*/*widget*info.xml")]:
        s = info.read_text(encoding="utf-8")
        t = s.replace(f'android:previewLayout="@layout/{live}"', f'android:previewLayout="@layout/{live}_preview"')
        if s != t:
            write(info, t)
for path in RES.glob("layout/*_widget*preview*.xml"):
    if path.stem[:-8] in SHEETS:
        continue
    s = path.read_text(encoding="utf-8")
    t = re.sub(r'android:text="([^"@]+)"', lambda m: f'android:text="{FIXED.get(m[1], m[1])}"', s)
    if s != t:
        write(path, t)
for i, folder in enumerate(FOLDERS):
    rows = "".join(f'    <string name="{k}">{v[i]}</string>\n' for k, v in WORDS.items())
    write(RES / folder / "widget_previews.xml", "<!-- Written by scripts/gen_widget_previews.py -->\n<resources>\n" + rows + "</resources>\n")
print("previews", len(SHEETS), "words", len(WORDS))
