import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'main.dart';
import 'offline_assets_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.api, required this.onLogout, required this.onThemeChanged});
  final ApiClient api;
  final VoidCallback onLogout;
  final ValueChanged<String> onThemeChanged;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('الإعدادات')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(15, 10, 15, 28),
            children: [
              _group(context, 'الحساب', [
                _item(context, Icons.person_outline, 'الملف الشخصي', 'بيانات الحساب والدعوات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileShortcutPage(api: api, onLogout: onLogout)))),
              ]),
              _group(context, 'التخصيص', [
                _item(context, Icons.tune_rounded, 'تعليمات المساعد وطول الإجابة', 'خصّص أسلوب الرد وطوله', () => Navigator.push(context, MaterialPageRoute(builder: (_) => PreferencesPage(api: api, onThemeChanged: onThemeChanged)))),
                _item(context, Icons.language_rounded, 'اللغة والمظهر', 'العربية والإنجليزية والفرنسية · فاتح وداكن', () => Navigator.push(context, MaterialPageRoute(builder: (_) => PreferencesPage(api: api, onThemeChanged: onThemeChanged)))),
              ]),
              _group(context, 'التكاملات والذكاء الاصطناعي', [
                _item(context, Icons.hub_outlined, 'خوادم MCP', 'أضف خوادم MCP موثوقة للقراءة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => McpSettingsPage(api: api)))),
                _item(context, Icons.key_outlined, 'حالة مفاتيح API', 'إدارة المفاتيح تتم بأمان داخل Cloudflare', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ApiStatusPage(api: api)))),
                _item(context, Icons.offline_bolt_rounded, 'المكتبة والذكاء المحلي', 'نزّل بيانات الشاملة وشغّل نموذجاً على الجهاز', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OfflineAssetsPage()))),
              ]),
              _group(context, 'المعرفة والمصادر', [
                _item(context, Icons.menu_book_outlined, 'المصادر الإسلامية', 'المواقع والموسوعات المعتمدة للبحث', () => Navigator.push(context, MaterialPageRoute(builder: (_) => SourcesPage(api: api)))),
                _item(context, Icons.rate_review_outlined, 'إرسال ملاحظة', 'ساعدنا على تحسين جودة الإجابات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => FeedbackPage(api: api)))),
              ]),
              _group(context, 'عن التطبيق', [
                _item(context, Icons.info_outline, 'عن مسلم', 'الهوية وروابط المطور', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPage()))),
                _item(context, Icons.privacy_tip_outlined, 'سياسة الخصوصية', 'كيف نتعامل مع بياناتك', () => _open(context, api, '/privacy', 'سياسة الخصوصية')),
                _item(context, Icons.gavel_outlined, 'شروط الاستخدام', 'الأحكام والضوابط', () => _open(context, api, '/terms', 'شروط الاستخدام')),
                _item(context, Icons.mail_outline, 'التواصل والدعم', 'mouhamed.support@gmail.com', () => launchUrl(Uri.parse('mailto:mouhamed.support@gmail.com'))),
              ]),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('تسجيل الخروج؟'), content: const Text('سيتم إنهاء جلسة الدخول على هذا الجهاز.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تسجيل الخروج'))]));
                  if (confirm == true) { await api.logout(); onLogout(); if (context.mounted) Navigator.pop(context); }
                },
                icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                label: const Text('تسجيل الخروج', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: BorderSide(color: Colors.redAccent.withOpacity(.25)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17))),
              ),
              const SizedBox(height: 20),
              const Center(child: Text('مسلم | م · إصدار 1.0.0', style: TextStyle(color: appMuted, fontSize: 11))),
            ],
          ),
        ),
      );

  Widget _group(BuildContext context, String title, List<Widget> children) => Padding(padding: const EdgeInsets.only(bottom: 20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Padding(padding: const EdgeInsets.fromLTRB(8, 3, 8, 9), child: Text(title, style: const TextStyle(color: appMuted, fontSize: 13, fontWeight: FontWeight.w800))), Container(decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(21), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.7))), child: Column(children: children))]));

  Widget _item(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
        leading: Container(width: 42, height: 42, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(14)), child: Icon(icon, size: 21)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(color: appMuted, fontSize: 11)),
        trailing: const Icon(Icons.chevron_left, color: appMuted),
        onTap: onTap,
      );

  Future<void> _open(BuildContext context, ApiClient api, String path, String title) async {
    final url = Uri.parse('${api.baseUrl}$path');
    await Navigator.push(context, MaterialPageRoute(builder: (_) => HostedDocumentPage(url: url, title: title)));
  }
}

