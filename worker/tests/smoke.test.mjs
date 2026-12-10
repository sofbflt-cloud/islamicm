import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { webcrypto } from 'node:crypto';

const sourcePath = new URL('../src.js', import.meta.url);
let source = await readFile(sourcePath, 'utf8');
source = source.replace("import { DurableObject } from 'cloudflare:workers';", `class DurableObject { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }`);
source = source.replace("import { connect } from 'cloudflare:sockets';", `function connect(...args) { if (typeof globalThis.__testSocketConnect !== 'function') throw new Error('SMTP is not part of this smoke test'); return globalThis.__testSocketConnect(...args); }`);
source = source.replace('export class QafAuth', 'class QafAuth').replace('export class QafUserData', 'class QafUserData').replace('export default {', 'const __worker = {');

const context = {
  console,
  crypto: webcrypto,
  TextEncoder,
  TextDecoder,
  URL,
  Request,
  Response,
  Headers,
  Uint8Array,
  Uint32Array,
  Date,
  Math,
  JSON,
  RegExp,
  Set,
  String,
  Number,
  Boolean,
  Array,
  Object,
  Error,
  AbortController,
  AbortSignal,
  btoa,
  atob,
  setTimeout,
  clearTimeout,
  fetch: (...args) => globalThis.fetch(...args),
};
vm.createContext(context);
vm.runInContext(`${source}\nglobalThis.__workerForTest = __worker; globalThis.__authClassForTest = QafAuth; globalThis.__userDataClassForTest = QafUserData;`, context, { timeout: 5000 });
const worker = context.__workerForTest;

async function request(path, options = {}, env = {}) {
  return worker.fetch(new Request(`https://worker.test${path}`, options), env);
}

test('QafAuth Durable Object remains exported with the required account and session handlers', () => {
  assert.equal(typeof context.__authClassForTest, 'function');
  for (const method of [
    'googleLogin', 'register', 'verify', 'login', 'resend',
    'forgot', 'reset', 'authenticate', 'logout', 'deleteAccount'
  ]) {
    assert.equal(typeof context.__authClassForTest.prototype[method], 'function', `QafAuth.${method} must exist`);
  }
});

test('health route exposes capability counts but never secret values', async () => {
  const response = await request('/health', {}, { AI: {} });
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.ok, true);
  assert.equal(body.storage, 'sqlite-durable-objects');
  assert.equal(body.openai_keys_configured, 0);
  assert.equal(body.email_ready, false);
  assert.equal(body.image_analysis, true);
  assert.equal(JSON.stringify(body).includes('SMTP_APP_PASSWORD'), false);
});

test('greetings are answered locally without calling AI or web search', async () => {
  assert.equal(context.isSimpleGreeting('هلا'), true);
  assert.equal(context.isSimpleGreeting('السلام عليكم'), true);
  assert.equal(context.shouldUseWebSearch('هلا'), false);
  const result = await context.generateAnswer({}, [{ role: 'user', content: 'هلا' }], 'تعليمات المساعد', {});
  assert.equal(result.provider, 'local');
  assert.match(result.text, /أهلاً|وعليكم السلام/);
  assert.equal(result.qaf_search_status, 'not_needed');
  assert.equal(result.timings_ms.total, 0);
});

test('web search is opt-in and complex questions get deeper reasoning', () => {
  assert.equal(context.shouldUseWebSearch('هلا'), false);
  assert.equal(context.shouldUseWebSearch('ابحث عن آخر الأخبار اليوم'), true);
  assert.equal(context.needsDeeperReasoning('قارن بين الأقوال والأدلة وناقش النتائج بالتفصيل'), true);
  assert.equal(context.needsDeeperReasoning('ما معنى الإحسان؟'), false);
});

test('privacy and terms documents are published as HTML', async () => {
  const privacy = await request('/privacy');
  const terms = await request('/terms');
  assert.equal(privacy.status, 200);
  assert.equal(terms.status, 200);
  assert.match(await privacy.text(), /سياسة الخصوصية/);
  assert.match(await terms.text(), /شروط الاستخدام/);
});

test('invite page renders a normalized referral code', async () => {
  const response = await request('/invite/abcdef');
  assert.equal(response.status, 200);
  assert.match(await response.text(), /ABCDEF/);
});

