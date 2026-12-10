# Cloudflare Worker — مسلم | م

## Published worker

`qaf-islamic-api` — `https://qaf-islamic-api.mouhamed-support.workers.dev`

## Required bindings

- `AI`: Cloudflare Workers AI. Fast text fallback: `@cf/zai-org/glm-4.7-flash`; image and deeper fallback: `@cf/qwen/qwen3.8-27b`.
- `AUTH`: Durable Object namespace → `QafAuth` (SQLite storage).
- `USER_DATA`: Durable Object namespace → `QafUserData` (SQLite storage).

## Secrets

- `JWT_SECRET` — HMAC signing secret for app sessions and OTP hashing.
- `SMTP_USER` — Gmail account used as SMTP sender.
- `SMTP_APP_PASSWORD` — Google App Password, not the account password.
- `OPENAI_API_KEY_1` … `OPENAI_API_KEY_5` — optional pool of OpenAI API keys.
- `QAF_API_KEY_1`, `QAF_API_KEY_2` — used by the server to retrieve passages from the official Qaf API v1.
- `GOOGLE_CLIENT_ID` — public Web OAuth client ID used as the expected audience when validating Google ID tokens. Configure the matching Android OAuth client with package `com.mouhamed.muslim_ai` and the signing certificate SHA-1.

## إعداد تسجيل الدخول باستخدام Google

1. في Google Cloud Console افتح Google Auth Platform ثم Clients.
2. أنشئ OAuth client من نوع Android باستخدام package name: `com.mouhamed.muslim_ai` وبصمة SHA-1 لشهادة توقيع APK الفعلية.
3. أنشئ OAuth client آخر من نوع Web application. لا يحتاج هذا المسار إلى Client Secret.
4. أضف معرّف Web client إلى Worker كمتغير نصي باسم `GOOGLE_CLIENT_ID`؛ هذا المعرّف عام وليس سراً.
5. أعد نشر Worker، ثم تحقق من `GET /api/auth/google/config` وأن `enabled` تساوي `true`.

لا تستخدم SHA-1 لشهادة Debug متغيرة مع إصدارات الإنتاج. استخدم شهادة توقيع ثابتة للإصدارات التي ستوزّعها، وسجّل بصمتها في Android OAuth client. يحتفظ Worker بمعرّف Google الفريد `sub`، ويتحقق من توقيع ID token والجمهور والبريد الموثّق قبل إنشاء جلسة مسلم. لا ترسل كلمات مرور Google أو Client Secret إلى تطبيق الهاتف.

## Optional text variables

- `OPENAI_MODEL` (default `gpt-5.4-mini`).
- `CLOUDFLARE_AI_MODEL` (optional override; otherwise the Worker selects `@cf/zai-org/glm-4.7-flash` for normal text and `@cf/qwen/qwen3.8-27b` for images or complex prompts).
- `QAF_API_BASE_URL` — `https://api.qaf.ai/v1` (the official Qaf API base URL).
- `QAF_API_MODE` — `search` or `api`; `api` is accepted as a backward-compatible alias for the Qaf search endpoint.

Qaf is a retrieval service, not an OpenAI-compatible chat model. The Worker sends Islamic questions to `POST /search`, injects the returned Arabic passages into the model context, and returns Qaf passage links as citations. Chat generation remains on OpenAI Responses API or Cloudflare Workers AI.

## Data model

`QafAuth` holds usernames, email addresses, PBKDF2 password hashes and salts, Google subject identifiers, email OTP hashes, login-attempt lockouts, and revocable JWT-backed sessions. Google sign-in uses the immutable Google `sub` claim as the provider identity and links a legacy account only when its email matches Google's verified email. `QafUserData` is routed by authenticated user ID and stores that user's preferences, conversations, messages, citations, and feedback. Images are sent to a configured AI provider for analysis but are not stored as image files in this database.

بيانات المجتمع محفوظة في كائن مشترك مخصص بالاسم `community-global-v1` من فئة `QafUserData`, ويحتوي على المنشورات والتعليقات والإعجابات والمتابعات والمحفوظات والبلاغات. هذا تصميم MVP منخفض الحركة ومركزي؛ عند نمو الاستخدام يجب تقسيم المجتمع إلى shards أو خدمة مستقلة لتجنب جعل كائن واحد عنق زجاجة. المنشورات في هذه المرحلة نصية فقط؛ لا يوجد رفع صور اجتماعية أو رسائل مباشرة أو إشعارات فورية أو لوحة إدارة مراجعة بلاغات.

