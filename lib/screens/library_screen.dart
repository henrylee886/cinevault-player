import 'package:material_ui/material_ui.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/vod_poster_card.dart';

class LibraryScreen extends StatelessWidget {
  final AppController controller;
  final void Function(VodItem item) onOpenVod;

  const LibraryScreen({
    super.key,
    required this.controller,
    required this.onOpenVod,
  });

  String _formatDuration(int ms) {
    final totalSec = (ms / 1000).floor();
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.border)),
            ),
            child: TabBar(
              indicatorColor: AppTheme.accent,
              labelColor: AppTheme.accent,
              unselectedLabelColor: AppTheme.textSecondary,
              tabs: [
                Tab(text: '观看历史 (${controller.history.length})'),
                Tab(text: '我的收藏 (${controller.favorites.length})'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildHistoryTab(context),
                _buildFavoritesTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(BuildContext context) {
    if (controller.history.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 48, color: AppTheme.textSecondary),
            SizedBox(height: 10),
            Text('暂无观看记录，播放影片后会自动记录断点续播进度',
                style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '点击记录即可断点续播',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
              TextButton.icon(
                onPressed: controller.clearHistory,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('清空历史'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: controller.history.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = controller.history[index];
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onOpenVod(entry.vod),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 88,
                          height: 58,
                          color: AppTheme.surfaceElevated,
                          child: entry.vod.poster.isNotEmpty
                              ? Image.network(
                                  entry.vod.poster,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.play_circle_outline,
                                    color: AppTheme.accent,
                                  ),
                                )
                              : const Icon(
                                  Icons.play_circle_outline,
                                  color: AppTheme.accent,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.vod.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${entry.episodeTitle} · 已播 ${_formatDuration(entry.positionMs)}'
                              '${entry.durationMs > 0 ? ' / ${_formatDuration(entry.durationMs)}' : ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: entry.progress,
                                minHeight: 4,
                                backgroundColor: AppTheme.surfaceElevated,
                                color: AppTheme.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.play_arrow_rounded, color: AppTheme.accent),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFavoritesTab() {
    if (controller.favorites.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bookmark_border_rounded, size: 48, color: AppTheme.textSecondary),
            SizedBox(height: 10),
            Text('还没有收藏影片，在播放页点击收藏即可加入',
                style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1100
            ? 6
            : w >= 850
                ? 5
                : w >= 620
                    ? 4
                    : w >= 420
                        ? 3
                        : 2;
        return GridView.builder(
          padding: const EdgeInsets.all(14),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.68,
          ),
          itemCount: controller.favorites.length,
          itemBuilder: (context, index) => VodPosterCard(
            item: controller.favorites[index],
            showSiteTag: true,
            onTap: () => onOpenVod(controller.favorites[index]),
          ),
        );
      },
    );
  }
}
