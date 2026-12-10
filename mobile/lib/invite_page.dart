import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'api_client.dart';
import 'main.dart';

class InvitePage extends StatefulWidget {
  const InvitePage({super.key, required this.api});
  final ApiClient api;
  @override
  State<InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends State<InvitePage> {
  final _name = TextEditingController();
  final _title = TextEditingController(text: 'رفيقك في المعرفة الإسلامية');
  final _message = TextEditingController(text: 'شارك النور والمعرفة مع من تحب.');
  String _theme = 'midnight';
  String _code = '';
  bool _loading = true;
  bool _saving = false;
  String _username = '';

  static const Map<String, List<Color>> _palettes = {
    'midnight': [Color(0xFF111827), Color(0xFF253B65), Color(0xFFB9D3F8)],
    'emerald': [Color(0xFF092D28), Color(0xFF14735E), Color(0xFFBDE7CB)],
    'sand': [Color(0xFF59452E), Color(0xFFB68E5A), Color(0xFFF3DDAF)],
    'royal': [Color(0xFF231B47), Color(0xFF604B9A), Color(0xFFE0D3FF)],
    'blue': [Color(0xFF092E51), Color(0xFF2375AE), Color(0xFFC9E8FF)],
    'rose': [Color(0xFF4C1D36), Color(0xFFAD5579), Color(0xFFFFD6E5)],
  };

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _name.dispose(); _title.dispose(); _message.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final result = await widget.api.me();
      final user = result['user'];
      final prefs = result['preferences'];
      if (user is Map) { _username = user['username']?.toString() ?? ''; _code = user['invite_code']?.toString() ?? ''; }
      if (prefs is Map) {
        _name.text = prefs['invite_name']?.toString() ?? '';
        _title.text = prefs['invite_title']?.toString() ?? _title.text;
        _message.text = prefs['invite_message']?.toString() ?? _message.text;
        final candidate = prefs['invite_theme']?.toString() ?? 'midnight';
        if (_palettes.containsKey(candidate)) _theme = candidate;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.api.updatePreferences({'invite_name': _name.text.trim(), 'invite_title': _title.text.trim(), 'invite_message': _message.text.trim(), 'invite_theme': _theme});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ تصميم بطاقة الدعوة.')));
    } catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  String get _inviteUrl => '${widget.api.baseUrl}/invite/$_code';

  Future<void> _share() async {
    if (_code.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رمز الدعوة غير متاح لهذا الحساب بعد.'))); return; }
    final name = _name.text.trim().isEmpty ? 'صديقي' : _name.text.trim();
    await SharePlus.instance.share(ShareParams(text: '${_title.text.trim()}\n${_message.text.trim()}\n\n$name يدعوك للانضمام إلى مسلم | م.\nرمز الدعوة: $_code\n$_inviteUrl', subject: 'دعوة إلى مسلم | م', title: 'دعوة إلى مسلم | م'));
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(
    appBar: AppBar(title: const Text('بطاقة الدعوة')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 28), children: [
      const Text('صمّم بطاقة دعوة تحمل اسمك ورسالتك واختر الألوان التي تناسبك.', style: TextStyle(color: appMuted, height: 1.7)),
      const SizedBox(height: 18),
      _InviteCard(palette: _palettes[_theme]!, name: _name.text.trim().isEmpty ? _username : _name.text.trim(), title: _title.text.trim(), message: _message.text.trim(), code: _code),
      const SizedBox(height: 24),
      const Text('تخصيص البطاقة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'الاسم المعروض على البطاقة'), onChanged: (_) => setState(() {})),
      const SizedBox(height: 10),
      TextField(controller: _title, maxLength: 60, decoration: const InputDecoration(labelText: 'عنوان البطاقة'), onChanged: (_) => setState(() {})),
      const SizedBox(height: 10),
      TextField(controller: _message, maxLength: 140, maxLines: 2, decoration: const InputDecoration(labelText: 'رسالة الدعوة'), onChanged: (_) => setState(() {})),
      const SizedBox(height: 16),
      const Text('لوحة الألوان', style: TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 10),
      Wrap(spacing: 11, runSpacing: 11, children: _palettes.entries.map((entry) => InkWell(onTap: () => setState(() => _theme = entry.key), borderRadius: BorderRadius.circular(30), child: Container(width: 45, height: 45, decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: entry.value), border: Border.all(color: _theme == entry.key ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor, width: _theme == entry.key ? 3 : 1)), child: _theme == entry.key ? const Icon(Icons.check, color: Colors.white) : null))).toList()),
      const SizedBox(height: 22),
      FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ التصميم')),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: _share, icon: const Icon(Icons.share_outlined), label: const Text('مشاركة الدعوة')),
      const SizedBox(height: 10),
      SelectableText(_inviteUrl, textAlign: TextAlign.center, style: const TextStyle(color: appMuted, fontSize: 11)),
    ]),
  ));
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.palette, required this.name, required this.title, required this.message, required this.code});
  final List<Color> palette;
  final String name, title, message, code;

  @override
  Widget build(BuildContext context) => Center(
    child: Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()..setEntry(3, 2, .0013)..rotateX(-.045)..rotateY(.035)..rotateZ(-.012),
      child: Container(
        width: math.min(MediaQuery.of(context).size.width - 42, 420),
        height: 255,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [palette[0], palette[1], palette[0]]),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: palette[2].withOpacity(.6), width: 1.1),
          boxShadow: [BoxShadow(color: palette[1].withOpacity(.38), blurRadius: 30, offset: const Offset(0, 20)), BoxShadow(color: Colors.black.withOpacity(.16), blurRadius: 7, offset: const Offset(0, 7))],
        ),
        child: Stack(children: [
          Positioned(left: -30, top: -45, child: Container(width: 190, height: 190, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: palette[2].withOpacity(.12), width: 26)))),
          Positioned(right: -22, bottom: -65, child: Container(width: 190, height: 190, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: palette[2].withOpacity(.10), width: 24)))),
          Padding(padding: const EdgeInsets.fromLTRB(22, 20, 22, 18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Container(width: 42, height: 42, decoration: BoxDecoration(color: palette[2].withOpacity(.17), borderRadius: BorderRadius.circular(13), border: Border.all(color: palette[2].withOpacity(.35))), child: Center(child: Text('م', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, color: palette[2])))), const SizedBox(width: 10), Text('مسلم | م', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)), const Spacer(), Icon(Icons.auto_awesome, color: palette[2], size: 21)]),
            const Spacer(),
            Text(title.isEmpty ? 'رفيقك في المعرفة الإسلامية' : title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900, height: 1.25)),
            const SizedBox(height: 8),
            Text(message, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withOpacity(.83), fontSize: 12, height: 1.55, fontWeight: FontWeight.w600)),
            const Spacer(),
            Row(children: [Expanded(child: Text(name.isEmpty ? 'دعوة من صديق' : 'من $name', style: TextStyle(color: palette[2], fontWeight: FontWeight.w800, fontSize: 13))), if (code.isNotEmpty) Text(code, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 13))]),
          ])),
        ]),
      ),
    ),
  );
}