test('API refuses protected routing when mandatory backend bindings are absent', async () => {
  const response = await request('/api/unknown');
  assert.equal(response.status, 503);
  const body = await response.json();
  assert.equal(body.ok, false);
  assert.equal(body.error.code, 'SERVER_NOT_CONFIGURED');
});


test('history deletion endpoint requires an authenticated session', async () => {
  const response = await request('/api/history', { method: 'DELETE' }, {
    AUTH: { getByName: () => ({ authenticate: async () => null }) },
    USER_DATA: { getByName: () => ({}) },
    JWT_SECRET: 'test-only-secret'
  });
  assert.equal(response.status, 401);
  const body = await response.json();
  assert.equal(body.error.code, 'UNAUTHORIZED');
});

test('Cloudflare fast text fallback disables hidden GLM thinking but complex prompts retain reasoning', async () => {
  let captured;
  const result = await context.callWorkersAi({
    AI: {
      run: async (model, options) => {
        captured = { model, options };
        return { response: 'إجابة سريعة.' };
      }
    }
  }, [{ role: 'user', content: 'ما معنى الإحسان؟' }], 'تعليمات');
  assert.equal(result.text, 'إجابة سريعة.');
  assert.equal(captured.model, '@cf/zai-org/glm-4.7-flash');
  assert.equal(JSON.stringify(captured.options.chat_template_kwargs), JSON.stringify({ enable_thinking: false }));
  assert.equal(captured.options.max_tokens, 1100);

  await context.callWorkersAi({
    AI: {
      run: async (model, options) => {
        captured = { model, options };
        return { response: 'تحليل مفصل.' };
      }
    }
  }, [{ role: 'user', content: 'قارن بين الأقوال والأدلة وناقش النتائج بالتفصيل.' }], 'تعليمات');
  assert.equal(captured.model, '@cf/qwen/qwen3.8-27b');
  assert.equal(captured.options.chat_template_kwargs, undefined);
  assert.equal(captured.options.max_tokens, 2600);
});

test('Cloudflare AI fallback converts uploaded image content to the Workers AI image_url shape', async () => {
  let captured;
  const result = await context.callWorkersAi({
    AI: {
      run: async (model, options) => {
        captured = { model, options };
        return { response: 'تم تحليل الصورة.' };
      }
    }
  }, [
    { role: 'user', content: [
      { type: 'input_text', text: 'حلل هذه الصورة' },
      { type: 'input_image', image_url: 'data:image/jpeg;base64,AA==', detail: 'auto' }
    ] }
  ], 'تعليمات المساعد');
  assert.equal(captured.model, '@cf/qwen/qwen3.8-27b');
  const userContent = captured.options.messages[1].content;
  assert.equal(userContent[0].type, 'text');
  assert.equal(userContent[1].type, 'image_url');
  assert.equal(userContent[1].image_url.url, 'data:image/jpeg;base64,AA==');
  assert.equal(result.text, 'تم تحليل الصورة.');
});


test('Qaf official search mode accepts the earlier api alias and validates its host', async () => {
  assert.equal(context.qafEndpoint({ QAF_API_BASE_URL: 'https://api.qaf.ai/v1', QAF_API_MODE: 'api' }).mode, 'search');
  assert.equal(context.qafEndpoint({ QAF_API_BASE_URL: 'https://example.com/v1', QAF_API_MODE: 'api' }), null);
  assert.equal(context.qafEndpoint({ QAF_API_BASE_URL: 'https://api.qaf.ai/v1', QAF_API_MODE: 'responses' }), null);
});