class ProfileShortcutPage extends StatelessWidget {
  const ProfileShortcutPage({super.key, required this.api, required this.onLogout});
  final ApiClient api; final VoidCallback onLogout;
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('الملف الشخصي')), body: FutureBuilder<Map<String, dynamic>>(future: api.me(), builder: (context, snapshot) {
    final user = snapshot.data?['user'];
    if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(20), children: [const CircleAvatar(radius: 42, child: Icon(Icons.person_outline, size: 40)), const SizedBox(height: 16), Center(child: Text(user is Map ? user['username']?.toString() ?? 'مسلم' : 'مسلم', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900))), Center(child: Text(user is Map ? user['email']?.toString() ?? '' : '', style: const TextStyle(color: appMuted))), const SizedBox(height: 20), ListTile(leading: const Icon(Icons.card_giftcard), title: const Text('الدعوات'), subtitle: Text('عدد الدعوات: ${user is Map ? user['referral_count'] ?? 0 : 0}')), ListTile(leading: const Icon(Icons.mail_outline), title: const Text('الدعم'), subtitle: const Text('mouhamed.support@gmail.com'), onTap: () => launchUrl(Uri.parse('mailto:mouhamed.support@gmail.com'))), ListTile(leading: const Icon(Icons.delete_sweep_outlined, color: Colors.redAccent), title: const Text('مسح سجل المحادثات', style: TextStyle(color: Colors.redAccent)), onTap: () async { final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('مسح سجل المحادثات؟'), content: const Text('سيتم حذف جميع المحادثات والرسائل المحفوظة في حسابك. لن يتم حذف الحساب أو إعداداتك.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('مسح السجل'))])); if (yes == true) { try { await api.clearHistory(); if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم مسح سجل المحادثات.'))); } catch (error) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); } } }), ListTile(leading: const Icon(Icons.delete_outline, color: Colors.redAccent), title: const Text('حذف الحساب', style: TextStyle(color: Colors.redAccent)), onTap: () async { final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('حذف الحساب؟'), content: const Text('سيتم حذف حسابك وبياناتك الأساسية. لا يمكن التراجع.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف'))])); if (yes == true) { await api.deleteAccount(); onLogout(); if (context.mounted) Navigator.pop(context); } })]);
  })));
}

class PreferencesPage extends StatefulWidget {
  const PreferencesPage({super.key, required this.api, required this.onThemeChanged});
  final ApiClient api; final ValueChanged<String> onThemeChanged;
  @override
  State<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends State<PreferencesPage> {
  final _instructions = TextEditingController();
  String _language = 'ar';
  String _theme = 'dark';
  String _length = 'medium';
  bool _haptics = true;
  bool _loading = true;
  bool _saving = false;
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _instructions.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final result = await widget.api.me();
      final p = result['preferences'];
      if (p is Map) {
        _instructions.text = p['custom_instructions']?.toString() ?? '';
        _language = p['language']?.toString() ?? 'ar'; _theme = p['theme']?.toString() ?? 'dark'; _length = p['response_length']?.toString() ?? 'medium'; _haptics = (p['haptics'] ?? 1) == 1 || p['haptics'] == true;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.api.updatePreferences({'language': _language, 'theme': _theme, 'response_length': _length, 'custom_instructions': _instructions.text, 'haptics': _haptics});
      widget.onThemeChanged(_theme);
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ التفضيلات.'))); Navigator.pop(context); }
    } catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('التخصيص'), actions: [IconButton(onPressed: _saving || _loading ? null : _save, icon: const Icon(Icons.check_rounded))]), body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(18), children: [
    const Text('تجربة المساعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)), const SizedBox(height: 12),
    _select('لغة الرد', _language, const {'ar': 'العربية', 'en': 'English', 'fr': 'Français'}, (v) => setState(() => _language = v)),
    const SizedBox(height: 10), _select('المظهر', _theme, const {'dark': 'داكن', 'light': 'فاتح', 'system': 'حسب الجهاز'}, (v) => setState(() => _theme = v)),
    const SizedBox(height: 10), _select('طول الإجابة', _length, const {'short': 'مختصرة', 'medium': 'متوسطة', 'long': 'مفصلة'}, (v) => setState(() => _length = v)),
    const SizedBox(height: 10), SwitchListTile(title: const Text('الاهتزاز اللمسي'), subtitle: const Text('استخدام الاستجابة اللمسية عندما يدعمها الجهاز.'), value: _haptics, onChanged: (v) => setState(() => _haptics = v)),
    const SizedBox(height: 20), const Text('تعليمات مخصصة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)), const SizedBox(height: 8), const Text('اكتب تفضيلاتك في طريقة الشرح، مستوى التفصيل، أو أسلوب ترتيب الإجابة.', style: TextStyle(color: appMuted, fontSize: 12)), const SizedBox(height: 12),
    TextField(controller: _instructions, maxLines: 7, maxLength: 2000, decoration: const InputDecoration(hintText: 'مثال: أفضّل الجداول المختصرة مع ذكر المصادر في نهاية كل إجابة.')),
    const SizedBox(height: 20), PrimaryButton(label: _saving ? 'جارٍ الحفظ…' : 'حفظ التغييرات', busy: _saving, onPressed: _saving ? null : _save),
  ])));

  Widget _select(String title, String value, Map<String, String> options, ValueChanged<String> onChanged) => Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8), child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700))), DropdownButton<String>(value: options.containsKey(value) ? value : options.keys.first, underline: const SizedBox(), items: options.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: (v) { if (v != null) onChanged(v); })])));
}

