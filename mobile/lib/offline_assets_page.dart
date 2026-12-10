import 'dart:async';

import 'package:flutter/material.dart';

import 'offline_services.dart';

class OfflineAssetsPage extends StatefulWidget {
  const OfflineAssetsPage({super.key});

  @override
  State<OfflineAssetsPage> createState() => _OfflineAssetsPageState();
}

class _OfflineAssetsPageState extends State<OfflineAssetsPage> {
  final _librarySearch = TextEditingController();
  List<OfflineLibraryHit> _libraryHits = [];
  bool _searchBusy = false;
  bool _modelBusy = false;
  bool _libraryInstalled = false;
  bool _refreshing = false;
  bool _libraryRefreshQueued = false;
  bool _modelDownloaded = false;
  bool _modelLoaded = false;
  double _loadProgress = 0;
  String? _message;
  String? _error;
  int _databaseCount = 0;
  int _tableCount = 0;
  int _narratorCount = 0;
  int _libraryInstalledSizeBytes = 0;
  DeviceRuntimeStats? _deviceStats;

  @override
  void initState() {
    super.initState();
    LocalShamelaLibrary.instance.downloadState.addListener(_onLibraryDownloadStateChanged);
    _refresh();
  }

  void _onLibraryDownloadStateChanged() {
    final state = LocalShamelaLibrary.instance.downloadState.value;
    if (state.installed && !_libraryInstalled) {
      if (_refreshing) {
        _libraryRefreshQueued = true;
      } else {
        unawaited(_refresh());
      }
    }
  }