test('Qaf retrieval searches Arabic passages and sends them to the model as grounded context', async () => {
  const requested = [];
  const previousFetch = context.fetch;
  context.fetch = async (url, options) => {
    requested.push({ url: String(url), options });
    if (String(url) === 'https://api.qaf.ai/v1/search') {
      return new Response(JSON.stringify({ results: [{
        id: 'd9335f69-e54b-59ae-a78c-50db734b8d50',
        title: 'رياض الصالحين — باب الصبر',
        url: 'https://qaf.ai/passages/d9335f69-e54b-59ae-a78c-50db734b8d50',
        text: 'إنما الصبر عند الصدمة الأولى.'
      }] }), { status: 200, headers: { 'content-type': 'application/json' } });
    }
    if (String(url) === 'https://quran-mcp-server.corpimco.workers.dev/api/call') {
      return new Response(JSON.stringify({ success: false, error: { code: 'TEST_NO_MCP_DATA' } }), {
        status: 200, headers: { 'content-type': 'application/json' }
      });
    }
    throw new Error('Unexpected URL in Qaf retrieval test: ' + String(url));
  };
  let capturedMessages;
  const env = {
    QAF_API_KEY_1: 'qaf_sk_test_key_0000000000',
    QAF_API_BASE_URL: 'https://api.qaf.ai/v1',
    QAF_API_MODE: 'api',
    AI: { run: async (_model, options) => {
      capturedMessages = options.messages;
      return { response: 'ورد في المصدر أن الصبر عند الصدمة الأولى.' };
    } }
  };
  try {
    const result = await context.generateAnswer(env, [{ role: 'user', content: [{ type: 'input_text', text: 'ما معنى الصبر في الحديث؟' }] }], 'تعليمات المساعد', {});
    const qafRequest = requested.find((item) => item.url === 'https://api.qaf.ai/v1/search');
    assert.ok(qafRequest);
    assert.equal(qafRequest.options.method, 'POST');
    assert.equal(qafRequest.options.headers.authorization, 'Bearer qaf_sk_test_key_0000000000');
    assert.deepEqual(JSON.parse(qafRequest.options.body), { query: 'ما معنى الصبر في الحديث؟', limit: 5, locale: 'ar' });
    assert.match(capturedMessages[0].content, /إنما الصبر عند الصدمة الأولى/);
    assert.equal(result.sources.length, 1);
    assert.equal(result.sources[0].title, 'رياض الصالحين — باب الصبر');
    assert.equal(result.sources[0].provider, 'Qaf');
    assert.equal(result.qaf_search_status, 'ok');
  } finally {
    context.fetch = previousFetch;
  }
});

test('Quran MCP retrieval searches Quran and hadith and builds source links from structured references', async () => {
  const calls = [];
  const previousFetch = context.fetch;
  context.fetch = async (url, options) => {
    calls.push({ url: String(url), body: JSON.parse(options.body) });
    const tool = JSON.parse(options.body).tool;
    const data = tool === 'search_quran'
      ? [{ surah: 2, ayah: 286, surahName: 'Al-Baqarah', text: 'لا يكلف الله نفساً إلا وسعها', translation: 'Allah does not burden a soul beyond that it can bear.' }]
      : [{ hadithNumber: 1, collection: 'bukhari', collectionName: 'Sahih al-Bukhari', text: 'إنما الأعمال بالنيات', book: 'بدء الوحي' }];
    return new Response(JSON.stringify({ success: true, data }), {
      status: 200, headers: { 'content-type': 'application/json' }
    });
  };
  try {
    const result = await context.searchQuranMcp(
      { QURAN_MCP_URL: 'https://quran-mcp-server.corpimco.workers.dev' },
      [{ role: 'user', content: 'ما معنى الآية والحديث عن النية؟' }]
    );
    assert.equal(calls.length, 2);
    assert.equal(result.status, 'ok');
    assert.match(result.context, /لا يكلف الله نفساً إلا وسعها/);
    assert.match(result.context, /إنما الأعمال بالنيات/);
    assert.ok(result.sources.some((source) => source.url === 'https://quran.com/2/286'));
    assert.ok(result.sources.some((source) => source.url === 'https://sunnah.com/bukhari:1'));
    assert.ok(result.sources.every((source) => source.provider === 'Quran MCP'));
  } finally {
    context.fetch = previousFetch;
  }
});

test('Quran MCP URL validation requires HTTPS and does not accept credentials or URL paths', () => {
  assert.equal(context.quranMcpApiUrl({}), 'https://quran-mcp-server.corpimco.workers.dev/api/call');
  assert.equal(context.quranMcpApiUrl({ QURAN_MCP_URL: '' }), null);
  assert.equal(context.quranMcpApiUrl({ QURAN_MCP_URL: 'http://quran-mcp.example.com' }), null);
  assert.equal(context.quranMcpApiUrl({ QURAN_MCP_URL: 'https://user:pass@example.com' }), null);
  assert.equal(context.quranMcpApiUrl({ QURAN_MCP_URL: 'https://example.com/path' }), null);
});

