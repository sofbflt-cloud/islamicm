import 'dart:async';

import 'package:flutter/material.dart';

import 'offline_services.dart';

class OfflineAssetsPage extends StatefulWidget {
  const OfflineAssetsPage({super.key});

  @override
  State<OfflineAssetsPage> createState() => _OfflineAssetsPageState();
}

class _OfflineAssetsPageState extends State<OfflineAssetsPage> {
  final _shamelaUrl = TextEditingController(text: shamelaOfficialDatabaseUrl);
  final _librarySearch = TextEditingController();
  List<OfflineLibraryHit> _libraryHits = [];
  bool _searchBusy = false;
  bool _libraryBusy = false;
  bool _modelBusy = false;
  bool _libraryInstalled = false;
  bool _modelDownloaded = false;
  bool _modelLoaded = false;
  double _libraryProgress = 0;
  double _modelProgress = 0;
  double _loadProgress = 0;
  double _extractProgress = 0;
  String? _message;
  String? _error;
  int _databaseCount = 0;
  int _tableCount = 0;
  int _narratorCount = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _shamelaUrl.dispose();
    _librarySearch.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final library = LocalShamelaLibrary.instance;
    final model = OfflineModelService.instance;
    final installed = await library.isInstalled;
    final databases = await library.indexedDatabaseCount;
    final tables = await library.indexedTableCount;
    final narrators = await library.indexedNarratorCount;
    final downloaded = await model.isDownloaded;
    final loaded = await model.isLoaded;
    if (!mounted) return;
    setState(() {
      _libraryInstalled = installed;
      _databaseCount = databases;
      _tableCount = tables;
      _narratorCount = narrators;
      _modelDownloaded = downloaded;
      _modelLoaded = loaded;
    });
  }

  Future<void> _downloadLibrary() async {
    setState(() {
      _libraryBusy = true;
      _libraryProgress = 0;
      _extractProgress = 0;
      _error = null;
      _message = 'جارٍ تنزيل حزمة بيانات المكتبة داخل التطبيق…';
    });
    try {
      await LocalShamelaLibrary.instance.downloadAndInstall(
        _shamelaUrl.text.trim(),
        onDownloadProgress: (value) {
          if (mounted) setState(() => _libraryProgress = value);
        },
        onExtractProgress: (value) {
          if (mounted) {
            setState(() {
              _extractProgress = value;
              _message = 'جارٍ فك ضغط الملفات وفحص قواعد البيانات…';
            });
          }
        },
      );
      await _refresh();
      if (mounted) {
        setState(() {
          _message = 'تم تثبيت قاعدة البيانات وفهرسة جداولها داخل مساحة التطبيق الخاصة.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _libraryBusy = false);
    }
  }

  Future<void> _searchLibrary() async {
    final query = _librarySearch.text.trim();
    if (query.length < 2) {
      setState(() => _error = 'اكتب كلمتين أو حرفين على الأقل للبحث.');
      return;
    }
    setState(() {
      _searchBusy = true;
      _error = null;
      _libraryHits = [];
    });
    try {
      final hits = await LocalShamelaLibrary.instance.search(query, limit: 10);
      if (mounted) {
        setState(() {
          _libraryHits = hits;
          _message = hits.isEmpty
              ? 'لم يُعثر على نتائج مطابقة في الفهرس المحلي.'
              : 'عدد النتائج المحلية: ' + hits.length.toString();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _searchBusy = false);
    }
  }

  Future<void> _downloadModel() async {
    setState(() {
      _modelBusy = true;
      _modelProgress = 0;
      _error = null;
      _message = 'جارٍ تنزيل نموذج الذكاء الاصطناعي إلى مساحة التطبيق الخاصة…';
    });
    try {
      await OfflineModelService.instance.download(
        onProgress: (value) {
          if (mounted) setState(() => _modelProgress = value);
        },
      );
      await _refresh();
      if (mounted) setState(() => _message = 'اكتمل تنزيل النموذج والتحقق من ملف GGUF.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _modelBusy = false);
    }
  }

  Future<void> _loadModel() async {
    setState(() {
      _modelBusy = true;
      _loadProgress = 0;
      _error = null;
      _message = 'جارٍ تجهيز النموذج في ذاكرة الهاتف…';
    });
    StreamSubscription<double>? subscription;
    try {
      subscription = OfflineModelService.instance.loadProgress.listen((value) {
        if (mounted) setState(() => _loadProgress = value);
      });
      await OfflineModelService.instance.load();
      await _refresh();
      if (mounted) setState(() => _message = 'النموذج المحلي جاهز. يمكنك اختيار وضع «دون اتصال» في شاشة المحادثة.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      await subscription?.cancel();
      if (mounted) setState(() => _modelBusy = false);
    }
  }

  Future<void> _unloadModel() async {
    try {
      await OfflineModelService.instance.unload();
      await _refresh();
      if (mounted) setState(() => _message = 'تم إيقاف النموذج وتحرير ذاكرته.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _deleteModel() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف النموذج المحلي؟'),
        content: const Text('سيتم حذف ملف النموذج من مساحة التطبيق وتحرير مساحة التخزين. يمكنك تنزيله مجدداً لاحقاً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف النموذج')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await OfflineModelService.instance.deleteModel();
      await _refresh();
      if (mounted) setState(() => _message = 'تم حذف ملف النموذج المحلي.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _deleteLibrary() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إزالة المكتبة المحلية؟'),
        content: const Text('سيتم حذف ملفات المكتبة المفكوكة وفهرس البحث من مساحة التطبيق. لن يتأثر النموذج المحلي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إزالة')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await LocalShamelaLibrary.instance.deleteLibrary();
      await _refresh();
      if (mounted) setState(() => _message = 'تمت إزالة المكتبة المحلية.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('المكتبة والذكاء المحلي'),
            actions: [
              IconButton(
                tooltip: 'تحديث الحالة',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              _introCard(context),
              const SizedBox(height: 14),
              _libraryCard(context),
              const SizedBox(height: 14),
              _modelCard(context),
              const SizedBox(height: 14),
              _offlineNotes(context),
              if (_message != null) ...[
                const SizedBox(height: 12),
                _notice(_message!, false),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                _notice(_error!, true),
              ],
            ],
          ),
        ),
      );

  Widget _introCard(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.offline_bolt_rounded, size: 32, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مسلم يعمل حتى دون إنترنت', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    SizedBox(height: 6),
                    Text('نزّل مصادر الشاملة ونموذج اللغة إلى الجهاز مرة واحدة. بعد اكتمال التثبيت تستطيع البحث في المكتبة وتشغيل إجابات نصية محلية دون اتصال.', style: TextStyle(height: 1.65, color: Colors.grey)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _libraryCard(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.menu_book_rounded, size: 25),
                const SizedBox(width: 9),
                const Expanded(child: Text('المكتبة الإسلامية — الشاملة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                _statePill(_libraryInstalled ? 'مثبّتة' : 'غير مثبتة', _libraryInstalled),
              ]),
              const SizedBox(height: 9),
              const Text(
                'سيُنزل التطبيق ملف ZIP ثم يفك ضغطه ويفحص قواعد البيانات داخل مجلد التطبيق. التنزيل والتثبيت والبحث تتم من هذه الشاشة دون فتح المتصفح.',
                style: TextStyle(height: 1.65, color: Colors.grey),
              ),
              const SizedBox(height: 13),
              TextField(
                controller: _shamelaUrl,
                keyboardType: TextInputType.url,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'رابط ملف بيانات المكتبة',
                  hintText: 'https://…/shamela-database.zip',
                  prefixIcon: Icon(Icons.link_rounded),
                  helperText: 'التنزيل وفك الضغط يجريان داخل التطبيق، دون فتح متصفح خارجي.',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _shamelaUrl.text = shamelaOfficialDatabaseUrl),
                    icon: const Icon(Icons.verified_outlined, size: 17),
                    label: const Text('البيانات الكاملة الرسمية'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _shamelaUrl.text = shamelaMediaFireShareUrl),
                    icon: const Icon(Icons.cloud_download_outlined, size: 17),
                    label: const Text('رابط MediaFire المرفق'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'تنبيه: رابط MediaFire المرسل يشير إلى حزمة برنامج Linux الأساسية؛ تحتوي فهرس الكتب وبيانات الرواة لكنها لا تتضمن وحدها كل نصوص الكتب. رابط البيانات الكاملة الرسمي هو الخيار المناسب لتنزيل محتوى الكتب. يحاول التطبيق حل رابط MediaFire داخلياً ثم يبدأ التنزيل دون مغادرة الشاشة.',
                style: TextStyle(color: Colors.grey, fontSize: 11, height: 1.55),
              ),
              if (_libraryBusy) ...[
                const SizedBox(height: 13),
                Text('التنزيل: ' + (_libraryProgress * 100).toStringAsFixed(0) + '%'),
                LinearProgressIndicator(value: _libraryProgress),
                const SizedBox(height: 8),
                Text('فك الضغط: ' + (_extractProgress * 100).toStringAsFixed(0) + '%'),
                LinearProgressIndicator(value: _extractProgress),
              ],
              const SizedBox(height: 13),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _libraryBusy ? null : _downloadLibrary,
                  icon: Icon(_libraryInstalled ? Icons.sync_rounded : Icons.download_rounded),
                  label: Text(_libraryBusy ? 'جارٍ تثبيت المكتبة…' : (_libraryInstalled ? 'تحديث / إعادة تثبيت المكتبة' : 'تنزيل وتثبيت داخل التطبيق')),
                ),
              ),
              if (_libraryInstalled) ...[
                const SizedBox(height: 8),
                Text(
                  'قواعد SQLite: ' + _databaseCount.toString() +
                  '  •  جداول مفهرسة: ' + _tableCount.toString() +
                  '  •  سجلات الرواة: ' + _narratorCount.toString(),
                  style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _librarySearch,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _searchLibrary(),
                  decoration: InputDecoration(
                    hintText: 'ابحث داخل كتب الشاملة المثبّتة',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      onPressed: _searchBusy ? null : _searchLibrary,
                      icon: const Icon(Icons.arrow_forward_rounded),
                    ),
                  ),
                ),
                if (_searchBusy)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: LinearProgressIndicator(),
                  ),
                ..._libraryHits.map((hit) => ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(hit.citationLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      subtitle: Text(hit.databaseName, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                          child: SelectableText(hit.text, style: const TextStyle(height: 1.7)),
                        ),
                      ],
                    )),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _libraryBusy ? null : _deleteLibrary,
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                    label: const Text('إزالة المكتبة من الجهاز', style: TextStyle(color: Colors.redAccent)),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _modelCard(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.memory_rounded, size: 25),
                const SizedBox(width: 9),
                const Expanded(child: Text('نموذج ذكاء اصطناعي محلي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                _statePill(_modelLoaded ? 'يعمل' : (_modelDownloaded ? 'منزّل' : 'غير مثبت'), _modelLoaded || _modelDownloaded),
              ]),
              const SizedBox(height: 9),
              const Text('Qwen3-1.7B · GGUF · Q4_K_M', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('حجم الملف نحو 1.28GB. يتم تشغيله على الهاتف عبر llama.cpp، ويُنزل مرة واحدة إلى مساحة التطبيق الخاصة.', style: TextStyle(height: 1.65, color: Colors.grey)),
              const SizedBox(height: 8),
              const Text('المصدر: Hugging Face · الترخيص: Apache-2.0', style: TextStyle(fontSize: 12, color: Colors.grey)),
              if (_modelBusy) ...[
                const SizedBox(height: 13),
                Text(_modelDownloaded ? 'تحميل الذاكرة: ' + (_loadProgress * 100).toStringAsFixed(0) + '%' : 'التنزيل: ' + (_modelProgress * 100).toStringAsFixed(0) + '%'),
                LinearProgressIndicator(value: _modelDownloaded ? _loadProgress : _modelProgress),
              ],
              const SizedBox(height: 13),
              if (!_modelDownloaded)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _modelBusy ? null : _downloadModel,
                    icon: const Icon(Icons.download_rounded),
                    label: Text(_modelBusy ? 'جارٍ تنزيل النموذج…' : 'تنزيل النموذج المحلي'),
                  ),
                )
              else if (!_modelLoaded)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _modelBusy ? null : _loadModel,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(_modelBusy ? 'جارٍ تشغيل النموذج…' : 'تحميل النموذج إلى الذاكرة وتشغيله'),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _modelBusy ? null : _unloadModel,
                    icon: const Icon(Icons.pause_rounded),
                    label: const Text('إيقاف النموذج وتحرير الذاكرة'),
                  ),
                ),
              if (_modelDownloaded)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _modelBusy ? null : _deleteModel,
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                    label: const Text('حذف ملف النموذج', style: TextStyle(color: Colors.redAccent)),
                  ),
                ),
              const SizedBox(height: 4),
              const Text('النموذج النصي المحلي لا يحلل الصور حالياً. تحليل الصور يحتاج وضع الإنترنت.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ),
      );

  Widget _offlineNotes(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('ملاحظات مهمة قبل التثبيت', style: TextStyle(fontWeight: FontWeight.w900)),
              SizedBox(height: 8),
              Text('• تأكد من وجود مساحة حرة كافية لحجم ملف المكتبة بعد فك ضغطه، إضافة إلى 1.28GB للنموذج المحلي.', style: TextStyle(height: 1.6, color: Colors.grey)),
              Text('• تشغيل النموذج يعتمد على ذاكرة الهاتف والمعالج؛ بعض الأجهزة قد تكون بطيئة أو لا تملك ذاكرة كافية لتحميله.', style: TextStyle(height: 1.6, color: Colors.grey)),
              Text('• لا تُرسل الأسئلة إلى الخادم عند تفعيل الوضع المحلي. وتبقى الملفات المخزنة ضمن مساحة التطبيق الخاصة.', style: TextStyle(height: 1.6, color: Colors.grey)),
              Text('• أجوبة النموذج المحلي ليست فتوى. راجع النص الأصلي والطبعة والصفحة، واستشر أهل العلم في الأحكام.', style: TextStyle(height: 1.6, color: Colors.grey)),
            ],
          ),
        ),
      );

  Widget _statePill(String label, bool ready) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: ready ? Colors.green.withOpacity(.12) : Colors.grey.withOpacity(.12),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: ready ? Colors.green : Colors.grey)),
      );

  Widget _notice(String text, bool error) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: error ? Colors.redAccent.withOpacity(.09) : Colors.green.withOpacity(.09),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(text, style: TextStyle(height: 1.6, color: error ? Colors.redAccent : Colors.green, fontWeight: FontWeight.w700)),
      );
}
