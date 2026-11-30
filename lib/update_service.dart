import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseNotes;
  final String downloadUrl;
  final int fileSizeBytes;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.fileSizeBytes,
  });
}

class UpdateService {
  UpdateService._();

  static const String _repoOwner = 'GalaxyCodeP';
  static const String _repoName = 'nayroy_pos';
  static const String _fallbackVersionName = '1.0.0';
  static const int _fallbackVersionCode = 1;
  static const MethodChannel _channel = MethodChannel('com.example.nayroy_pos/updater');

  static Future<Map<String, dynamic>?> _getAppInfo() async {
    if (kIsWeb) return null;
    if (!Platform.isAndroid) {
      return {
        'versionName': _fallbackVersionName,
        'versionCode': _fallbackVersionCode,
        'cacheDir': Directory.systemTemp.path,
      };
    }
    final res = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
    return res;
  }

  static Future<String> getCurrentVersionLabel() async {
    try {
      final info = await _getAppInfo();
      if (info == null) return '-';
      final name = info['versionName'] as String? ?? '1.0.0';
      final code = info['versionCode'] as int? ?? 1;
      return '$name ($code)';
    } catch (_) {
      return '-';
    }
  }

  /// ตรวจสอบเวอร์ชันล่าสุดจาก GitHub Releases
  /// คืนค่า AppUpdateInfo หากมีเวอร์ชันใหม่กว่า, หรือ null หากเป็นเวอร์ชันล่าสุดแล้ว
  static Future<AppUpdateInfo?> checkForUpdate({
    @visibleForTesting String? overrideCurrentVersion,
    @visibleForTesting int? overrideCurrentCode,
  }) async {
    if (kIsWeb) return null;

    final appInfo = overrideCurrentVersion != null
        ? {
            'versionName': overrideCurrentVersion,
            'versionCode': overrideCurrentCode ?? 1,
          }
        : await _getAppInfo();
    if (appInfo == null) return null;

    final currentName = (appInfo['versionName'] as String? ?? '1.0.0').trim();
    final currentCode = appInfo['versionCode'] as int? ?? 1;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'NayRoyPOS/$currentName');
      final res = await req.close().timeout(const Duration(seconds: 10));

      if (res.statusCode == 404) {
        // ยังไม่มี Release ใน GitHub
        return null;
      }
      if (res.statusCode != 200) {
        throw HttpException('GitHub API status ${res.statusCode}');
      }

      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;

      final tagName = (json['tag_name'] as String? ?? '').trim();
      if (tagName.isEmpty) return null;

      if (!_isNewerVersion(tagName, currentName, currentCode)) {
        return null;
      }

      final assets = (json['assets'] as List<dynamic>? ?? const []);
      Map<String, dynamic>? apkAsset;
      for (final item in assets) {
        if (item is Map<String, dynamic>) {
          final name = (item['name'] as String? ?? '').toLowerCase();
          if (name.endsWith('.apk')) {
            apkAsset = item;
            break;
          }
        }
      }
      if (apkAsset == null) return null;

      final downloadUrl = (apkAsset['browser_download_url'] as String? ?? '').trim();
      if (downloadUrl.isEmpty) return null;