test('Qaf rate limiting does not retry another API key from the same account', async () => {
  let calls = 0;
  const previousFetch = context.fetch;
  context.fetch = async () => { calls += 1; return new Response('{}', { status: 429 }); };
  try {
    const result = await context.searchQafPassages({
      QAF_API_KEY_1: 'qaf_sk_test_key_0000000000',
      QAF_API_KEY_2: 'qaf_sk_test_key_1111111111',
      QAF_API_BASE_URL: 'https://api.qaf.ai/v1', QAF_API_MODE: 'search'
    }, [{ role: 'user', content: 'ما حكم الصلاة؟' }]);
    assert.equal(result.status, 'rate_limited');
    assert.equal(calls, 1);
  } finally {
    context.fetch = previousFetch;
  }
});


test('password hashing uses the Cloudflare Workers supported PBKDF2 iteration limit', async () => {
  const previousCrypto = context.crypto;
  let requestedIterations = 0;
  context.crypto = {
    subtle: {
      importKey: (...args) => webcrypto.subtle.importKey(...args),
      deriveBits: (algorithm, key, length) => {
        requestedIterations = algorithm.iterations;
        return webcrypto.subtle.deriveBits(algorithm, key, length);
      }
    }
  };
  try {
    const hash = await context.derivePassword('StrongPass123', '00112233445566778899aabbccddeeff');
    assert.equal(requestedIterations, 100_000);
    assert.match(hash, /^[0-9a-f]{64}$/);
  } finally {
    context.crypto = previousCrypto;
  }
});


test('Gmail SMTP accepts a grouped Google App Password and normalizes sender whitespace', async () => {
  const writes = [];
  const replies = [
    '220 smtp.gmail.com ESMTP ready\r\n',
    '250-smtp.gmail.com\r\n250 AUTH LOGIN\r\n',
    '334 VXNlcm5hbWU6\r\n',
    '334 UGFzc3dvcmQ6\r\n',
    '235 2.7.0 Accepted\r\n',
    '250 2.1.0 OK\r\n',
    '250 2.1.5 OK\r\n',
    '354 Go ahead\r\n',
    '250 2.0.0 Message accepted\r\n',
    '221 2.0.0 Closing connection\r\n'
  ];
  const chunks = replies.map((value) => new TextEncoder().encode(value));
  const previousConnect = context.__testSocketConnect;
  context.__testSocketConnect = () => ({
    opened: Promise.resolve(),
    readable: { getReader: () => ({
      read: async () => chunks.length ? { value: chunks.shift(), done: false } : { value: undefined, done: true },
      cancel: async () => {}
    }) },
    writable: { getWriter: () => ({
      write: async (value) => writes.push(new TextDecoder().decode(value)),
      close: async () => {}
    }) },
    close: async () => {}
  });
  try {
    await context.sendSmtpEmail(
      { SMTP_USER: '  tester@gmail.com  ', SMTP_APP_PASSWORD: 'abcd efgh ijkl mnop' },
      'recipient@example.com',
      'رمز تفعيل الحساب',
      'رمزك: 123456',
      '<p>123456</p>'
    );
    assert.equal(writes[2], Buffer.from('tester@gmail.com').toString('base64') + '\r\n');
    assert.equal(writes[3], Buffer.from('abcdefghijklmnop').toString('base64') + '\r\n');
    assert.match(writes[4], /MAIL FROM:<tester@gmail.com>/);
    assert.match(writes[7], /From: Muslim <tester@gmail.com>/);
    assert.match(writes[7], /To: recipient@example.com/);
  } finally {
    context.__testSocketConnect = previousConnect;
  }
});

test('Gmail SMTP rejects a malformed app password before opening a connection', async () => {
  let connected = false;
  const previousConnect = context.__testSocketConnect;
  context.__testSocketConnect = () => { connected = true; throw new Error('unexpected connection'); };
  try {
    await assert.rejects(
      context.sendSmtpEmail(
        { SMTP_USER: 'tester@gmail.com', SMTP_APP_PASSWORD: 'abcd efgh' },
        'recipient@example.com', 'subject', 'text', '<p>text</p>'
      ),
      /SMTP_APP_PASSWORD_INVALID/
    );
    assert.equal(connected, false);
  } finally {
    context.__testSocketConnect = previousConnect;
  }
});



