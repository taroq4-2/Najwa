# الحسنات المرجوّة: القواعد وأدلتها · Hoped-for hasanat: the rules and their evidence

<div dir="rtl">

كل رقم في نجوى رجاءٌ مستند إلى النصوص وإلى ما سجّلته أنت، وليس حسابًا لأجر أحد عند الله. ولا يُضرب كل ذكر في عشر حسنات، ولا تُحوَّل المغفرة ولا الحفظ ولا الدرجات إلى حسنات.

</div>

Every figure in Najwa is a hope based on the texts and on what the person recorded, not a measure of anyone's reward with Allah. There is no general ten-for-everything multiplier, and forgiveness, protection and degrees are never turned into hasanat.

The rules in code: [`WorshipCatalog.kt`](../../core/src/main/kotlin/org/najwa/core/WorshipCatalog.kt) (Android) and [`Worship.swift`](../../ios/NajwaCore/Sources/NajwaCore/Worship.swift) (iPhone).

## Rules

Model fields:

- **Required** is the repetitions in one sitting. 99 of a required 100 never qualifies.
- **Window**:
  - `DAY` rules count at most once a day.
  - `MORNING`, `EVENING` and `BEFORE_SLEEP` rules count at most once.
  - `AFTER_PRAYER` rules count up to five times.
- **Relation `ANY`** means the text says "or", so no number is added.

| Id | Action | Required | Window | Outcomes | Evidence |
| :--- | :--- | ---: | :--- | :--- | :--- |
| `quran.letters` | each confirmed Quran letter | 1 | any | HASANAT 10 per letter | الترمذي 2910 |
| `prayer.five` | each prayer marked prayed | 1 | any | EXPIATION (condition: major sins avoided) | مسلم 233 |
| `prayer.jamaah` | prayer marked "in congregation" | 1 | any | VIRTUE (27 degrees, not hasanat) | البخاري 645، مسلم 650 |
| `dhikr.tasbih_bihamdihi.100` | سبحان الله وبحمده | 100 | day | EXPIATION (no number) | البخاري 6405، مسلم 2691 |
| `dhikr.tahlil.100` | full tahlil | 100 | day | HASANAT 100 + EXPIATION 100 (shown, never summed) + PROTECTION + VIRTUE (ALL) | البخاري 3293، مسلم 2691 |
| `dhikr.tahlil.10` | full tahlil | 10 | day | VIRTUE (four souls freed) | مسلم 2693 |
| `dhikr.tasbih.100` | سبحان الله | 100 | day | HASANAT 1000 **or** EXPIATION 1000 (ANY, never summed) | مسلم 2698 |
| `routine.after_prayer.100` | 33 + 33 + 33 and the closing tahlil | 1 | after prayer | EXPIATION | مسلم 597 |
| `dhikr.salawat` | blessings upon the Prophet ﷺ | 1 | any | VIRTUE (ten blessings, not hasanat) | مسلم 408 |
| `dhikr.kursi.sleep` | Ayat al-Kursi (sleep adhkar) | 1 | before sleep | PROTECTION | البخاري 2311 |
| `dhikr.muawwidhat.morning` / `.evening` | Al-Ikhlas, Al-Falaq and An-Nas | 3 | morning / evening | PROTECTION | أبو داود 5082، الترمذي 3575 |
| `dhikr.bismillah.morning` / `.evening` | بسم الله الذي لا يضر | 3 | morning / evening | PROTECTION | أبو داود 5088، الترمذي 3388 |
| `dhikr.kalimat.evening` | أعوذ بكلمات الله التامات | 1 | evening | PROTECTION | مسلم 2709 |
| `dhikr.sayyid_istighfar.morning` / `.evening` | Sayyid al-istighfar | 1 | morning / evening | VIRTUE | البخاري 6306 |
| `prayer.fatihah` | al-Fatihah in the rak'ahs of each prayer marked prayed (139 letters a rak'ah; Friday noon counts two) | 1 | any | HASANAT 10 per letter | الترمذي 2910، البخاري 756 |
| `dhikr.sleep.hundred` | 33 tasbih, 33 tahmid, 34 takbir in the sleep adhkar | 1 | before sleep | HASANAT 1000 | أبو داود 5065، الترمذي 3410 |
| `dhikr.tahlil.morning` | full tahlil in the morning adhkar | 1 | morning | HASANAT 10 + EXPIATION 10 + PROTECTION + VIRTUE | أبو داود 5077 |

`quran.letters` also counts the Quran passages completed as adhkar (Ayat al-Kursi, the last two verses of al-Baqarah, al-Ikhlas, al-Falaq and an-Nas), with the letters of the bundled mushaf and without the basmalah headings. How letters are counted: [QURAN_LETTERS.md](QURAN_LETTERS.md).

The "100 sins erased" of the tahlil narration appears only in the evidence wording; the expiation indicator counts recorded actions, not sins. Totals are always worked out again from the stored records.
