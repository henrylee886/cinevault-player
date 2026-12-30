import 'package:material_ui/material_ui.dart';
import '../models/repo_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/vod_poster_card.dart';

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
    setState(() => _selectedSiteFilter = null);
    widget.controller.search(q);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final results = ctrl.searchResults;
    final siteNames = results.keys.toList();

    final visibleItems = _selectedSiteFilter == null
        ? results.values.expand((e) => e).toList()
        : (results[_selectedSiteFilter] ?? const <VodItem>[]);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _triggerSearch,
                  decoration: InputDecoration(
                    hintText: '聚合搜索当前仓库全部片源（输入片名 / 类型 / 演员）',
                    prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.textSecondary),
                    suffixIcon: _textController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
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
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () => _triggerSearch(_textController.text),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('搜索', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        if (siteNames.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('全部 (${results.values.fold<int>(0, (a, b) => a + b.length)})'),
                    selected: _selectedSiteFilter == null,
                    onSelected: (_) => setState(() => _selectedSiteFilter = null),
                  ),
                ),
                ...siteNames.map(
                  (name) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$name (${results[name]?.length ?? 0})'),
                      selected: _selectedSiteFilter == name,
                      onSelected: (_) => setState(() => _selectedSiteFilter = name),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ctrl.searching
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: AppTheme.accent),
                      SizedBox(height: 12),
                      Text('正在聚合搜索全部站点...', style: TextStyle(color: AppTheme.textSecondary)),
                    ],
                  ),
                )
              : visibleItems.isNotEmpty
                  ? LayoutBuilder(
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
                          itemCount: visibleItems.length,
                          itemBuilder: (context, index) => VodPosterCard(
                            item: visibleItems[index],
                            showSiteTag: true,
                            onTap: () => widget.onOpenVod(visibleItems[index]),
                          ),
                        );
                      },
                    )
                  : _buildEmptyOrHistory(ctrl),
        ),
      ],
    );
  }

  Widget _buildEmptyOrHistory(AppController ctrl) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (ctrl.lastSearchKeyword.isNotEmpty) ...[
          const SizedBox(height: 24),
          const Icon(Icons.search_off_rounded, size: 46, color: AppTheme.textSecondary),
          const SizedBox(height: 10),
          Text(
            '未找到与「${ctrl.lastSearchKeyword}」相关的片源',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 24),
        ],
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
            '支持跨站点聚合搜索\n试试搜索「Big Buck」「Sintel」「科幻」或你导入源中的片名',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary, height: 1.5),
          ),
        ],
      ],
    );
  }
}
