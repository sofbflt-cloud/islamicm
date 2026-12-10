import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:background_downloader/background_downloader.dart' hide Database;
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_archive/flutter_archive.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart' as llama;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'shamela_cp500.dart';

const shamelaMediaFireShareUrl =
    'https://www.mediafire.com/file/9qhrh41blhztann/shamela-linux-1448.11.zip/file';
const shamelaOfficialDatabaseUrl =
    'https://dev.shamela.ws/downloads/shamela-database-1448.zip';


class DeviceRuntimeStats {
  const DeviceRuntimeStats({
    required this.totalRamBytes,
    required this.availableRamBytes,
    required this.memoryThresholdBytes,
    required this.lowMemory,
    required this.lowRamDevice,
    required this.maxHeapBytes,
    required this.totalStorageBytes,
    required this.availableStorageBytes,
  });

  final int totalRamBytes;
  final int availableRamBytes;
  final int memoryThresholdBytes;
  final bool lowMemory;
  final bool lowRamDevice;
  final int maxHeapBytes;
  final int totalStorageBytes;
  final int availableStorageBytes;

  static DeviceRuntimeStats? tryParse(Object? value) {
    if (value is! Map) return null;
    int number(String key) => (value[key] as num?)?.toInt() ?? 0;
    bool flag(String key) => value[key] == true;
    final totalRam = number('totalRamBytes');
    final availableRam = number('availableRamBytes');
    final totalStorage = number('totalStorageBytes');
    final availableStorage = number('availableStorageBytes');
    if (totalRam <= 0 || availableRam < 0 || totalStorage <= 0 || availableStorage < 0) {
      return null;
    }
    return DeviceRuntimeStats(
      totalRamBytes: totalRam,
      availableRamBytes: availableRam,
      memoryThresholdBytes: number('memoryThresholdBytes'),
      lowMemory: flag('lowMemory'),
      lowRamDevice: flag('lowRamDevice'),
      maxHeapBytes: number('maxHeapBytes'),
      totalStorageBytes: totalStorage,
      availableStorageBytes: availableStorage,
    );
  }
}

const MethodChannel _deviceRuntimeChannel =
    MethodChannel('com.mouhamed.muslim_ai/device');

Future<DeviceRuntimeStats?> readDeviceRuntimeStats() async {
  if (!Platform.isAndroid) return null;
  try {
    final value = await _deviceRuntimeChannel
        .invokeMethod<Object?>('deviceStats')
        .timeout(const Duration(seconds: 3));
    return DeviceRuntimeStats.tryParse(value);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  } on TimeoutException {
    return null;
  }
}

String formatStorageBytes(int? value) {
  if (value == null || value < 0) return 'غير متاح';
  if (value < 1024) return '$value B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var amount = value / 1024;
  var unit = 0;
  while (amount >= 1024 && unit < units.length - 1) {
    amount /= 1024;
    unit += 1;
  }
  final digits = amount >= 100 ? 0 : (amount >= 10 ? 1 : 2);
  return amount.toStringAsFixed(digits) + ' ' + units[unit];
}

Future<void>? _persistentDownloaderStart;

Future<void> ensurePersistentDownloaderStarted() async {
  final current = _persistentDownloaderStart;
  if (current != null) {
    await current;
    return;
  }
  final pending = () async {
    await FileDownloader().start();
    await FileDownloader().resumeFromBackground();
  }();
  _persistentDownloaderStart = pending;
  try {
    await pending;
  } catch (_) {
    _persistentDownloaderStart = null;
    rethrow;
  }
}

class OfflineLibraryDownloadState {
  const OfflineLibraryDownloadState({
    this.status,
    this.progress = 0,
    this.extractProgress = 0,
    this.expectedBytes,
    this.downloadedBytes = 0,
    this.networkSpeedMbPerSecond,
    this.timeRemaining,
    this.installed = false,
    this.installing = false,
    this.error,
  });

  final TaskStatus? status;
  final double progress;
  final double extractProgress;
  final int? expectedBytes;
  final int downloadedBytes;
  final double? networkSpeedMbPerSecond;
  final Duration? timeRemaining;
  final bool installed;
  final bool installing;
  final String? error;

  bool get isActive =>
      status == TaskStatus.enqueued ||
      status == TaskStatus.running ||
      status == TaskStatus.waitingToRetry ||
      status == TaskStatus.paused;

  bool get isPaused => status == TaskStatus.paused;
  bool get isWaitingToRetry => status == TaskStatus.waitingToRetry;
  bool get isBusy => isActive || installing;
}

class OfflineAssetException implements Exception {
  const OfflineAssetException(this.message);
  final String message;
  @override
  String toString() => message;
}

class OfflineLibraryHit {
  const OfflineLibraryHit({
    required this.title,
    required this.text,
    required this.databaseName,
    this.page,
  });

  final String title;
  final String text;
  final String databaseName;
  final String? page;

  String get citationLabel {
    final pageLabel = page == null || page!.isEmpty ? '' : '، ص ' + page!;
    return title + pageLabel + ' — المكتبة الشاملة';
  }

  Map<String, dynamic> toSourceMap() => {
        'title': citationLabel,
        'kind': 'مرجع محلي من المكتبة الشاملة',
        'url': '',
        'database': databaseName,
      };
}

class _SqliteTableSpec {
  const _SqliteTableSpec({
    required this.databasePath,
    required this.databaseName,
    required this.table,
    required this.textColumns,
    this.titleColumn,
    this.pageColumn,
  });

  final String databasePath;
  final String databaseName;
  final String table;
  final List<String> textColumns;
  final String? titleColumn;
  final String? pageColumn;

  Map<String, dynamic> toJson() => {
        'databasePath': databasePath,
        'databaseName': databaseName,
        'table': table,
        'textColumns': textColumns,
        'titleColumn': titleColumn,
        'pageColumn': pageColumn,
      };

  factory _SqliteTableSpec.fromJson(Map<String, dynamic> json) =>
      _SqliteTableSpec(
        databasePath: json['databasePath'] as String,
        databaseName: json['databaseName'] as String,
        table: json['table'] as String,
        textColumns: (json['textColumns'] as List).cast<String>(),
        titleColumn: json['titleColumn'] as String?,
        pageColumn: json['pageColumn'] as String?,
      );
}

/// Downloads and installs an authorized Shamela data archive in app-private
/// storage. The archive itself is never opened in another app or browser.
class LocalShamelaLibrary with WidgetsBindingObserver {
  LocalShamelaLibrary._();
  static final LocalShamelaLibrary instance = LocalShamelaLibrary._();

  static const _maxDatabaseFiles = 12000;
  static const _maxTableSpecs = 12000;
  static const _maxSearchSpecs = 120;
  static const _libraryTaskId = 'muslim-shamela-library-v2';
  static const _libraryArchiveName = 'shamela-database.zip';

  Future<void>? _backgroundInitialization;
  StreamSubscription<TaskUpdate>? _downloadUpdates;
  bool _installing = false;

  final ValueNotifier<OfflineLibraryDownloadState> downloadState =
      ValueNotifier(const OfflineLibraryDownloadState());

  Future<Directory> _supportDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'muslim'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<Directory> get _libraryDirectory async =>
      Directory(p.join((await _supportDirectory()).path, 'shamela'));

  Future<File> get _indexFile async =>
      File(p.join((await _libraryDirectory).path, '.muslim-library-index.json'));

  Future<File> get _narratorIndexFile async =>
      File(p.join((await _libraryDirectory).path, '.muslim-narrators.sqlite'));

  Future<int> get indexedTableCount async => (await _readIndex()).length;

  Future<int> get indexedDatabaseCount async =>
      (await _readIndex()).map((item) => item.databasePath).toSet().length;

  Future<int> get indexedNarratorCount async {
    final file = await _narratorIndexFile;
    if (!await file.exists()) return 0;
    Database? db;
    try {
      db = await openDatabase(file.path, readOnly: true, singleInstance: false);
      final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM narrator_records');
      return (rows.first['total'] as int?) ?? 0;
    } catch (_) {
      return 0;
    } finally {
      await db?.close();
    }
  }

