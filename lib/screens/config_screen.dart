import 'package:material_ui/material_ui.dart';
import '../services/update_service.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

class ConfigScreen extends StatefulWidget {
  final AppController controller;

  const ConfigScreen({super.key, required this.controller});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _jsonController = TextEditingController();
  final UpdateService _updateService = UpdateService();
  bool _pasteMode = false;

  String _currentVersion = '...';
  bool _checkingUpdate = false;
  bool _downloadingUpdate = false;
  UpdateCheckResult? _updateResult;
  String? _updateError;
  int _downloadedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedFilePath;

  @override
  void initState() {
    super.initState();
    _loadCurrentVersion();
  }

  Future<void> _loadCurrentVersion() async {
    final ver = await _updateService.getCurrentVersion();
    if (mounted) {
      setState(() => _currentVersion = ver);
    }
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _checkingUpdate = true;
      _updateError = null;
    });
    try {
      final result = await _updateService.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _currentVersion = result.currentVersion;
        _updateResult = result;
        _downloadedFilePath = null;
      });
      if (!result.hasUpdate) {
        _showToast('当前已是最新版本 (v${result.currentVersion})');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _updateError = e.toString());
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _downloadAndInstallUpdate() async {
    final latest = _updateResult?.latest;
    if (latest == null) return;

    // If already downloaded (e.g. returning after granting install permission), install right away.
    if (_downloadedFilePath != null) {
      await _triggerInstall(_downloadedFilePath!);
      return;
    }

    setState(() {
      _downloadingUpdate = true;
      _updateError = null;
      _downloadedBytes = 0;
      _totalBytes = latest.assetSize;
    });

    try {
      final filePath = await _updateService.downloadAsset(
        latest,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _downloadedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloadingUpdate = false;
        _downloadedFilePath = filePath;
      });
      await _triggerInstall(filePath);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadingUpdate = false;
        _updateError = '下载更新失败：$e';
      });
    }
  }

  Future<void> _triggerInstall(String filePath) async {
    try {
      final outcome = await _updateService.installDownloadedFile(filePath);
      if (!mounted) return;
      switch (outcome) {
        case InstallOutcome.launched:
          _showToast('已拉起系统安装界面，请确认覆盖安装');
          break;
        case InstallOutcome.needPermission:
          _showToast('请在系统设置中开启「允许安装未知应用」，返回后再点一次「立即安装」');
          break;
        case InstallOutcome.windowsRestarting:
          _showToast('正在解压更新并自动重启...');
          break;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _updateError = '启动安装失败：$e');
    }
  }

  String _formatMb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _jsonController.dispose();
    super.dispose();
  }

  Future<void> _submitSource() async {
    final name = _nameController.text.trim();
    final url = _urlController.text.trim();
    final raw = _jsonController.text.trim();

    if (!_pasteMode && url.isEmpty) {
      _showToast('请先输入影视仓多仓 / 单仓 / M3U 配置地址');
      return;
    }
    if (_pasteMode && raw.isEmpty) {
      _showToast('请先粘贴 JSON 配置或 M3U / TXT 直播源内容');
      return;
    }

    // If user pasted a single http(s) URL into the raw text box, treat it as a remote URL.
    final isSingleUrlInPaste = _pasteMode &&
        !raw.contains('\n') &&
        (raw.startsWith('http://') || raw.startsWith('https://'));

    await widget.controller.addAndActivateProfile(
      name: name.isEmpty
          ? ((_pasteMode && !isSingleUrlInPaste) ? '本地粘贴配置' : '远程多仓配置')
          : name,
      url: isSingleUrlInPaste ? raw : (_pasteMode ? '' : url),
      inlineContent: (_pasteMode && !isSingleUrlInPaste) ? raw : null,
    );

    if (!mounted) return;
    if (widget.controller.errorMessage != null) {
      _showToast(widget.controller.errorMessage!);
    } else {
      _nameController.clear();
      _urlController.clear();
      _jsonController.clear();
      _showToast('配置已导入并生效！');
    }
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final repo = ctrl.activeRepo;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Import card
        _SectionCard(
          title: '导入影视仓 / TVBox 视频源',
          subtitle: '兼容影视仓多仓 (storeHouse)、多线路 (urls)、TVBox 单仓 (sites/lives)、MacCMS JSON/XML 接口及 M3U/TXT 直播源',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('远程链接导入'),
                    icon: Icon(Icons.link_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('直接粘贴文本'),
                    icon: Icon(Icons.code_rounded, size: 18),
                  ),
                ],
                selected: {_pasteMode},
                onSelectionChanged: (v) => setState(() => _pasteMode = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: '配置名称（可选）',
                  hintText: '例如：我的私有片库 / 家庭 NAS 影仓',
                ),
              ),
              const SizedBox(height: 10),
              if (!_pasteMode)
                TextField(
                  controller: _urlController,
                  decoration: const InputDecoration(
                    labelText: '配置接口 URL',
                    hintText: 'https://example.com/storehouse.json 或 live.m3u',
                  ),
                )
              else
                TextField(
                  controller: _jsonController,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: '粘贴 JSON / M3U / TXT 源内容',
                    hintText: '{"storeHouse": [...]} 或 {"sites": [...]} 或 #EXTM3U...',
                    alignLabelWithHint: true,
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: ctrl.loadingConfig ? null : _submitSource,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: ctrl.loadingConfig
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                      )
                    : const Icon(Icons.cloud_download_rounded),
                label: const Text('导入并切换使用', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Saved profiles
        _SectionCard(
          title: '已保存配置 (${ctrl.profiles.length})',
          subtitle: '点击任意配置即可立即切换仓库与片源',
          child: Column(
            children: ctrl.profiles.map((p) {
              final active = ctrl.activeProfile?.id == p.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: active ? AppTheme.accentSoft : AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: active ? AppTheme.accent : AppTheme.border,
                  ),
                ),
                child: ListTile(
                  leading: Icon(
                    p.isBuiltin ? Icons.inventory_2_rounded : Icons.hub_rounded,
                    color: active ? AppTheme.accent : AppTheme.textSecondary,
                  ),
                  title: Text(
                    p.name,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? AppTheme.accent : AppTheme.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    p.url.isNotEmpty ? p.url : '本地粘贴配置',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: p.isBuiltin
                      ? const Chip(label: Text('内置', style: TextStyle(fontSize: 11)))
                      : IconButton(
                          icon: const Icon(Icons.delete_outline, color: AppTheme.textSecondary),
                          onPressed: () => ctrl.deleteProfile(p),
                        ),
                  onTap: () => ctrl.activateProfile(p),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),

        // Active multi-warehouse / multi-line / site inspector
        if (ctrl.storeHouses.isNotEmpty || ctrl.repoLines.isNotEmpty || repo != null)
          _SectionCard(
            title: '当前仓库状态',
            subtitle: '多仓 → 多线路 → 站点 / 直播源实时结构',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ctrl.storeHouses.isNotEmpty) ...[
                  const Text('多仓列表 (storeHouse)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ctrl.storeHouses.map((h) {
                      final active = ctrl.activeStoreHouse?.sourceUrl == h.sourceUrl;
                      return ChoiceChip(
                        label: Text(h.sourceName),
                        selected: active,
                        onSelected: (_) => ctrl.selectStoreHouse(h),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                if (ctrl.repoLines.isNotEmpty) ...[
                  const Text('线路列表 (urls)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ctrl.repoLines.map((l) {
                      final active = ctrl.activeLine?.url == l.url;
                      return ChoiceChip(
                        label: Text(l.name),
                        selected: active,
                        onSelected: (_) => ctrl.selectLine(l),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                if (repo != null) ...[
                  Text(
                    '点播站点 (${repo.sites.length}) · 直播源 (${repo.lives.length})',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: repo.sites.map((s) {
                      final active = ctrl.activeSite?.key == s.key;
                      return ChoiceChip(
                        label: Text('${s.name} (${s.typeLabel})'),
                        selected: active,
                        onSelected: (_) => ctrl.selectSite(s),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 14),

        // Playback preference & embedding instructions
        _SectionCard(
          title: '播放偏好与源内嵌说明',
          subtitle: '设置默认倍速，或将自定义源永久打包进 APK / Windows 程序',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('默认播放倍速', style: TextStyle(fontSize: 13)),
                  DropdownButton<double>(
                    value: ctrl.defaultSpeed,
                    dropdownColor: AppTheme.surfaceElevated,
                    items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                        .map((s) => DropdownMenuItem(value: s, child: Text('${s}x')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) ctrl.setDefaultSpeed(v);
                    },
                  ),
                ],
              ),
              const Divider(height: 22),
              const Text(
                '如何将你自己的源永久内嵌到安装包：',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.accent),
              ),
              const SizedBox(height: 6),
              const Text(
                '直接替换项目中的 assets/builtin_config.json（支持标准 storeHouse / urls / sites / lives 格式），然后重新执行 flutter build apk 或 flutter build windows 即可开箱即带你的内置仓库。',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildUpdateCard(),
      ],
    );
  }

  Widget _buildUpdateCard() {
    final result = _updateResult;
    final hasUpdate = result?.hasUpdate == true;
    final progress = _totalBytes > 0
        ? (_downloadedBytes / _totalBytes).clamp(0.0, 1.0)
        : null;

    return _SectionCard(
      title: '应用版本与在线更新',
      subtitle: '当前版本：v$_currentVersion · 自动检测 GitHub Releases 最新安装包',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (_checkingUpdate || _downloadingUpdate)
                      ? null
                      : _checkForUpdates,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.border),
                    foregroundColor: AppTheme.textPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: _checkingUpdate
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.accent,
                          ),
                        )
                      : const Icon(Icons.system_update_rounded, size: 18),
                  label: Text(_checkingUpdate ? '正在检查...' : '检查版本更新'),
                ),
              ),
            ],
          ),
          if (_updateError != null) ...[
            const SizedBox(height: 10),
            Text(
              _updateError!,
              style: const TextStyle(fontSize: 12, color: AppTheme.liveRed),
            ),
          ],
          if (result != null && !hasUpdate) ...[
            const SizedBox(height: 10),
            Text(
              '✓ 当前已是最新版本 (v${result.currentVersion})',
              style: const TextStyle(fontSize: 12, color: Color(0xFF4ADE80)),
            ),
          ],
          if (hasUpdate && result != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accent.withValues(alpha: 0.6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '发现新版本 ${result.latest.tagName}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (result.latest.assetSize > 0)
                        Text(
                          '${_formatMb(result.latest.assetSize)} MB',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  if (result.latest.notes.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      result.latest.notes,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ],
                  if (_downloadingUpdate) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        color: AppTheme.accent,
                        backgroundColor: AppTheme.surface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _totalBytes > 0
                          ? '正在下载 ${_formatMb(_downloadedBytes)} MB / ${_formatMb(_totalBytes)} MB (${((progress ?? 0) * 100).toStringAsFixed(0)}%)'
                          : '正在下载 ${_formatMb(_downloadedBytes)} MB...',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.accent,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _downloadingUpdate ? null : _downloadAndInstallUpdate,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: Icon(
                        _downloadedFilePath != null
                            ? Icons.install_mobile_rounded
                            : Icons.download_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _downloadingUpdate
                            ? '正在下载更新包...'
                            : (_downloadedFilePath != null ? '立即安装更新' : '立即下载并自动更新'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
