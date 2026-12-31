import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class ReleaseInfo {
  final String tagName;
  final String version;
  final String title;
  final String notes;
  final String releasePageUrl;
  final String downloadUrl;
  final String assetName;
  final int assetSize;

  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.notes,
    required this.releasePageUrl,
    required this.downloadUrl,
    required this.assetName,
    required this.assetSize,
  });
}

class UpdateCheckResult {
  final String currentVersion;
  final ReleaseInfo latest;
  final bool hasUpdate;

  const UpdateCheckResult({
    required this.currentVersion,
    required this.latest,
    required this.hasUpdate,
  });
}

enum InstallOutcome {
  launched,
  needPermission,
  windowsRestarting,
}

/// Checks GitHub Releases for new versions and performs in-app download & install
/// on both Android (native FileProvider installer) and Windows (self-extracting restart).
class UpdateService {
  static const String githubRepo = 'henrylee886/cinevault-player';
  static const String latestReleaseApi =
      'https://api.github.com/repos/$githubRepo/releases/latest';
  static const MethodChannel _channel = MethodChannel('com.cinevault/updater');

  static String normalizeVersion(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final plusIdx = cleaned.indexOf('+');
    return plusIdx >= 0 ? cleaned.substring(0, plusIdx) : cleaned;
  }

  /// Returns > 0 if [a] is newer than [b], 0 if equal, < 0 if older.
  static int compareVersions(String a, String b) {
    final pa = normalizeVersion(a)
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final pb = normalizeVersion(b)
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (int i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return normalizeVersion(info.version);
    } catch (_) {
      return '1.0.0';
    }
  }

  Future<String> _getAndroidPrimaryAbi() async {
    try {
      final abi = await _channel.invokeMethod<String>('getPrimaryAbi');
      return (abi == null || abi.isEmpty) ? 'arm64-v8a' : abi;
    } catch (_) {
      return 'arm64-v8a';
    }
  }

  Future<UpdateCheckResult> checkForUpdate() async {
    final currentVersion = await getCurrentVersion();
    final response = await http
        .get(
          Uri.parse(latestReleaseApi),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'CineVault-Updater',
          },
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('检查更新失败 (HTTP ${response.statusCode})');
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final tagName = (json['tag_name'] ?? '').toString().trim();
    final latestVersion = normalizeVersion(tagName);
    final title = (json['name'] ?? tagName).toString().trim();
    final notes = (json['body'] ?? '').toString().trim();
    final releasePageUrl = (json['html_url'] ?? '').toString().trim();
    final rawAssets = (json['assets'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    final picked = await _pickAssetForCurrentPlatform(rawAssets);
    if (picked == null) {
      throw Exception('最新版本 ($tagName) 未找到适配当前设备的安装包');
    }

    final info = ReleaseInfo(
      tagName: tagName,
      version: latestVersion,
      title: title,
      notes: notes,
      releasePageUrl: releasePageUrl,
      downloadUrl: (picked['browser_download_url'] ?? '').toString().trim(),
      assetName: (picked['name'] ?? '').toString().trim(),
      assetSize: (picked['size'] as num?)?.toInt() ?? 0,
    );

    return UpdateCheckResult(
      currentVersion: currentVersion,
      latest: info,
      hasUpdate: compareVersions(latestVersion, currentVersion) > 0,
    );
  }

  Future<Map<String, dynamic>?> _pickAssetForCurrentPlatform(
    List<Map<String, dynamic>> assets,
  ) async {
    if (assets.isEmpty) return null;

    if (!kIsWeb && Platform.isAndroid) {
      final abi = await _getAndroidPrimaryAbi();
      final preferArmv7 = abi.contains('armeabi') && !abi.contains('arm64');
      if (preferArmv7) {
        final v7 = assets.where((a) => '${a['name']}'.contains('armv7')).firstOrNull;
        if (v7 != null) return v7;
      }
      final arm64 = assets.where((a) => '${a['name']}'.contains('arm64')).firstOrNull;
      if (arm64 != null) return arm64;
      return assets.where((a) => '${a['name']}'.endsWith('.apk')).firstOrNull;
    }

    if (!kIsWeb && Platform.isWindows) {
      final win = assets
          .where((a) => '${a['name']}'.toLowerCase().contains('windows'))
          .firstOrNull;
      if (win != null) return win;
      return assets.where((a) => '${a['name']}'.endsWith('.zip')).firstOrNull;
    }

    return assets.first;
  }

  /// Downloads the release asset into local cache and reports live progress.
  Future<String> downloadAsset(
    ReleaseInfo release, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final updateDir = Directory('${cacheDir.path}${Platform.pathSeparator}cinevault_update');
    if (!await updateDir.exists()) {
      await updateDir.create(recursive: true);
    }

    final targetFile = File(
      '${updateDir.path}${Platform.pathSeparator}${release.assetName}',
    );
    final tempFile = File('${targetFile.path}.part');
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(release.downloadUrl));
      request.headers['User-Agent'] = 'CineVault-Updater';
      final response = await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('下载失败 (HTTP ${response.statusCode})');
      }

      final total = response.contentLength ?? release.assetSize;
      int received = 0;
      final sink = tempFile.openWrite();

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tempFile.rename(targetFile.path);
      return targetFile.path;
    } finally {
      client.close();
    }
  }

  /// Triggers native installation for the downloaded file.
  Future<InstallOutcome> installDownloadedFile(String filePath) async {
    if (!kIsWeb && Platform.isAndroid) {
      final status = await _channel.invokeMethod<String>(
        'installApk',
        {'path': filePath},
      );
      if (status == 'NEED_PERMISSION') {
        return InstallOutcome.needPermission;
      }
      return InstallOutcome.launched;
    }

    if (!kIsWeb && Platform.isWindows) {
      await _launchWindowsSelfUpdater(filePath);
      return InstallOutcome.windowsRestarting;
    }

    throw UnsupportedError('当前平台不支持自动安装');
  }

  Future<void> _launchWindowsSelfUpdater(String zipPath) async {
    final exeFile = File(Platform.resolvedExecutable);
    final appDir = exeFile.parent.path;
    final exeName = exeFile.uri.pathSegments.last;
    final scriptFile = File(
      '${File(zipPath).parent.path}${Platform.pathSeparator}apply_update.ps1',
    );

    final escapedZip = zipPath.replaceAll("'", "''");
    final escapedDir = appDir.replaceAll("'", "''");
    final escapedExe = exeName.replaceAll("'", "''");

    final psScript = '''
Start-Sleep -Seconds 2
Expand-Archive -LiteralPath '$escapedZip' -DestinationPath '$escapedDir' -Force
Start-Process -FilePath (Join-Path '$escapedDir' '$escapedExe')
''';
    await scriptFile.writeAsString(psScript, flush: true);

    await Process.start(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        scriptFile.path,
      ],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}
