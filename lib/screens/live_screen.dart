import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

class LiveScreen extends StatefulWidget {
  final AppController controller;
  final VoidCallback onOpenConfig;

  const LiveScreen({
    super.key,
    required this.controller,
    required this.onOpenConfig,
  });

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<String>? _errorSub;

  int _groupIndex = 0;
  LiveChannel? _activeChannel;
  int _streamIndex = 0;
  String? _liveError;

  void _ensurePlayer() {
    if (_player != null) return;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final player = Player(
      configuration: const PlayerConfiguration(
        logLevel: MPVLogLevel.error,
      ),
    );
    final controller = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: !isAndroid,
        hwdec: isAndroid ? 'no' : null,
      ),
    );
    _errorSub = player.stream.error.listen((err) {
      if (mounted && err.isNotEmpty) {
        setState(() => _liveError = err);
      }
    });
    _player = player;
    _videoController = controller;
  }

  Future<void> _playChannel(LiveChannel channel, {int streamIndex = 0}) async {
    if (channel.urls.isEmpty) return;
    _ensurePlayer();
    final idx = streamIndex.clamp(0, channel.urls.length - 1);
    setState(() {
      _activeChannel = channel;
      _streamIndex = idx;
      _liveError = null;
    });
    await _videoController!.platform.future;
    if (!mounted) return;
    await _player!.open(
      Media(
        channel.urls[idx],
        httpHeaders: const {'User-Agent': 'okhttp/4.12.0 CineVault/1.0'},
      ),
      play: true,
    );
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final groups = ctrl.liveGroups;
    final lives = ctrl.activeRepo?.lives ?? const <LiveSource>[];

    if (ctrl.loadingLive) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppTheme.accent),
            SizedBox(height: 12),
            Text('正在加载直播频道列表...', style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ),
      );
    }

    if (groups.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.live_tv_rounded, size: 52, color: AppTheme.textSecondary),
              const SizedBox(height: 12),
              const Text(
                '当前仓库暂无直播源',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                '你可以在「配置」中直接粘贴 M3U / M3U8 链接或 TVBox TXT (#genre#) 直播源。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.onOpenConfig,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.add_link_rounded),
                label: const Text('导入直播源'),
              ),
            ],
          ),
        ),
      );
    }

    final safeGroupIdx = _groupIndex.clamp(0, groups.length - 1);
    final currentGroup = groups[safeGroupIdx];
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Column(
      children: [
        if (lives.length > 1)
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.border)),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: lives.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final src = lives[i];
                final selected = ctrl.activeLiveSource?.name == src.name;
                return Center(
                  child: ChoiceChip(
                    label: Text(src.name),
                    selected: selected,
                    onSelected: (_) => ctrl.selectLiveSource(src),
                  ),
                );
              },
            ),
          ),
        Expanded(
          child: isWide
              ? Row(
                  children: [
                    SizedBox(
                      width: 150,
                      child: _buildGroupSidebar(groups, safeGroupIdx),
                    ),
                    SizedBox(
                      width: 240,
                      child: _buildChannelList(currentGroup),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: _buildLivePlayerCard(),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: _buildLivePlayerCard(compact: true),
                    ),
                    SizedBox(
                      height: 46,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        itemCount: groups.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final selected = i == safeGroupIdx;
                          return ChoiceChip(
                            label: Text('${groups[i].name} (${groups[i].channels.length})'),
                            selected: selected,
                            onSelected: (_) => setState(() => _groupIndex = i),
                          );
                        },
                      ),
                    ),
                    Expanded(child: _buildChannelList(currentGroup)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildGroupSidebar(List<LiveGroup> groups, int selectedIdx) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(right: BorderSide(color: AppTheme.border)),
      ),
      child: ListView.builder(
        itemCount: groups.length,
        itemBuilder: (_, i) {
          final active = i == selectedIdx;
          return ListTile(
            dense: true,
            selected: active,
            selectedTileColor: AppTheme.accentSoft,
            title: Text(
              groups[i].name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                color: active ? AppTheme.accent : AppTheme.textPrimary,
              ),
            ),
            trailing: Text(
              '${groups[i].channels.length}',
              style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
            ),
            onTap: () => setState(() => _groupIndex = i),
          );
        },
      ),
    );
  }

  Widget _buildChannelList(LiveGroup group) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: AppTheme.border)),
      ),
      child: ListView.separated(
        padding: const EdgeInsets.all(10),
        itemCount: group.channels.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (_, i) {
          final ch = group.channels[i];
          final active = _activeChannel?.name == ch.name && _activeChannel?.group == ch.group;
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _playChannel(ch),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: active ? AppTheme.accentSoft : AppTheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: active ? AppTheme.accent : AppTheme.border,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    active ? Icons.graphic_eq_rounded : Icons.tv_rounded,
                    size: 18,
                    color: active ? AppTheme.accent : AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ch.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? AppTheme.accent : AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  if (ch.urls.length > 1)
                    Text(
                      '${ch.urls.length}源',
                      style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLivePlayerCard({bool compact = false}) {
    final ch = _activeChannel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(compact ? 0 : 14),
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (ch != null && _videoController != null)
                    Video(
                      controller: _videoController!,
                      controls: AdaptiveVideoControls,
                    )
                  else
                    const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.live_tv_rounded, size: 42, color: AppTheme.accent),
                          SizedBox(height: 10),
                          Text(
                            '选择左侧或下方频道开始放映直播流',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  if (_liveError != null)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '直播流连接失败，请切换备用线路\n$_liveError',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (ch != null && !compact) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.liveRed,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${ch.group} · ${ch.name}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                if (ch.urls.length > 1)
                  Wrap(
                    spacing: 6,
                    children: List.generate(ch.urls.length, (i) {
                      final active = i == _streamIndex;
                      return ChoiceChip(
                        label: Text('源 ${i + 1}'),
                        selected: active,
                        onSelected: (_) => _playChannel(ch, streamIndex: i),
                      );
                    }),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
