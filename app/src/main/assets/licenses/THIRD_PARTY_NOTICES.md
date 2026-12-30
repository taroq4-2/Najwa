# Najwa third-party notices

This notice covers the 80 external artifacts in the resolved application runtime graph listed on 2026-12-30, plus the packaged fonts (Noto Sans Arabic, Noto Naskh Arabic, Amiri, Markazi Text) and the King Fahd Complex Hafs font and text. Dependencies may be reduced by the release code shrinker; this notice deliberately retains their attributions. The internal `Najwa:core` module is application code and is not a third-party dependency.

License texts are packaged with the application in `assets/licenses/`: `Apache-2.0.txt`, `Boost-1.0.txt`, `Noto-OFL.txt`, `NotoNaskhArabic-OFL.txt`, `Amiri-OFL.txt`, `MarkaziText-OFL.txt` and `KFGQPC-Hafs-font.txt`. This notice is included there as `THIRD_PARTY_NOTICES.md`. These third-party licenses do not assign a license to Najwa's own source code, logo, or other original materials.

## AndroidX, Jetpack Compose, and Material components

The Android Open Source Project and the respective component contributors.

License: Apache License 2.0. Exact artifact versions appear in the inventory below. License declarations were checked against the cached published POMs; the complete Apache terms were copied verbatim from `androidx.core:core:1.15.0`, entry `META-INF/androidx/core/core/LICENSE.txt`. The identical text also occurs in `core-ktx:1.15.0`.

The graphics-path native source includes Android Open Source Project path/math code and Filament math headers under Apache-2.0. Credits include Copyright 2022 The Android Open Source Project; Copyright (C) 2006 The Android Open Source Project; and Copyright 2013 The Android Open Source Project. Its Android/Skia platform interaction does not by itself mean the complete Skia engine is distributed inside this application.

Source: https://github.com/androidx/androidx

## Kotlin standard library 2.1.21

Copyright 2010-2024 JetBrains s.r.o. and Kotlin Programming Language contributors.

License: Apache License 2.0. The upstream attribution inventory identifies these embedded JVM/common contributions:

- Collection code derived from GWT, Copyright 2007-08 Google Inc. (Apache-2.0).
- Unsigned JVM utilities derived from Guava's UnsignedLongs, Copyright 2011 The Guava Authors (Apache-2.0).
- JVM mathematical functions derived from Boost special math functions, Copyright Eric Ford & Hubert Holin 2001 (Boost Software License 1.0, included as `Boost-1.0.txt`).

Sources: https://github.com/JetBrains/kotlin/blob/v2.1.21/license/COPYRIGHT.txt and https://github.com/JetBrains/kotlin/blob/v2.1.21/license/README.md

## kotlinx.coroutines 1.10.2

Copyright 2000-2020 JetBrains s.r.o. and Kotlin Programming Language contributors.

License: Apache License 2.0. This is the copyright wording carried in the upstream 1.9.0 license; its dates have not been altered to match the app release date.

Source: https://github.com/Kotlin/kotlinx.coroutines/blob/1.9.0/LICENSE.txt

## ZXing core 3.5.3

The ZXing authors. License: Apache License 2.0, as declared by the published `com.google.zxing:core:3.5.3` POM. Used to draw QR codes on the phone.

Source: https://github.com/zxing/zxing

## JetBrains Java annotations 23.0.0

JetBrains s.r.o. and contributors. License: Apache License 2.0, as declared by the published `org.jetbrains:annotations:23.0.0` POM.

Source: https://github.com/JetBrains/java-annotations

## Guava ListenableFuture 1.0

Copyright (C) 2007 The Guava Authors.

License: Apache License 2.0. The artifact inherits its license from `com.google.guava:guava-parent:26.0-android`; the complete Guava library is not an additional runtime artifact in this graph.

Source: https://github.com/google/guava/blob/v26.0/guava/src/com/google/common/util/concurrent/ListenableFuture.java

## Noto Sans Arabic, version 2.010

