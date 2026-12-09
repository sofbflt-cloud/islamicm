# مسلم | م — Muslim AI

مساعد إسلامي باللغة العربية بواجهة Android مبنية باستخدام Flutter وخدمات خلفية على Cloudflare.

**المطور:** محمد (@mouhamed_ma)  
**البريد:** mouhamed.support@gmail.com  
**Telegram:** https://t.me/quran_maa  
**Instagram:** https://www.instagram.com/mohaa_raaa?avpt=MXJ6NzNjbXhndGZsNw==  
**TikTok:** https://www.tiktok.com/@moha_maaa

## الوثائق القانونية

- سياسة الخصوصية: https://qaf-islamic-api.mouhamed-support.workers.dev/privacy
- شروط الاستخدام: https://qaf-islamic-api.mouhamed-support.workers.dev/terms
- [سياسة الخصوصية داخل المستودع](PRIVACY_POLICY_AR.md)
- [شروط الاستخدام داخل المستودع](TERMS_OF_USE_AR.md)

## استعادة السورس الكامل

حزمة Flutter والـCloudflare Worker والاختبارات مضغوطة إلى أرشيف XZ ومقسمة إلى أجزاء Base64 داخل `release/source-chunks/` لتجاوز حد حجم ملفات GitHub Contents.

من Linux أو macOS:

```bash
cat release/source-chunks/part-* | base64 --decode > release/muslim-islamic-ai-source.tar.xz
sha256sum --check release/source-chunks/SHA256SUMS
mkdir -p source
tar -xJf release/muslim-islamic-ai-source.tar.xz -C source
```

راجع [دليل الاستعادة والبناء بالعربية](release/BUILD_FROM_REPOSITORY_AR.md).

## البناء والتحقق

ملف GitHub Actions في `.github/workflows/android.yml` يعيد تكوين الأرشيف ويشغّل اختبارات Worker، ثم يثبت Flutter ويشغّل التحليل والاختبارات ويبني APK إصدار Android. عند نجاح البناء يُرفع APK كـWorkflow Artifact باسم `muslim-islamic-ai-android` في تبويب Actions.

## Backend وQaf

- API Worker: https://qaf-islamic-api.mouhamed-support.workers.dev
- Qaf API Base URL: `https://api.qaf.ai/v1`
- وضع Qaf: `search`
- يستخدم تكامل Qaf البحث والاسترجاع عن المقاطع والمراجع، ثم يمرر السياق المسترجع إلى نموذج الإجابة (RAG). هذا لا يعني تدريباً مستمراً أو ذاتياً للنموذج.

يتم تخزين مفاتيح OpenAI وQaf وبيانات SMTP في Cloudflare Worker Secrets فقط، ولا تُضمّن في التطبيق أو هذا المستودع.

## الخصوصية والأمان

- التسجيل بالبريد الإلكتروني وكلمة المرور والتحقق برمز OTP.
- لا يتم إرسال كلمات المرور الخام إلى قاعدة البيانات؛ يتم اشتقاق تجزئة كلمة المرور وإدارة الجلسات من الخادم.
- لا تضع مفاتيح API أو كلمات مرور البريد أو مفاتيح التوقيع داخل Git أو APK.
- لا يفرض التطبيق اشتراك Pro أو عداد استخدام داخل التطبيق. لكن مزودي API والاستضافة والبريد قد يفرضون حدوداً أو تكاليف خارج سيطرة التطبيق.

## الملاحظات

الإجابات الدينية آلية وتحتاج إلى التحقق من النصوص والمراجع والسياق، ولا تمثل فتوى شرعية. يمكن أن تختلف النتائج باختلاف المصادر وتوفرها.
