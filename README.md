# مسلم | م — Muslim AI

تطبيق مساعد إسلامي باللغة العربية، بواجهة Android مبنية باستخدام Flutter وخدمات خلفية على Cloudflare.

**المطور:** محمد (@mouhamed_ma)  
**البريد:** mouhamed.support@gmail.com  
**Telegram:** https://t.me/quran_maa  
**Instagram:** https://www.instagram.com/mohaa_raaa?avpt=MXJ6NzNjbXhndGZsNw==  
**TikTok:** https://www.tiktok.com/@moha_maaa

## الوثائق القانونية

- سياسة الخصوصية: https://muslim-legal-pages.mouhamed-support.workers.dev/privacy
- شروط الاستخدام: https://muslim-legal-pages.mouhamed-support.workers.dev/terms
- [نسخة سياسة الخصوصية داخل المستودع](PRIVACY_POLICY_AR.md)
- [نسخة شروط الاستخدام داخل المستودع](TERMS_OF_USE_AR.md)

## Backend

- API Worker: https://qaf-islamic-api.mouhamed-support.workers.dev
- Pages Worker: `muslim-legal-pages` في حساب Cloudflare MOUHAMED.

## التشغيل والأمان

- لا تحفظ مفاتيح OpenAI أو Qaf أو SMTP أو مفاتيح التوقيع في GitHub أو داخل APK.
- خزّن المفاتيح في Cloudflare Worker Secrets فقط.
- لا يحتوي التطبيق على شاشة Pro أو اشتراكات أو عداد استخدام يفرضه التطبيق.
- قد يفرض مزود الذكاء الاصطناعي أو الاستضافة قيود استخدام أو تكاليف خارج التطبيق؛ لذلك لا تعني مجانية التطبيق أن واجهات API غير محدودة لدى مزود الخدمة.

## حالة التسليم

يتضمن هذا المستودع حالياً صفحة المشروع والوثائق القانونية. حزمة السورس الكاملة (Flutter + Cloudflare Worker + الاختبارات + إعداد Android) أُرفقت كأرشيف مستقل في التسليم الحالي، ولم تُرفع بعد كملفات مصدرية إلى هذا المستودع. لا تستخدم هذا المستودع وحده باعتباره إصدار Android نهائياً قبل إضافة الأرشيف وتشغيل Android CI.

## ملاحظات الدقة

المعرفة الإسلامية في التطبيق تعتمد على البحث والاسترجاع من مصادر موثوقة عند توافرها، وليست تدريباً تلقائياً مستمراً للنموذج. يجب التحقق من الآيات والأحاديث والأحكام والمراجع، ولا يعد الرد الآلي فتوى شرعية.
