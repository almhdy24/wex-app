# BRAND — ويكس تكنولوجي (Navy)

حزمة `brand-navy/` لم تكن موجودة على الجهاز عند التنفيذ. الألوان من جدول المهمة، والأيقونات تُولَّد بالكود من مواصفات الرمز نفسها (`scripts/gen_brand_assets.py`). عند توفر الحزمة الرسمية تُستبدل الملفات الناتجة فقط.

## الرموز (مصدر واحد: `tokens/tokens.json`)
توليد: `python3 scripts/gen_tokens.py --css ../wex-web/src/styles/tokens.v2.css` ثم `cp tokens/tokens.json ../wex-web/tokens/`.

| الدور | الرمز | القيمة |
|---|---|---|
| النص والأسعار (ink) | ink-900 | #0A1A33 |
| أساسي (primary) | navy-600 | #17356F |
| أساسي مضغوط (primaryHover) | navy-700 | #102A5A |
| أساسي ناعم (primarySoft) | navy-50 | #E6ECF7 |
| أساسي على الداكن (primaryOnDark) | navy-500 | #7EA0E6 (للخلفيات الداكنة فقط) |
| التمييز (accent) | sun-500 | #F0A530 |
| نص التمييز (accentInk) | sun-700 | #7A4B00 |
| تمييز ناعم (accentSoft) | sun-50 | #FDF1DA |
| الخلفية (background) | paper | #F5F6F9 |
| البطاقة (card) | surface | #FFFFFF |
| لوح الصور | sunken | #ECEEF3 |
| الحدود (border) | line | #E1E5EC |
| ثانوي (muted) | muted | #55627A |
| تدرج واحد فقط | hero | #0A1A33 إلى #15335F (135 درجة) |

الحالات: نجاح #1B7F45 على #E6F5EC، خطر #C93B3B على #FCEBEA. للنص على هذه الخلفيات استخدم `successText` #17703D و`dangerText` #B83232 (يحققان 4.5).

## قواعد
- النص والأسعار = ink. الأساسي للأزرار والروابط والتنقل النشط وحلقات التركيز (navy-600 على الفاتح).
- الكهرماني للعروض وكمية محدودة وزر العرض فقط، وعنصر واحد في كل منطقة.
- نصف القطر: 12 للعناصر، 20 للبطاقات، 28 لأعلى الورقة. بطاقات بحدود 1px بدون ظل. ظل واحد عائم فقط (التنقل السفلي، الأشرطة اللاصقة، الأوراق).
- خط IBM Plex Sans Arabic (OFL، مضمّن)، أرقام لاتينية، العملة «ج.س».
- ممنوع: بنفسجي/نيلي/أخضر مزرق كلون هوية، تدرجات غير hero، تمويه، توهج، كتل زخرفية، رسوم جاهزة، رموز تعبيرية، علامات تعجب.

## خريطة الأصول (كلها مولّدة)
- التطبيق: `assets/icon/app_icon.png` (1024 كامل)، `assets/brand/*` (rounded/ios بلا ألفا/adaptive/play/lockup)، `android/app/src/main/res/{mipmap,drawable}-*` (ic_launcher، ic_launcher_foreground، ic_stat_wex، splash_icon)، `values/colors.xml` و`values-v31/styles.xml` (شاشة البداية)، بيانات الإشعارات الافتراضية في `AndroidManifest.xml`.
- الموقع: `public/favicon.svg|png`، `public/icons/*`، `public/assets/logo*.png`، `public/og-share-1200x630.png`، `public/splash/ios-*.png`، `manifest.webmanifest` (إصدار `?v=navy1`).
- الإدارة (PWA آيفون): `public/admin-manifest.webmanifest` (النطاق `/admin/`)، `public/admin/icons/*`، لون السمة #0A1A33. الأيقونة المثبّتة على الآيفون لا تتغير إلا بحذف التطبيق من الشاشة الرئيسية وإضافته من جديد.

إعادة التوليد: `python3 scripts/gen_brand_assets.py` (يحتاج Pillow مع raqm).
