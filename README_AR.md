# مسلم | م — Muslim AI

تطبيق Android عربي للمحادثة والبحث في المعرفة الإسلامية، أُعيد بناؤه من الصفر بالاستناد إلى تسجيل الشاشة المرفق. المشروع لا يحتوي على شيفرة تطبيق Qaf الأصلية أو شعاره أو موارده المحمية أو واجهاته الداخلية الخاصة.

**المطور:** محمد  
**اسم المستخدم:** `@mouhamed_ma`  
**الدعم:** `mouhamed.support@gmail.com`  
**Telegram:** https://t.me/quran_maa  
**Instagram:** https://www.instagram.com/mohaa_raaa?avpt=MXJ6NzNjbXhndGZsNw==  
**TikTok:** https://www.tiktok.com/@moha_maaa

## روابط الخدمة المنشورة

- API: https://qaf-islamic-api.mouhamed-support.workers.dev
- سياسة الخصوصية: https://qaf-islamic-api.mouhamed-support.workers.dev/privacy
- شروط الاستخدام: https://qaf-islamic-api.mouhamed-support.workers.dev/terms
- معلومات الخدمة: https://qaf-islamic-api.mouhamed-support.workers.dev/about
- فحص الإعدادات العامة: https://qaf-islamic-api.mouhamed-support.workers.dev/health

## وظائف التطبيق

- حسابات باسم مستخدم وبريد إلكتروني وكلمة مرور، دون Google Sign-In أو تسجيل اجتماعي.
- تأكيد البريد برمز من 6 أرقام، وإعادة إرسال الرمز واستعادة كلمة المرور.
- حفظ المحادثات وسجلها وتفضيلات المستخدم كلٌ في مساحة مستقلة.
- إجابات Markdown مع إظهار مصادر البحث وروابطها عند إرجاعها من مزود الذكاء الاصطناعي.
- البحث المقيّد بمجموعة مواقع إسلامية معروفة عند اكتشاف سؤال إسلامي في طلبات OpenAI.
- رفع صور JPG وPNG وWebP وتحليلها عند تفعيل مزود متوافق مع الرؤية (OpenAI أو Qaf متوافق).
- تحويل الكلام إلى نص عبر خدمات التعرف الصوتي في الجهاز، وقراءة الرد صوتياً عبر محرك TTS المثبت على الجهاز.
- إعداد طول الإجابة والتعليمات المخصصة ولغة الرد والمظهر.
- خوادم MCP يضيفها المستخدم بنفسه؛ يقيّد الطلب الأدوات إلى أدوات القراءة، لكن ينبغي عدم إضافة خادم غير موثوق.
- بطاقة دعوة ثلاثية الأبعاد قابلة لتغيير الاسم والعنوان والرسالة ولوحة الألوان، مع مشاركة رمز ورابط الإحالة.
- إعدادات الحساب، المصادر، التواصل، الخصوصية، الشروط، وحذف الحساب.
- لا توجد اشتراكات Pro أو مشتريات داخل التطبيق أو عدادات استخدام يفرضها التطبيق.

## البنية التقنية

### Android

- Flutter / Dart.
- `flutter_secure_storage` لتخزين رمز جلسة الدخول على الجهاز.
- `image_picker` لإرفاق الصور والتقاطها.
- `speech_to_text` للإدخال الصوتي و`flutter_tts` لقراءة الردود.
- `flutter_markdown` لعرض الردود و`share_plus` للمشاركة و`url_launcher` لفتح المصادر والروابط.

### Cloudflare

- Worker: `qaf-islamic-api`.
- حساب Cloudflare: اتصال `MOUHAMED`.
- `QafAuth`: حسابات المستخدمين، كلمات المرور المشتقة، OTP والجلسات.
- `QafUserData`: كائن SQLite مستقل لكل مستخدم لتخزين التفضيلات والمحادثات والرسائل والتقييمات.
- Workers AI: بديل للمحادثة النصية وتحليل الصور باستخدام `@cf/qwen/qwen3.8-27b` عند عدم وجود مفاتيح OpenAI أو Qaf متوافق.
- Gmail SMTP عبر TLS على `smtp.gmail.com:465` لإرسال رموز التحقق.

