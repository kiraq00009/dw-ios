# دورلي للآيفون — تطبيق أصليّ (SwiftUI)

تطبيق كامل مبرمج للآيفون (مو غلاف): واجهة SwiftUI، والتشغيل بمشغّل آبل نفسه (AVPlayer) — ملء الشاشة، AirPlay، صورة داخل صورة، وأزرار شاشة القفل. نفس مكتبة الموقع ونفس سيرفرنا.

**الشاشات:** الرئيسيّة (بنر متحرّك + صفوف + أكمل المشاهدة + قائمتي) · الأفلام · المسلسلات · البثّ المباشر · البحث · صفحة العمل (القصّة بالعربي، الأبطال، المواسم والحلقات، مشابهة) · قائمتي.

**التشغيل:** mp4 ⇒ `/vod` · نسخة جاهزة ⇒ `/vodx` · mkv/HEVC ⇒ `/hlsvod` (تحويل السيرفر، نفس سفاري) · مباشر ⇒ `/hls` · ترجمة عربيّة من `/api/subtitles`.

## البناء بالسحابة (بدون ماك)

1. سوّي حساب مجّاني على **github.com**.
2. سوّي مستودع جديد **خاصّ (Private)** باسم `dawwirli-ios`.
3. ارفع محتوى هذا المجلّد عليه (أسهل طريقة: برنامج GitHub Desktop ← Add existing repository ← اختر هذا المجلّد ← Publish).
4. افتح تبويب **Actions** بالمستودع ← يشتغل «iOS build» تلقائيًّا (~10 دقايق، مجّاني).
5. بعد ما يخلص: افتح التشغيل ← **Artifacts** ← نزّل `Dawwirli-iOS` ← بيه `Dawwirli-unsigned.ipa`.

## التنصيب على آيفونك

**قبل شهادة المطوّر (مجّاني):** برنامج **Sideloadly** على الكمبيوتر ← وصّل الآيفون بالكيبل ← اسحب ملف الـipa ← سجّل بـ Apple ID مالك ← يتنصّب. (بالحساب المجّاني التطبيق يشتغل 7 أيّام ويحتاج إعادة توقيع.)

**بعد شهادة المطوّر (99$ بالسنة):** من developer.apple.com سوّي:
- شهادة **Apple Distribution** ← صدّرها ملف `.p12` بكلمة سرّ.
- **App ID** بالمعرّف `watch.dawwirli.app`.
- **Provisioning Profile** نوع App Store (للمتجر/TestFlight) أو Ad Hoc (لأجهزة محدّدة).

وبالمستودع: Settings ← Secrets and variables ← Actions ← أضف:

| الاسم | القيمة |
|---|---|
| `APPLE_P12_BASE64` | ملف الـp12 محوّل base64 |
| `APPLE_P12_PASSWORD` | كلمة سرّ الـp12 |
| `APPLE_PROFILE_BASE64` | ملف الـmobileprovision محوّل base64 |
| `APPLE_TEAM_ID` | Team ID (من صفحة Membership) |

بعدها كلّ بناء يطلّع هم `Dawwirli-signed.ipa` جاهز لـ TestFlight / App Store.

## ملاحظات

- المشروع يتولّد بـ **XcodeGen** من `project.yml` (ما نرفع ملف xcodeproj).
- إذا عندك ماك لاحقًا: `brew install xcodegen && xcodegen generate` ثمّ افتح `Dawwirli.xcodeproj`.
