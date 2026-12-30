# المساهمة في نجوى · Contributing to Najwa

<div dir="rtl">

شكرًا لوقتك. لا تحتاج إلى معرفة بالبرمجة لتساعد: ملاحظة واضحة عن وقت أو كلمة تكفي. افتح [بلاغًا](https://github.com/taroq4-2/Najwa/issues/new/choose) أو اكتب إلى [contact@os73.com](mailto:contact@os73.com).

### وقت صلاة غير صحيح

تحقق أولًا من المدينة وطريقة الحساب والمذهب في العصر ودقائق التعديل. فإن بقي الفرق فأخبرنا بـ:

- المدينة والدولة والتاريخ.
- طريقة الحساب، وما عدّلته من دقائق.
- الوقت الذي يعرضه نجوى، والوقت الصحيح، ورابط التقويم الرسمي أو صورته.

اسم المدينة يكفي، فلا ترسل عنوانك.

### خطأ في نص أو مرجع

اذكر مكان النص في التطبيق، والخطأ، وصوابه، ومصدره: الكتاب والجزء والصفحة، أو رقم الحديث. لا نغيّر نصًا دينيًا بلا مصدر. وأدلة الحسنات في [`docs/worship/EVIDENCE.md`](docs/worship/EVIDENCE.md).

### تصحيح ترجمة

اذكر اللغة والجملة كما تظهر واقتراحك. وإن أردت التعديل بنفسك:

- أندرويد: `app/src/main/res/values-*/`، ثم شغّل `python scripts/check_texts.py`.
- iPhone: `ios/Najwa/Shared/*.lproj/Localizable.strings`، ثم شغّل `python ios/strings/check_keys.py`.

إن كانت الجملة في التطبيقين فعدّلها فيهما معًا، وأبقِ الرموز مثل `%1$d` و`%@` كما هي.

### تعديل في الشيفرة

1. للتغيير الكبير افتح بلاغًا أولًا لنتفق على الفكرة.
2. اجعل كل طلب دمج لأمر واحد، وأضف اختبارًا لما تغيّره.
3. شغّل الاختبارات. وإن غيّرت حساب المواقيت فغيّره في Kotlin وSwift معًا، وحدّث المواقيت المرجعية.

### قواعد لا نتجاوزها

- لا إذن إنترنت في تطبيق أندرويد، ولا اتصال بخادم في تطبيق iPhone.
- لا إعلانات ولا أدوات تتبع أو تحليل.
- لا نص دينيًا بلا مصدر.
- لا مادة لا تملك حق نشرها.

تُنشر مساهمتك برخصة المشروع [Apache-2.0](LICENSE).

</div>

---

Thank you for your time. You do not need to write code to help: a clear note about a time or a word is enough. Open an [issue](https://github.com/taroq4-2/Najwa/issues/new/choose) or write to [contact@os73.com](mailto:contact@os73.com).

### A wrong prayer time

First check the city, the calculation method, the asr school and your minute adjustments. If the difference is still there, tell us:

- The city, country and date.
- The calculation method, and any minutes you adjusted.
- The time Najwa shows, the correct time, and a link to the official timetable or a picture of it.

The city's name is enough. Please do not send your address.

### A mistake in a text or reference

Say where the text is in the app, what is wrong, what it should be, and the source: book, volume and page, or hadith number. We do not change a religious text without a source. The evidence for hasanat is in [`docs/worship/EVIDENCE.md`](docs/worship/EVIDENCE.md).

### A translation fix

Give the language, the sentence as it appears, and your suggestion. To make the change yourself:

- Android: edit `app/src/main/res/values-*/`, then run `python scripts/check_texts.py`.
- iPhone: edit `ios/Najwa/Shared/*.lproj/Localizable.strings`, then run `python ios/strings/check_keys.py`.

If the sentence is in both apps, change it in both. Leave placeholders such as `%1$d` and `%@` as they are.

### A code change

1. For a large change, open an issue first so we can agree on the idea.
2. Keep each pull request to one thing, and add a test for what you change.
3. Run the tests. If you change how prayer times are calculated, change both the Kotlin and the Swift code and update the reference times.

```sh
# Android
export NAJWA_TEST_TMP="$PWD/build/test-tmp"
./gradlew -PplatformTests=true :core:test :app:testDebugUnitTest :app:lintRelease

# iPhone (macOS)
swift test --package-path ios/NajwaCore

# المواقيت المرجعية · Reference times
./gradlew :core:test --tests '*GoldenExportTest*' "-Pnajwa.golden=$PWD/ios/NajwaCore/Tests/NajwaCoreTests/Resources/golden.json"
```

### Rules we keep

- No internet permission in the Android app, and no server connection in the iPhone app.
- No ads, trackers or analytics.
- No religious text without a source.
- Nothing you do not have the right to publish.

Your contribution is published under the project's [Apache-2.0](LICENSE) licence.
