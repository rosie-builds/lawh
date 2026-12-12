# لوح — Lawh

دفتر ملاحظات عربي بكتابة يدوية، مبني بـ Flutter للأندرويد.
An Arabic-first handwriting notebook for Android, built with Flutter.

## المزايا / Features

- دفاتر: إنشاء، إعادة تسمية، نسخة، حذف، مجلدات، بحث، عرض شبكة أو قائمة.
- كتابة يدوية: قلم بأربعة أحجام وثمانية ألوان، قلم تظليل، ممحاة (خط / منطقة)، تراجع وإعادة.
- نص: صناديق نص بحجم خط قابل للتغيير، عربي وإنجليزي في نفس الصفحة.
- أشكال: خط، سهم، مستطيل، بيضاوي.
- تحديد: تحريك وتكبير العناصر المحددة بمقابض الزوايا.
- PDF: استيراد صفحات PDF كخلفية والكتابة فوقها، وتصدير الدفتر PDF، وتصدير صفحة PNG، ومشاركة الدفتر كملف `.lawh`.
- واجهة عربية أولاً (RTL) مع تبديل للإنجليزية، خط أميري، Material 3، وضع ليلي.

## صور / Screenshots

| الشاشة الرئيسية | المحرر |
| --- | --- |
| ![الرئيسية](docs/screenshots/01-home.png) | ![المحرر](docs/screenshots/02-editor.png) |

**ملاحظة / Note:** التطبيق لم يُجرَّب على جهاز حقيقي بعد. · The app has not been run on a physical device yet.

## التشغيل / Run

```bash
flutter pub get
flutter run
```

## بناء APK / Build the APK

```bash
flutter build apk --release --target-platform android-arm64
```

النتيجة: `build/app/outputs/flutter-apk/app-release.apk`.

## التوقيع / Signing

البناء يحتاج مفتاح توقيع. أنشئ `android/key.properties` و ضع فيه:

```
storePassword=...
keyPassword=...
keyAlias=lawh
storeFile=lawh-release.jks
```

وضع `lawh-release.jks` داخل `android/app/`. المفتاح غير مرفوع مع الكود عن قصد.

## الاختبارات / Tests

```bash
flutter test
```

`test/core_test.dart` يغطي الموديل والتخزين وتصدير PDF/PNG وملف `.lawh`.
`test/screenshot_test.dart` يرسم شاشات التطبيق فعلياً ويحفظ صور في `/tmp/shots`.

## البنية / Layout

- `lib/models` — الكائنات (خط، نص، شكل) والدفاتر.
- `lib/render` — الرسم على Canvas وتصدير الصفحة صورة.
- `lib/data` — التخزين على الجهاز (مجلد لكل دفتر).
- `lib/services` — PDF والتصدير والمشاركة.
- `lib/ui` — الشاشات وأدوات الرسم.

الخطوط: Amiri (رخصة OFL) في `assets/fonts`.