Copyright 2022 The Noto Project Authors (https://github.com/notofonts/arabic)

License: SIL Open Font License 1.1. The full copyright and license are in `Noto-OFL.txt`. The regular and bold TTF name tables both declare this copyright, version 2.010, and OFL 1.1. Font files: `noto_sans_arabic_regular.ttf` and `noto_sans_arabic_bold.ttf`.

Modified copies: `najwa_page_regular.ttf` and `najwa_page_bold.ttf` are the same two fonts with only their vertical line metrics changed by Najwa (ascent, descent and line gap); every glyph is as published. They are under the same SIL OFL 1.1, whose files declare no Reserved Font Name.

## King Fahd Glorious Quran Printing Complex (KFGQPC): Hafs font and Quran text

The mushaf reader is set in the Complex's Hafs font (version 3.0, `KFGQPC Hafs V30.ttf`, packaged unchanged as `kfgqpc_hafs.ttf`) and shows the Complex's Hafs text from the certified document in the same package (`assets/quran/quran-hafs.txt`, text unchanged; each verse's end mark is kept in its own field). Source: https://qurancomplex.gov.sa/fonts/hafs (hafs-3.0.zip, SHA-256 DB6329E457B912E012160EC1EAA5CF15BD2116F47EA0F466A6C8951EA5F95C29). Property of the King Fahd Glorious Quran Printing Complex, all rights reserved; used in Najwa with the Complex's permission, held by the developer. The licence written inside the font file is in `KFGQPC-Hafs-font.txt`.

## GeoNames

The offline places catalog is derived from GeoNames country dumps, under Creative Commons Attribution 4.0. Najwa filters populated places, derives display names and search aliases, and sorts by population. Data refreshed 2026-11-08.

The world extension uses the GeoNames [cities500 export and first-level administrative areas](https://download.geonames.org/export/dump/), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Najwa selected useful aliases, added region labels and split the export by country or territory. World data fetched 2026-11-11.

The Arabic names of 291 larger places in the Arab countries, which the export writes in Latin letters only, were added by Najwa (`assets/cities-ar.tsv`).

Source: https://www.geonames.org/export/ · https://creativecommons.org/licenses/by/4.0/

## Tanzil Quran metadata

The mushaf's page, surah and juz index (`assets/quran/index.txt`) is derived from the Tanzil Quran metadata, Copyright (C) 2008-2009 Tanzil.info, under [Creative Commons Attribution 3.0](https://creativecommons.org/licenses/by/3.0/); the derived file holds only numbers and surah names. The Quran text itself is the King Fahd Complex text above. The reading tracker's letter counts (`assets/quran/page_letters.txt`) are counted from that text with `scripts/build_kfgqpc_assets.py`.

## Tafsir al-Jalalayn

The tafsir text (`assets/quran/tafsir-jalalayn.txt`) comes from [Tanzil.net](https://tanzil.net/trans/), offered there for non-commercial use. Najwa corrected letters mistyped inside the Quran phrases it quotes, by the King Fahd Complex text above.

## Resolved external runtime artifacts

All coordinates below declare Apache-2.0 directly or through the Guava parent POM. Kotlin's embedded Boost attribution is additionally covered above.

| Coordinate | License |
| --- | --- |
| `androidx.activity:activity-compose:1.10.1` | Apache-2.0 |
| `androidx.activity:activity-ktx:1.10.1` | Apache-2.0 |
| `androidx.activity:activity:1.10.1` | Apache-2.0 |
| `androidx.annotation:annotation-experimental:1.4.1` | Apache-2.0 |
| `androidx.annotation:annotation-jvm:1.8.1` | Apache-2.0 |
| `androidx.annotation:annotation:1.8.1` | Apache-2.0 |
| `androidx.arch.core:core-common:2.2.0` | Apache-2.0 |
| `androidx.arch.core:core-runtime:2.2.0` | Apache-2.0 |
| `androidx.autofill:autofill:1.0.0` | Apache-2.0 |
| `androidx.collection:collection-jvm:1.4.4` | Apache-2.0 |
| `androidx.collection:collection-ktx:1.4.4` | Apache-2.0 |
| `androidx.collection:collection:1.4.4` | Apache-2.0 |
| `androidx.compose.animation:animation-android:1.7.5` | Apache-2.0 |
| `androidx.compose.animation:animation-core-android:1.7.5` | Apache-2.0 |
| `androidx.compose.animation:animation-core:1.7.5` | Apache-2.0 |
| `androidx.compose.animation:animation:1.7.5` | Apache-2.0 |
| `androidx.compose.foundation:foundation-android:1.7.5` | Apache-2.0 |
| `androidx.compose.foundation:foundation-layout-android:1.7.5` | Apache-2.0 |
| `androidx.compose.foundation:foundation-layout:1.7.5` | Apache-2.0 |
| `androidx.compose.foundation:foundation:1.7.5` | Apache-2.0 |
| `androidx.compose.material3:material3-android:1.3.1` | Apache-2.0 |
| `androidx.compose.material3:material3:1.3.1` | Apache-2.0 |
| `androidx.compose.material:material-icons-core-android:1.7.5` | Apache-2.0 |
| `androidx.compose.material:material-icons-core:1.7.5` | Apache-2.0 |
| `androidx.compose.material:material-ripple-android:1.7.5` | Apache-2.0 |
| `androidx.compose.material:material-ripple:1.7.5` | Apache-2.0 |
| `androidx.compose.runtime:runtime-android:1.7.5` | Apache-2.0 |
| `androidx.compose.runtime:runtime-saveable-android:1.7.5` | Apache-2.0 |
| `androidx.compose.runtime:runtime-saveable:1.7.5` | Apache-2.0 |
| `androidx.compose.runtime:runtime:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-android:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-geometry-android:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-geometry:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-graphics-android:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-graphics:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-text-android:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-text:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-unit-android:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-unit:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-util-android:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui-util:1.7.5` | Apache-2.0 |
| `androidx.compose.ui:ui:1.7.5` | Apache-2.0 |
| `androidx.concurrent:concurrent-futures:1.1.0` | Apache-2.0 |
| `androidx.core:core-ktx:1.16.0` | Apache-2.0 |
| `androidx.core:core-viewtree:1.0.0` | Apache-2.0 |
| `androidx.core:core:1.16.0` | Apache-2.0 |
| `androidx.customview:customview-poolingcontainer:1.0.0` | Apache-2.0 |
| `androidx.emoji2:emoji2:1.3.0` | Apache-2.0 |
| `androidx.graphics:graphics-path:1.0.1` | Apache-2.0 |
| `androidx.interpolator:interpolator:1.0.0` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-common-java8:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-common-jvm:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-common:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-livedata-core:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-process:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-runtime-android:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-runtime-compose-android:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-runtime-compose:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-runtime-ktx-android:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-runtime-ktx:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-runtime:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-viewmodel-android:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-viewmodel-ktx:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-viewmodel-savedstate:2.8.3` | Apache-2.0 |
| `androidx.lifecycle:lifecycle-viewmodel:2.8.3` | Apache-2.0 |
| `androidx.profileinstaller:profileinstaller:1.4.0` | Apache-2.0 |
| `androidx.savedstate:savedstate-ktx:1.2.1` | Apache-2.0 |
| `androidx.savedstate:savedstate:1.2.1` | Apache-2.0 |
| `androidx.startup:startup-runtime:1.1.1` | Apache-2.0 |
| `androidx.tracing:tracing:1.2.0` | Apache-2.0 |
| `androidx.versionedparcelable:versionedparcelable:1.1.1` | Apache-2.0 |
| `com.google.guava:listenablefuture:1.0` | Apache-2.0 |
| `com.google.zxing:core:3.5.3` | Apache-2.0 |
| `org.jetbrains.kotlin:kotlin-stdlib-common:2.1.21` | Apache-2.0 |
| `org.jetbrains.kotlin:kotlin-stdlib:2.1.21` | Apache-2.0 |
| `org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2` | Apache-2.0 |
| `org.jetbrains.kotlinx:kotlinx-coroutines-core-jvm:1.10.2` | Apache-2.0 |
| `org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2` | Apache-2.0 |
| `org.jetbrains:annotations:23.0.0` | Apache-2.0 |
| `org.jspecify:jspecify:1.0.0` | Apache-2.0 |

## Fonts of the adhkar and the lock designs

| Font | Files | Copyright | Licence |
|---|---|---|---|
| Noto Naskh Arabic | `res/font/noto_naskh_arabic.ttf` | The Noto Project Authors | SIL Open Font License 1.1 (`NotoNaskhArabic-OFL.txt`) |
| Amiri | `res/font/amiri_regular.ttf`, `res/font/amiri_bold.ttf` | The Amiri Project Authors | SIL Open Font License 1.1 (`Amiri-OFL.txt`) |
| Markazi Text | `res/font/markazi_text.ttf` | The Markazi Text Authors | SIL Open Font License 1.1 (`MarkaziText-OFL.txt`) |

They come unmodified from the Google Fonts repository, and are used where the iPhone app uses fonts that Apple does not license for other systems.

## Adhan recordings

`res/raw/adhan_1.m4a` and `res/raw/adhan_2.m4a` are two recordings that the developer has the right to publish in Najwa. They are not covered by Najwa's Apache-2.0 licence: replace them, or get permission, before publishing them in another app.

## Adhkar, hadiths and books

The daily adhkar follow *Hisn al-Muslim* by Sa'id ibn Ali ibn Wahf al-Qahtani, with their hadith references. The words of the hadith adhkar in `assets/adhkar/library.tsv` come from the [hadith-api](https://github.com/fawazahmed0/hadith-api) project, released to the public domain under the Unlicense. The lessons and questions cite 82 books, listed with their authors in `docs/SOURCES.md` and in the app under About > Sources and tools; the books stay with their authors and publishers.

## Scope and maintenance

JUnit, Hamcrest, Android instrumented-test dependencies, Gradle, the Android Gradle plugin, and the Kotlin compiler are development/test tooling, not application runtime components in this inventory. If distributing those binaries separately, preserve their own accompanying licenses and notices.

Najwa's own source code, and the lessons and questions written for it, are licensed under Apache-2.0 (see `LICENSE`). That license does not cover the third-party materials listed above, including the King Fahd Complex text and font, the tafsir text, the adhan recordings, the quoted books and the GeoNames and Tanzil data.

Regenerate and review this inventory whenever runtime dependencies or bundled media change. Retain these notice assets in both the Google Play bundle and the website APK.
