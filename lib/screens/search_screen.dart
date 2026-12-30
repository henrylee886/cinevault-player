import 'package:material_ui/material_ui.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

class SearchScreen extends StatefulWidget {
  final AppController controller;
  final void Function(VodItem item) onOpenVod;

  const SearchScreen({
    super.key,
    required this.controller,
    required this.onOpenVod,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _textController = TextEditingController();
  String? _selectedSiteFilter;
  bool _exactMatch = false;
  bool _listMode = false;

  @override
  void initState() {
    super.initState();
    _textController.text = widget.controller.lastSearchKeyword;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _triggerSearch(String value) {
    final q = value.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _selectedSiteFilter = null);
    widget.controller.search(q);
  }

  List<VodItem> _applyExactFilter(List<VodItem> items, String keyword) {
    if (!_exactMatch || keyword.trim().isEmpty) return items;
    final lower = keyword.trim().toLowerCase();
    return items.where((item) => item.title.toLowerCase().contains(lower)).toList();
  }

  void _showSiteFilterSheet() {
    final ctrl = widget.controller;
    final searchableSites = (ctrl.activeRepo?.sites ?? const <SiteSource>[])
        .where((s) => s.searchable && s.isNativeSupported)
        .toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: ctrl,
          builder: (_, _) {
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '聚合搜索站点范围 (${searchableSites.length - ctrl.excludedSearchSiteKeys.length}/${searchableSites.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            if (ctrl.excludedSearchSiteKeys.isEmpty) {
                              for (final s in searchableSites) {
                                ctrl.toggleSearchSiteExclusion(s.key);
                              }
                            } else {
                              ctrl.excludedSearchSiteKeys.clear();
                              // Trigger rebuild via public toggle/notify
                              if (searchableSites.isNotEmpty) {
                                ctrl.toggleSearchSiteExclusion(searchableSites.first.key);
                                ctrl.toggleSearchSiteExclusion(searchableSites.first.key);
                              }
                            }
                          },
                          child: Text(
                            ctrl.excludedSearchSiteKeys.isEmpty ? '全不选' : '全选',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (searchableSites.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '当前仓库暂无支持原生搜索的站点',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: searchableSites.length,
                        itemBuilder: (_, i) {
                          final site = searchableSites[i];
                          final enabled = !ctrl.excludedSearchSiteKeys.contains(site.key);
                          return CheckboxListTile(
                            value: enabled,
                            activeColor: AppTheme.accent,
                            title: Text(site.name, style: const TextStyle(fontSize: 14)),
                            subtitle: Text(
                              site.typeLabel,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            onChanged: (_) => ctrl.toggleSearchSiteExclusion(site.key),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final keyword = ctrl.lastSearchKeyword;
    final rawResults = ctrl.searchResults;

    // Apply exact/fuzzy filter per site
    final filteredMap = <String, List<VodItem>>{};
    for (final entry in rawResults.entries) {
      final list = _applyExactFilter(entry.value, keyword);
      if (list.isNotEmpty) {
        filteredMap[entry.key] = list;
      }
    }

    final siteNames = filteredMap.keys.toList();
    if (_selectedSiteFilter != null && !filteredMap.containsKey(_selectedSiteFilter)) {
      _selectedSiteFilter = null;
    }

    final visibleItems = _selectedSiteFilter == null
        ? filteredMap.values.expand((e) => e).toList()
        : (filteredMap[_selectedSiteFilter] ?? const <VodItem>[]);

    final hasActiveSearch = keyword.isNotEmpty || ctrl.searching || rawResults.isNotEmpty;

    return Column(
      children: [
        _buildTopBar(),
        Expanded(
          child: hasActiveSearch
              ? _buildSplitSearchBody(ctrl, siteNames, filteredMap, visibleItems)
              : _buildHistoryAndTips(ctrl),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _textController,
                textInputAction: TextInputAction.search,
                onSubmitted: _triggerSearch,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: '全站聚合搜索影片...',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                  suffixIcon: _textController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 17),
                          onPressed: () {
                            _textController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _exactMatch = !_exactMatch),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: _exactMatch ? AppTheme.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _exactMatch ? AppTheme.accent : AppTheme.border,
                ),
              ),
              child: Text(
                _exactMatch ? '精确' : '模糊',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _exactMatch ? AppTheme.accent : AppTheme.textPrimary,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: _listMode ? '切换海报墙' : '切换列表视图',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              _listMode ? Icons.grid_view_rounded : Icons.view_list_rounded,
              size: 21,
            ),
            onPressed: () => setState(() => _listMode = !_listMode),
          ),
          IconButton(
            tooltip: '筛选搜索站点',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.tune_rounded, size: 21),
            onPressed: _showSiteFilterSheet,
          ),
          IconButton(
            tooltip: '开始搜索',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.search_rounded, size: 23, color: AppTheme.accent),
            onPressed: () => _triggerSearch(_textController.text),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitSearchBody(
    AppController ctrl,
    List<String> siteNames,
    Map<String, List<VodItem>> filteredMap,
    List<VodItem> visibleItems,
  ) {
    final totalHits = filteredMap.values.fold<int>(0, (a, b) => a + b.length);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final sidebarWidth = screenWidth >= 820 ? 185.0 : 118.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left site sidebar — matches 影视仓 `搜索(8/28)` + `全部显示` + matched site list
        Container(
          width: sidebarWidth,
          decoration: const BoxDecoration(
            color: AppTheme.surface,
            border: Border(right: BorderSide(color: AppTheme.border)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
                child: Column(
                  children: [
                    Text(
                      '搜索(${ctrl.searchCompletedSites}/${ctrl.searchTotalSites})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (ctrl.searching) ...[
                      const SizedBox(height: 6),
                      const LinearProgressIndicator(
                        minHeight: 2,
                        color: AppTheme.accent,
                        backgroundColor: AppTheme.surfaceElevated,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
                  children: [
                    _SiteSidebarTile(
                      label: '全部显示',
                      count: totalHits,
                      selected: _selectedSiteFilter == null,
                      onTap: () => setState(() => _selectedSiteFilter = null),
                    ),
                    const SizedBox(height: 6),
                    ...siteNames.map((name) {
                      final count = filteredMap[name]?.length ?? 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _SiteSidebarTile(
                          label: name,
                          count: count,
                          selected: _selectedSiteFilter == name,
                          onTap: () => setState(() => _selectedSiteFilter = name),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Right results area
        Expanded(
          child: visibleItems.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ctrl.searching
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(color: AppTheme.accent),
                              SizedBox(height: 12),
                              Text(
                                '正在并发搜索全部站点...',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.search_off_rounded,
                                size: 42,
                                color: AppTheme.textSecondary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _exactMatch
                                    ? '精确模式下未找到「${ctrl.lastSearchKeyword}」\n可点右上角切换为「模糊」搜索'
                                    : '未在可搜索站点中找到「${ctrl.lastSearchKeyword}」',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                  ),
                )
              : _listMode
                  ? ListView.separated(
                      padding: const EdgeInsets.all(10),
                      itemCount: visibleItems.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _SearchListTile(
                        item: visibleItems[i],
                        onTap: () => widget.onOpenVod(visibleItems[i]),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final cols = w >= 980
                            ? 5
                            : w >= 720
                                ? 4
                                : w >= 480
                                    ? 3
                                    : 2;
                        return GridView.builder(
                          padding: const EdgeInsets.all(8),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 0.72,
                          ),
                          itemCount: visibleItems.length,
                          itemBuilder: (_, i) => _SearchPosterCard(
                            item: visibleItems[i],
                            onTap: () => widget.onOpenVod(visibleItems[i]),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildHistoryAndTips(AppController ctrl) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (ctrl.searchHistory.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '最近搜索',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              TextButton.icon(
                onPressed: ctrl.clearSearchHistory,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('清空'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ctrl.searchHistory
                .map(
                  (kw) => ActionChip(
                    label: Text(kw),
                    onPressed: () {
                      _textController.text = kw;
                      _triggerSearch(kw);
                    },
                  ),
                )
                .toList(),
          ),
        ] else ...[
          const SizedBox(height: 60),
          const Icon(Icons.manage_search_rounded, size: 52, color: AppTheme.textSecondary),
          const SizedBox(height: 12),
          const Text(
            '支持全仓跨站点实时并发搜索\n输入片名后，左侧会实时列出搜到的各个站点，右侧即时展示全部片源',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary, height: 1.55),
          ),
        ],
      ],
    );
  }
}

class _SiteSidebarTile extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _SiteSidebarTile({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accentSoft : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppTheme.accent : AppTheme.border,
            width: selected ? 1.3 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppTheme.accent : AppTheme.textPrimary,
                ),
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 4),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  color: selected ? AppTheme.accent : AppTheme.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Poster card modeled after 影视仓 search results:
/// Top banner shows `siteName` + `remarks`, bottom centered bold title.
class _SearchPosterCard extends StatelessWidget {
  final VodItem item;
  final VoidCallback onTap;

  const _SearchPosterCard({
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hash = item.title.codeUnits.fold<int>(0, (a, b) => a + b);
    final hue = (hash * 47) % 360;
    final fallbackColor = HSLColor.fromAHSL(1, hue.toDouble(), 0.55, 0.34).toColor();

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.poster.isNotEmpty)
              Image.network(
                item.poster,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _ColorTitleFallback(
                  color: fallbackColor,
                  title: item.title,
                ),
              )
            else
              _ColorTitleFallback(color: fallbackColor, title: item.title),

            // Top dark scrim for site name + remarks
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 5, 6, 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.82),
                      Colors.black.withValues(alpha: 0.45),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.siteName.isNotEmpty)
                      Text(
                        item.siteName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.accent,
                        ),
                      ),
                    if (item.remarks.isNotEmpty || item.year.isNotEmpty)
                      Text(
                        [item.year, item.remarks]
                            .where((e) => e.isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Bottom dark scrim + centered bold movie title
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 16, 6, 7),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.88),
                      Colors.black.withValues(alpha: 0.55),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Text(
                  item.title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorTitleFallback extends StatelessWidget {
  final Color color;
  final String title;

  const _ColorTitleFallback({required this.color, required this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, AppTheme.surface],
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        title,
        maxLines: 2,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _SearchListTile extends StatelessWidget {
  final VodItem item;
  final VoidCallback onTap;

  const _SearchListTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 48,
                height: 64,
                color: AppTheme.surfaceElevated,
                child: item.poster.isNotEmpty
                    ? Image.network(
                        item.poster,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.movie_outlined,
                          color: AppTheme.accent,
                        ),
                      )
                    : const Icon(Icons.movie_outlined, color: AppTheme.accent),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [item.siteName, item.year, item.remarks]
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppTheme.accent),
                  ),
                ],
              ),
            ),
            const Icon(Icons.play_arrow_rounded, color: AppTheme.accent),
          ],
        ),
      ),
    );
  }
}
