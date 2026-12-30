import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

class PlayerDetailScreen extends StatefulWidget {
  final AppController controller;
  final VodItem initialItem;

  const PlayerDetailScreen({
    super.key,
    required this.controller,
    required this.initialItem,
  });

  @override
  State<PlayerDetailScreen> createState() => _PlayerDetailScreenState();
}

class _PlayerDetailScreenState extends State<PlayerDetailScreen> {
  late final Player _player;
  late final VideoController _videoController;
  final FocusNode _keyboardFocus = FocusNode();

  late VodItem _item;
  bool _loadingDetail = false;
  int _routeIndex = 0;
  int _episodeIndex = 0;
  double _speed = 1.0;
  bool _isFullscreen = false;
  String? _playerError;

  StreamSubscription<bool>? _completedSub;
  StreamSubscription<String>? _errorSub;
  Timer? _progressTimer;

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _speed = widget.controller.defaultSpeed;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    _player = Player(
      configuration: const PlayerConfiguration(
        logLevel: MPVLogLevel.error,
      ),
    );
    _videoController = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        // Avoid libmpv ff_mediacodec_surface_ref native SIGSEGV on Xiaomi/Android 13+
        enableHardwareAcceleration: !isAndroid,
        hwdec: isAndroid ? 'no' : null,
      ),
    );

    _completedSub = _player.stream.completed.listen((done) {
      if (done && mounted) {
        _playNextEpisode();
      }
    });

    _errorSub = _player.stream.error.listen((err) {
      if (err.isNotEmpty && mounted) {
        setState(() => _playerError = err);
      }
    });

    _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _saveProgress();
    });

    _loadAndStart();
  }

  Future<void> _loadAndStart() async {
    if (!_item.hasDirectRoutes) {
      setState(() => _loadingDetail = true);
      final resolved = await widget.controller.resolveItemDetail(_item);
      if (!mounted) return;
      setState(() {
        _item = resolved;
        _loadingDetail = false;
      });
    }

    if (_item.routes.isEmpty) return;

    final hist = widget.controller.findHistory(_item);
    int rIdx = 0;
    int eIdx = 0;
    int seekMs = 0;
    if (hist != null && hist.routeIndex < _item.routes.length) {
      rIdx = hist.routeIndex;
      if (hist.episodeIndex < _item.routes[rIdx].episodes.length) {
        eIdx = hist.episodeIndex;
        seekMs = hist.positionMs;
      }
    }

    await _playEpisode(rIdx, eIdx, seekToMs: seekMs);
  }

  Future<void> _playEpisode(
    int routeIndex,
    int episodeIndex, {
    int seekToMs = 0,
  }) async {
    if (routeIndex >= _item.routes.length) return;
    final route = _item.routes[routeIndex];
    if (episodeIndex >= route.episodes.length) return;
    final ep = route.episodes[episodeIndex];

    setState(() {
      _routeIndex = routeIndex;
      _episodeIndex = episodeIndex;
      _playerError = null;
    });

    // Ensure AndroidVideoController has applied vo/hwdec before opening media.
    await _videoController.platform.future;
    if (!mounted) return;

    await _player.open(
      Media(
        ep.url,
        httpHeaders: const {'User-Agent': 'okhttp/4.12.0 CineVault/1.0'},
      ),
      play: true,
    );
    await _player.setRate(_speed);

    if (seekToMs > 3000) {
      // Wait briefly for duration to become available before seeking
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) {
          _player.seek(Duration(milliseconds: seekToMs));
        }
      });
    }
  }

  void _playNextEpisode() {
    if (_item.routes.isEmpty) return;
    final episodes = _item.routes[_routeIndex].episodes;
    if (_episodeIndex + 1 < episodes.length) {
      _playEpisode(_routeIndex, _episodeIndex + 1);
    }
  }

  void _playPrevEpisode() {
    if (_item.routes.isEmpty) return;
    if (_episodeIndex > 0) {
      _playEpisode(_routeIndex, _episodeIndex - 1);
    }
  }

  void _saveProgress() {
    if (_item.routes.isEmpty) return;
    final route = _item.routes[_routeIndex];
    if (_episodeIndex >= route.episodes.length) return;
    final pos = _player.state.position.inMilliseconds;
    final dur = _player.state.duration.inMilliseconds;
    if (pos <= 1000) return;

    widget.controller.recordProgress(
      vod: _item,
      routeIndex: _routeIndex,
      episodeIndex: _episodeIndex,
      episodeTitle: route.episodes[_episodeIndex].title,
      positionMs: pos,
      durationMs: dur,
    );
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      _player.playOrPause();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _player.seek(_player.state.position + const Duration(seconds: 10));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      final target = _player.state.position - const Duration(seconds: 10);
      _player.seek(target.isNegative ? Duration.zero : target);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _player.setVolume((_player.state.volume + 10).clamp(0, 100));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _player.setVolume((_player.state.volume - 10).clamp(0, 100));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyF) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.escape && _isFullscreen) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _saveProgress();
    _progressTimer?.cancel();
    _completedSub?.cancel();
    _errorSub?.cancel();
    _keyboardFocus.dispose();
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 960;

    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        backgroundColor: AppTheme.bg,
        appBar: _isFullscreen
            ? null
            : AppBar(
                title: Text(
                  _item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                actions: [
                  AnimatedBuilder(
                    animation: widget.controller,
                    builder: (_, _) {
                      final fav = widget.controller.isFavorite(_item);
                      return IconButton(
                        tooltip: fav ? '取消收藏' : '加入收藏',
                        icon: Icon(
                          fav ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                          color: fav ? AppTheme.accent : AppTheme.textPrimary,
                        ),
                        onPressed: () => widget.controller.toggleFavorite(_item),
                      );
                    },
                  ),
                  PopupMenuButton<double>(
                    tooltip: '播放倍速',
                    initialValue: _speed,
                    onSelected: (val) {
                      setState(() => _speed = val);
                      _player.setRate(val);
                    },
                    itemBuilder: (_) => _speeds
                        .map((s) => PopupMenuItem(
                              value: s,
                              child: Text('${s}x 倍速'),
                            ))
                        .toList(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: Text(
                            '${_speed}x',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
        body: _isFullscreen
            ? _buildPlayerStage(fullscreen: true)
            : isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 7,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: _buildPlayerStage(fullscreen: false),
                                ),
                              ),
                              const SizedBox(height: 14),
                              _buildTransportStrip(),
                              const SizedBox(height: 16),
                              _buildMetadataCard(),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        width: 340,
                        decoration: const BoxDecoration(
                          color: AppTheme.surface,
                          border: Border(left: BorderSide(color: AppTheme.border)),
                        ),
                        child: _buildEpisodePanel(),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: _buildPlayerStage(fullscreen: false),
                      ),
                      _buildTransportStrip(),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildEpisodePanel(scrollable: false),
                              const SizedBox(height: 16),
                              _buildMetadataCard(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildPlayerStage({required bool fullscreen}) {
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            controller: _videoController,
            controls: AdaptiveVideoControls,
          ),
          if (_loadingDetail)
            const Center(
              child: CircularProgressIndicator(color: AppTheme.accent),
            ),
          if (_playerError != null)
            Center(
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.liveRed),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: AppTheme.liveRed, size: 30),
                    const SizedBox(height: 8),
                    Text(
                      '播放出错，可尝试切换其他线路\n$_playerError',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          if (fullscreen)
            Positioned(
              left: 12,
              top: 12,
              child: SafeArea(
                child: IconButton.filledTonal(
                  onPressed: _toggleFullscreen,
                  icon: const Icon(Icons.fullscreen_exit_rounded),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTransportStrip() {
    final hasRoutes = _item.routes.isNotEmpty;
    final episodes = hasRoutes ? _item.routes[_routeIndex].episodes : const <PlayEpisode>[];
    final currentEp =
        episodes.isNotEmpty && _episodeIndex < episodes.length ? episodes[_episodeIndex] : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '上一集',
            onPressed: _episodeIndex > 0 ? _playPrevEpisode : null,
            icon: const Icon(Icons.skip_previous_rounded),
          ),
          IconButton(
            tooltip: '下一集',
            onPressed: _episodeIndex + 1 < episodes.length ? _playNextEpisode : null,
            icon: const Icon(Icons.skip_next_rounded),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              currentEp != null
                  ? '正在播放：${_item.routes[_routeIndex].name} · ${currentEp.title}'
                  : '等待加载片源...',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
          ),
          IconButton(
            tooltip: '重播 / 刷新',
            onPressed: hasRoutes ? () => _playEpisode(_routeIndex, _episodeIndex) : null,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
          IconButton(
            tooltip: _isFullscreen ? '退出全屏 (F)' : '全屏放映 (F)',
            onPressed: _toggleFullscreen,
            icon: Icon(
              _isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEpisodePanel({bool scrollable = true}) {
    if (_loadingDetail) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(color: AppTheme.accent)),
      );
    }

    if (_item.routes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          '当前条目未返回可播放地址。',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    final currentRoute = _item.routes[_routeIndex];

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '播放线路',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(_item.routes.length, (i) {
            final selected = i == _routeIndex;
            return ChoiceChip(
              label: Text(_item.routes[i].name),
              selected: selected,
              selectedColor: AppTheme.accentSoft,
              side: BorderSide(color: selected ? AppTheme.accent : AppTheme.border),
              labelStyle: TextStyle(
                color: selected ? AppTheme.accent : AppTheme.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
              onSelected: (_) {
                final epIdx =
                    _episodeIndex < _item.routes[i].episodes.length ? _episodeIndex : 0;
                _playEpisode(i, epIdx);
              },
            );
          }),
        ),
        const SizedBox(height: 16),
        Text(
          '选集 (${currentRoute.episodes.length})',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(currentRoute.episodes.length, (idx) {
            final ep = currentRoute.episodes[idx];
            final active = idx == _episodeIndex;
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _playEpisode(_routeIndex, idx),
              child: Container(
                constraints: const BoxConstraints(minWidth: 74),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: active ? AppTheme.accent : AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: active ? AppTheme.accent : AppTheme.border,
                  ),
                ),
                child: Text(
                  ep.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? Colors.black : AppTheme.textPrimary,
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );

    if (!scrollable) return content;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: content,
    );
  }

  Widget _buildMetadataCard() {
    final chips = [
      if (_item.siteName.isNotEmpty) _item.siteName,
      if (_item.typeName.isNotEmpty) _item.typeName,
      if (_item.year.isNotEmpty) _item.year,
      if (_item.area.isNotEmpty) _item.area,
      if (_item.remarks.isNotEmpty) _item.remarks,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _item.title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: chips
                  .map(
                    (c) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        c,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (_item.director.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('导演：${_item.director}',
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          ],
          if (_item.actor.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('主演：${_item.actor}',
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          ],
          if (_item.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _item.description,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimary,
                height: 1.55,
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'Windows 快捷键：空格 播放/暂停 · ←/→ 快退/快进10秒 · ↑/↓ 音量 · F 全屏',
            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }
}
