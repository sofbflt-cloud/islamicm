import 'package:flutter/material.dart';

import 'api_client.dart';
import 'main.dart' show appMuted, appPanel, appPanel2;

class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _posts = [];
  String? _myId;
  String? _tag;
  String? _error;
  bool _loading = false;
  bool _moreLoading = false;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
    _load(refresh: true);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadIdentity() async {
    try {
      final value = await widget.api.me();
      final user = value['user'];
      if (mounted) setState(() => _myId = user is Map ? user['id']?.toString() : null);
    } catch (_) {}
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loading || _moreLoading || !_hasMore) return;
    if (_scroll.position.extentAfter < 450) _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading || _moreLoading) return;
    if (refresh) {
      setState(() { _loading = true; _error = null; _hasMore = true; });
    } else {
      if (!_hasMore) return;
      setState(() => _moreLoading = true);
    }
    try {
      final before = !refresh && _posts.isNotEmpty ? _posts.last['created_at']?.toString() : null;
      final result = await widget.api.communityPosts(before: before, tag: _tag, limit: 20);
      final items = (result['posts'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        if (refresh) _posts.clear();
        _posts.addAll(items);
        _hasMore = items.length == 20;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() { _loading = false; _moreLoading = false; });
    }
  }

  void _toast(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _compose() async {
    final text = TextEditingController();
    final tags = TextEditingController();
    var visibility = 'public';
    final submit = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: appPanel,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) => Padding(
          padding: EdgeInsets.fromLTRB(18, 8, 18, MediaQuery.of(context).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('منشور جديد', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: text,
                autofocus: true,
                minLines: 4,
                maxLines: 7,
                maxLength: 4000,
                decoration: const InputDecoration(
                  hintText: 'شارك فائدة أو سؤالاً أو تجربة نافعة…',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: tags,
                decoration: const InputDecoration(
                  labelText: 'وسوم اختيارية',
                  hintText: 'القرآن، الصلاة، الأخلاق',
                  prefixIcon: Icon(Icons.sell_outlined),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: visibility,
                decoration: const InputDecoration(labelText: 'خصوصية المنشور'),
                items: const [
                  DropdownMenuItem(value: 'public', child: Text('عام — يراه الجميع')),
                  DropdownMenuItem(value: 'followers', child: Text('المتابعون فقط')),
                  DropdownMenuItem(value: 'private', child: Text('أنا فقط')),
                ],
                onChanged: (value) => update(() => visibility = value ?? 'public'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  if (text.text.trim().length < 2) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('اكتب محتوى المنشور أولاً.')),
                    );
                    return;
                  }
                  Navigator.pop(sheetContext, true);
                },
                icon: const Icon(Icons.send_rounded),
                label: const Text('نشر'),
              ),
              const SizedBox(height: 4),
              const Text(
                'النشر النصي متاح حالياً؛ رفع الصور يحتاج تفعيل تخزين الوسائط.',
                textAlign: TextAlign.center,
                style: TextStyle(color: appMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
    if (submit == true) {
      try {
        final values = tags.text.split(RegExp(r'[,،]')).map((item) => item.trim()).where((item) => item.isNotEmpty).take(5).toList();
        await widget.api.createCommunityPost(
          content: text.text.trim(),
          visibility: visibility,
          tags: values,
        );
        await _load(refresh: true);
        if (mounted) _toast('تم نشر المشاركة.');
      } catch (error) {
        if (mounted) _toast(error.toString());
      }
    }
    text.dispose();
    tags.dispose();
  }

  Future<void> _like(Map<String, dynamic> post) async {
    final id = post['id']?.toString() ?? '';
    final index = _posts.indexWhere((item) => item['id'] == id);
    if (id.isEmpty || index < 0) return;
    final previous = _posts[index]['liked_by_me'] == true;
    final count = (_posts[index]['likes_count'] as num?)?.toInt() ?? 0;
    setState(() {
      _posts[index]['liked_by_me'] = !previous;
      _posts[index]['likes_count'] = count + (previous ? -1 : 1);
    });
    try {
      final value = await widget.api.toggleCommunityLike(id);
      if (mounted) setState(() {
        _posts[index]['liked_by_me'] = value['liked'] == true;
        _posts[index]['likes_count'] = (value['likes_count'] as num?)?.toInt() ?? count;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _posts[index]['liked_by_me'] = previous;
          _posts[index]['likes_count'] = count;
        });
        _toast(error.toString());
      }
    }
  }

  Future<void> _follow(Map<String, dynamic> post) async {
    final id = post['author_id']?.toString() ?? '';
    if (id.isEmpty || id == _myId) return;
    final old = post['following_author'] == true;
    try {
      final value = await widget.api.toggleCommunityFollow(id);
      if (!mounted) return;
      setState(() {
        for (final item in _posts.where((item) => item['author_id'] == id)) {
          item['following_author'] = value['following'] == true;
        }
      });
    } catch (error) {
      if (mounted) _toast(error.toString());
    }
  }

  Future<void> _save(Map<String, dynamic> post) async {
    try {
      final result = await widget.api.toggleCommunitySave(post['id'].toString());
      if (mounted) _toast(result['saved'] == true ? 'أُضيف إلى المحفوظات.' : 'أُزيل من المحفوظات.');
    } catch (error) {
      if (mounted) _toast(error.toString());
    }
  }

  Future<void> _delete(Map<String, dynamic> post) async {
    final id = post['id']?.toString() ?? '';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المنشور؟'),
        content: const Text('سيتم حذف المنشور وتعليقاته وتفاعلاته.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.api.deleteCommunityPost(id);
      if (mounted) setState(() => _posts.removeWhere((item) => item['id'] == id));
    } catch (error) {
      if (mounted) _toast(error.toString());
    }
  }

  Future<void> _report(Map<String, dynamic> post) async {
    try {
      await widget.api.reportCommunityPost(post['id'].toString(), 'مراجعة محتوى المنشور');
      if (mounted) _toast('تم إرسال البلاغ للمراجعة.');
    } catch (error) {
      if (mounted) _toast(error.toString());
    }
  }

  Future<void> _comments(Map<String, dynamic> post) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: appPanel,
      builder: (_) => CommunityCommentsSheet(api: widget.api, postId: post['id'].toString()),
    );
    if (mounted) _load(refresh: true);
  }

  void _filterTag(String value) {
    setState(() => _tag = _tag == value ? null : value);
    _load(refresh: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('المجتمع الإسلامي'),
          actions: [
            IconButton(onPressed: () => _load(refresh: true), icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث'),
            IconButton(onPressed: _compose, icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'منشور جديد'),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _compose,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('اكتب منشوراً'),
        ),
        body: Column(
          children: [
            if (_tag != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: InputChip(label: Text('وسم: ' + _tag!), onDeleted: () => _filterTag(_tag!)),
                ),
              ),
            Expanded(
              child: _loading && _posts.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _posts.isEmpty
                      ? _buildError()
                      : _posts.isEmpty
                          ? _buildEmpty()
                          : RefreshIndicator(
                              onRefresh: () => _load(refresh: true),
                              child: ListView.separated(
                                controller: _scroll,
                                padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
                                itemCount: _posts.length + (_moreLoading ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  if (index >= _posts.length) return const Padding(
                                    padding: EdgeInsets.all(18),
                                    child: Center(child: CircularProgressIndicator()),
                                  );
                                  return _card(_posts[index]);
                                },
                              ),
                            ),
            ),
          ],
        ),
      );

  Widget _card(Map<String, dynamic> post) {
    final id = post['author_id']?.toString() ?? '';
    final mine = id.isNotEmpty && id == _myId;
    final visibility = post['visibility']?.toString() ?? 'public';
    final tags = (post['tags'] as List? ?? []).map((item) => item.toString()).toList();
    final created = _relativeTime(post['created_at']?.toString());
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: appPanel2, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.person_outline_rounded, color: Colors.white70),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(post['author_name']?.toString() ?? 'مسلم', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(created + ' · ' + _visibilityLabel(visibility), style: const TextStyle(color: appMuted, fontSize: 11)),
                    ],
                  ),
                ),
                if (!mine)
                  TextButton(
                    onPressed: () => _follow(post),
                    child: Text(post['following_author'] == true ? 'تتابعه' : 'متابعة'),
                  ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'save') _save(post);
                    if (value == 'report') _report(post);
                    if (value == 'delete') _delete(post);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'save', child: Text('حفظ المنشور')),
                    if (!mine) const PopupMenuItem(value: 'report', child: Text('الإبلاغ عن المنشور')),
                    if (mine) const PopupMenuItem(value: 'delete', child: Text('حذف المنشور')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SelectableText(post['content']?.toString() ?? '', style: const TextStyle(fontSize: 15, height: 1.75)),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: tags.map((tag) => ActionChip(
                  label: Text('#' + tag, style: const TextStyle(fontSize: 11)),
                  onPressed: () => _filterTag(tag),
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
            ],
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _like(post),
                    icon: Icon(
                      post['liked_by_me'] == true ? Icons.favorite : Icons.favorite_border,
                      color: post['liked_by_me'] == true ? Colors.redAccent : appMuted,
                    ),
                    label: Text((post['likes_count'] ?? 0).toString()),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: () => _comments(post),
                    icon: const Icon(Icons.mode_comment_outlined),
                    label: Text((post['comments_count'] ?? 0).toString()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() => Center(
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 42, color: appMuted),
              const SizedBox(height: 12),
              const Text('تعذر تحميل المجتمع', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(_error ?? '', textAlign: TextAlign.center, style: const TextStyle(color: appMuted)),
              const SizedBox(height: 14),
              FilledButton.icon(onPressed: () => _load(refresh: true), icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );

  Widget _buildEmpty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.forum_outlined, size: 52, color: appMuted),
              const SizedBox(height: 14),
              const Text('ابدأ مجتمعاً نافعاً', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 7),
              const Text('شارك فائدة أو سؤالاً نافعاً، وتفاعل باحترام مع الآخرين.', textAlign: TextAlign.center, style: TextStyle(color: appMuted, height: 1.6)),
              const SizedBox(height: 18),
              FilledButton.icon(onPressed: _compose, icon: const Icon(Icons.edit_outlined), label: const Text('إنشاء أول منشور')),
            ],
          ),
        ),
      );

  String _visibilityLabel(String value) {
    if (value == 'followers') return 'للمتابعين';
    if (value == 'private') return 'خاص';
    return 'عام';
  }

  String _relativeTime(String? raw) {
    final value = DateTime.tryParse(raw ?? '')?.toLocal();
    if (value == null) return 'الآن';
    final diff = DateTime.now().difference(value);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inHours < 1) return 'منذ ' + diff.inMinutes.toString() + ' د';
    if (diff.inDays < 1) return 'منذ ' + diff.inHours.toString() + ' س';
    if (diff.inDays < 7) return 'منذ ' + diff.inDays.toString() + ' ي';
    return value.day.toString() + '/' + value.month.toString() + '/' + value.year.toString();
  }
}