class ApiStatusPage extends StatefulWidget {
  const ApiStatusPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<ApiStatusPage> createState() => _ApiStatusPageState();
}

class _ApiStatusPageState extends State<ApiStatusPage> {
  late Future<Map<String, dynamic>> _future;
  @override
  void initState() { super.initState(); _future = widget.api.config(); }
  void _refresh() => setState(() => _future = widget.api.config());
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('حالة خدمات الذكاء الاصطناعي'), actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))]), body: FutureBuilder<Map<String, dynamic>>(future: _future, builder: (context, s) {
    if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
    if (s.hasError) return Center(child: Text(s.error.toString()));
    final config = s.data?['config'] is Map ? Map<String, dynamic>.from(s.data!['config']) : <String, dynamic>{};
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('المفاتيح محفوظة داخل Cloudflare ولا يتم إرسالها إلى الهاتف أو إظهار قيمها هنا.', style: TextStyle(color: appMuted)), const SizedBox(height: 18),
      _statusCard('OpenAI', '${config['openai_keys_configured'] ?? 0} من 5 مفاتيح مضافة', (config['openai_keys_configured'] ?? 0) > 0, Icons.auto_awesome),
      _statusCard('مفاتيح مكتبة قاف', '${config['qaf_keys_configured'] ?? 0} من 2 مفاتيح مضافة', (config['qaf_keys_configured'] ?? 0) > 0, Icons.menu_book_outlined),
      _statusCard('استرجاع المراجع من قاف', config['qaf_endpoint_ready'] == true ? 'البحث في كتب قاف مهيأ' : 'أضف العنوان الرسمي ونمط search', config['qaf_endpoint_ready'] == true, Icons.link),
      _statusCard('البريد الإلكتروني', config['email_ready'] == true ? 'إرسال رموز التحقق مهيأ' : 'غير مهيأ', config['email_ready'] == true, Icons.email_outlined),
      _statusCard('محرك توليد الإجابة', config['provider']?.toString() ?? 'غير معروف', config['provider'] == 'cloudflare-ai-fallback', Icons.cloud_outlined),
      const SizedBox(height: 16), const Text('مكان الإعداد: Cloudflare Dashboard ← Workers & Pages ← qaf-islamic-api ← Settings ← Variables and Secrets. أضف مفاتيح OPENAI_API_KEY_1 إلى OPENAI_API_KEY_5، ومفتاحي QAF_API_KEY_1 وQAF_API_KEY_2. عنوان قاف الرسمي: https://api.qaf.ai/v1، ونمط QAF_API_MODE هو search (وتقبل النسخة api كاسم بديل).', style: TextStyle(height: 1.7, fontSize: 12, color: appMuted)),
      const SizedBox(height: 12), const Text('لا تضع أي مفتاح في التطبيق أو في مستودع GitHub. يستخدم قاف لاسترجاع مقاطع الكتب والمراجع، بينما يتولى OpenAI أو Cloudflare Workers AI توليد الإجابة. قد تفرض مزودات الخدمة حدوداً أو حصصاً خارج التطبيق.', style: TextStyle(height: 1.7, fontSize: 12, fontWeight: FontWeight.w700)),
    ]);
  })));
  Widget _statusCard(String title, String subtitle, bool ready, IconData icon) => Card(margin: const EdgeInsets.only(bottom: 10), child: ListTile(leading: Icon(icon), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(subtitle), trailing: Icon(ready ? Icons.check_circle : Icons.info_outline, color: ready ? Colors.green : Colors.orange)));
}