      return AppUpdateInfo(
        currentVersion: currentName,
        latestVersion: _stripPrefix(tagName),
        tagName: tagName,
        releaseNotes: (json['body'] as String? ?? '').trim(),
        downloadUrl: downloadUrl,
        fileSizeBytes: (apkAsset['size'] as int?) ?? 0,
      );
    } finally {
      client.close(force: true);
    }
  }

  static String _stripPrefix(String v) =>
      v.trim().replaceFirst(RegExp(r'^[vV]'), '');

  static bool _isNewerVersion(
    String remoteTag,
    String currentName,
    int currentCode,
  ) {
    final remoteClean = _stripPrefix(remoteTag);
    final currentClean = _stripPrefix(currentName);

    final remoteParts = remoteClean.split('+');
    final currentParts = currentClean.split('+');

    final remoteNums = _parseSemver(remoteParts[0]);
    final currentNums = _parseSemver(currentParts[0]);

    for (var i = 0; i < 3; i++) {
      if (remoteNums[i] > currentNums[i]) return true;
      if (remoteNums[i] < currentNums[i]) return false;
    }

    if (remoteParts.length > 1) {
      final remoteBuild = int.tryParse(remoteParts[1].replaceAll(RegExp(r'[^0-9]'), ''));
      if (remoteBuild != null) {
        return remoteBuild > currentCode;
      }
    }
    return false;
  }

  static List<int> _parseSemver(String v) {
    final segments = v.split('.');
    return List<int>.generate(3, (i) {
      if (i >= segments.length) return 0;
      final digits = segments[i].replaceAll(RegExp(r'[^0-9]'), '');
      return int.tryParse(digits) ?? 0;
    });
  }

  /// ดาวน์โหลด APK แล้วเปิดหน้าติดตั้งของ Android
  static Future<void> downloadAndInstall(
    AppUpdateInfo info, {
    required void Function(double? progress, int receivedBytes, int totalBytes) onProgress,
  }) async {
    final appInfo = await _getAppInfo();
    final cacheDir = appInfo?['cacheDir'] as String?;
    if (cacheDir == null || cacheDir.isEmpty) {
      throw StateError('ไม่พบโฟลเดอร์สำหรับดาวน์โหลด');
    }

    final apkFile = File('$cacheDir/nayroy_pos_update.apk');
    if (await apkFile.exists()) {
      await apkFile.delete();
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse(info.downloadUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'NayRoyPOS');
      final res = await req.close();
      if (res.statusCode != 200) {
        throw HttpException('ดาวน์โหลดไม่สำเร็จ (HTTP ${res.statusCode})');
      }

      final totalBytes = res.contentLength > 0 ? res.contentLength : info.fileSizeBytes;
      var receivedBytes = 0;
      sink = apkFile.openWrite();

      await for (final chunk in res) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        final progress = totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;
        onProgress(progress, receivedBytes, totalBytes);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      await _channel.invokeMethod('installApk', {'path': apkFile.path});
    } catch (e) {
      await sink?.close();
      if (await apkFile.exists()) {
        await apkFile.delete();
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  /// ตรวจสอบอัปเดตและแสดงหน้าต่างแจ้งเตือนอัตโนมัติ
  /// [silent] = true สำหรับเช็คเบื้องหลังตอนเปิดแอพ (ไม่มีอัปเดตหรือไม่มีเน็ตจะไม่รบกวน)
  static Future<void> checkAndPrompt(
    BuildContext context, {
    bool silent = true,
  }) async {
    if (kIsWeb) return;
    final messenger = ScaffoldMessenger.maybeOf(context);

    try {
      final info = await checkForUpdate();
      if (!context.mounted) return;

      if (info == null) {
        if (!silent) {
          messenger?.showSnackBar(
            const SnackBar(content: Text('แอพเป็นเวอร์ชันล่าสุดแล้ว')),
          );
        }
        return;
      }

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _UpdateDialog(info: info),
      );
    } catch (e) {
      debugPrint('Update check error: $e');
      if (!silent && context.mounted) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text('ไม่สามารถตรวจสอบอัปเดตได้: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }
}

class _UpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;
  const _UpdateDialog({required this.info});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double? _progress;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _error;

  String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  Future<void> _startUpdate() async {
    if (!Platform.isAndroid) {
      setState(() {
        _error = 'การดาวน์โหลดและติดตั้ง APK อัตโนมัติรองรับเฉพาะเครื่อง Android POS';
      });
      return;
    }
    setState(() {
      _downloading = true;
      _error = null;
      _progress = 0;
    });
    try {
      await UpdateService.downloadAndInstall(
        widget.info,
        onProgress: (p, r, t) {
          if (!mounted) return;
          setState(() {
            _progress = p;
            _receivedBytes = r;
            _totalBytes = t;
          });
        },
      );
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = 'อัปเดตไม่สำเร็จ: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sizeText = widget.info.fileSizeBytes > 0
        ? ' (${_mb(widget.info.fileSizeBytes)} MB)'
        : '';

    return AlertDialog(
      title: const Row(children: [
        Icon(Icons.system_update, color: Colors.green, size: 28),
        SizedBox(width: 10),
        Text('พบเวอร์ชันใหม่'),
      ]),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'เวอร์ชันปัจจุบัน: ${widget.info.currentVersion}\n'
              'เวอร์ชันใหม่: ${widget.info.latestVersion}$sizeText',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (widget.info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('รายละเอียดการอัปเดต:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(widget.info.releaseNotes),
                ),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 8),
              Text(
                _totalBytes > 0
                    ? 'กำลังดาวน์โหลด ${_mb(_receivedBytes)} / ${_mb(_totalBytes)} MB '
                      '(${((_progress ?? 0) * 100).toStringAsFixed(0)}%)'
                    : 'กำลังดาวน์โหลด...',
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Colors.red.shade700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading ? null : () => Navigator.pop(context),
          child: const Text('ภายหลัง'),
        ),
        FilledButton.icon(
          onPressed: _downloading ? null : _startUpdate,
          icon: const Icon(Icons.download),
          label: Text(_downloading ? 'กำลังอัปเดต...' : 'อัปเดตเลย'),
        ),
      ],
    );
  }
}
