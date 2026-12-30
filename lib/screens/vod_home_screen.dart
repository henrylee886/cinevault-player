import 'package:material_ui/material_ui.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/vod_poster_card.dart';

class VodHomeScreen extends StatefulWidget {
  final AppController controller;
  final void Function(VodItem item) onOpenVod;
  final VoidCallback onOpenConfig;

  const VodHomeScreen({
    super.key,
    required this.controller,
    required this.onOpenVod,
    required this.onOpenConfig,
  });

  @override
  State<VodHomeScreen> createState() => _VodHomeScreenState();
}

class _VodHomeScreenState extends State<VodHomeScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 300) {
      widget.controller.loadMoreItems();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final site = ctrl.activeSite;

    return Column(
      children: [
        // Site & Category filter bar
        if (ctrl.categories.isNotEmpty) _buildCategoryBar(ctrl),
        Expanded(
          child: RefreshIndicator(
            color: AppTheme.accent,
            onRefresh: () async {
              if (site != null) {
                await ctrl.selectSite(site);
              } else if (ctrl.activeProfile != null) {
                await ctrl.activateProfile(ctrl.activeProfile!, persist: false);
              }
            },
            child: _buildBody(context, ctrl),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryBar(AppController ctrl) {
    final cats = [
      const VodCategory(typeId: 'all', typeName: '全部推荐'),
      ...ctrl.categories,
    ];
    return Container(
      height: 50,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = cats[index];
          final selected = (ctrl.activeCategoryId ?? 'all') == cat.typeId;
          return ChoiceChip(
            label: Text(cat.typeName),
            selected: selected,
            selectedColor: AppTheme.accentSoft,
            labelStyle: TextStyle(
              color: selected ? AppTheme.accent : AppTheme.textSecondary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              fontSize: 13,
            ),
            side: BorderSide(
              color: selected ? AppTheme.accent : AppTheme.border,
            ),
            onSelected: (_) => ctrl.selectCategory(cat.typeId),
          );
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppController ctrl) {
    if (ctrl.loadingConfig || ctrl.loadingVod) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppTheme.accent),
            SizedBox(height: 12),
            Text('正在解析影视源...', style: TextStyle(color: AppTheme.textSecondary)),
          ],
        ),
      );
    }

    if (ctrl.errorMessage != null && ctrl.vodItems.isEmpty) {
      return _buildMessageState(
        icon: Icons.cloud_off_rounded,
        title: '视频源读取失败',
        subtitle: ctrl.errorMessage!,
        actionLabel: '前往仓库配置',
        onAction: widget.onOpenConfig,
      );
    }

    if (ctrl.activeSite != null && !ctrl.activeSite!.isNativeSupported) {
      return _buildMessageState(
        icon: Icons.extension_off_rounded,
        title: '「${ctrl.activeSite!.name}」为 Spider 扩展源 (type=${ctrl.activeSite!.type})',
        subtitle: '当前跨平台播放器原生支持内置片库及标准 MacCMS JSON / XML 接口 (type=0/1) 与 M3U/TXT 直播源。\n请点击上方站点名切换其他标准采集源，或在仓库配置中导入 JSON/M3U 源。',
        actionLabel: '切换站点 / 配置',
        onAction: widget.onOpenConfig,
      );
    }

    if (ctrl.vodItems.isEmpty) {
      return _buildMessageState(
        icon: Icons.video_library_outlined,
        title: '当前片源暂无视频',
        subtitle: '你可以在「配置」页导入影视仓多仓链接、TVBox 单仓 JSON 或 M3U 直播源。',
        actionLabel: '添加视频源',
        onAction: widget.onOpenConfig,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1200
            ? 6
            : width >= 920
                ? 5
                : width >= 660
                    ? 4
                    : width >= 430
                        ? 3
                        : 2;

        final featured = ctrl.vodItems.first;
        return CustomScrollView(
          controller: _scrollController,
          slivers: [
            // Featured cinema hero banner on first page / all category
            if ((ctrl.activeCategoryId ?? 'all') == 'all' && ctrl.vodItems.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                  child: _FeaturedHero(
                    item: featured,
                    onPlay: () => widget.onOpenVod(featured),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.all(14),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.68,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = ctrl.vodItems[index];
                    return VodPosterCard(
                      item: item,
                      onTap: () => widget.onOpenVod(item),
                    );
                  },
                  childCount: ctrl.vodItems.length,
                ),
              ),
            ),
            if (ctrl.loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.accent,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildMessageState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 60),
        Icon(icon, size: 52, color: AppTheme.textSecondary),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.5),
        ),
        const SizedBox(height: 20),
        Center(
          child: FilledButton.icon(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.black,
            ),
            icon: const Icon(Icons.tune_rounded),
            label: Text(actionLabel),
          ),
        ),
      ],
    );
  }
}

class _FeaturedHero extends StatelessWidget {
  final VodItem item;
  final VoidCallback onPlay;

  const _FeaturedHero({required this.item, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPlay,
      child: Container(
        height: 168,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1E2638), Color(0xFF111622)],
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.poster.isNotEmpty)
              Image.network(
                item.poster,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    AppTheme.bg.withValues(alpha: 0.94),
                    AppTheme.bg.withValues(alpha: 0.72),
                    AppTheme.bg.withValues(alpha: 0.25),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.accent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          '精选推荐',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      if (item.remarks.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          item.remarks,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.accent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.description.isNotEmpty
                        ? item.description
                        : '${item.year} ${item.typeName} · 点击立即放映',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: FilledButton.icon(
                onPressed: onPlay,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('立即播放', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