test('Google auth configuration is public but exposes only the public OAuth client ID', async () => {
  const disabled = await request('/api/auth/google/config');
  assert.equal(disabled.status, 200);
  assert.deepEqual(await disabled.json(), { ok: true, enabled: false, server_client_id: null });

  const enabled = await request('/api/auth/google/config', {}, {
    GOOGLE_CLIENT_ID: 'example-web-client.apps.googleusercontent.com'
  });
  const body = await enabled.json();
  assert.equal(body.enabled, true);
  assert.equal(body.server_client_id, 'example-web-client.apps.googleusercontent.com');
});

test('Google ID token verification validates the Google signature and audience', async () => {
  const pair = await webcrypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: 'SHA-256'
    },
    true,
    ['sign', 'verify']
  );
  const jwk = await webcrypto.subtle.exportKey('jwk', pair.publicKey);
  jwk.kid = 'smoke-test-key';
  jwk.alg = 'RS256';
  jwk.use = 'sig';

  const encode = (value) => Buffer.from(typeof value === 'string' ? value : JSON.stringify(value)).toString('base64url');
  const header = encode({ alg: 'RS256', kid: jwk.kid, typ: 'JWT' });
  const payload = encode({
    iss: 'https://accounts.google.com',
    aud: 'muslim-web-client.apps.googleusercontent.com',
    sub: 'google-subject-123456',
    email: 'google-user@example.com',
    email_verified: true,
    iat: Math.floor(Date.now() / 1000),
    exp: Math.floor(Date.now() / 1000) + 3600,
    name: 'Google User'
  });
  const unsigned = header + '.' + payload;
  const signature = await webcrypto.subtle.sign(
    { name: 'RSASSA-PKCS1-v1_5' },
    pair.privateKey,
    Buffer.from(unsigned)
  );
  const token = unsigned + '.' + Buffer.from(signature).toString('base64url');

  const previousFetch = context.fetch;
  context.fetch = async (url) => {
    assert.equal(String(url), 'https://www.googleapis.com/oauth2/v3/certs');
    return new Response(JSON.stringify({ keys: [jwk] }), {
      status: 200,
      headers: { 'content-type': 'application/json', 'cache-control': 'public, max-age=3600' }
    });
  };

  try {
    const identity = await context.verifyGoogleIdToken(token, 'muslim-web-client.apps.googleusercontent.com');
    assert.equal(identity.sub, 'google-subject-123456');
    assert.equal(identity.email, 'google-user@example.com');
    assert.equal(identity.name, 'Google User');

    await assert.rejects(
      context.verifyGoogleIdToken(token, 'different-client.apps.googleusercontent.com'),
      /GOOGLE_TOKEN_INVALID/
    );

    const tokenParts = token.split('.');
    const alteredSignature = (tokenParts[2][0] === 'A' ? 'B' : 'A') + tokenParts[2].slice(1);
    const tampered = tokenParts[0] + '.' + tokenParts[1] + '.' + alteredSignature;
    await assert.rejects(
      context.verifyGoogleIdToken(tampered, 'muslim-web-client.apps.googleusercontent.com'),
      /GOOGLE_TOKEN_INVALID/
    );
  } finally {
    context.fetch = previousFetch;
  }
});

test('root endpoint is public and gives a helpful API status response', async () => {
  const response = await request('/');
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.ok, true);
  assert.equal(body.status, 'online');
  assert.equal(body.health, '/health');
});

test('favicon request is public and does not require an authenticated session', async () => {
  const response = await request('/favicon.ico');
  assert.equal(response.status, 204);
});


test('Qaf retrieval outage does not force web search for an ordinary Islamic explanation', async () => {
  let openAiBody;
  const previousFetch = context.fetch;
  context.fetch = async (url, options = {}) => {
    const value = String(url);
    if (value === 'https://api.qaf.ai/v1/search') {
      return new Response('{}', { status: 503 });
    }
    if (value === 'https://quran-mcp-server.corpimco.workers.dev/api/call') {
      return new Response(JSON.stringify({ success: false, error: { code: 'TEST_NO_MCP_DATA' } }), {
        status: 200, headers: { 'content-type': 'application/json' }
      });
    }
    if (value === 'https://api.openai.com/v1/responses') {
      openAiBody = JSON.parse(options.body);
      return new Response(JSON.stringify({
        output_text: 'آية الكرسي آية عظيمة من سورة البقرة.'
      }), { status: 200, headers: { 'content-type': 'application/json' } });
    }
    throw new Error('Unexpected URL in latency test: ' + value);
  };
  try {
    const result = await context.generateAnswer({
      QAF_API_KEY_1: 'qaf_sk_test_key_0000000000',
      QAF_API_BASE_URL: 'https://api.qaf.ai/v1',
      QAF_API_MODE: 'search',
      OPENAI_API_KEY_1: 'sk-test-openai-key'
    }, [{ role: 'user', content: 'ما معنى آية الكرسي وما فضلها؟' }], 'تعليمات', {
      response_length: 'medium'
    });
    assert.equal(result.text, 'آية الكرسي آية عظيمة من سورة البقرة.');
    assert.equal(result.qaf_search_status, 'http_503');
    assert.equal(openAiBody.tools, undefined);
    assert.equal(openAiBody.reasoning.effort, 'low');
  } finally {
    context.fetch = previousFetch;
  }
});

