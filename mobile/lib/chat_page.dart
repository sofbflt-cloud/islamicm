import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'invite_page.dart';
import 'offline_assets_page.dart';
import 'offline_services.dart';
import 'main.dart';
import 'settings_pages.dart';

class ChatMessage {
  ChatMessage({required this.role, required this.content, this.sources = const [], this.pending = false, this.attachmentName});
  final String role;
  final String content;
  final List<Map<String, dynamic>> sources;
  final bool pending;
  final String? attachmentName;
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.api, required this.onLogout, required this.onThemeChanged});
  final ApiClient api;
  final VoidCallback onLogout;
  final ValueChanged<String> onThemeChanged;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _text = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _imagePicker = ImagePicker();
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final List<ChatMessage> _messages = [];
  String? _conversationId;
  XFile? _attachment;
  bool _busy = false;
  bool _localMode = false;
  bool _listening = false;
  bool _speechAvailable = false;
  bool _ttsReady = false;
  Map<String, dynamic>? _user;
  List<Map<String, dynamic>> _conversations = [];
  String _language = 'ar';

  @override
  void initState() {
    super.initState();
    _loadAccount();
    _loadConversations();
    _setupVoice();
  }

  @override
  void dispose() {
    _text.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    _tts.stop();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    try {
      final result = await widget.api.me();
      final user = result['user'];
      final preferences = result['preferences'];
      if (!mounted) return;
      setState(() {
        _user = user is Map<String, dynamic> ? user : null;
        if (preferences is Map && preferences['language'] is String) _language = preferences['language'] as String;
      });
      if (preferences is Map && preferences['theme'] is String) widget.onThemeChanged(preferences['theme'] as String);
    } catch (_) {}
  }

  Future<void> _loadConversations() async {
    try {
      final result = await widget.api.conversations();
      final items = (result['conversations'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (mounted) setState(() => _conversations = items);
    } catch (_) {}
  }

  Future<void> _setupVoice() async {
    try {
      _speechAvailable = await _speech.initialize(onStatus: (status) { if (status == 'done' || status == 'notListening') { if (mounted) setState(() => _listening = false); } }, onError: (_) { if (mounted) setState(() => _listening = false); });
      await _tts.setSpeechRate(.46);
      await _tts.setPitch(1.0);
      _ttsReady = true;
    } catch (_) {
      _speechAvailable = false;
      _ttsReady = false;
    }
    if (mounted) setState(() {});
  }

  void _newChat() {
    setState(() { _conversationId = null; _messages.clear(); _attachment = null; _text.clear(); });
    Navigator.pop(context);
  }

  Future<void> _openConversation(String id) async {
    Navigator.pop(context);
    setState(() { _busy = true; _messages.clear(); _conversationId = id; });
    try {
      final result = await widget.api.conversation(id);
      final list = (result['messages'] as List? ?? []).whereType<Map>().map((item) {
        final row = Map<String, dynamic>.from(item);
        final rawSources = row['sources'];
        return ChatMessage(
          role: row['role']?.toString() ?? 'assistant',
          content: row['content']?.toString() ?? '',
          attachmentName: row['attachment_name']?.toString(),
          sources: rawSources is List ? rawSources.whereType<Map>().map((x) => Map<String, dynamic>.from(x)).toList() : const [],
        );
      }).toList();
      if (mounted) setState(() => _messages.addAll(list));
      _jumpToBottom();
    } catch (error) {
      if (mounted) _toast(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteConversation(String id) async {
    try {
      await widget.api.deleteConversation(id);
      if (_conversationId == id) setState(() { _conversationId = null; _messages.clear(); });
      await _loadConversations();
      if (mounted) _toast('تم حذف المحادثة.');
    } catch (error) { if (mounted) _toast(error.toString()); }
  }

  Future<void> _chooseImage(ImageSource source) async {
    try {
      final file = await _imagePicker.pickImage(source: source, imageQuality: 78, maxWidth: 1800, maxHeight: 1800);
      if (file != null && mounted) setState(() => _attachment = file);
    } catch (_) {
      if (mounted) _toast('تعذر فتح الصور. تحقق من أذونات التطبيق.');
    }
  }

  void _showAttachmentOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('اختيار صورة من المعرض'), onTap: () { Navigator.pop(context); _chooseImage(ImageSource.gallery); }),
        ListTile(leading: const Icon(Icons.camera_alt_outlined), title: const Text('التقاط صورة بالكاميرا'), onTap: () { Navigator.pop(context); _chooseImage(ImageSource.camera); }),
      ]))),
    );
  }

  Future<void> _toggleVoice() async {
    if (!_speechAvailable) { _toast('الإدخال الصوتي غير متاح على هذا الجهاز أو لم يُمنح إذن الميكروفون.'); return; }
    if (_listening) { await _speech.stop(); if (mounted) setState(() => _listening = false); return; }
    try {
      await _speech.listen(
        localeId: _language == 'en' ? 'en_US' : (_language == 'fr' ? 'fr_FR' : 'ar_SA'),
        onResult: (result) {
          _text.text = result.recognizedWords;
          _text.selection = TextSelection.collapsed(offset: _text.text.length);
          if (mounted) setState(() {});
        },
      );
      if (mounted) setState(() => _listening = true);
    } catch (_) { _toast('تعذر بدء التسجيل الصوتي.'); }
  }

  Future<void> _speak(String text) async {
    if (!_ttsReady || text.isEmpty) { _toast('تحويل النص إلى كلام غير متاح حالياً.'); return; }
    try {
      await _tts.stop();
      await _tts.setLanguage(_language == 'en' ? 'en-US' : (_language == 'fr' ? 'fr-FR' : 'ar-SA'));
      await _tts.speak(text);
    } catch (_) { _toast('تعذر تشغيل الصوت.'); }
  }

  Future<void> _send() async {
    if (_busy) return;
    final question = _text.text.trim();
    final selected = _attachment;
    if (question.isEmpty && selected == null) return;

    if (_localMode) {
      if (selected != null) {
        _toast('تحليل الصور يتطلب وضع «مع الإنترنت». النموذج المحلي الحالي نصّي فقط.');
        return;
      }
      if (question.isEmpty) return;
      if (!await OfflineModelService.instance.isLoaded) {
        _toast('النموذج المحلي غير محمّل. افتح «المكتبة والذكاء المحلي» ثم نزّله وشغّله.');
        return;
      }
    }

    if (selected != null) {
      final size = await selected.length();
      if (size > 7 * 1024 * 1024) {
        _toast('حجم الصورة كبير. اختر صورة أقل من 7 ميغابايت.');
        return;
      }
    }

    Map<String, dynamic>? imagePayload;
    if (selected != null) {
      final bytes = await selected.readAsBytes();
      final name = selected.name.toLowerCase();
      final mime = name.endsWith('.png')
          ? 'image/png'
          : (name.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      imagePayload = {
        'name': selected.name,
        'mime_type': mime,
        'data': base64Encode(bytes),
      };
    }

    setState(() {
      _busy = true;
      _messages.add(ChatMessage(
        role: 'user',
        content: question.isEmpty ? 'حلّل الصورة المرفقة.' : question,
        attachmentName: selected?.name,
      ));
      _messages.add(ChatMessage(role: 'assistant', content: '', pending: true));
      _text.clear();
      _attachment = null;
    });
    _jumpToBottom();

    try {
      if (_localMode) {
        final previous = _messages.where((item) => !item.pending).toList();
        if (previous.isNotEmpty && previous.last.role == 'user') {
          previous.removeLast();
        }
        final history = previous.reversed.take(6).toList().reversed
            .map((item) => <String, String>{
                  'role': item.role,
                  'content': item.content,
                })
            .toList();
        final references = await LocalShamelaLibrary.instance.search(
          question,
          limit: 6,
        );
        final answer = StringBuffer();
        await for (final token in OfflineModelService.instance.generate(
          question: question,
          references: references,
          history: history,
        )) {
          answer.write(token);
        }
        final sourceMaps = references
            .map((hit) => hit.toSourceMap())
            .toList(growable: false);
        if (mounted) {
          setState(() {
            _messages.removeWhere((item) => item.pending);
            _messages.add(ChatMessage(
              role: 'assistant',
              content: answer.toString().trim().isEmpty
                  ? 'لم يُنشئ النموذج إجابة. جرّب سؤالاً أقصر أو أعد تحميل النموذج.'
                  : answer.toString().trim(),
              sources: sourceMaps,
            ));
          });
        }
      } else {
        final result = await widget.api.chat(
          question,
          conversationId: _conversationId,
          image: imagePayload,
        );
        final sources = (result['sources'] as List? ?? [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        final id = result['conversation_id']?.toString();
        if (mounted) {
          setState(() {
            _conversationId = id;
            _messages.removeWhere((item) => item.pending);
            _messages.add(ChatMessage(
              role: 'assistant',
              content: result['answer']?.toString() ?? '',
              sources: sources,
            ));
          });
          _loadConversations();
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _messages.removeWhere((item) => item.pending);
          _messages.add(ChatMessage(
            role: 'assistant',
            content: 'تعذر الحصول على إجابة.\n\n' + error.toString(),
          ));
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      _jumpToBottom();
    }
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
    });
  }

  void _toast(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));

  void _openSettings() {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(api: widget.api, onLogout: widget.onLogout, onThemeChanged: widget.onThemeChanged)));
  }

  void _openOfflineAssets() {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => const OfflineAssetsPage()));
  }

  void _openProfile() {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => ProfilePage(api: widget.api, onLogout: widget.onLogout)));
  }

  void _openInvite() {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => InvitePage(api: widget.api)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            leading: Builder(builder: (context) => IconButton(onPressed: () => Scaffold.of(context).openDrawer(), icon: const Icon(Icons.menu_rounded))),
            title: Row(mainAxisSize: MainAxisSize.min, children: [const MuslimMark(size: 30), const SizedBox(width: 9), const Text('مسلم')]),
            actions: [
              IconButton(onPressed: _openProfile, icon: const Icon(Icons.account_circle_outlined), tooltip: 'الملف الشخصي'),
              IconButton(onPressed: _newChat, icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'محادثة جديدة'),
            ],
          ),
          drawer: _buildDrawer(),
          body: Column(children: [
            Expanded(child: _messages.isEmpty ? _buildWelcome() : _buildMessages()),
            _buildComposer(),
            SafeArea(top: false, child: Padding(padding: const EdgeInsets.only(bottom: 5, top: 3), child: Text('قد تحتوي الإجابات المولدة آلياً على أخطاء؛ راجع المصادر.', style: TextStyle(color: appMuted.withOpacity(.75), fontSize: 10, fontWeight: FontWeight.w500)))),
          ]),
        ),
      );

  Widget _buildWelcome() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 24),
        children: [
          const SizedBox(height: 18),
          Center(
            child: Column(
              children: [
                const MuslimMark(size: 58),
                const SizedBox(height: 18),
                Text(
                  'مسلم',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.6,
                      ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'مساعدك للمعرفة والبحث الإسلامي',
                  style: TextStyle(color: appMuted, fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 24),
                const Text(
                  'كيف أساعدك اليوم؟',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 3, bottom: 11),
            child: Text('ابدأ بسؤال', style: TextStyle(color: appMuted, fontWeight: FontWeight.w600, fontSize: 12)),
          ),
          _suggestion('ما معنى آية الكرسي وما فضلها؟', Icons.menu_book_outlined),
          _suggestion('تحقق من صحة حديث: إنما الأعمال بالنيات.', Icons.verified_outlined),
          _suggestion('لخّص أحكام صلاة المسافر مع المصادر.', Icons.mosque_outlined),
        ],
      );

  Widget _suggestion(String text, IconData icon) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Material(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(17), child: InkWell(borderRadius: BorderRadius.circular(17), onTap: () { _text.text = text; _send(); }, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16), child: Row(children: [Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 13), Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))), const Icon(Icons.arrow_back, size: 17, color: appMuted)])))));

  Widget _buildMessages() => ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        itemCount: _messages.length,
        itemBuilder: (context, index) {
          final item = _messages[index];
          final isUser = item.role == 'user';
          return TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, progress, child) => Opacity(
              opacity: progress,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - progress)),
                child: child,
              ),
            ),
            child: Align(
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * (isUser ? .88 : .98),
                ),
                margin: EdgeInsets.only(bottom: isUser ? 17 : 22),
                padding: isUser
                    ? const EdgeInsets.fromLTRB(15, 12, 15, 12)
                    : const EdgeInsets.fromLTRB(3, 2, 3, 6),
                decoration: isUser
                    ? BoxDecoration(
                        color: appPanel2,
                        borderRadius: BorderRadius.circular(21),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isUser) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MuslimMark(size: 23),
                          const SizedBox(width: 8),
                          const Text(
                            'مسلم',
                            style: TextStyle(
                              color: appMuted,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.pending)
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TypingIndicator(),
                          SizedBox(width: 10),
                          Text(
                            'أفكر في سؤالك…',
                            style: TextStyle(color: appMuted, fontWeight: FontWeight.w500, fontSize: 13),
                          ),
                        ],
                      )
                    else if (isUser)
                      Text(
                        item.content,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.65),
                      )
                    else
                      MarkdownBody(
                        data: item.content,
                        selectable: true,
                        onTapLink: (text, href, title) {
                          if (href != null) launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
                        },
                        styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                          p: const TextStyle(fontSize: 15, height: 1.78, fontWeight: FontWeight.w400, color: Colors.white),
                          h1: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, height: 1.35),
                          h2: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white, height: 1.4),
                          h3: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white),
                          listBullet: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                          code: const TextStyle(color: Colors.white, backgroundColor: appPanel2),
                          blockquote: const TextStyle(color: appMuted, fontSize: 14, height: 1.65),
                        ),
                      ),
                    if (item.attachmentName != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 9),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.image_outlined, size: 16, color: appMuted),
                            const SizedBox(width: 6),
                            Text(item.attachmentName!, style: const TextStyle(color: appMuted, fontSize: 12)),
                          ],
                        ),
                      ),
                    if (!isUser && item.sources.isNotEmpty) _buildSources(item.sources),
                    if (!isUser && !item.pending)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'استمع للإجابة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _speak(item.content),
                              icon: const Icon(Icons.volume_up_outlined, size: 18, color: appMuted),
                            ),
                            IconButton(
                              tooltip: 'نسخ الإجابة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: item.content));
                                if (mounted) _toast('تم نسخ الإجابة.');
                              },
                              icon: const Icon(Icons.copy_rounded, size: 17, color: appMuted),
                            ),
                            IconButton(
                              tooltip: 'مشاركة الإجابة',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => SharePlus.instance.share(
                                ShareParams(text: item.content, subject: 'إجابة من مسلم'),
                              ),
                              icon: const Icon(Icons.ios_share_rounded, size: 17, color: appMuted),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  Widget _buildSources(List<Map<String, dynamic>> sources) => Padding(padding: const EdgeInsets.only(top: 10), child: Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.07), borderRadius: BorderRadius.circular(14)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('المصادر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)), const SizedBox(height: 7), ...sources.take(10).map((source) {
    final href = source['url']?.toString() ?? '';
    final title = source['title']?.toString() ?? href;
    return InkWell(onTap: () { if (href.isNotEmpty) { final uri = Uri.tryParse(href); if (uri != null && uri.hasScheme) launchUrl(uri, mode: LaunchMode.externalApplication); } }, child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [const Icon(Icons.open_in_new, size: 14, color: appMuted), const SizedBox(width: 8), Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12, fontWeight: FontWeight.w700)))])));
  })])));

  Widget _quickAction(String title, IconData icon, String prompt) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: appPanel,
          borderRadius: BorderRadius.circular(28),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: _busy
                ? null
                : () {
                    _text.text = prompt;
                    _text.selection = TextSelection.collapsed(offset: prompt.length);
                    _inputFocus.requestFocus();
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _buildComposer() => Padding(
        padding: const EdgeInsets.fromLTRB(15, 5, 15, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_messages.isEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _quickAction(
                      'اشرح آية',
                      Icons.menu_book_rounded,
                      'اشرح لي الآية التالية مع ذكر السورة والآية والمراجع الموثوقة: ',
                    ),
                    _quickAction(
                      'تحقق من الحديث',
                      Icons.verified_outlined,
                      'تحقق من صحة الحديث التالي، واذكر التخريج وأقوال أهل العلم والمصادر: ',
                    ),
                    _quickAction(
                      'سؤال فقهي',
                      Icons.balance_rounded,
                      'بيّن حكم المسألة التالية مع ذكر أقوال أهل العلم وأدلتهم باختصار: ',
                    ),
                  ],
                ),
              ),
            if (_attachment != null)
              Container(
                margin: const EdgeInsets.only(top: 8, bottom: 7),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: appPanel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: appLine),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(File(_attachment!.path), width: 48, height: 48, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_attachment!.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    IconButton(
                      onPressed: () => setState(() => _attachment = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 7),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsetsDirectional.fromSTEB(7, 6, 7, 6),
              decoration: BoxDecoration(
                color: appPanel,
                borderRadius: BorderRadius.circular(27),
                border: Border.all(color: _text.text.isNotEmpty ? const Color(0xFF55555B) : appLine, width: .9),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _localMode
                        ? () => _toast('تحليل الصور متاح في وضع الإنترنت فقط.')
                        : _showAttachmentOptions,
                    tooltip: 'إرفاق صورة',
                    icon: const Icon(Icons.add_rounded, color: Colors.white, size: 24),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      focusNode: _inputFocus,
                      minLines: 1,
                      maxLines: 6,
                      textInputAction: TextInputAction.newline,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 15, height: 1.45, fontWeight: FontWeight.w400),
                      decoration: const InputDecoration(
                        hintText: 'اسأل مسلم…',
                        filled: false,
                        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 11),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _busy ? null : _toggleVoice,
                    tooltip: _listening ? 'إيقاف التسجيل' : 'إدخال صوتي',
                    icon: Icon(
                      _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                      color: _listening ? Colors.white : appMuted,
                      size: 21,
                    ),
                  ),
                  AnimatedScale(
                    scale: _busy ? .92 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: IconButton(
                        onPressed: _busy ? null : _send,
                        tooltip: 'إرسال',
                        icon: Icon(
                          _busy ? Icons.hourglass_top_rounded : Icons.arrow_upward_rounded,
                          color: appBlack,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _buildDrawer() => Drawer(
        child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 18), child: Row(children: [const MuslimMark(size: 48), const SizedBox(width: 12), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('مسلم | م', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), Text('رفيقك في المعرفة الإسلامية', style: TextStyle(color: appMuted, fontSize: 12))]))])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 13), child: FilledButton.icon(onPressed: _newChat, icon: const Icon(Icons.add), label: const Text('محادثة جديدة'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)))),
          const SizedBox(height: 12),
          ListTile(leading: const Icon(Icons.person_outline), title: const Text('الملف الشخصي'), onTap: _openProfile),
          ListTile(leading: const Icon(Icons.card_giftcard_outlined), title: const Text('بطاقة دعوة صديق'), onTap: _openInvite),
          ListTile(leading: const Icon(Icons.tune_rounded), title: const Text('الإعدادات والتخصيص'), onTap: _openSettings),
          SwitchListTile(
            secondary: const Icon(Icons.offline_bolt_rounded),
            title: const Text('استخدام النموذج المحلي'),
            subtitle: const Text('إجابة على الجهاز دون إرسال السؤال إلى الخادم'),
            value: _localMode,
            onChanged: (value) {
              setState(() => _localMode = value);
              Navigator.pop(context);
            },
          ),
          ListTile(leading: const Icon(Icons.menu_book_outlined), title: const Text('إدارة المكتبة المحلية'), onTap: _openOfflineAssets),
          const Divider(height: 14),
          const Padding(padding: EdgeInsets.fromLTRB(18, 8, 18, 6), child: Text('المحادثات الأخيرة', style: TextStyle(color: appMuted, fontWeight: FontWeight.w800, fontSize: 12))),
          Expanded(child: _conversations.isEmpty ? const Center(child: Text('لا توجد محادثات سابقة', style: TextStyle(color: appMuted))) : ListView.builder(itemCount: _conversations.length, itemBuilder: (context, index) {
            final item = _conversations[index];
            final id = item['id']?.toString() ?? '';
            return ListTile(dense: true, leading: const Icon(Icons.chat_bubble_outline, size: 19), title: Text(item['title']?.toString() ?? 'محادثة', maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () => _openConversation(id), trailing: PopupMenuButton<String>(onSelected: (value) { if (value == 'delete') _deleteConversation(id); }, itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('حذف المحادثة'))], child: const Icon(Icons.more_horiz, color: appMuted)));
          })),
          const Divider(height: 1),
          Padding(padding: const EdgeInsets.all(16), child: Text(_user?['username']?.toString() ?? 'حساب مسلم', style: const TextStyle(fontWeight: FontWeight.w800))),
        ])),
      );
}


