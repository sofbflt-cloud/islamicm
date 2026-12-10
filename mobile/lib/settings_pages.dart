import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'main.dart';
import 'offline_assets_page.dart';
import 'profile_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.api, required this.onLogout, required this.onThemeChanged});
  final ApiClient api;
  final VoidCallback onLogout;
  final ValueChanged<String> onThemeChanged;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: Directionality.of(context),
        child: Scaffold(
          appBar: AppBar(title: const Text('الإعدادات')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(15, 10, 15, 28),
            children: [
              _group(context, 'الحساب', [
                _item(context, Icons.person_outline, 'الملف الشخصي', 'الاسم والصورة وإعدادات الحساب', () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfilePage(api: api, onLogout: onLogout)))),
              ]),
              _group(context, 'التخصيص', [
                _item(context, Icons.tune_rounded, 'تعليمات المساعد وطول الإجابة', 'خصّص أسلوب الرد وطوله', () => Navigator.push(context, MaterialPageRoute(builder: (_) => PreferencesPage(api: api, onThemeChanged: onThemeChanged)))),
                _item(context, Icons.language_rounded, 'لغة الرد', 'العربية والإنجليزية والفرنسية', () => Navigator.push(context, MaterialPageRoute(builder: (_) => PreferencesPage(api: api, onThemeChanged: onThemeChanged)))),
              ]),
              _group(context, 'خدمات التطبيق', [
                _item(context, Icons.offline_bolt_rounded, 'المحتوى دون اتصال', 'إدارة المكتبة المحلية على هذا الجهاز', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OfflineAssetsPage()))),
              ]),
              _group(context, 'المعرفة والمصادر', [
                _item(context, Icons.menu_book_outlined, 'المصادر الإسلامية', 'المواقع والموسوعات المعتمدة للبحث', () => Navigator.push(context, MaterialPageRoute(builder: (_) => SourcesPage(api: api)))),
                _item(context, Icons.rate_review_outlined, 'إرسال ملاحظة', 'ساعدنا على تحسين جودة الإجابات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => FeedbackPage(api: api)))),
              ]),
              _group(context, 'عن التطبيق', [
                _item(context, Icons.info_outline, 'هوية التطبيق', 'رسالة التطبيق وإصداره', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPage()))),
                _item(context, Icons.code_rounded, 'هوية المطوّر', 'قنوات التواصل والحسابات الرسمية', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DeveloperIdentityPage()))),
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
              const Center(child: Text('مسلم | م · إصدار 1.3.0', style: TextStyle(color: appMuted, fontSize: 11))),
            ],
          ),
        ),
      );

  Widget _group(BuildContext context, String title, List<Widget> children) => Padding(padding: const EdgeInsets.only(bottom: 20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Padding(padding: const EdgeInsets.fromLTRB(8, 3, 8, 9), child: Text(title, style: const TextStyle(color: appMuted, fontSize: 14, fontWeight: FontWeight.w800))), Container(decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(21), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.7))), child: Column(children: children))]));

  Widget _item(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
        leading: Container(width: 42, height: 42, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(14)), child: Icon(icon, size: 21)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        subtitle: Text(subtitle, style: const TextStyle(color: appMuted, fontSize: 13, height: 1.45, fontWeight: FontWeight.w500)),
        trailing: const Icon(Icons.chevron_left, color: appMuted),
        onTap: onTap,
      );

  Future<void> _open(BuildContext context, ApiClient api, String path, String title) async {
    final url = Uri.parse('${api.baseUrl}$path');
    await Navigator.push(context, MaterialPageRoute(builder: (_) => HostedDocumentPage(url: url, title: title)));
  }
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
        _language = p['language']?.toString() ?? 'ar';
        _length = p['response_length']?.toString() ?? 'medium';
        _haptics = (p['haptics'] ?? 1) == 1 || p['haptics'] == true;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final updated = await widget.api.updatePreferences({
        'language': _language,
        'response_length': _length,
        'custom_instructions': _instructions.text,
        'haptics': _haptics,
      });
      final saved = updated['preferences'];
      if (saved is! Map ||
          saved['language']?.toString() != _language ||
          saved['response_length']?.toString() != _length) {
        throw const ApiException('لم يؤكد الخادم حفظ جميع التفضيلات.');
      }
      appLocale.value = Locale(_language);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ التفضيلات والتحقق منها.')),
        );
        Navigator.pop(context);
      }
    } catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: const Text('التخصيص'), actions: [IconButton(onPressed: _saving || _loading ? null : _save, icon: const Icon(Icons.check_rounded))]), body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(18), children: [
    const Text('تجربة المساعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)), const SizedBox(height: 12),
    _select('لغة الرد', _language, const {'ar': 'العربية', 'en': 'English', 'fr': 'Français'}, (v) => setState(() => _language = v)),
    const SizedBox(height: 10), 
    const SizedBox(height: 10), _select('طول الإجابة', _length, const {'short': 'مختصرة', 'medium': 'متوسطة', 'long': 'مفصلة'}, (v) => setState(() => _length = v)),
    const SizedBox(height: 10), SwitchListTile(title: const Text('الاهتزاز اللمسي'), subtitle: const Text('استخدام الاستجابة اللمسية عندما يدعمها الجهاز.'), value: _haptics, onChanged: (v) => setState(() => _haptics = v)),
    const SizedBox(height: 20), const Text('تعليمات مخصصة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)), const SizedBox(height: 8), const Text('اكتب تفضيلاتك في طريقة الشرح، مستوى التفصيل، أو أسلوب ترتيب الإجابة.', style: TextStyle(color: appMuted, fontSize: 12)), const SizedBox(height: 12),
    TextField(controller: _instructions, maxLines: 7, maxLength: 2000, decoration: const InputDecoration(hintText: 'مثال: أفضّل الجداول المختصرة مع ذكر المصادر في نهاية كل إجابة.')),
    const SizedBox(height: 20), PrimaryButton(label: _saving ? 'جارٍ الحفظ…' : 'حفظ التغييرات', busy: _saving, onPressed: _saving ? null : _save),
  ])));

  Widget _select(String title, String value, Map<String, String> options, ValueChanged<String> onChanged) => Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8), child: Row(children: [Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700))), DropdownButton<String>(value: options.containsKey(value) ? value : options.keys.first, underline: const SizedBox(), items: options.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: (v) { if (v != null) onChanged(v); })])));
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
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: const Text('المصادر الإسلامية')), body: FutureBuilder<Map<String, dynamic>>(future: _future, builder: (context, s) {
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
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: const Text('إرسال ملاحظة')), body: ListView(padding: const EdgeInsets.all(20), children: [const Text('كيف تقيّم تجربتك؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), const SizedBox(height: 13), Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (i) => IconButton(onPressed: () => setState(() => _rating = i + 1), icon: Icon(i < _rating ? Icons.star_rounded : Icons.star_outline_rounded, size: 34, color: Colors.amber)))), const SizedBox(height: 18), TextField(controller: _note, maxLines: 6, maxLength: 1200, decoration: const InputDecoration(hintText: 'اكتب اقتراحك أو بلّغ عن خطأ في إجابة…')), const SizedBox(height: 18), PrimaryButton(label: _busy ? 'جارٍ الإرسال…' : 'إرسال الملاحظة', busy: _busy, onPressed: _busy ? null : _send)])));
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: Directionality.of(context),
        child: Scaffold(
          appBar: AppBar(title: const Text('هوية التطبيق')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 32),
            children: [
              const Center(child: MuslimMark(size: 82)),
              const SizedBox(height: 18),
              Text(
                'مسلم | م',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 7),
              Text(
                'مساعدك للمعرفة والبحث الإسلامي',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: appMuted,
                    ),
              ),
              const SizedBox(height: 25),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    'مسلم تطبيق عربي للمحادثة والبحث في الموضوعات الإسلامية، مع اهتمام بعرض المراجع والتنبيه إلى التحقق من المسائل الشرعية. الإجابات المولدة آلياً أداة مساعدة وليست بديلاً عن الرجوع إلى المصادر الأصلية أو سؤال أهل العلم المؤهلين.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          height: 1.8,
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('الإصدار'),
                  subtitle: const Text('1.3.0'),
                ),
              ),
            ],
          ),
        ),
      );
}

class HostedDocumentPage extends StatelessWidget {
  const HostedDocumentPage({super.key, required this.url, required this.title});
  final Uri url; final String title;
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: Text(title)), body: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.policy_outlined, size: 58), const SizedBox(height: 18), const Text('المستند منشور على خادم التطبيق. افتحه في المتصفح لقراءة النص الكامل.', textAlign: TextAlign.center, style: TextStyle(height: 1.7)), const SizedBox(height: 18), SelectableText(url.toString(), textAlign: TextAlign.center), const SizedBox(height: 16), FilledButton.icon(onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication), icon: const Icon(Icons.open_in_new), label: const Text('فتح المستند'))]))));
}