test('profile preferences persist across QafUserData instances and reject invalid avatars', async () => {
  class FakeUserPreferencesSql {
    constructor() { this.row = null; }
    exec(query, ...values) {
      if (query.includes('INSERT OR IGNORE INTO user_preferences')) {
        if (!this.row) {
          this.row = {
            language: 'ar',
            theme: 'dark',
            response_length: 'medium',
            custom_instructions: '',
            haptics: 1,
            invite_name: '',
            invite_theme: 'midnight',
            invite_title: 'رفيقك في المعرفة الإسلامية',
            invite_message: 'شارك النور والمعرفة مع من تحب.',
            mcp_servers: '[]',
            profile_display_name: '',
            profile_avatar_data: '',
            updated_at: values[0]
          };
        }
        return { toArray: () => [], one: () => null };
      }
      if (query.includes('SELECT language, theme, response_length')) {
        const row = this.row ? { ...this.row } : {};
        return { toArray: () => this.row ? [row] : [], one: () => row };
      }
      if (query.startsWith('UPDATE user_preferences SET')) {
        const [
          language, theme, responseLength, instructions, haptics,
          inviteName, inviteTheme, inviteTitle, inviteMessage, servers,
          displayName, avatarData, updatedAt
        ] = values;
        Object.assign(this.row, {
          language, theme, response_length: responseLength,
          custom_instructions: instructions, haptics,
          invite_name: inviteName, invite_theme: inviteTheme,
          invite_title: inviteTitle, invite_message: inviteMessage,
          mcp_servers: servers, profile_display_name: displayName,
          profile_avatar_data: avatarData, updated_at: updatedAt
        });
        return { toArray: () => [], one: () => null };
      }
      return { toArray: () => [], one: () => null };
    }
  }

  const sql = new FakeUserPreferencesSql();
  const ctx = {
    storage: { sql },
    blockConcurrencyWhile: (callback) => Promise.resolve().then(callback)
  };
  const firstSession = new context.__userDataClassForTest(ctx, {});
  await firstSession.ready;
  const avatar = Buffer.from('valid-image-payload').toString('base64');
  const saved = firstSession.updatePreferences({
    profile_display_name: 'محمد اختبار',
    profile_avatar_data: avatar
  });
  assert.equal(saved.profile_display_name, 'محمد اختبار');
  assert.equal(saved.profile_avatar_data, avatar);

  const afterRestart = new context.__userDataClassForTest(ctx, {});
  await afterRestart.ready;
  const restored = afterRestart.getPreferences();
  assert.equal(restored.profile_display_name, 'محمد اختبار');
  assert.equal(restored.profile_avatar_data, avatar);

  assert.throws(
    () => afterRestart.updatePreferences({
      profile_display_name: 'اسم جديد',
      profile_avatar_data: 'not-valid-base64!'
    }),
    /INVALID_PROFILE_AVATAR/
  );
  assert.equal(afterRestart.getPreferences().profile_display_name, 'محمد اختبار');
});

test('community Durable Object exposes the complete MVP operation surface', () => {
  const methods = [
    'createCommunityPost', 'listCommunityPosts', 'toggleCommunityLike',
    'listCommunityComments', 'createCommunityComment', 'toggleCommunityFollow',
    'communityProfileStats', 'saveCommunityPost', 'deleteCommunityPost',
    'reportCommunityPost', 'deleteCommunityUserData', 'listSavedCommunityPosts'
  ];
  for (const method of methods) {
    assert.equal(typeof context.__userDataClassForTest.prototype[method], 'function', 'QafUserData.' + method + ' must exist');
  }
  assert.equal(typeof context.__authClassForTest.prototype.getPublicProfile, 'function');
});