class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 39,
        height: 20,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(3, (index) {
            final begin = index * .18;
            final end = (begin + .62).clamp(0.0, 1.0).toDouble();
            return AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final value = CurvedAnimation(
                  parent: _controller,
                  curve: Interval(begin, end, curve: Curves.easeInOut),
                ).value;
                return Container(
                  width: 6,
                  height: 6 + (value * 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.45 + value * .55),
                    borderRadius: BorderRadius.circular(20),
                  ),
                );
              },
            );
          }),
        ),
      );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.api, required this.onLogout});
  final ApiClient api;
  final VoidCallback onLogout;
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async { try { final result = await widget.api.me(); if (mounted) setState(() { _data = result['user'] is Map ? Map<String, dynamic>.from(result['user']) : null; _loading = false; }); } catch (_) { if (mounted) setState(() => _loading = false); } }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('الملف الشخصي')), body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(20), children: [
    const SizedBox(height: 18), Center(child: CircleAvatar(radius: 44, backgroundColor: Theme.of(context).colorScheme.surface, child: const Icon(Icons.person_outline, size: 42))), const SizedBox(height: 14),
    Center(child: Text(_data?['username']?.toString() ?? 'مستخدم مسلم', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
    Center(child: Text(_data?['email']?.toString() ?? '', style: const TextStyle(color: appMuted))),
    const SizedBox(height: 22),
    _ProfileStat(label: 'عدد الدعوات', value: (_data?['referral_count'] ?? 0).toString(), icon: Icons.group_outlined),
    const SizedBox(height: 12),
    Card(child: Padding(padding: const EdgeInsets.all(17), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('هوية المطور', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)), const SizedBox(height: 12), const Text('محمد · @mouhamed_ma', style: TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 8), const Text('قناة المطور: t.me/quran_maa', style: TextStyle(color: appMuted)), const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, children: [TextButton.icon(onPressed: () => launchUrl(Uri.parse('https://t.me/quran_maa'), mode: LaunchMode.externalApplication), icon: const Icon(Icons.send), label: const Text('تيليغرام')), TextButton.icon(onPressed: () => launchUrl(Uri.parse('https://www.instagram.com/mohaa_raaa?avpt=MXJ6NzNjbXhndGZsNw=='), mode: LaunchMode.externalApplication), icon: const Icon(Icons.camera_alt_outlined), label: const Text('إنستغرام')), TextButton.icon(onPressed: () => launchUrl(Uri.parse('https://www.tiktok.com/@moha_maaa'), mode: LaunchMode.externalApplication), icon: const Icon(Icons.music_note), label: const Text('تيك توك'))])]))),
    ListTile(leading: const Icon(Icons.card_giftcard_outlined), title: const Text('تخصيص بطاقة الدعوة'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvitePage(api: widget.api)))),
    ListTile(leading: const Icon(Icons.mail_outline), title: const Text('التواصل مع المطور'), subtitle: const Text('mouhamed.support@gmail.com'), onTap: () => launchUrl(Uri.parse('mailto:mouhamed.support@gmail.com'))),
    const SizedBox(height: 14),
    OutlinedButton.icon(onPressed: _confirmDelete, icon: const Icon(Icons.delete_outline, color: Colors.redAccent), label: const Text('حذف الحساب وبياناته', style: TextStyle(color: Colors.redAccent))),
  ])));

  Future<void> _confirmDelete() async {
    final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('حذف الحساب نهائياً؟'), content: const Text('سيتم حذف حسابك ومحادثاتك وإعداداتك من مساحة البيانات الأساسية. هذا الإجراء لا يمكن التراجع عنه.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف الحساب'))]));
    if (confirm != true) return;
    try { await widget.api.deleteAccount(); widget.onLogout(); if (mounted) Navigator.pop(context); }
    catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()))); }
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.label, required this.value, required this.icon});
  final String label; final String value; final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [Icon(icon, size: 25, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 12), Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))), Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))])));
}
