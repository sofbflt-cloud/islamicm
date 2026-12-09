# استعادة مصدر تطبيق مسلم | م من المستودع

ملف المصدر مضغوط إلى أرشيف XZ ثم قُسّم إلى أجزاء Base64 بسبب حد واجهة GitHub Contents للنصوص. الأجزاء هي ملفات المصدر الكاملة وليست ملفات تنفيذية.

على Linux أو macOS، من مجلد المستودع:

```bash
cat release/source-chunks/part-* | base64 --decode > release/muslim-islamic-ai-source.tar.xz
sha256sum --check release/source-chunks/SHA256SUMS
mkdir -p source
tar -xJf release/muslim-islamic-ai-source.tar.xz -C source
```

على Windows PowerShell مع توفر `base64` و`tar`:

```powershell
Get-Content release/source-chunks/part-* -Raw | Set-Content -NoNewline release/source.b64
certutil -decode release/source.b64 release/muslim-islamic-ai-source.tar.xz
```

بعد الاستعادة ستجد تطبيق Flutter داخل `mobile/` وخادم Cloudflare داخل `worker/`.

## بناء Android

يوجد سير GitHub Actions في `.github/workflows/android.yml` يعيد تكوين الأرشيف، يشغّل اختبارات Worker، ثم يشغّل تحليل Flutter واختبار الواجهات ويبني APK. نتيجة البناء وملف APK تظهر في تبويب Actions بعد اكتمال التشغيل.
