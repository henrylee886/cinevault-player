import 'package:material_ui/material_ui.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'config_screen.dart';
import 'library_screen.dart';
import 'live_screen.dart';
import 'player_detail_screen.dart';
import 'search_screen.dart';
import 'vod_home_screen.dart';

class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  void _openVod(VodItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerDetailScreen(
          controller: widget.controller,
          initialItem: item,
        ),
      ),
    );
  }

  void _showSitePicker() {
    final rawSites = widget.controller.activeRepo?.sites ?? const <SiteSource>[];
    if (rawSites.isEmpty) {
      setState(() => _tabIndex = 4);
      return;
    }

    // Pin directly playable sites (type -1/0/1/4) to the top; group JAR/Spider sites below.
    final supported = rawSites.where((s) => s.isNativeSupported).toList();
    final unsupported = rawSites.where((s) => !s.isNativeSupported).toList();
    final sites = [...supported, ...unsupported];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  '切换片源站点（可直接播放 ${supported.length} / 共 ${sites.length}）',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: sites.length,
                  itemBuilder: (_, i) {
                    final site = sites[i];
                    final active = widget.controller.activeSite?.key == site.key;
                    return ListTile(
                      leading: Icon(
                        site.isNativeSupported
                            ? Icons.play_circle_outline_rounded
                            : Icons.extension_off_outlined,
                        color: active
                            ? AppTheme.accent
                            : (site.isNativeSupported
                                ? const Color(0xFF4ADE80)
                                : AppTheme.textSecondary),
                      ),
                      title: Text(
                        site.name,
                        style: TextStyle(
                          color: active
                              ? AppTheme.accent
                              : (site.isNativeSupported
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary),
                          fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                      subtitle: Text(
                        site.isNativeSupported
                            ? '${site.typeLabel} · 可直接播放'
                            : '${site.typeLabel} · 需安卓 JAR 插件（暂不支持）',
                        style: TextStyle(
                          fontSize: 11,
                          color: site.isNativeSupported
                              ? const Color(0xFF4ADE80)
                              : AppTheme.textSecondary,
                        ),
                      ),
                      trailing: active
                          ? const Icon(Icons.check_circle_rounded, color: AppTheme.accent)
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.controller.selectSite(site);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showRepoSwitcher() {
    final ctrl = widget.controller;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                '影视仓 · 仓库与线路切换',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              if (ctrl.storeHouses.isNotEmpty) ...[
                const Text('多仓 (storeHouse)',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ctrl.storeHouses.map((h) {
                    final active = ctrl.activeStoreHouse?.sourceUrl == h.sourceUrl;
                    return ChoiceChip(
                      label: Text(h.sourceName),
                      selected: active,
                      onSelected: (_) {
                        Navigator.pop(ctx);
                        ctrl.selectStoreHouse(h);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],
              if (ctrl.repoLines.isNotEmpty) ...[
                const Text('线路 (urls)',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ctrl.repoLines.map((l) {
                    final active = ctrl.activeLine?.url == l.url;
                    return ChoiceChip(
                      label: Text(l.name),
                      selected: active,
                      onSelected: (_) {
                        Navigator.pop(ctx);
                        ctrl.selectLine(l);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],
              const Text('已保存配置',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
              const SizedBox(height: 6),
              ...ctrl.profiles.map((p) {
                final active = ctrl.activeProfile?.id == p.id;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    p.isBuiltin ? Icons.inventory_2_rounded : Icons.hub_rounded,
                    color: active ? AppTheme.accent : AppTheme.textSecondary,
                  ),
                  title: Text(p.name),
                  trailing: active
                      ? const Icon(Icons.check_rounded, color: AppTheme.accent)
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    ctrl.activateProfile(p);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final screens = [
          VodHomeScreen(
            controller: ctrl,
            onOpenVod: _openVod,
            onOpenConfig: () => setState(() => _tabIndex = 4),
          ),
          LiveScreen(
            controller: ctrl,
            onOpenConfig: () => setState(() => _tabIndex = 4),
          ),
          SearchScreen(
            controller: ctrl,
            onOpenVod: _openVod,
          ),
          LibraryScreen(
            controller: ctrl,
            onOpenVod: _openVod,
          ),
          ConfigScreen(controller: ctrl),
        ];

        final appBar = AppBar(
          titleSpacing: 14,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppTheme.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 18),
              ),
              const SizedBox(width: 10),
              const Text(
                '影仓',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _showSitePicker,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            ctrl.activeSite?.name ?? ctrl.activeProfile?.name ?? '选择片源',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 16, color: AppTheme.accent),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '切换仓库 / 线路',
              icon: const Icon(Icons.warehouse_outlined),
              onPressed: _showRepoSwitcher,
            ),
            IconButton(
              tooltip: '聚合搜索',
              icon: const Icon(Icons.search_rounded),
              onPressed: () => setState(() => _tabIndex = 2),
            ),
          ],
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.border),
          ),
        );

        if (ctrl.initializing) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppTheme.accent),
                  SizedBox(height: 12),
                  Text('正在启动影仓播放器...', style: TextStyle(color: AppTheme.textSecondary)),
                ],
              ),
            ),
          );
        }

        if (isWide) {
          return Scaffold(
            appBar: appBar,
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (i) => setState(() => _tabIndex = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.movie_outlined),
                      selectedIcon: Icon(Icons.movie_rounded),
                      label: Text('点播'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.live_tv_outlined),
                      selectedIcon: Icon(Icons.live_tv_rounded),
                      label: Text('直播'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.search_rounded),
                      selectedIcon: Icon(Icons.manage_search_rounded),
                      label: Text('搜索'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.bookmarks_outlined),
                      selectedIcon: Icon(Icons.bookmarks_rounded),
                      label: Text('片单'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune_rounded),
                      label: Text('配置'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1, color: AppTheme.border),
                Expanded(
                  child: IndexedStack(
                    index: _tabIndex,
                    children: screens,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: appBar,
          body: IndexedStack(
            index: _tabIndex,
            children: screens,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.movie_outlined),
                selectedIcon: Icon(Icons.movie_rounded),
                label: '点播',
              ),
              NavigationDestination(
                icon: Icon(Icons.live_tv_outlined),
                selectedIcon: Icon(Icons.live_tv_rounded),
                label: '直播',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_rounded),
                selectedIcon: Icon(Icons.manage_search_rounded),
                label: '搜索',
              ),
              NavigationDestination(
                icon: Icon(Icons.bookmarks_outlined),
                selectedIcon: Icon(Icons.bookmarks_rounded),
                label: '片单',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: '配置',
              ),
            ],
          ),
        );
      },
    );
  }
}