**تم نشر إصدار أولي من Worker وتُحدّث شيفرته بهذا المشروع؛ اختبار البريد الحقيقي والإجابات بمفاتيح مزودي الذكاء الاصطناعي لا يُعتبر ناجحاً قبل تشغيل اختبارات التكامل على الحساب. لم تُنشأ قاعدة D1 جديدة** لأن حساب Cloudflare وصل إلى حد قواعد D1؛ ولم تُحذف أو تُعدّل قواعد D1 أو Workers الخاصة بمشاريع أخرى. التخزين الجديد في Durable Objects. توثيق Cloudflare يوضح أن تخزين SQLite داخل Durable Objects خاص بالكائن ويدعم SQL ومعاملات متسقة: https://developers.cloudflare.com/durable-objects/api/sqlite-storage-api/.

## أسرار Cloudflare المطلوبة

المسار: Cloudflare Dashboard → Workers & Pages → `qaf-islamic-api` → Settings → Variables and Secrets.

**تم التحقق من وجود أسماء الأسرار التالية في إعدادات Worker (لم تُقرأ القيم السرية):**

- `JWT_SECRET`
- `SMTP_USER`
- `SMTP_APP_PASSWORD`
- `OPENAI_API_KEY_1` … `OPENAI_API_KEY_5`
- `QAF_API_KEY_1` و`QAF_API_KEY_2`
- `QAF_API_BASE_URL` و`QAF_API_MODE`

وجود أسماء الأسرار لا يثبت صلاحية قيمها؛ يتم اختبار الاتصال الفعلي عند إرسال أول طلب إلى المزود.

- `OPENAI_API_KEY_1`
- `OPENAI_API_KEY_2`
- `OPENAI_API_KEY_3`
- `OPENAI_API_KEY_4`
- `OPENAI_API_KEY_5`

المحرك يستخدم مفاتيح OpenAI بالتناوب لتوزيع الطلبات، ويستدعي Responses API مع أداة `web_search` للحصول على معلومات حديثة ومصادر. النموذج الافتراضي `gpt-5.4-mini`، ويمكن تغييره بمتغير نصي `OPENAI_MODEL`.

**تكامل Qaf الرسمي (استرجاع المعرفة الإسلامية):**

- `QAF_API_KEY_1`
- `QAF_API_KEY_2`
- `QAF_API_BASE_URL` = `https://api.qaf.ai/v1`
- `QAF_API_MODE` = `search` (تقبل النسخة `api` كاسم بديل)

Qaf ليس نموذج محادثة متوافقاً مع OpenAI؛ بل خدمة بحث واسترجاع لنصوص الكتب الإسلامية. يرسل Worker السؤال الإسلامي إلى `POST /search`، يسترجع حتى خمسة مقاطع عربية، يضيفها إلى سياق الإجابة، ويعرض روابط المقاطع في المصادر. يتولى OpenAI أو Workers AI توليد صياغة الإجابة. راجع التوثيق الرسمي: https://developers.qaf.ai/api.

لا تضف أي مفتاح في Flutter أو ملفات هذا المستودع أو GitHub Actions. لا تضع كلمات مرور Gmail أو مفاتيح API في المحادثة.

## حدود الخدمة المجانية

- التطبيق لا يفرض اشتراكاً أو حداً يومياً على المستخدم.
- ذلك لا يلغي حدود أو أسعار OpenAI أو Cloudflare أو Qaf أو خدمات التعرف الصوتي في الجهاز. قد تفرض الخطط مزايا محدودة أو تكاليف أو حصص استخدام، وقد يتوقف المزود عن الخدمة عند بلوغ حصته.
- Workers AI الاحتياطي يقدم المحادثة وتحليل الصور عبر نموذج Qwen 3.8 27B. يوفر Qaf استرجاعاً من مكتبته الإسلامية عند تفعيله، لكنه لا يساوي بحث الويب العام؛ بحث الويب الحديث متاح عند تفعيل OpenAI Responses API.
- لا يدّعي التطبيق أنه يعيد تدريب أوزان النموذج ذاتياً. يعتمد على البحث والمراجع التي يسترجعها كل طلب، ويمكن جمع ملاحظات المستخدمين لتحسين المنتج بعد مراجعتها بشرياً.