class CommunityCommentsSheet extends StatefulWidget {
  const CommunityCommentsSheet({super.key, required this.api, required this.postId});
  final ApiClient api;
  final String postId;

  @override
  State<CommunityCommentsSheet> createState() => _CommunityCommentsSheetState();
}

class _CommunityCommentsSheetState extends State<CommunityCommentsSheet> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await widget.api.communityComments(widget.postId);
      if (!mounted) return;
      setState(() {
        _comments = (result['comments'] as List? ?? [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final value = _controller.text.trim();
    if (value.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.api.addCommunityComment(widget.postId, value);
      _controller.clear();
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.of(context).viewInsets.bottom + 12),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * .68,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('التعليقات', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                          ? Center(child: Text(_error!, style: const TextStyle(color: appMuted)))
                          : _comments.isEmpty
                              ? const Center(child: Text('لا توجد تعليقات بعد. كن أول من يشارك.', style: TextStyle(color: appMuted)))
                              : ListView.separated(
                                  itemCount: _comments.length,
                                  separatorBuilder: (_, __) => const Divider(height: 14),
                                  itemBuilder: (context, index) {
                                    final item = _comments[index];
                                    final reply = item['parent_id'] != null;
                                    return Padding(
                                      padding: EdgeInsetsDirectional.only(start: reply ? 24 : 0),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(item['author_name']?.toString() ?? 'مسلم', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                          const SizedBox(height: 4),
                                          Text(item['content']?.toString() ?? '', style: const TextStyle(height: 1.6)),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1200,
                        decoration: const InputDecoration(hintText: 'اكتب تعليقاً…', counterText: ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