  Future<bool> get isInstalled async => (await _indexFile).exists();

  static bool isValidDownloadUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    final host = uri.host.toLowerCase();
    final mediaFireShare = (host == 'mediafire.com' || host == 'www.mediafire.com') &&
        uri.pathSegments.length >= 3 && uri.pathSegments.first == 'file';
    final mediaFireDirect = host.endsWith('.mediafire.com');
    final officialShamela = host == 'dev.shamela.ws' &&
        uri.path.toLowerCase().startsWith('/downloads/');
    return mediaFireShare || mediaFireDirect || officialShamela;
  }

  Future<String> _resolveArchiveUrl(String value) async {
    final uri = Uri.parse(value.trim());
    final host = uri.host.toLowerCase();
    if (host != 'mediafire.com' && host != 'www.mediafire.com') return uri.toString();

    final response = await http.get(
      uri,
      headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Mobile Safari/537.36'},
    ).timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) {
      throw OfflineAssetException('تعذر فتح صفحة MediaFire (HTTP ${response.statusCode}). جرّب رابط البيانات الرسمي.');
    }

    final bytes = response.bodyBytes;
    if (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      return response.request?.url.toString() ?? uri.toString();
    }

    final html = utf8.decode(bytes, allowMalformed: true)
        .replaceAll('&amp;', '&')
        .replaceAll('&#x2F;', '/')
        .replaceAll(r'\/', '/');
    final patterns = <RegExp>[
      RegExp(r"""id=["']downloadButton["'][^>]*href=["']([^"']+)["']""", caseSensitive: false),
      RegExp(r"""href=["'](https?://download[^"']*mediafire\.com/[^"']+)["']""", caseSensitive: false),
      RegExp(r"""data-download-url=["']([^"']+)["']""", caseSensitive: false),
    ];
    String? candidate;
    for (final pattern in patterns) {
      final match = pattern.firstMatch(html);
      if (match != null) {
        candidate = match.group(1);
        if (candidate != null && candidate.startsWith('http')) break;
      }
    }
    if (candidate == null) {
      throw const OfflineAssetException(
        'رابط MediaFire المرسل هو صفحة مشاركة، ولم يظهر رابط تنزيل مباشر في الصفحة. استخدم زر «البيانات الكاملة الرسمية» أو ضع رابط التحميل المباشر من MediaFire.',
      );
    }
    candidate = candidate.replaceAll('&amp;', '&').replaceAll(r'\/', '/');
    final direct = Uri.tryParse(candidate);
    if (direct == null || direct.scheme != 'https' ||
        !direct.host.toLowerCase().endsWith('mediafire.com')) {
      throw const OfflineAssetException('لم أتمكن من التحقق من رابط التنزيل المباشر في MediaFire.');
    }
    return direct.toString();
  }

  Future<void> initializeBackgroundDownloads() async {
    final current = _backgroundInitialization;
    if (current != null) {
      await current;
      return;
    }
    final pending = _initializeBackgroundDownloads();
    _backgroundInitialization = pending;
    try {
      await pending;
    } catch (_) {
      _backgroundInitialization = null;
      rethrow;
    }
  }

  Future<void> _initializeBackgroundDownloads() async {
    WidgetsBinding.instance.addObserver(this);
    _downloadUpdates ??= FileDownloader().updates.listen(
      _handleLibraryDownloadUpdate,
      onError: (Object error, StackTrace stackTrace) {
        downloadState.value = OfflineLibraryDownloadState(
          installed: false,
          error: 'تعذر متابعة حالة تنزيل المكتبة. افتح الصفحة لتحديث الحالة.',
        );
      },
    );
    await ensurePersistentDownloaderStarted();
    await refreshDownloadState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(FileDownloader().resumeFromBackground());
      unawaited(refreshDownloadState());
    }
  }

  void _handleLibraryDownloadUpdate(TaskUpdate update) {
    if (update.task.taskId != _libraryTaskId) return;
    if (update is TaskProgressUpdate) {
      downloadState.value = OfflineLibraryDownloadState(
        status: TaskStatus.running,
        progress: update.progress.clamp(0.0, 1.0).toDouble(),
        expectedBytes: update.hasExpectedFileSize ? update.expectedFileSize : downloadState.value.expectedBytes,
        downloadedBytes: update.hasExpectedFileSize
            ? (update.expectedFileSize * update.progress.clamp(0.0, 1.0)).round()
            : downloadState.value.downloadedBytes,
        networkSpeedMbPerSecond: update.hasNetworkSpeed ? update.networkSpeed : downloadState.value.networkSpeedMbPerSecond,
        timeRemaining: update.hasTimeRemaining ? update.timeRemaining : downloadState.value.timeRemaining,
      );
      return;
    }
    if (update is TaskStatusUpdate) {
      if (update.status == TaskStatus.complete) {
        downloadState.value = OfflineLibraryDownloadState(
          status: TaskStatus.complete,
          progress: 1,
          installing: true,
        );
        unawaited(_installDownloadedArchive());
        return;
      }
      downloadState.value = OfflineLibraryDownloadState(
        status: update.status,
        progress: downloadState.value.progress,
        error: _libraryStatusError(
          update.status,
          responseStatusCode: update.responseStatusCode,
        ) ?? (update.status == TaskStatus.failed ? update.exception?.toString() : null),
      );
    }
  }

  String? _libraryStatusError(TaskStatus status, {int? responseStatusCode}) {
    if (responseStatusCode == 404 || status == TaskStatus.notFound) {
      return 'لم يُعثر على ملف المكتبة في مصدر التنزيل. تحقق من المصدر ثم أعد المحاولة.';
    }
    if (status == TaskStatus.failed) {
      return 'تعذر تنزيل المكتبة. تحقق من الاتصال والمساحة المتاحة ثم أعد المحاولة.';
    }
    if (status == TaskStatus.canceled) {
      return 'تم إلغاء تنزيل المكتبة.';
    }
    return null;
  }

  Future<Directory> _libraryDownloadDirectory() async {
    final support = await _supportDirectory();
    final directory = Directory(p.join(support.path, 'muslim', 'downloads'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> get _libraryArchiveFile async =>
      File(p.join((await _libraryDownloadDirectory()).path, _libraryArchiveName));

  Future<int> get installedSizeBytes async {
    final root = await _libraryDirectory;
    if (!await root.exists()) return 0;
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } on FileSystemException {
          // Ignore files removed while taking the size snapshot.
        }
      }
    }
    return total;
  }

  Future<int> get downloadedArchiveSizeBytes async {
    final archive = await _libraryArchiveFile;
    if (!await archive.exists()) return 0;
    try {
      return await archive.length();
    } on FileSystemException {
      return 0;
    }
  }

  Future<bool> _controlLibraryTask(
    Future<bool> Function(DownloadTask task) action,
  ) async {
    await ensurePersistentDownloaderStarted();
    final task = await FileDownloader().taskForId(_libraryTaskId);
    if (task is! DownloadTask) return false;
    final changed = await action(task);
    await refreshDownloadState();
    return changed;
  }

  Future<bool> pauseDownload() =>
      _controlLibraryTask((task) => FileDownloader().pause(task));

  Future<bool> resumeDownload() =>
      _controlLibraryTask((task) => FileDownloader().resume(task));

  Future<bool> cancelDownload() =>
      _controlLibraryTask((task) => FileDownloader().cancel(task));

  Future<void> refreshDownloadState() async {
    final installed = await isInstalled;
    final actualBytes = await downloadedArchiveSizeBytes;
    final record = await FileDownloader().database.recordForId(_libraryTaskId);
    final task = await FileDownloader().taskForId(_libraryTaskId);
    final expected = task is DownloadTask ? await task.expectedFileSize() : -1;
    final expectedBytes = expected > 0 ? expected : null;

    if (installed && !_installing && (record == null || record.status == TaskStatus.complete)) {
      downloadState.value = OfflineLibraryDownloadState(
        status: record?.status,
        progress: 1,
        expectedBytes: expectedBytes,
        downloadedBytes: actualBytes,
        installed: true,
      );
      return;
    }

    if (record == null) {
      downloadState.value = OfflineLibraryDownloadState(
        installed: installed,
        expectedBytes: expectedBytes,
        downloadedBytes: actualBytes,
      );
      return;
    }

    if (record.status == TaskStatus.complete) {
      downloadState.value = OfflineLibraryDownloadState(
        status: TaskStatus.complete,
        progress: 1,
        expectedBytes: expectedBytes,
        downloadedBytes: actualBytes,
        installed: installed,
        installing: !installed,
      );
      if (!installed) unawaited(_installDownloadedArchive());
      return;
    }

    final progress = record.progress.clamp(0.0, 1.0).toDouble();
    downloadState.value = OfflineLibraryDownloadState(
      status: record.status,
      progress: progress,
      expectedBytes: expectedBytes,
      downloadedBytes: actualBytes > 0
          ? actualBytes
          : (expectedBytes == null ? 0 : (expectedBytes * progress).round()),
      installed: installed,
      error: _libraryStatusError(record.status),
    );
  }

  /// Enqueues a durable Android download and returns immediately. Leaving
  /// this page does not cancel the native download task.
  Future<void> downloadAndInstall(
    String url, {
    void Function(double progress)? onDownloadProgress,
    void Function(double progress)? onExtractProgress,
  }) async {
    final inputUrl = url.trim();
    if (!isValidDownloadUrl(inputUrl)) {
      throw const OfflineAssetException(
        'رابط تنزيل المكتبة غير صالح. استخدم رابط HTTPS معتمداً لملف ZIP.',
      );
    }
    await initializeBackgroundDownloads();

    final downloader = FileDownloader();
    final existing = await downloader.database.recordForId(_libraryTaskId);
    if (existing != null && (
      existing.status == TaskStatus.enqueued ||
      existing.status == TaskStatus.running ||
      existing.status == TaskStatus.waitingToRetry ||
      existing.status == TaskStatus.paused
    )) {
      await refreshDownloadState();
      if (existing.status == TaskStatus.paused) {
        final task = await downloader.taskForId(_libraryTaskId);
        if (task is DownloadTask) await downloader.resume(task);
      }
      return;
    }
    if (existing?.status == TaskStatus.complete) {
      await refreshDownloadState();
      if (_installing) return;
      if (!await isInstalled) {
        final archive = await _libraryArchiveFile;
        if (await archive.exists() && await archive.length() > 100) {
          await _installDownloadedArchive();
          if (await isInstalled) return;
        }
      }
    }
    if (existing != null) {
      await downloader.database.deleteRecordWithId(_libraryTaskId);
    }

    final cleanUrl = await _resolveArchiveUrl(inputUrl);
    final directory = await _libraryDownloadDirectory();
    final archive = File(p.join(directory.path, _libraryArchiveName));
    if (await archive.exists()) await archive.delete();

    final task = DownloadTask(
      taskId: _libraryTaskId,
      url: cleanUrl,
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Mobile Safari/537.36',
        'Accept': 'application/zip,application/octet-stream,*/*',
      },
      filename: _libraryArchiveName,
      baseDirectory: BaseDirectory.applicationSupport,
      directory: 'muslim/muslim/downloads',
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 8,
      displayName: 'تنزيل بيانات المكتبة الشاملة',
      metaData: 'shamela-library-v2',
    );

    final queued = await downloader.enqueue(task);
    if (!queued) {
      final latest = await downloader.database.recordForId(_libraryTaskId);
      if (latest != null && (
        latest.status == TaskStatus.enqueued ||
        latest.status == TaskStatus.running ||
        latest.status == TaskStatus.waitingToRetry ||
        latest.status == TaskStatus.paused
      )) {
        await refreshDownloadState();
        return;
      }
      throw const OfflineAssetException(
        'لم يبدأ تنزيل المكتبة في الخلفية. تحقق من الاتصال ثم أعد المحاولة.',
      );
    }

    downloadState.value = const OfflineLibraryDownloadState(
      status: TaskStatus.enqueued,
      progress: 0,
    );
  }

  Future<void> _installDownloadedArchive() async {
    if (_installing) return;
    _installing = true;
    final previous = downloadState.value;
    downloadState.value = OfflineLibraryDownloadState(
      status: TaskStatus.complete,
      progress: 1,
      extractProgress: 0,
      installed: false,
      installing: true,
    );

    Directory? staging;
    Directory? installed;
    Directory? backup;
    var replacedInstalled = false;
    try {
      final archiveFile = await _libraryArchiveFile;
      if (!await archiveFile.exists() || await archiveFile.length() < 100) {
        throw const OfflineAssetException(
          'اكتمل التنزيل لكن ملف المكتبة غير مكتمل أو غير موجود.',
        );
      }

      RandomAccessFile? zipHandle;
      try {
        zipHandle = await archiveFile.open();
        final signature = await zipHandle.read(4);
        if (signature.length < 2 || signature[0] != 0x50 || signature[1] != 0x4B) {
          throw const OfflineAssetException(
            'مصدر المكتبة أعاد محتوى ليس ZIP صالحاً. لم يتم استبدال المكتبة الحالية.',
          );
        }
      } finally {
        await zipHandle?.close();
      }

      final support = await _supportDirectory();
      final stagingDirectory = Directory(p.join(support.path, 'shamela-staging'));
      staging = stagingDirectory;
      if (await stagingDirectory.exists()) await stagingDirectory.delete(recursive: true);
      await stagingDirectory.create(recursive: true);

      await ZipFile.extractToDirectory(
        zipFile: archiveFile,
        destinationDir: stagingDirectory,
        onExtracting: (entry, progress) {
          downloadState.value = OfflineLibraryDownloadState(
            status: TaskStatus.complete,
            progress: 1,
            extractProgress: progress.clamp(0.0, 1.0).toDouble(),
            installed: false,
            installing: true,
          );
          final normalized = entry.name.toLowerCase();
          final parts = normalized.split('/');
          final isDatabasePath = parts.contains('database');
          final isDatabaseFile = !entry.isDirectory &&
              (normalized.endsWith('.db') || normalized.endsWith('.sqlite') ||
                  normalized.endsWith('.sqlite3') || normalized.endsWith('.s3db'));
          final isLuceneStore = normalized.contains('/store/') || normalized.startsWith('store/');
          return (isDatabasePath || isDatabaseFile || isLuceneStore)
              ? ZipFileOperation.includeItem
              : ZipFileOperation.skipItem;
        },
      );

      final stagedSpecs = await _scanSqliteFiles(stagingDirectory);
      final stagedNarratorCount = await _buildShamelaNarratorIndex(stagingDirectory);
      if (stagedSpecs.isEmpty && stagedNarratorCount == 0) {
        throw const OfflineAssetException(
          'فك الضغط اكتمل، لكن لم يتم العثور على قواعد بيانات الشاملة المعروفة. لم نستبدل المكتبة الحالية.',
        );
      }

      final installedDirectory = await _libraryDirectory;
      installed = installedDirectory;
      final stagedSpecsForInstall = stagedSpecs
          .map((item) => _SqliteTableSpec(
                databasePath: item.databasePath.replaceFirst(stagingDirectory.path, installedDirectory.path),
                databaseName: item.databaseName,
                table: item.table,
                textColumns: item.textColumns,
                titleColumn: item.titleColumn,
                pageColumn: item.pageColumn,
              ))
          .toList(growable: false);

      // Write the index before touching the currently installed library.
      final stagedIndex = File(p.join(staging.path, '.muslim-library-index.json'));
      await stagedIndex.writeAsString(
        jsonEncode({
          'schemaVersion': 1,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'tables': stagedSpecsForInstall.map((item) => item.toJson()).toList(),
          'narratorEntries': stagedNarratorCount,
        }),
        flush: true,
      );

      backup = Directory(p.join(support.path, 'shamela-backup'));
      if (await backup.exists()) await backup.delete(recursive: true);
      final hadInstalledLibrary = await installedDirectory.exists();
      if (hadInstalledLibrary) await installedDirectory.rename(backup.path);

      try {
        await stagingDirectory.rename(installedDirectory.path);
        replacedInstalled = true;
      } catch (_) {
        if (hadInstalledLibrary && await backup.exists() && !await installedDirectory.exists()) {
          await backup.rename(installedDirectory.path);
        }
        rethrow;
      }

      final newSpecs = stagedSpecs
        .map((item) => _SqliteTableSpec(
                databasePath: item.databasePath.replaceFirst(stagingDirectory.path, installedDirectory.path),
                databaseName: item.databaseName,
                table: item.table,
                textColumns: item.textColumns,
                titleColumn: item.titleColumn,
                pageColumn: item.pageColumn,
              ))
          .toList(growable: false);

      final index = File(p.join(installedDirectory.path, '.muslim-library-index.json'));
      await index.writeAsString(
        jsonEncode({
          'schemaVersion': 1,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'tables': newSpecs.map((item) => item.toJson()).toList(),
          'narratorEntries': stagedNarratorCount,
        }),
        flush: true,
      );

      if (await backup.exists()) await backup.delete(recursive: true);
      if (await archiveFile.exists()) await archiveFile.delete();
      await FileDownloader().database.deleteRecordWithId(_libraryTaskId);
      downloadState.value = const OfflineLibraryDownloadState(
        status: TaskStatus.complete,
        progress: 1,
        extractProgress: 1,
        installed: true,
      );
    } catch (error) {
      if (staging != null && await staging.exists()) {
        try { await staging.delete(recursive: true); } catch (_) {}
      }
      final installedDirectory = installed;
      if (replacedInstalled && installedDirectory != null && await installedDirectory.exists()) {
        try {
          await installedDirectory.delete(recursive: true);
          if (backup != null && await backup.exists()) {
            await backup.rename(installedDirectory.path);
          }
        } catch (_) {
          // Keep the original error visible; the next refresh will expose
          // the incomplete state instead of claiming a successful install.
        }
      }
      downloadState.value = OfflineLibraryDownloadState(
        status: TaskStatus.complete,
        progress: previous.progress > 0 ? previous.progress : 1,
        extractProgress: previous.extractProgress,
        installed: false,
        error: error.toString(),
      );
    } finally {
      _installing = false;
    }
  }

  Future<int> _buildShamelaNarratorIndex(Directory root) async {
    final sources = <File>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File && p.basename(entity.path).toLowerCase() == 's1.db') {
        if (await _hasSqliteHeader(entity)) sources.add(entity);
      }
    }
    if (sources.isEmpty) return 0;

    final target = File(p.join(root.path, '.muslim-narrators.sqlite'));
    if (await target.exists()) await target.delete();
    Database? indexDb;
    var inserted = 0;
    try {
      indexDb = await openDatabase(
        target.path,
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE narrator_records ('
            'id INTEGER PRIMARY KEY, name TEXT, long_name TEXT, '
            'death_year TEXT, jarh TEXT, summary TEXT, search_normalized TEXT NOT NULL)',
          );
          await db.execute('CREATE INDEX narrator_name_idx ON narrator_records(name)');
        },
      );

      for (final sourceFile in sources) {
        Database? sourceDb;
        try {
          sourceDb = await openDatabase(
            sourceFile.path,
            readOnly: true,
            singleInstance: false,
          );
          final tables = await sourceDb.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND lower(name)='b' LIMIT 1",
          );
          if (tables.isEmpty) continue;
          final columns = await sourceDb.rawQuery('PRAGMA table_info("b")');
          final columnNames = columns.map((row) => row['name']?.toString() ?? '').toSet();
          if (!columnNames.containsAll(['i', 's', 'l', 'd', 'a', 'b'])) continue;

          var offset = 0;
          const pageSize = 300;
          while (true) {
            final rows = await sourceDb.rawQuery(
              'SELECT i, s, l, d, a, b FROM "b" ORDER BY i LIMIT ? OFFSET ?',
              [pageSize, offset],
            );
            if (rows.isEmpty) break;
            final batch = indexDb.batch();
            for (final row in rows) {
              final id = row['i'];
              final name = decodeShamelaBlob(row['s']).trim();
              final longName = decodeShamelaBlob(row['l']).trim();
              final jarh = decodeShamelaBlob(row['a']);
              final summary = decodeShamelaBlob(row['b']);
              final death = row['d']?.toString() ?? '';
              final normalized = _normalize(
                [name, longName, jarh, summary].join(' '),
              );
              if (normalized.isEmpty || id == null) continue;
              batch.insert(
                'narrator_records',
                {
                  'id': id,
                  'name': name,
                  'long_name': longName,
                  'death_year': death,
                  'jarh': jarh.length > 12000 ? jarh.substring(0, 12000) : jarh,
                  'summary': summary.length > 5000 ? summary.substring(0, 5000) : summary,
                  'search_normalized': normalized.length > 24000
                      ? normalized.substring(0, 24000)
                      : normalized,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
            await batch.commit(noResult: true);
            inserted += rows.length;
            offset += rows.length;
            if (rows.length < pageSize) break;
          }
        } catch (_) {
          // A version-specific service database must not prevent other books
          // and compatible service files from being installed.
        } finally {
          await sourceDb?.close();
        }
      }
    } finally {
      await indexDb?.close();
    }

    if (inserted == 0 && await target.exists()) await target.delete();
    return inserted;
  }

  Future<List<OfflineLibraryHit>> _searchNarrators(
    String needle,
    int limit,
  ) async {
    final file = await _narratorIndexFile;
    if (!await file.exists() || limit <= 0) return const [];
    Database? db;
    try {
      db = await openDatabase(file.path, readOnly: true, singleInstance: false);
      final rows = await db.rawQuery(
        'SELECT id, name, long_name, death_year, jarh, summary '
        'FROM narrator_records WHERE search_normalized LIKE ? LIMIT ?',
        ['%' + needle + '%', limit],
      );
      return rows.map((row) {
        final name = row['name']?.toString().trim();
        final title = (name == null || name.isEmpty) ? 'راوٍ من الشاملة' : name;
        final death = row['death_year']?.toString() ?? '';
        return OfflineLibraryHit(
          title: 'ترجمة الراوي: ' + title,
          text: _formatNarratorRecord(row),
          databaseName: 'بيانات الرواة — S1.db',
          page: death.isEmpty ? null : 'الوفاة ' + death + ' هـ',
        );
      }).toList();
    } catch (_) {
      return const [];
    } finally {
      await db?.close();
    }
  }

  static String _formatNarratorRecord(Map<String, Object?> row) {
    final output = StringBuffer();
    final name = row['name']?.toString().trim() ?? '';
    final longName = row['long_name']?.toString().trim() ?? '';
    final death = row['death_year']?.toString() ?? '';
    if (longName.isNotEmpty && longName != name) output.writeln(longName);
    if (death.isNotEmpty) output.writeln('سنة الوفاة: ' + death + ' هـ');

    final jarh = row['jarh']?.toString() ?? '';
    try {
      final parsed = jsonDecode(jarh);
      final groups = parsed is Map ? parsed['garh'] : null;
      if (groups is List) {
        output.writeln();
        output.writeln('أقوال أهل العلم في الراوي:');
        for (final group in groups.whereType<List>()) {
          if (group.length < 2) continue;
          final authority = group[0]?.toString() ?? 'نقل';
          final quotes = group[1];
          if (quotes is! List) continue;
          for (final quote in quotes.whereType<List>().take(6)) {
            if (quote.isEmpty) continue;
            final statement = quote[0]?.toString().trim() ?? '';
            final reference = quote.length > 1
                ? quote[1]?.toString().trim() ?? ''
                : '';
            if (statement.isEmpty) continue;
            output.write('• ' + authority + ': ' + statement);
            if (reference.isNotEmpty) output.write(' (' + reference + ')');
            output.writeln();
          }
        }
      }
    } catch (_) {
      if (jarh.isNotEmpty) output.writeln(jarh);
    }

    final summary = row['summary']?.toString() ?? '';
    try {
      final parsed = jsonDecode(summary);
      final details = parsed is Map ? parsed['summary'] : null;
      if (details is List && details.isNotEmpty) {
        output.writeln();
        output.writeln('بيانات مختصرة:');
        for (final item in details.whereType<List>().take(12)) {
          if (item.length < 2) continue;
          output.writeln('• ' + item[0].toString() + ': ' + item[1].toString());
        }
      }
    } catch (_) {
      if (summary.isNotEmpty) output.writeln(summary);
    }

    final value = output.toString().trim();
    return _cleanText(value.isEmpty ? name : value);
  }

  Future<void> deleteLibrary() async {
    final directory = await _libraryDirectory;
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<List<OfflineLibraryHit>> search(
    String query, {
    int limit = 5,
  }) async {
    final needle = _normalize(query);
    if (needle.length < 2) return const [];

    final safeLimit = limit.clamp(1, 12).toInt();
    final hits = <OfflineLibraryHit>[];
    final seen = <String>{};

    final narratorHits = await _searchNarrators(
      needle,
      safeLimit <= 2 ? 1 : 2,
    );
    for (final hit in narratorHits) {
      hits.add(hit);
      seen.add(hit.databaseName + '|' + hit.title + '|' + hit.text.hashCode.toString());
    }

    final specs = await _readIndex();
    if (specs.isEmpty || hits.length >= safeLimit) return hits;

    final orderedSpecs = specs.toList()
      ..sort((a, b) {
        int rank(_SqliteTableSpec spec) {
          var value = 0;
          for (final column in spec.textColumns) {
            final candidate = _columnRank(column);
            if (candidate > value) value = candidate;
          }
          return value;
        }
        return rank(b).compareTo(rank(a));
      });
    final perTableLimit = (safeLimit / 2).ceil();

    for (final spec in orderedSpecs.take(_maxSearchSpecs)) {
      if (hits.length >= safeLimit) break;
      Database? database;
      try {
        if (!await File(spec.databasePath).exists()) continue;
        database = await openDatabase(
          spec.databasePath,
          readOnly: true,
          singleInstance: false,
        );

        final columns = spec.textColumns.take(4).toList();
        if (columns.isEmpty) continue;
        final clauses = columns
            .map((column) => _normalizedSqlColumn(column) + ' LIKE ?');
        final parameters = <Object?>[
          for (var index = 0; index < columns.length; index++) '%' + needle + '%',
          perTableLimit,
        ];

        var rows = await database.rawQuery(
          'SELECT * FROM ' + _quoteIdentifier(spec.table) +
              ' WHERE (' + clauses.join(' OR ') + ') LIMIT ?',
          parameters,
        );

        if (rows.isEmpty) {
          final words = needle
              .split(' ')
              .where((word) => word.length >= 3)
              .take(3)
              .toList();
          if (words.isNotEmpty) {
            final anyWordClauses = <String>[];
            final anyWordParameters = <Object?>[];
            for (final word in words) {
              for (final column in columns) {
                anyWordClauses.add(_normalizedSqlColumn(column) + ' LIKE ?');
                anyWordParameters.add('%' + word + '%');
              }
            }
            rows = await database.rawQuery(
              'SELECT * FROM ' + _quoteIdentifier(spec.table) +
                  ' WHERE (' + anyWordClauses.join(' OR ') + ') LIMIT ?',
              [...anyWordParameters, perTableLimit],
            );
          }
        }

        for (final row in rows) {
          final content = _bestText(row, columns);
          if (content.length < 35) continue;
          final title = _stringValue(row, spec.titleColumn) ??
              p.basenameWithoutExtension(spec.databaseName);
          final page = _stringValue(row, spec.pageColumn);
          final key = spec.databaseName + '|' + title + '|' +
              (page ?? '') + '|' + content.hashCode.toString();
          if (!seen.add(key)) continue;
          hits.add(OfflineLibraryHit(
            title: title,
            text: _cleanText(content),
            databaseName: spec.databaseName,
            page: page,
          ));
          if (hits.length >= safeLimit) break;
        }
      } catch (_) {
        // A malformed/unsupported database must not block the other books.
      } finally {
        await database?.close();
      }
    }

    return hits;
  }

  Future<List<_SqliteTableSpec>> _readIndex() async {
    final file = await _indexFile;
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      final rows = (decoded as Map<String, dynamic>)['tables'] as List? ?? [];
      return rows
          .whereType<Map>()
          .map((row) => _SqliteTableSpec.fromJson(
                Map<String, dynamic>.from(row),
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<_SqliteTableSpec>> _scanSqliteFiles(Directory root) async {
    final specs = <_SqliteTableSpec>[];
    var scanned = 0;
    await for (final entity
        in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      if (!(name.endsWith('.db') ||
          name.endsWith('.sqlite') ||
          name.endsWith('.sqlite3') ||
          name.endsWith('.s3db'))) {
        continue;
      }
      scanned++;
      if (scanned > _maxDatabaseFiles) break;
      if (!await _hasSqliteHeader(entity)) continue;

      Database? database;
      try {
        database = await openDatabase(
          entity.path,
          readOnly: true,
          singleInstance: false,
        );
        final tables = await database.rawQuery(
          "SELECT name FROM sqlite_master "
          "WHERE type='table' AND name NOT LIKE 'sqlite_%' "
          'ORDER BY name LIMIT 120',
        );
        for (final tableRow in tables) {
          if (specs.length >= _maxTableSpecs) break;
          final table = tableRow['name']?.toString() ?? '';
          if (table.isEmpty) continue;
          final columns = await database.rawQuery(
            'PRAGMA table_info(' + _quoteIdentifier(table) + ')',
          );

          final textColumns = <String>[];
          for (final column in columns) {
            final columnName = column['name']?.toString() ?? '';
            final type = column['type']?.toString().toUpperCase() ?? '';
            if (columnName.isEmpty) continue;
            final likelyText = RegExp(
              r'(nass|text|body|content|matn|txt|book|page|arabic|النص|المتن|المحتوى)',
              caseSensitive: false,
            ).hasMatch(columnName);
            final textType = type.contains('TEXT') ||
                type.contains('CHAR') ||
                type.contains('CLOB');
            if (likelyText || textType) textColumns.add(columnName);
          }

          if (textColumns.isEmpty) continue;
          final ranked = textColumns.toList()
            ..sort((a, b) => _columnRank(b).compareTo(_columnRank(a)));
          final selected = ranked.take(4).toList();
          final names = columns
              .map((item) => item['name']?.toString() ?? '')
              .toSet();
          final titleColumn = _firstColumn(
            names,
            r'(title|book.?name|name|اسم.?الكتاب|عنوان)',
          );
          final pageColumn = _firstColumn(
            names,
            r'(page.?no|page.?number|page|safha|رقم.?الصفحة|الصفحة|ص)',
          );

          specs.add(_SqliteTableSpec(
            databasePath: entity.path,
            databaseName: p.basename(entity.path),
            table: table,
            textColumns: selected,
            titleColumn: titleColumn,
            pageColumn: pageColumn,
          ));
        }
      } catch (_) {
        // Continue scanning the rest of the extracted archive.
      } finally {
        await database?.close();
      }
    }
    return specs;
  }

  static Future<bool> _hasSqliteHeader(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final bytes = await handle.read(16);
      return ascii.decode(bytes, allowInvalid: true).startsWith('SQLite format 3');
    } catch (_) {
      return false;
    } finally {
      await handle?.close();
    }
  }

  static String _quoteIdentifier(String value) =>
      '"' + value.replaceAll('"', '""') + '"';

  static String _normalizedSqlColumn(String column) {
    var expression = 'CAST(' + _quoteIdentifier(column) + ' AS TEXT)';
    const marks = [
      'َ', 'ً', 'ُ', 'ٌ', 'ِ', 'ٍ', 'ْ', 'ّ', 'ٰ',
      'ٖ', 'ٗ', '٘', 'ٙ', 'ٚ', 'ٛ', 'ٜ', 'ٝ', 'ٞ',
      'ٟ', 'ۖ', 'ۗ', 'ۘ', 'ۙ', 'ۚ', 'ۛ', 'ۜ', '۞',
      '۟', '۠', 'ۡ', 'ۢ', 'ۣ', 'ۤ', 'ۥ', 'ۦ', 'ۧ',
      'ۨ', '۩', '۪', '۫', '۬', 'ۭ',
    ];
    for (final mark in marks) {
      expression = 'REPLACE(' + expression + ', \'' + mark + '\', \'\')';
    }
    return expression;
  }

  static String _normalize(String value) {
    return value
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? _firstColumn(Set<String> names, String pattern) {
    final matcher = RegExp(pattern, caseSensitive: false);
    for (final name in names) {
      if (matcher.hasMatch(name)) return name;
    }
    return null;
  }

  static int _columnRank(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('nass') || lower.contains('matn') || lower == 'text') {
      return 100;
    }
    if (lower.contains('content') || lower.contains('body')) return 80;
    if (lower.contains('page') || lower.contains('txt')) return 50;
    return 10;
  }

  static String? _stringValue(Map<String, Object?> row, String? column) {
    if (column == null) return null;
    final value = row[column];
    return value?.toString();
  }

  static String _bestText(Map<String, Object?> row, List<String> columns) {
    var best = '';
    for (final column in columns) {
      final value = row[column];
      if (value == null) continue;
      final text = value is Uint8List || value is List<int>
          ? decodeShamelaBlob(value)
          : value.toString();
      if (text.length > best.length) best = text;
    }
    return best;
  }

  static String _cleanText(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// A durable view of the on-device model transfer.
/// The transfer itself is owned by background_downloader, not by a page widget.
class OfflineModelDownloadState {
  const OfflineModelDownloadState({
    this.status,
    this.progress = 0,
    this.expectedBytes,
    this.downloadedBytes = 0,
    this.networkSpeedMbPerSecond,
    this.timeRemaining,
    this.downloaded = false,
    this.error,
  });

  final TaskStatus? status;
  final double progress;
  final int? expectedBytes;
  final int downloadedBytes;
  final double? networkSpeedMbPerSecond;
  final Duration? timeRemaining;
  final bool downloaded;
  final String? error;

  bool get isActive =>
      status == TaskStatus.enqueued ||
      status == TaskStatus.running ||
      status == TaskStatus.waitingToRetry ||
      status == TaskStatus.paused;

  bool get isPaused => status == TaskStatus.paused;
  bool get isWaitingToRetry => status == TaskStatus.waitingToRetry;
}

/// On-device GGUF inference using llama.cpp. The model remains inside the
/// application's private support directory and is never uploaded to Cloudflare.
/// Downloads are enqueued in the native background downloader and tracked
/// independently of the current Flutter route.
class OfflineModelService with WidgetsBindingObserver {
  OfflineModelService._();

  static final OfflineModelService instance = OfflineModelService._();

  static const modelName = 'Qwen3-1.7B-Q4_K_M';
  static const modelFileName = 'qwen3-1.7b-q4_k_m.gguf';
  static const modelSizeLabel = '1.28 GB';
  // The previous TensorBlock repository no longer contains the Q4_K_M file.
  // This verified ggml-org repository currently publishes this exact file.
  static const modelUrl =
      'https://huggingface.co/ggml-org/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf?download=true';
  static const _downloadTaskId = 'muslim-qwen3-17b-q4km-v2';

  Stream<double> get loadProgress =>
      _controller?.loadProgress ?? const Stream<double>.empty();

  llama.LlamaController? _controller;
  bool _loaded = false;
  bool _generating = false;
  bool _unloading = false;
  Future<void>? _loadFuture;
  Future<void>? _unloadFuture;
  Completer<void>? _generationFinished;
  Future<void>? _backgroundInitialization;
  StreamSubscription<TaskUpdate>? _downloadUpdates;

  final ValueNotifier<OfflineModelDownloadState> downloadState =
      ValueNotifier(const OfflineModelDownloadState());

  Future<void> initializeBackgroundDownloads() async {
    final existing = _backgroundInitialization;
    if (existing != null) {
      await existing;
      return;
    }
    final pending = _initializeBackgroundDownloads();
    _backgroundInitialization = pending;
    try {
      await pending;
    } catch (_) {
      _backgroundInitialization = null;
      rethrow;
    }
  }

  Future<void> _initializeBackgroundDownloads() async {
    WidgetsBinding.instance.addObserver(this);
    // Subscribe before start(): start() restores persisted records and
    // replays updates that arrived while the app was not in the foreground.
    _downloadUpdates ??= FileDownloader().updates.listen(
      _handleDownloadUpdate,
      onError: (Object error, StackTrace stackTrace) {
        downloadState.value = OfflineModelDownloadState(
          error: 'تعذر متابعة حالة التنزيل. افتح الصفحة لتحديث الحالة.',
        );
      },
    );
    await ensurePersistentDownloaderStarted();
    await refreshDownloadState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(FileDownloader().resumeFromBackground());
      unawaited(refreshDownloadState());
    }
  }

  Future<Directory> _modelDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'muslim', 'models'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> get _modelFile async =>
      File(p.join((await _modelDirectory()).path, modelFileName));

  Future<bool> _isValidModelFile(File file) async {
    try {
      if (!await file.exists() || await file.length() < 500 * 1024 * 1024) {
        return false;
      }
      final handle = await file.open();
      try {
        final magic = ascii.decode(await handle.read(4), allowInvalid: true);
        return magic == 'GGUF';
      } finally {
        await handle.close();
      }
    } catch (_) {
      return false;
    }
  }

  Future<bool> get isDownloaded async => _isValidModelFile(await _modelFile);

  Future<void> refreshDownloadState() async {
    final file = await _modelFile;
    if (await _isValidModelFile(file)) {
      final size = await file.length();
      downloadState.value = OfflineModelDownloadState(
        status: TaskStatus.complete,
        progress: 1,
        expectedBytes: size,
        downloadedBytes: size,
        downloaded: true,
      );
      return;
    }

    final record = await FileDownloader().database.recordForId(_downloadTaskId);
    if (record != null) {
      if (record.status == TaskStatus.complete) {
        // A native download can report complete even when the file was
        // truncated or replaced by an HTML error page. Do not expose that
        // terminal record as a successful model download.
        await FileDownloader().database.deleteRecordWithId(_downloadTaskId);
        downloadState.value = const OfflineModelDownloadState(
          status: TaskStatus.failed,
          error: 'اكتمل التنزيل لكن ملف النموذج غير صالح. أعد المحاولة.',
        );
        return;
      }
      final task = await FileDownloader().taskForId(_downloadTaskId);
      final expected = task is DownloadTask ? await task.expectedFileSize() : -1;
      final expectedBytes = expected > 0 ? expected : null;
      downloadState.value = OfflineModelDownloadState(
        status: record.status,
        progress: record.progress.clamp(0.0, 1.0).toDouble(),
        expectedBytes: expectedBytes,
        downloadedBytes: expectedBytes == null
            ? 0
            : (expectedBytes * record.progress.clamp(0.0, 1.0)).round(),
        error: _statusError(record.status),
      );
      return;
    }

    final activeTask = await FileDownloader().taskForId(_downloadTaskId);
    if (activeTask != null) {
      final expected = activeTask is DownloadTask
          ? await activeTask.expectedFileSize()
          : -1;
      downloadState.value = OfflineModelDownloadState(
        status: TaskStatus.enqueued,
        expectedBytes: expected > 0 ? expected : null,
      );
      return;
    }
    downloadState.value = const OfflineModelDownloadState();
  }

  String? _statusError(TaskStatus status, {int? responseStatusCode}) {
    if (responseStatusCode == 404 || status == TaskStatus.notFound) {
      return 'لم يعثر الخادم على ملف النموذج. تم تحديث مصدر التنزيل في هذه النسخة؛ اضغط إعادة المحاولة.';
    }
    if (status == TaskStatus.failed) {
      return 'تعذر تنزيل النموذج. تحقق من الإنترنت والمساحة المتاحة ثم أعد المحاولة.';
    }
    if (status == TaskStatus.canceled) {
      return 'تم إلغاء تنزيل النموذج.';
    }
    return null;
  }

  void _handleDownloadUpdate(TaskUpdate update) {
    if (update.task.taskId != _downloadTaskId) return;

    if (update is TaskProgressUpdate) {
      downloadState.value = OfflineModelDownloadState(
        status: TaskStatus.running,
        progress: update.progress.clamp(0.0, 1.0).toDouble(),
        expectedBytes: update.hasExpectedFileSize ? update.expectedFileSize : downloadState.value.expectedBytes,
        downloadedBytes: update.hasExpectedFileSize
            ? (update.expectedFileSize * update.progress.clamp(0.0, 1.0)).round()
            : downloadState.value.downloadedBytes,
        networkSpeedMbPerSecond: update.hasNetworkSpeed ? update.networkSpeed : downloadState.value.networkSpeedMbPerSecond,
        timeRemaining: update.hasTimeRemaining ? update.timeRemaining : downloadState.value.timeRemaining,
      );
      return;
    }

    if (update is TaskStatusUpdate) {
      if (update.status == TaskStatus.complete) {
        unawaited(_verifyCompletedDownload());
        return;
      }
      downloadState.value = OfflineModelDownloadState(
        status: update.status,
        progress: downloadState.value.progress,
        error: _statusError(
          update.status,
          responseStatusCode: update.responseStatusCode,
        ) ?? (update.status == TaskStatus.failed
            ? update.exception?.toString()
            : null),
      );
    }
  }

  Future<void> _verifyCompletedDownload() async {
    final file = await _modelFile;
    if (await _isValidModelFile(file)) {
      downloadState.value = const OfflineModelDownloadState(
        status: TaskStatus.complete,
        progress: 1,
        downloaded: true,
      );
      return;
    }
    if (await file.exists()) await file.delete();
    await FileDownloader().database.deleteRecordWithId(_downloadTaskId);
    downloadState.value = const OfflineModelDownloadState(
      status: TaskStatus.failed,
      error: 'اكتمل اتصال التنزيل لكن الملف لا يحتوي نموذج GGUF صالحاً. أعد المحاولة.',
    );
  }

  /// Starts or reconnects to a persistent native download and returns as soon
  /// as it is enqueued. The transfer continues when the user leaves this page.
  Future<void> download() async {
    await initializeBackgroundDownloads();

    final file = await _modelFile;
    if (await _isValidModelFile(file)) {
      downloadState.value = const OfflineModelDownloadState(
        status: TaskStatus.complete,
        progress: 1,
        downloaded: true,
      );
      return;
    }

    final downloader = FileDownloader();
    final record = await downloader.database.recordForId(_downloadTaskId);
    if (record != null && (
      record.status == TaskStatus.enqueued ||
      record.status == TaskStatus.running ||
      record.status == TaskStatus.waitingToRetry ||
      record.status == TaskStatus.paused
    )) {
      downloadState.value = OfflineModelDownloadState(
        status: record.status,
        progress: record.progress.clamp(0.0, 1.0).toDouble(),
      );
      if (record.status == TaskStatus.paused) {
        final task = await downloader.taskForId(_downloadTaskId);
        if (task is DownloadTask) await downloader.resume(task);
      }
      return;
    }

    // A terminal record (including the old 404/notFound result) must not
    // block a fresh attempt with the corrected source URL.
    if (record != null) {
      await downloader.database.deleteRecordWithId(_downloadTaskId);
    }
    if (await file.exists()) await file.delete();

    final task = DownloadTask(
      taskId: _downloadTaskId,
      url: modelUrl,
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124 Safari/537.36',
        'Accept': 'application/octet-stream',
      },
      filename: modelFileName,
      baseDirectory: BaseDirectory.applicationSupport,
      directory: 'muslim/models',
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 8,
      displayName: 'تنزيل نموذج مسلم المحلي',
      metaData: 'muslim-qwen3-17b-q4km-v2',
    );

    final queued = await downloader.enqueue(task);
    if (!queued) {
      final latest = await downloader.database.recordForId(_downloadTaskId);
      if (latest != null && (
        latest.status == TaskStatus.enqueued ||
        latest.status == TaskStatus.running ||
        latest.status == TaskStatus.waitingToRetry ||
        latest.status == TaskStatus.paused
      )) {
        downloadState.value = OfflineModelDownloadState(
          status: latest.status,
          progress: latest.progress.clamp(0.0, 1.0).toDouble(),
        );
        return;
      }
      throw const OfflineAssetException(
        'لم يبدأ تنزيل النموذج في الخلفية. تحقق من الاتصال ثم أعد المحاولة.',
      );
    }

    downloadState.value = const OfflineModelDownloadState(
      status: TaskStatus.enqueued,
      progress: 0,
    );
  }

  Future<bool> _controlModelTask(
    Future<bool> Function(DownloadTask task) action,
  ) async {
    await ensurePersistentDownloaderStarted();
    final task = await FileDownloader().taskForId(_downloadTaskId);
    if (task is! DownloadTask) return false;
    final changed = await action(task);
    await refreshDownloadState();
    return changed;
  }

  Future<bool> pauseDownload() =>
      _controlModelTask((task) => FileDownloader().pause(task));

  Future<bool> resumeDownload() =>
      _controlModelTask((task) => FileDownloader().resume(task));

  Future<bool> cancelDownload() =>
      _controlModelTask((task) => FileDownloader().cancel(task));

  Future<bool> get isLoaded async {
    final controller = _controller;
    if (!_loaded || controller == null || _unloading) return false;
    try {
      _loaded = await controller.isModelLoaded();
    } catch (_) {
      _loaded = false;
    }
    return _loaded;
  }

  String? localModelMemoryError(DeviceRuntimeStats? stats) {
    if (stats == null) {
      return 'تعذر قراءة ذاكرة الجهاز. حدّث التطبيق أو Android ثم أعد المحاولة.';
    }
    const minimumTotalRam = 4 * 1024 * 1024 * 1024;
    const minimumAvailableRam = 1800 * 1024 * 1024;
    if (stats.lowRamDevice || stats.lowMemory ||
        stats.totalRamBytes < minimumTotalRam ||
        stats.availableRamBytes < minimumAvailableRam) {
      final available = formatStorageBytes(stats.availableRamBytes);
      return 'ذاكرة الهاتف غير كافية لتشغيل نموذج 1.28 GB بأمان. '
          'المتاح حالياً: ' + available + '. أغلق التطبيقات الأخرى ثم حاول مجدداً، '
          'أو استخدم وضع الإنترنت.';
    }
    return null;
  }

  llama.LlamaController _controllerOrCreate() =>
      _controller ??= llama.LlamaController();

  Future<void> load({void Function(double progress)? onProgress}) {
    final existing = _loadFuture;
    if (existing != null) return existing;
    final pending = _loadSafely(onProgress: onProgress);
    _loadFuture = pending;
    return pending.whenComplete(() {
      if (identical(_loadFuture, pending)) _loadFuture = null;
    });
  }

  Future<void> _disposeControllerSafely() async {
    final controller = _controller;
    _controller = null;
    _loaded = false;
    if (controller == null) return;
    try {
      await controller.stop();
    } catch (_) {
      // Stop may be a no-op when no generation is active.
    }
    try {
      await controller.dispose();
    } catch (_) {
      // Drop the Dart reference even if native cleanup reports an error.
    }
  }

  Future<void> _loadSafely({void Function(double progress)? onProgress}) async {
    if (!Platform.isAndroid) {
      throw const OfflineAssetException('تشغيل النموذج المحلي متاح في نسخة Android فقط.');
    }
    if (_unloading) {
      throw const OfflineAssetException('النموذج قيد الإيقاف. انتظر لحظة ثم حاول مجدداً.');
    }
    if (await isLoaded) return;

    final file = await _modelFile;
    if (!await _isValidModelFile(file)) {
      throw const OfflineAssetException(
        'ملف النموذج المحلي غير مكتمل أو غير صالح. أعد تنزيل ملف GGUF ثم حاول مجدداً.',
      );
    }

    final stats = await readDeviceRuntimeStats();
    final memoryError = localModelMemoryError(stats);
    if (memoryError != null) throw OfflineAssetException(memoryError);

    final availableStorage = stats!.availableStorageBytes;
    if (availableStorage < 256 * 1024 * 1024) {
      throw OfflineAssetException(
        'مساحة التخزين المتاحة منخفضة جداً (' +
            formatStorageBytes(availableStorage) +
            '). حرّر مساحة قبل تحميل النموذج.',
      );
    }

    StreamSubscription<double>? progressSubscription;
    try {
      final controller = _controllerOrCreate();
      if (onProgress != null) {
        progressSubscription = controller.loadProgress.listen(
          onProgress,
          onError: (_) {},
        );
      }
      // Use a conservative CPU configuration until GPU behavior is validated
      // on this target handset and its driver.
      // Do not wrap native model loading in Future.timeout: timing out a
      // Dart Future does not cancel the JNI operation. Disposing the controller
      // while the native load continues can reintroduce a use-after-free crash.
      await controller.loadModel(
        modelPath: file.path,
        threads: Platform.numberOfProcessors.clamp(1, 3).toInt(),
        contextSize: 1024,
        gpuLayers: 0,
      );

      _loaded = await controller.isModelLoaded();
      if (!_loaded) {
        throw const OfflineAssetException(
          'لم يؤكد محرك الذكاء المحلي اكتمال تحميل النموذج. أعد المحاولة أو استخدم وضع الإنترنت.',
        );
      }
    } catch (error) {
      await progressSubscription?.cancel();
      await _disposeControllerSafely();
      if (error is OfflineAssetException) rethrow;
      if (error is PlatformException) {
        throw OfflineAssetException(
          'تعذر تشغيل محرك الذكاء المحلي (' +
              error.code +
              '). تحقق من توافق الهاتف وذاكرته ثم أعد المحاولة.',
        );
      }
      throw OfflineAssetException('تعذر تحميل النموذج المحلي: ' + error.toString());
    } finally {
      await progressSubscription?.cancel();
    }
  }

  Stream<String> generate({
    required String question,
    required List<OfflineLibraryHit> references,
    List<Map<String, String>> history = const [],
  }) async* {
    if (_unloading) {
      throw const OfflineAssetException('النموذج قيد الإيقاف حالياً. انتظر ثم حاول مجدداً.');
    }
    if (_generating) {
      throw const OfflineAssetException('النموذج يعالج سؤالاً آخر بالفعل. انتظر انتهاء الإجابة الحالية.');
    }

    // Claim the native controller before the asynchronous loaded-state check.
    // Otherwise unload() can observe _generating == false and dispose the
    // controller in the gap before generation starts, which can crash JNI.
    _generating = true;
    _generationFinished = Completer<void>();
    try {
      final controller = _controller;
      if (!await isLoaded || controller == null) {
        throw const OfflineAssetException(
          'النموذج المحلي غير محمّل. افتح صفحة المكتبة واضغط تشغيل النموذج أولاً.',
        );
      }

      final libraryContext = references.isEmpty
          ? 'لم يتم العثور على مقاطع من المكتبة المحلية لهذا السؤال.'
          : references
              .map((hit) => '[' + hit.citationLabel + ']\n' +
                  hit.text.substring(0, hit.text.length.clamp(0, 1200).toInt()))
              .join('\n\n---\n\n');

      final messages = <llama.ChatMessage>[
        llama.ChatMessage(
          role: 'system',
          content: 'أنت مساعد مسلم يعمل محلياً دون اتصال بالإنترنت. '
              'أجب بالعربية الواضحة وبأسلوب دقيق ومحترم. '
              'عند ورود مقاطع من المكتبة الشاملة، اعتمد عليها أولاً، '
              'وانسب كل نقل إلى عنوانه وصفحته كما وردا. '
              'لا تخترع أحاديث أو آيات أو أسماء كتب أو أرقام صفحات. '
              'إذا لم تكن المقاطع كافية لإثبات حكم شرعي فصرّح بأن الدليل المحلي غير كافٍ، '
              'واطلب الرجوع إلى عالم مؤهل. لا تدّع أنك فتوى أو أنك تتصل بالإنترنت.',
        ),
        for (final item in history.take(6))
          if (item['role'] == 'user' || item['role'] == 'assistant')
            llama.ChatMessage(
              role: item['role']!,
              content: item['content'] ?? '',
            ),
        llama.ChatMessage(
          role: 'user',
          content: 'السؤال:\n' + question + '\n\n'
              'مقاطع المكتبة الشاملة المحلية:\n' + libraryContext + '\n\n'
              'اكتب إجابة موجزة موثقة بقدر ما تسمح به المقاطع. '
              'إن لم توجد إحالة صريحة فلا تنسب قولاً إلى مصدر.',
        ),
      ];

      await for (final token in controller.generateChat(
        messages: messages,
        maxTokens: 384,
        temperature: 0.35,
        topP: 0.85,
        topK: 30,
        repeatPenalty: 1.12,
      ).timeout(
        const Duration(seconds: 45),
        onTimeout: (sink) {
          sink.addError(const OfflineAssetException(
            'لم يصدر النموذج المحلي أي رمز لمدة 45 ثانية. تحقق من ذاكرة الهاتف، ثم أوقف النموذج وأعد تشغيله.',
          ));
          sink.close();
        },
      )) {
        yield token;
      }
    } on PlatformException catch (error) {
      throw OfflineAssetException(
        'أبلغ محرك النموذج المحلي عن خطأ (' +
            error.code +
            '). أوقف النموذج وأعد تشغيله. ' +
            (error.message ?? ''),
      );
    } finally {
      _generating = false;
      final finished = _generationFinished;
      _generationFinished = null;
      if (finished != null && !finished.isCompleted) finished.complete();
    }
  }

  Future<void> unload() {
    final existing = _unloadFuture;
    if (existing != null) return existing;
    final pending = _unloadSafely();
    _unloadFuture = pending;
    return pending.whenComplete(() {
      if (identical(_unloadFuture, pending)) _unloadFuture = null;
    });
  }

  Future<void> _unloadSafely() async {
    if (_unloading) return;
    _unloading = true;
    try {
      // If loading has started, let the native load settle before disposal.
      final loading = _loadFuture;
      if (loading != null) {
        try {
          await loading;
        } catch (_) {
          // Failed loads clean up their own controller in _loadSafely.
        }
      }
      final controller = _controller;
      if (controller == null) {
        _loaded = false;
        return;
      }

      if (_generating) {
        try {
          await controller.stop();
        } catch (_) {
          // Wait for generation to terminate before freeing native memory.
        }
        final finished = _generationFinished;
        if (finished != null) {
          try {
            await finished.future.timeout(const Duration(seconds: 8));
          } on TimeoutException {
            throw const OfflineAssetException(
              'ما زال النموذج ينفذ عملية داخلية. لم يتم تحرير الذاكرة لتجنب انهيار التطبيق.',
            );
          }
        }
      }
      if (_generating) {
        throw const OfflineAssetException(
          'لم يتوقف التوليد بالكامل. أعد المحاولة بعد انتهاء المهمة الحالية.',
        );
      }
      await _disposeControllerSafely();
    } finally {
      _unloading = false;
    }
  }

  Future<void> deleteModel() async {
    final downloader = FileDownloader();
    final task = await downloader.taskForId(_downloadTaskId);
    if (task is DownloadTask) {
      try {
        await downloader.cancel(task);
      } catch (_) {
        // Engine shutdown is still required before deleting the model file.
      }
    }
    await unload();
    final file = await _modelFile;
    if (await file.exists()) await file.delete();
    await downloader.database.deleteRecordWithId(_downloadTaskId);
    downloadState.value = const OfflineModelDownloadState();
  }
}