## تشغيل وبناء Android محلياً

يتطلب Flutter SDK حديثاً (Dart 3.11 أو أحدث بسبب إصدارات الحزم الحالية) وAndroid SDK / Java 17.

```bash
cd mobile
flutter create --platforms=android --org com.mouhamed --project-name muslim_ai --no-pub .
cd ..
python3 scripts/configure_android.py
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=https://qaf-islamic-api.mouhamed-support.workers.dev
flutter build apk --release --dart-define=API_BASE_URL=https://qaf-islamic-api.mouhamed-support.workers.dev
```

يرفع البناء الآلي APK كـ Artifact بعد نجاح جميع خطوات CI. لا تُضمّن ملفات التوقيع أو أسرار النشر في هذا المستودع.

ملف APK الناتج محلياً:

`mobile/build/app/outputs/flutter-apk/app-release.apk`

## البناء الآلي

`/.github/workflows/android.yml` يشغّل أولاً فحوصات Worker واختباراته، ثم ينشئ ملفات Android المولدة، يثبت Flutter، يحلل Dart، يشغّل اختبارات الواجهة، ويبني APK Release عند الدفع إلى `main` أو فتح Pull Request. ينشر APK الناتج كـ GitHub Actions Artifact لمدة 30 يوماً. هذا لا يوقّع التطبيق للنشر في Google Play؛ يلزم إعداد توقيع Android منفصل باستخدام أسرار خارج المستودع.

## ملاحظات مهمة قبل النشر العام

1. اختبر التسجيل ورمز البريد وإعادة الإرسال واستعادة كلمة المرور فعلياً مع حساب بريد تملكه.
2. تأكد من أن قيم أسرار OpenAI وQaf صحيحة وأن `QAF_API_BASE_URL` يساوي `https://api.qaf.ai/v1`. نمط `QAF_API_MODE` يقبل `search` أو `api` كاسم بديل. عدد المفاتيح يُعرض في شاشة حالة API دون كشف القيم.
3. عند أول استخدام لـ Workers AI أو OpenAI تحقق من الحساب والفوترة وحدود الخطة.
4. اختبر أذونات الكاميرا والميكروفون على جهاز Android فعلي؛ يتطلب التعرف الصوتي محركاً وخدمة لغة متاحة في الجهاز.
5. اختبر إرسال صورة تحت 7 ميغابايت من اتصال فعلي.
6. راجع نصوص الخصوصية والشروط قانونياً بما يناسب بلد الإطلاق ومقدمي الخدمة.
7. لا تعتمد على الإجابات الدينية كفتوى ملزمة؛ تحقق من نص الآية والحديث والتخريج والمصدر، وارجع إلى أهل العلم المؤهلين في النوازل.

## الاختبارات والقيود المعروفة

- تم فحص صياغة JavaScript للخادم باستخدام `node --check`.
- تم تجهيز اختبارات Widget وبناء Android آلي في GitHub Actions.
- بيئة العمل التي أُنجز منها المصدر لا تتضمن Flutter/Dart/Android SDK؛ لذلك لا أدّعي نجاح `flutter analyze` أو اختبار Android أو إصدار APK محلياً. حالة GitHub Actions بعد الدفع هي المرجع لإثبات نجاح البناء.
- لا يحتوي المشروع على قاعدة بيانات كتب إسلامية كاملة تضم آلاف الكتب. يعتمد البحث المباشر على مزود البحث المتصل والمواقع المسموح بها، لذلك لا ينبغي التسويق له بوصفه مكتبة شاملة أو مدققاً شرعياً مستقلاً.