test('community feed is protected and returns posts for an authenticated viewer', async () => {
  const responseUnauthorized = await request('/api/community/posts', {
    headers: { authorization: 'Bearer invalid-session' }
  }, {
    JWT_SECRET: 'test-secret',
    AUTH: { getByName: () => ({ authenticate: async () => null }) },
    USER_DATA: { getByName: () => ({}) }
  });
  assert.equal(responseUnauthorized.status, 401);

  const calls = [];
  const community = {
    listCommunityPosts: (viewerId, options) => {
      calls.push({ viewerId, options });
      return [{
        id: '123e4567-e89b-12d3-a456-426614174000',
        author_id: 'user-2',
        author_name: 'Muslim',
        content: 'فائدة نافعة',
        visibility: 'public',
        tags: ['القرآن'],
        likes_count: 2,
        comments_count: 1,
        liked_by_me: false
      }];
    }
  };
  const env = {
    JWT_SECRET: 'test-secret',
    AUTH: {
      getByName: () => ({
        authenticate: async (token) => token === 'valid-test-session'
          ? { id: 'user-1', username: 'tester' }
          : null
      })
    },
    USER_DATA: {
      getByName: (name) => name === 'community-global-v1' ? community : {}
    }
  };
  const response = await request('/api/community/posts?tag=القرآن&limit=5', {
    headers: { authorization: 'Bearer valid-test-session' }
  }, env);
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.ok, true);
  assert.equal(body.posts.length, 1);
  assert.equal(body.posts[0].content, 'فائدة نافعة');
  assert.equal(calls[0].viewerId, 'user-1');
  assert.equal(calls[0].options.tag, 'القرآن');
  assert.equal(calls[0].options.limit, 5);
});

test('community post creation validates authenticated author and returns 201', async () => {
  let saved;
  const community = {
    createCommunityPost: (input) => {
      saved = input;
      return { id: '123e4567-e89b-12d3-a456-426614174000', ...input };
    }
  };
  const env = {
    JWT_SECRET: 'test-secret',
    AUTH: {
      getByName: () => ({
        authenticate: async () => ({ id: 'user-1', username: 'tester' })
      })
    },
    USER_DATA: {
      getByName: (name) => name === 'community-global-v1' ? community : {}
    }
  };
  const response = await request('/api/community/posts', {
    method: 'POST',
    headers: {
      authorization: 'Bearer valid-test-session',
      'content-type': 'application/json'
    },
    body: JSON.stringify({
      content: 'نصيحة نافعة للمجتمع',
      visibility: 'followers',
      tags: ['القرآن', 'الأخلاق']
    })
  }, env);
  assert.equal(response.status, 201);
  const body = await response.json();
  assert.equal(body.ok, true);
  assert.equal(saved.authorId, 'user-1');
  assert.equal(saved.authorName, 'tester');
  assert.equal(saved.visibility, 'followers');
  assert.deepEqual(saved.tags, ['القرآن', 'الأخلاق']);
});

test('community comment creation returns HTTP 201 for an authenticated author', async () => {
  let saved;
  const community = {
    createCommunityComment: (input) => {
      saved = input;
      return { id: 'comment-1', ...input };
    }
  };
  const env = {
    JWT_SECRET: 'test-secret',
    AUTH: {
      getByName: () => ({
        authenticate: async () => ({ id: 'user-1', username: 'tester' })
      })
    },
    USER_DATA: {
      getByName: (name) => name === 'community-global-v1' ? community : {}
    }
  };
  const response = await request('/api/community/posts/123e4567-e89b-12d3-a456-426614174000/comments', {
    method: 'POST',
    headers: {
      authorization: 'Bearer valid-test-session',
      'content-type': 'application/json'
    },
    body: JSON.stringify({ content: 'جزاك الله خيراً' })
  }, env);
  assert.equal(response.status, 201);
  const body = await response.json();
  assert.equal(body.ok, true);
  assert.equal(saved.postId, '123e4567-e89b-12d3-a456-426614174000');
  assert.equal(saved.authorId, 'user-1');
  assert.equal(saved.content, 'جزاك الله خيراً');
});