## API routes

- `GET /health`
- `GET /privacy`, `GET /terms`, `GET /about`
- `GET /invite/:code`
- `GET /api/auth/google/config` — public Google Sign-In client configuration.
- `POST /api/auth/google` — verifies a signed Google ID token, creates or links an account, and issues a Muslim session.
- `POST /api/auth/register`, `/verify`, `/login`, `/resend`, `/forgot`, `/reset`
- `POST /api/auth/logout`, `DELETE /api/auth/account`
- `GET /api/me`, `/api/config`, `/api/sources`
- `GET /api/diagnostics/ai` — authenticated, runs small connection tests for OpenAI, Qaf, and Workers AI without exposing credentials.
- `GET /api/diagnostics/ai` — authenticated, runs small connection tests for OpenAI, Qaf, and Workers AI without exposing credentials.
- `PATCH /api/preferences`
- `POST /api/chat`
- `GET /api/conversations`, `GET|DELETE /api/conversations/:uuid`, `DELETE /api/history`
- `POST /api/feedback`
- `GET /api/community/posts` — موجز المنشورات مع ترقيم صفحات، وفلترة حسب الوسم أو الكاتب، واحترام إعداد الخصوصية.
- `POST /api/community/posts` — إنشاء منشور نصي عام أو للمتابعين أو خاص.
- `POST /api/community/posts/:uuid/like` — إضافة/إزالة إعجاب.
- `GET|POST /api/community/posts/:uuid/comments` — قراءة التعليقات وإضافة تعليق أو رد.
- `POST /api/community/users/:uuid/follow` — متابعة/إلغاء متابعة مستخدم موثق.
- `GET /api/community/users/:uuid` — الملف العام وأرقام التفاعل.
- `POST /api/community/posts/:uuid/save` و`GET /api/community/saved` — حفظ المنشورات وعرض المحفوظات.
- `POST /api/community/posts/:uuid/report` — الإبلاغ عن منشور.
- `DELETE /api/community/posts/:uuid` — حذف منشور صاحبه فقط.
- حذف الحساب يزيل منشورات المستخدم وتعليقاته وتفاعلاته ومتابعاته ومحفوظاته وبلاغاته من قاعدة المجتمع.

## Deployment notes

The worker was deployed using the Cloudflare account connection. Re-deployment must preserve the existing Durable Object namespaces/classes and `secret_text` bindings. Do not add a new D1 database: the account was already at its D1 database quota, and existing databases belong to other projects. For the deployment API, keep the current class names `QafAuth` and `QafUserData` and the existing migration tag `v1`.

Never commit `.dev.vars`, credentials, API keys, OTP codes, or session tokens.

## تكامل Quran MCP (قرآن وحديث وتفسير وتلاوة)

يستطيع Worker الآن تنفيذ استرجاع إضافي من خادم Quran MCP عبر REST endpoint المتوافق مع مصدر المشروع:

- عنوان افتراضي: `https://quran-mcp-server.corpimco.workers.dev`
- متغير اختياري: `QURAN_MCP_URL` (عنوان HTTPS للجذر فقط، دون مسار أو بيانات دخول).
- نقطة الاستدعاء: `POST /api/call`.
- أدوات الاسترجاع المستخدمة تلقائياً في الأسئلة الإسلامية: `search_quran` و`search_hadith` (Bukhari وMuslim).
- تُضاف روابط الآيات بصيغة Quran.com وروابط الأحاديث بصيغة Sunnah.com فقط عند وجود أرقام/معرفات صالحة في نتيجة البحث.
- تُعرض حالة الاسترجاع في `quran_mcp_search_status` ووقت الاستدعاء في `timings_ms.quran_mcp`.
- لا يُعتبر فشل MCP سبباً لإيقاف المحادثة؛ يستمر النظام باستخدام Qaf أو مزود النموذج المتاح.
- نتائج البحث قرائن أولية وليست فتوى، ولا تُستنتج درجة الحديث ما لم يذكر مصدر تخريج موثوق الدرجة صراحة.

يمكن تعطيل هذا المصدر بتعيين `QURAN_MCP_URL` إلى نص فارغ في إعدادات Worker. لا تضع عنواناً يقدمه مستخدم التطبيق في هذا المتغير؛ إنه إعداد تشغيل إداري فقط.