  @override
  void dispose() {
    LocalShamelaLibrary.instance.downloadState.removeListener(_onLibraryDownloadStateChanged);
    _librarySearch.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _libraryRefreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final library = LocalShamelaLibrary.instance;
      final model = OfflineModelService.instance;
      await library.initializeBackgroundDownloads();
      await library.refreshDownloadState();
      final installed = await library.isInstalled;
      final databases = await library.indexedDatabaseCount;
      final tables = await library.indexedTableCount;
      final narrators = await library.indexedNarratorCount;
      final installedSize = await library.installedSizeBytes;
      final deviceStats = await readDeviceRuntimeStats();
      await model.initializeBackgroundDownloads();
      await model.refreshDownloadState();
      final downloaded = await model.isDownloaded;
      final loaded = await model.isLoaded;
      if (!mounted) return;
      setState(() {
        _libraryInstalled = installed;
        _databaseCount = databases;
        _tableCount = tables;
        _narratorCount = narrators;
        _libraryInstalledSizeBytes = installedSize;
        _deviceStats = deviceStats;
        _modelDownloaded = downloaded;
        _modelLoaded = loaded;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      _refreshing = false;
      if (_libraryRefreshQueued && mounted) {
        _libraryRefreshQueued = false;
        unawaited(_refresh());
      }
    }
  }

  Future<void> _downloadLibrary() async {
    setState(() {
      _error = null;
      _message = null;
    });
    try {
      await LocalShamelaLibrary.instance.downloadAndInstall(shamelaOfficialDatabaseUrl);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('بدأ تنزيل المكتبة في الخلفية. يمكنك مغادرة الصفحة أو التطبيق.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }


  Future<void> _controlLibrary(Future<bool> Function() action, String label) async {
    try {
      final changed = await action();
      await LocalShamelaLibrary.instance.refreshDownloadState();
      if (mounted && !changed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('لم ينفذ النظام ' + label + '. قد لا يدعم مصدر الملف الاستئناف الجزئي.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _controlModel(Future<bool> Function() action, String label) async {
    try {
      final changed = await action();
      await OfflineModelService.instance.refreshDownloadState();
      if (mounted && !changed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('لم يتم تنفيذ ' + label + '. تحقق من حالة التنزيل ثم حاول مجدداً.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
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
      _error = null;
      _message = null;
    });
    try {
      await OfflineModelService.instance.download();
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('بدأ تنزيل النموذج في الخلفية. يمكنك متابعة المحادثة.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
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
        textDirection: Directionality.of(context),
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
              const SizedBox(height: 12),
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
          padding: const EdgeInsets.all(15),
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

  Widget _libraryCard(BuildContext context) =>
      ValueListenableBuilder<OfflineLibraryDownloadState>(
        valueListenable: LocalShamelaLibrary.instance.downloadState,
        builder: (context, transfer, _) {
          final installed = _libraryInstalled || transfer.installed;
          final busy = transfer.isBusy;
          final percent = (transfer.progress * 100).round();
          final statusLabel = transfer.installing
              ? 'جارٍ التثبيت'
              : transfer.isWaitingToRetry
                  ? 'إعادة المحاولة'
                  : transfer.isActive
                      ? 'قيد التنزيل'
                      : installed
                          ? 'مثبّتة'
                          : transfer.error != null
                              ? 'تعذّر التنزيل'
                              : 'غير مثبتة';

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.menu_book_rounded, size: 25),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'المكتبة الإسلامية — الشاملة',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      _statePill(statusLabel, installed),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'نزّل قاعدة الشاملة مرة واحدة لتبحث في الكتب محلياً. يعمل التنزيل في الخلفية ولا يتوقف لمجرد مغادرة هذه الصفحة.',
                    style: TextStyle(height: 1.7, color: Color(0xFFB8B8BD), fontSize: 14),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.verified_rounded, color: Colors.white),
                        SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('مصدر بيانات المكتبة المثبّت', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                              SizedBox(height: 4),
                              Text('مصدر ثابت داخل التطبيق ولا يمكن تغييره من حساب المستخدم.', style: TextStyle(color: Color(0xFF9B9BA2), fontSize: 12)),
                            ],
                          ),
                        ),
                        Icon(Icons.lock_outline_rounded, color: Color(0xFF9B9BA2), size: 19),
                      ],
                    ),
                  ),
                  if (transfer.expectedBytes != null || transfer.downloadedBytes > 0 || installed) ...[
                    const SizedBox(height: 12),
                    Text(
                      'الحجم المتوقع: ' + formatStorageBytes(transfer.expectedBytes),
                      style: const TextStyle(fontSize: 12, color: Color(0xFFB8B8BD), fontWeight: FontWeight.w600),
                    ),
                    if (transfer.downloadedBytes > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'تم تنزيل: ' + formatStorageBytes(transfer.downloadedBytes) +
                              (transfer.expectedBytes == null ? '' : ' من ' + formatStorageBytes(transfer.expectedBytes)),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2)),
                        ),
                      ),
                    if (transfer.networkSpeedMbPerSecond != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'السرعة: ' + transfer.networkSpeedMbPerSecond!.toStringAsFixed(2) + ' MB/s' +
                              (transfer.timeRemaining == null ? '' : ' · المتبقي ' + transfer.timeRemaining!.inMinutes.toString() + ' دقيقة'),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2)),
                        ),
                      ),
                  ],
                  if (installed) ...[
                    const SizedBox(height: 7),
                    Text(
                      'حجم المكتبة المثبّتة: ' + formatStorageBytes(_libraryInstalledSizeBytes),
                      style: const TextStyle(fontSize: 12, color: Color(0xFFB8B8BD), fontWeight: FontWeight.w600),
                    ),
                    if (_deviceStats != null)
                      Text(
                        'المساحة المتبقية في الجهاز: ' + formatStorageBytes(_deviceStats!.availableStorageBytes),
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2)),
                      ),
                  ],
                  if (transfer.isActive) ...[
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          transfer.isPaused
                              ? 'التنزيل متوقف مؤقتاً'
                              : transfer.isWaitingToRetry
                                  ? 'إعادة المحاولة تلقائياً'
                                  : 'التنزيل مستمر في الخلفية',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        Text('$percent%', style: const TextStyle(color: Color(0xFF9B9BA2), fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 9),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        value: transfer.progress <= 0 ? null : transfer.progress,
                        minHeight: 7,
                        backgroundColor: const Color(0xFF222225),
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'يمكنك مغادرة الصفحة. قد يوقف Android المهمة مؤقتاً وفق قيود الطاقة، ثم يستأنفها إذا سمح مصدر الملف بذلك.',
                      style: TextStyle(color: Color(0xFF9B9BA2), fontSize: 12, height: 1.55),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (!transfer.isPaused)
                          OutlinedButton.icon(
                            onPressed: () => _controlLibrary(
                              LocalShamelaLibrary.instance.pauseDownload,
                              'الإيقاف المؤقت',
                            ),
                            icon: const Icon(Icons.pause_rounded, size: 17),
                            label: const Text('إيقاف مؤقت'),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: () => _controlLibrary(
                              LocalShamelaLibrary.instance.resumeDownload,
                              'الاستئناف',
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, size: 17),
                            label: const Text('استئناف'),
                          ),
                        TextButton.icon(
                          onPressed: () => _controlLibrary(
                            LocalShamelaLibrary.instance.cancelDownload,
                            'الإلغاء',
                          ),
                          icon: const Icon(Icons.close_rounded, size: 17),
                          label: const Text('إلغاء'),
                        ),
                      ],
                    ),
                  ],
                  if (transfer.installing) ...[
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('فك ضغط المكتبة وفهرستها', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        Text(
                          '\${(transfer.extractProgress * 100).round()}%',
                          style: const TextStyle(color: Color(0xFF9B9BA2), fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        value: transfer.extractProgress <= 0 ? null : transfer.extractProgress,
                        minHeight: 7,
                        backgroundColor: const Color(0xFF222225),
                        color: Colors.white,
                      ),
                    ),
                  ],
                  if (transfer.error != null) ...[
                    const SizedBox(height: 13),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF241719),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0xFF503033), width: .7),
                      ),
                      child: Text(
                        transfer.error!,
                        style: const TextStyle(color: Color(0xFFE7A5A8), fontSize: 12, height: 1.55),
                      ),
                    ),
                  ],
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: busy ? null : _downloadLibrary,
                      icon: Icon(
                        busy
                            ? (transfer.installing ? Icons.folder_open_rounded : Icons.downloading_rounded)
                            : (installed ? Icons.sync_rounded : Icons.download_rounded),
                      ),
                      label: Text(
                        transfer.installing
                            ? 'جارٍ تجهيز المكتبة…'
                            : transfer.isActive
                                ? 'التنزيل مستمر في الخلفية'
                                : transfer.error != null
                                    ? 'إعادة محاولة التنزيل'
                                    : installed
                                        ? 'تحديث المكتبة'
                                        : 'تنزيل المكتبة',
                      ),
                    ),
                  ),
                  if (installed) ...[
                    const SizedBox(height: 10),
                    Text(
                      'قواعد SQLite: $_databaseCount  •  الجداول المفهرسة: $_tableCount  •  سجلات الرواة: $_narratorCount',
                      style: const TextStyle(color: Color(0xFFB8B8BD), fontWeight: FontWeight.w600, fontSize: 12, height: 1.6),
                    ),
                    const SizedBox(height: 13),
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
                          title: Text(hit.citationLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          subtitle: Text(hit.databaseName, style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2))),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                              child: SelectableText(hit.text, style: const TextStyle(fontSize: 14, height: 1.75)),
                            ),
                          ],
                        )),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: busy ? null : _deleteLibrary,
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                        label: const Text('إزالة المكتبة من الجهاز', style: TextStyle(color: Colors.redAccent)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );

  Widget _modelCard(BuildContext context) => ValueListenableBuilder<OfflineModelDownloadState>(
        valueListenable: OfflineModelService.instance.downloadState,
        builder: (context, transfer, _) {
          final downloaded = _modelDownloaded || transfer.downloaded;
          final downloading = transfer.isActive;
          final waitingRetry = transfer.isWaitingToRetry;
          final ready = _modelLoaded || downloaded;
          final percent = (transfer.progress * 100).round();
          final statusLabel = _modelLoaded
              ? 'يعمل'
              : downloaded
                  ? 'جاهز للتشغيل'
                  : waitingRetry
                      ? 'إعادة المحاولة'
                      : downloading
                          ? 'قيد التنزيل'
                          : transfer.error != null
                              ? 'يحتاج إعادة المحاولة'
                              : 'غير مثبت';

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF222225),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.memory_rounded, size: 21),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Text(
                          'الذكاء الاصطناعي المحلي',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      _statePill(statusLabel, ready),
                    ],
                  ),
                  const SizedBox(height: 17),
                  const Text(
                    'Qwen3 · 1.7B · Q4_K_M',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'نموذج لغوي يعمل على الهاتف دون اتصال. يُنزّل مرة واحدة ويُحفظ داخل مساحة التطبيق الخاصة.',
                    style: TextStyle(fontSize: 13, height: 1.6, color: const Color(0xFF9B9BA2)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 5,
                    children: [
                      Text(
                        'الحجم المرجعي: ' + OfflineModelService.modelSizeLabel,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2), fontWeight: FontWeight.w600),
                      ),
                      const Text('Apache-2.0', style: TextStyle(fontSize: 12, color: Color(0xFF9B9BA2))),
                    ],
                  ),
                  if (transfer.expectedBytes != null || transfer.downloadedBytes > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        'حجم الملف حسب الخادم: ' + formatStorageBytes(transfer.expectedBytes) +
                            (transfer.downloadedBytes > 0
                                ? ' · تم تنزيل ' + formatStorageBytes(transfer.downloadedBytes)
                                : ''),
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2)),
                      ),
                    ),
                  if (_deviceStats != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'المساحة المتبقية: ' + formatStorageBytes(_deviceStats!.availableStorageBytes),
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2)),
                      ),
                    ),
                  if (_modelBusy && downloaded) ...[
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'تحميل النموذج إلى ذاكرة الهاتف',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          (_loadProgress * 100).round().toString() + '%',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2), fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        value: _loadProgress <= 0 ? null : _loadProgress,
                        minHeight: 6,
                        backgroundColor: const Color(0xFF222225),
                        color: Colors.white,
                      ),
                    ),
                  ],
                  if (downloading) ...[
                    const SizedBox(height: 18),
                    if (transfer.networkSpeedMbPerSecond != null)
                      Text(
                        'السرعة: ' + transfer.networkSpeedMbPerSecond!.toStringAsFixed(2) + ' MB/s' +
                            (transfer.timeRemaining == null ? '' : ' · المتبقي ' + transfer.timeRemaining!.inMinutes.toString() + ' دقيقة'),
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9B9BA2)),
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          transfer.isPaused
                              ? 'متوقف مؤقتاً وسيستأنف تلقائياً'
                              : waitingRetry
                                  ? 'إعادة المحاولة تلقائياً بعد استراحة قصيرة'
                                  : 'التنزيل مستمر في الخلفية',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          percent.toString() + '%',
                          style: const TextStyle(fontSize: 12, color: const Color(0xFF9B9BA2), fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        value: transfer.progress <= 0 ? null : transfer.progress,
                        minHeight: 6,
                        backgroundColor: const Color(0xFF222225),
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'يستمر مدير التنزيل في الخلفية، وقد يوقفه Android مؤقتاً حسب قيود الطاقة أو الشبكة.',
                      style: TextStyle(fontSize: 11, height: 1.55, color: Color(0xFF9B9BA2)),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (!transfer.isPaused)
                          OutlinedButton.icon(
                            onPressed: () => _controlModel(
                              OfflineModelService.instance.pauseDownload,
                              'الإيقاف المؤقت',
                            ),
                            icon: const Icon(Icons.pause_rounded, size: 17),
                            label: const Text('إيقاف مؤقت'),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: () => _controlModel(
                              OfflineModelService.instance.resumeDownload,
                              'الاستئناف',
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, size: 17),
                            label: const Text('استئناف'),
                          ),
                        TextButton.icon(
                          onPressed: () => _controlModel(
                            OfflineModelService.instance.cancelDownload,
                            'الإلغاء',
                          ),
                          icon: const Icon(Icons.close_rounded, size: 17),
                          label: const Text('إلغاء'),
                        ),
                      ],
                    ),
                  ],
                  if (transfer.error != null && !downloading) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF241719),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: const Color(0xFF503033), width: .7),
                      ),
                      child: Text(
                        transfer.error!,
                        style: const TextStyle(fontSize: 12, height: 1.5, color: Color(0xFFE7A5A8)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (!downloaded)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: downloading || _modelBusy ? null : _downloadModel,
                        icon: Icon(downloading ? Icons.downloading_rounded : Icons.download_rounded),
                        label: Text(
                          downloading
                              ? 'التنزيل مستمر في الخلفية'
                              : transfer.error != null
                                  ? 'إعادة محاولة التنزيل'
                                  : 'تنزيل النموذج المحلي',
                        ),
                      ),
                    )
                  else if (!_modelLoaded)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _modelBusy ? null : _loadModel,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(_modelBusy ? 'جارٍ تجهيز النموذج…' : 'تشغيل النموذج على الجهاز'),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _modelBusy ? null : _unloadModel,
                        icon: const Icon(Icons.pause_rounded),
                        label: const Text('إيقاف النموذج وتحرير الذاكرة'),
                      ),
                    ),
                  if (downloaded)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _modelBusy ? null : _deleteModel,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: const Color(0xFF9B9BA2)),
                        label: const Text('حذف النموذج من الجهاز', style: TextStyle(color: const Color(0xFF9B9BA2), fontSize: 12)),
                      ),
                    ),
                  const SizedBox(height: 2),
                  const Text(
                    'النموذج المحلي نصّي ولا يحلل الصور حالياً. تحليل الصور يحتاج وضع الإنترنت.',
                    style: TextStyle(fontSize: 11, height: 1.5, color: const Color(0xFF9B9BA2)),
                  ),
                ],
              ),
            ),
          );
        },
      );

  Widget _offlineNotes(BuildContext context) => Card(
        child: Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(17, 0, 17, 16),
            leading: const Icon(Icons.info_outline_rounded, color: Color(0xFF9B9BA2), size: 20),
            title: const Text(
              'معلومات حول الاستخدام دون اتصال',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'المساحة، أداء الجهاز، وحدود النموذج المحلي',
              style: TextStyle(fontSize: 11, color: Color(0xFF9B9BA2)),
            ),
            children: const [
              _OfflineNoteLine('وفّر مساحة كافية لتنزيل النموذج وقواعد المكتبة وفك ضغطها.'),
              _OfflineNoteLine('سرعة التشغيل تعتمد على ذاكرة الهاتف والمعالج المتاحين.'),
              _OfflineNoteLine('في الوضع المحلي لا تُرسل الأسئلة إلى الخادم.'),
              _OfflineNoteLine('إجابات النموذج المحلي ليست فتوى؛ راجع المصادر وأهل العلم.'),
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

class _OfflineNoteLine extends StatelessWidget {
  const _OfflineNoteLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('•  ', style: TextStyle(color: Color(0xFF9B9BA2))),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: Color(0xFFB8B8BD),
                ),
              ),
            ),
          ],
        ),
      );
}