class McpSettingsPage extends StatefulWidget {
  const McpSettingsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<McpSettingsPage> createState() => _McpSettingsPageState();
}

class _McpSettingsPageState extends State<McpSettingsPage> {
  List<Map<String, dynamic>> _servers = [];
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async { try { final me = await widget.api.me(); final prefs = me['preferences']; if (prefs is Map && prefs['mcp_servers'] is List) _servers = (prefs['mcp_servers'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(); } catch (_) {} if (mounted) setState(() => _loading = false); }
  Future<void> _save() async { try { await widget.api.updatePreferences({'mcp_servers': _servers}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ قائمة MCP.'))); } catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); } }
  Future<void> _addServer() async {
    final label = TextEditingController(); final url = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (context) => Directionality(textDirection: TextDirection.rtl, child: AlertDialog(title: const Text('إضافة خادم MCP'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: label, decoration: const InputDecoration(labelText: 'اسم الخادم')), const SizedBox(height: 10), TextField(controller: url, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رابط HTTPS'))]), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إضافة'))])));
    if (result == true) {
      final uri = Uri.tryParse(url.text.trim());
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || label.text.trim().isEmpty) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل اسماً ورابط HTTPS صالحاً.'))); return; }
      if (_servers.length >= 5) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الحد الحالي خمسة خوادم MCP لكل حساب.'))); return; }
      setState(() => _servers.add({'label': label.text.trim(), 'url': uri.toString()})); await _save();
    }
    label.dispose(); url.dispose();
  }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('خوادم MCP'), actions: [IconButton(onPressed: _addServer, icon: const Icon(Icons.add))]), body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(18), children: [const Text('يمكن ربط خوادم MCP بعيدة. تقتصر صلاحية الأدوات في الطلب على الأدوات المصنفة للقراءة، لكن لا تضف إلا خادماً تثق به وتجنب إرسال معلومات حساسة.', style: TextStyle(color: appMuted, height: 1.7)), const SizedBox(height: 15), if (_servers.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(22), child: Center(child: Text('لم تتم إضافة خوادم بعد.')))), ..._servers.asMap().entries.map((entry) => Card(child: ListTile(leading: const Icon(Icons.hub_outlined), title: Text(entry.value['label']?.toString() ?? 'MCP'), subtitle: Text(entry.value['url']?.toString() ?? '', textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis), trailing: IconButton(onPressed: () async { setState(() => _servers.removeAt(entry.key)); await _save(); }, icon: const Icon(Icons.delete_outline, color: Colors.redAccent))))), const SizedBox(height: 16), FilledButton.icon(onPressed: _addServer, icon: const Icon(Icons.add), label: const Text('إضافة خادم'))])));
}

class SourcesPage extends StatefulWidget {
  const SourcesPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<SourcesPage> createState() => _SourcesPageState();
}
class _SourcesPageState extends State<SourcesPage> {
  late Future<Map<String, dynamic>> _future;
  @override
  void initState() { super.initState(); _future = widget.api.sources(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('المصادر الإسلامية')), body: FutureBuilder<Map<String, dynamic>>(future: _future, builder: (context, s) {
    if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
    final sources = (s.data?['sources'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    return ListView(padding: const EdgeInsets.all(17), children: [const Text('تُستخدم هذه المواقع كمصادر للبحث والاستدلال عند توافرها. وجود المصدر في القائمة لا يعني أن كل محتوياته معتمدة أو أن كل إجابة ستستشهد به.', style: TextStyle(color: appMuted, height: 1.7)), const SizedBox(height: 14), ...sources.map((source) { final url = source['url']?.toString() ?? ''; return Card(child: ListTile(leading: const Icon(Icons.menu_book_outlined), title: Text(source['name']?.toString() ?? ''), subtitle: Text(source['kind']?.toString() ?? ''), trailing: const Icon(Icons.open_in_new), onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication))); })]);
  })));
}

class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}
class _FeedbackPageState extends State<FeedbackPage> {
  final _note = TextEditingController();
  int _rating = 5;
  bool _busy = false;
  @override
  void dispose() { _note.dispose(); super.dispose(); }
  Future<void> _send() async { setState(() => _busy = true); try { await widget.api.feedback(_rating, _note.text.trim()); if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('شكراً لملاحظتك.'))); Navigator.pop(context); } } catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); } finally { if (mounted) setState(() => _busy = false); } }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('إرسال ملاحظة')), body: ListView(padding: const EdgeInsets.all(20), children: [const Text('كيف تقيّم تجربتك؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), const SizedBox(height: 13), Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (i) => IconButton(onPressed: () => setState(() => _rating = i + 1), icon: Icon(i < _rating ? Icons.star_rounded : Icons.star_outline_rounded, size: 34, color: Colors.amber)))), const SizedBox(height: 18), TextField(controller: _note, maxLines: 6, maxLength: 1200, decoration: const InputDecoration(hintText: 'اكتب اقتراحك أو بلّغ عن خطأ في إجابة…')), const SizedBox(height: 18), PrimaryButton(label: _busy ? 'جارٍ الإرسال…' : 'إرسال الملاحظة', busy: _busy, onPressed: _busy ? null : _send)])));
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('عن مسلم')), body: ListView(padding: const EdgeInsets.all(22), children: [const SizedBox(height: 15), const Center(child: MuslimMark(size: 78)), const SizedBox(height: 16), const Center(child: Text('مسلم | م', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900))), const Center(child: Text('مساعدك الإسلامي الذكي', style: TextStyle(color: appMuted))), const SizedBox(height: 24), const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('منصة عربية للمحادثة والبحث في الموضوعات الإسلامية، مع اهتمام بإظهار المراجع والتنبيه إلى التحقق من المسائل الشرعية. الإجابات المولدة آلياً ليست بديلاً عن سؤال أهل العلم المؤهلين.', style: TextStyle(height: 1.8)))), const SizedBox(height: 16), const Text('المطور', style: TextStyle(fontWeight: FontWeight.w900)), const ListTile(leading: Icon(Icons.person_outline), title: Text('محمد'), subtitle: Text('@mouhamed_ma')), ListTile(leading: const Icon(Icons.send), title: const Text('قناة المطور على Telegram'), subtitle: const Text('t.me/quran_maa'), onTap: () => launchUrl(Uri.parse('https://t.me/quran_maa'), mode: LaunchMode.externalApplication)), ListTile(leading: const Icon(Icons.camera_alt_outlined), title: const Text('Instagram'), subtitle: const Text('@mohaa_raaa'), onTap: () => launchUrl(Uri.parse('https://www.instagram.com/mohaa_raaa?avpt=MXJ6NzNjbXhndGZsNw=='), mode: LaunchMode.externalApplication)), ListTile(leading: const Icon(Icons.music_note), title: const Text('TikTok'), subtitle: const Text('@moha_maaa'), onTap: () => launchUrl(Uri.parse('https://www.tiktok.com/@moha_maaa'), mode: LaunchMode.externalApplication)), const ListTile(leading: Icon(Icons.email_outlined), title: Text('البريد الإلكتروني'), subtitle: Text('mouhamed.support@gmail.com'))])));
}

class HostedDocumentPage extends StatelessWidget {
  const HostedDocumentPage({super.key, required this.url, required this.title});
  final Uri url; final String title;
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: Text(title)), body: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.policy_outlined, size: 58), const SizedBox(height: 18), const Text('المستند منشور على خادم التطبيق. افتحه في المتصفح لقراءة النص الكامل.', textAlign: TextAlign.center, style: TextStyle(height: 1.7)), const SizedBox(height: 18), SelectableText(url.toString(), textAlign: TextAlign.center), const SizedBox(height: 16), FilledButton.icon(onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication), icon: const Icon(Icons.open_in_new), label: const Text('فتح المستند'))]))));
}
