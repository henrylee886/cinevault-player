import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/repo_models.dart';
import '../services/config_parser.dart';
import '../services/storage_service.dart';
import '../services/vod_service.dart';

/// Central application state managing 影视仓 multi-warehouse hierarchy:
/// SavedProfile -> StoreHouse (多仓) -> RepoLine (多线路) -> RepoConfig (单仓: Sites + Lives)
class AppController extends ChangeNotifier {
  static const String builtinProfileId = 'builtin_default';

  final VodService vodService;
  final StorageService storage;

  AppController({
    VodService? vodService,
    StorageService? storage,
  })  : vodService = vodService ?? VodService(),
        storage = storage ?? StorageService();

  bool initializing = true;
  bool loadingConfig = false;
  bool loadingVod = false;
  bool loadingMore = false;
  bool loadingLive = false;
  bool searching = false;
  String? errorMessage;

  // Source profiles
  List<SavedSourceProfile> profiles = [];
  SavedSourceProfile? activeProfile;

  // Multi-warehouse & Multi-line state (影视仓)
  List<StoreHouseEntry> storeHouses = [];
  StoreHouseEntry? activeStoreHouse;

  List<RepoLineEntry> repoLines = [];
  RepoLineEntry? activeLine;

  // Active single repo (sites + lives)
  RepoConfig? activeRepo;
  SiteSource? activeSite;

  // VOD home state
  List<VodCategory> categories = [];
  String? activeCategoryId;
  List<VodItem> vodItems = [];
  int currentPage = 1;
  int pageCount = 1;

  // Live TV state
  LiveSource? activeLiveSource;
  List<LiveGroup> liveGroups = [];

  // Search state
  Map<String, List<VodItem>> searchResults = {};
  List<String> searchHistory = [];
  String lastSearchKeyword = '';
  int searchCompletedSites = 0;
  int searchTotalSites = 0;
  final Set<String> excludedSearchSiteKeys = {};
  int _searchToken = 0;

  // User library
  List<WatchHistoryEntry> history = [];
  List<VodItem> favorites = [];
  double defaultSpeed = 1.0;

  Future<void> init() async {
    initializing = true;
    notifyListeners();

    try {
      final savedProfiles = await storage.loadProfiles();
      final activeId = await storage.loadActiveProfileId();
      history = await storage.loadHistory();
      favorites = await storage.loadFavorites();
      searchHistory = await storage.loadSearchHistory();
      defaultSpeed = await storage.loadPlaybackSpeed();

      const builtinProfile = SavedSourceProfile(
        id: builtinProfileId,
        name: '内置影仓 (开箱演示源)',
        url: 'asset://assets/builtin_config.json',
        isBuiltin: true,
      );

      profiles = [
        builtinProfile,
        ...savedProfiles.where((p) => p.id != builtinProfileId),
      ];

      final target = profiles.firstWhere(
        (p) => p.id == activeId,
        orElse: () => builtinProfile,
      );
      await activateProfile(target, persist: false);
    } catch (e) {
      errorMessage = '初始化失败: $e';
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  /// Activates a saved profile (either built-in asset, remote URL, or inline JSON/M3U).
  Future<void> activateProfile(
    SavedSourceProfile profile, {
    bool persist = true,
  }) async {
    activeProfile = profile;
    loadingConfig = true;
    errorMessage = null;
    storeHouses = [];
    activeStoreHouse = null;
    repoLines = [];
    activeLine = null;
    notifyListeners();

    if (persist) {
      await storage.saveActiveProfileId(profile.id);
    }

    try {
      ParsedConfigPayload payload;
      if (profile.isBuiltin || profile.url.startsWith('asset://')) {
        final assetPath = profile.url.replaceFirst('asset://', '');
        final raw = await rootBundle.loadString(assetPath);
        payload = ConfigParser.parseAnyConfig(
          raw,
          sourceUrl: profile.url,
          fallbackName: profile.name,
        );
      } else if (profile.inlineContent != null &&
          profile.inlineContent!.trim().isNotEmpty) {
        payload = ConfigParser.parseAnyConfig(
          profile.inlineContent!,
          sourceUrl: profile.url.isEmpty ? null : profile.url,
          fallbackName: profile.name,
        );
      } else {
        payload = await vodService.loadRemoteConfig(
          profile.url,
          fallbackName: profile.name,
        );
      }

      await _applyPayload(payload);
    } catch (e) {
      errorMessage = '加载源配置失败: $e';
    } finally {
      loadingConfig = false;
      notifyListeners();
    }
  }

  Future<void> _applyPayload(ParsedConfigPayload payload) async {
    switch (payload.kind) {
      case ConfigKind.storeHouse:
        storeHouses = payload.storeHouses;
        if (storeHouses.isNotEmpty) {
          await selectStoreHouse(storeHouses.first);
        }
        break;
      case ConfigKind.multiLine:
        repoLines = payload.lines;
        if (repoLines.isNotEmpty) {
          await selectLine(repoLines.first);
        }
        break;
      case ConfigKind.singleRepo:
        if (payload.singleRepo != null) {
          await _applyRepo(payload.singleRepo!);
        }
        break;
      case ConfigKind.livePlaylist:
        final live = LiveSource(
          name: payload.title,
          builtinGroups: payload.liveGroups,
        );
        activeRepo = RepoConfig(
          name: payload.title,
          sites: const [],
          lives: [live],
        );
        activeSite = null;
        categories = [];
        vodItems = [];
        activeLiveSource = live;
        liveGroups = payload.liveGroups;
        notifyListeners();
        break;
    }
  }

  Future<void> selectStoreHouse(StoreHouseEntry house) async {
    activeStoreHouse = house;
    loadingConfig = true;
    errorMessage = null;
    repoLines = [];
    activeLine = null;
    notifyListeners();

    try {
      final payload = await _loadUrlOrAsset(house.sourceUrl, house.sourceName);
      if (payload.kind == ConfigKind.multiLine) {
        repoLines = payload.lines;
        if (repoLines.isNotEmpty) {
          await selectLine(repoLines.first);
        }
      } else if (payload.kind == ConfigKind.singleRepo &&
          payload.singleRepo != null) {
        await _applyRepo(payload.singleRepo!);
      } else if (payload.kind == ConfigKind.livePlaylist) {
        await _applyPayload(payload);
      }
    } catch (e) {
      errorMessage = '切换仓库「${house.sourceName}」失败: $e';
    } finally {
      loadingConfig = false;
      notifyListeners();
    }
  }

  Future<void> selectLine(RepoLineEntry line) async {
    activeLine = line;
    loadingConfig = true;
    errorMessage = null;
    notifyListeners();

    try {
      final payload = await _loadUrlOrAsset(line.url, line.name);
      if (payload.kind == ConfigKind.singleRepo && payload.singleRepo != null) {
        await _applyRepo(payload.singleRepo!);
      } else if (payload.kind == ConfigKind.livePlaylist) {
        await _applyPayload(payload);
      }
    } catch (e) {
      errorMessage = '切换线路「${line.name}」失败: $e';
    } finally {
      loadingConfig = false;
      notifyListeners();
    }
  }

  Future<ParsedConfigPayload> _loadUrlOrAsset(String url, String name) async {
    if (url.startsWith('asset://')) {
      final raw = await rootBundle.loadString(url.replaceFirst('asset://', ''));
      return ConfigParser.parseAnyConfig(raw, sourceUrl: url, fallbackName: name);
    }
    return vodService.loadRemoteConfig(url, fallbackName: name);
  }

  Future<void> _applyRepo(RepoConfig repo) async {
    activeRepo = repo;
    liveGroups = [];
    activeLiveSource = repo.lives.isNotEmpty ? repo.lives.first : null;

    if (activeLiveSource != null) {
      _loadLiveGroupsInBackground(activeLiveSource!);
    }

    final supportedSite = repo.sites.where((s) => s.isNativeSupported).firstOrNull ??
        (repo.sites.isNotEmpty ? repo.sites.first : null);

    if (supportedSite != null) {
      await selectSite(supportedSite);
    } else {
      activeSite = null;
      categories = [];
      vodItems = [];
      notifyListeners();
    }
  }

  Future<void> _loadLiveGroupsInBackground(LiveSource source) async {
    loadingLive = true;
    notifyListeners();
    try {
      liveGroups = await vodService.loadLiveSource(source);
    } catch (_) {
      liveGroups = source.builtinGroups;
    } finally {
      loadingLive = false;
      notifyListeners();
    }
  }

  Future<void> selectLiveSource(LiveSource source) async {
    activeLiveSource = source;
    await _loadLiveGroupsInBackground(source);
  }

  Future<void> selectSite(SiteSource site) async {
    activeSite = site;
    activeCategoryId = 'all';
    loadingVod = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await vodService.fetchHome(site);
      categories = result.categories;
      vodItems = result.items;
      currentPage = result.page;
      pageCount = result.pageCount;
    } catch (e) {
      errorMessage = '读取站点「${site.name}」失败: $e';
      categories = [];
      vodItems = [];
    } finally {
      loadingVod = false;
      notifyListeners();
    }
  }

  Future<void> selectCategory(String categoryId) async {
    final site = activeSite;
    if (site == null) return;
    activeCategoryId = categoryId;
    loadingVod = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await vodService.fetchCategory(
        site,
        categoryId: categoryId == 'all' ? null : categoryId,
        page: 1,
      );
      vodItems = result.items;
      currentPage = result.page;
      pageCount = result.pageCount;
    } catch (e) {
      errorMessage = '加载分类失败: $e';
    } finally {
      loadingVod = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreItems() async {
    final site = activeSite;
    if (site == null || loadingMore || currentPage >= pageCount) return;
    loadingMore = true;
    notifyListeners();

    try {
      final nextPage = currentPage + 1;
      final result = await vodService.fetchCategory(
        site,
        categoryId: activeCategoryId == 'all' ? null : activeCategoryId,
        page: nextPage,
      );
      vodItems = [...vodItems, ...result.items];
      currentPage = result.page;
      pageCount = result.pageCount;
    } catch (_) {
      // Keep existing items on pagination error
    } finally {
      loadingMore = false;
      notifyListeners();
    }
  }

  Future<VodItem> resolveItemDetail(VodItem item) async {
    final site = activeRepo?.sites.where((s) => s.key == item.siteKey).firstOrNull ??
        activeSite;
    if (site == null) return item;
    try {
      return await vodService.fetchDetail(site, item);
    } catch (_) {
      return item;
    }
  }

  /// Adds a new remote URL or pasted inline JSON/M3U profile and immediately activates it.
  Future<void> addAndActivateProfile({
    required String name,
    String url = '',
    String? inlineContent,
  }) async {
    final trimmedName = name.trim().isEmpty ? '自定义仓库' : name.trim();
    final trimmedUrl = url.trim();
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';

    final profile = SavedSourceProfile(
      id: id,
      name: trimmedName,
      url: trimmedUrl,
      inlineContent: inlineContent?.trim().isEmpty == true ? null : inlineContent,
    );

    profiles = [...profiles, profile];
    await storage.saveProfiles(profiles.where((p) => !p.isBuiltin).toList());
    await activateProfile(profile);
  }

  Future<void> deleteProfile(SavedSourceProfile profile) async {
    if (profile.isBuiltin) return;
    profiles = profiles.where((p) => p.id != profile.id).toList();
    await storage.saveProfiles(profiles.where((p) => !p.isBuiltin).toList());
    if (activeProfile?.id == profile.id && profiles.isNotEmpty) {
      await activateProfile(profiles.first);
    } else {
      notifyListeners();
    }
  }

  void toggleSearchSiteExclusion(String siteKey) {
    if (excludedSearchSiteKeys.contains(siteKey)) {
      excludedSearchSiteKeys.remove(siteKey);
    } else {
      excludedSearchSiteKeys.add(siteKey);
    }
    notifyListeners();
  }

  Future<void> search(String keyword) async {
    final q = keyword.trim();
    if (q.isEmpty) return;

    final token = ++_searchToken;
    lastSearchKeyword = q;
    searching = true;
    searchResults = {};
    searchCompletedSites = 0;

    final allSites = activeRepo?.sites ?? [];
    final targetSites = allSites
        .where((s) =>
            s.searchable &&
            s.isNativeSupported &&
            !excludedSearchSiteKeys.contains(s.key))
        .toList();
    searchTotalSites = targetSites.length;

    if (!searchHistory.contains(q)) {
      searchHistory = [q, ...searchHistory].take(20).toList();
      await storage.saveSearchHistory(searchHistory);
    }
    notifyListeners();

    try {
      await vodService.searchAcrossSitesStream(
        targetSites,
        q,
        isCancelled: () => token != _searchToken,
        onSiteCompleted: (site, items, completed, total) {
          if (token != _searchToken) return;
          searchCompletedSites = completed;
          searchTotalSites = total;
          if (items.isNotEmpty) {
            searchResults = {
              ...searchResults,
              site.name: items,
            };
          }
          notifyListeners();
        },
      );
    } finally {
      if (token == _searchToken) {
        searching = false;
        notifyListeners();
      }
    }
  }

  Future<void> clearSearchHistory() async {
    searchHistory = [];
    await storage.saveSearchHistory([]);
    notifyListeners();
  }

  bool isFavorite(VodItem item) {
    return favorites.any((f) => f.id == item.id && f.siteKey == item.siteKey);
  }

  Future<void> toggleFavorite(VodItem item) async {
    if (isFavorite(item)) {
      favorites = favorites
          .where((f) => !(f.id == item.id && f.siteKey == item.siteKey))
          .toList();
    } else {
      favorites = [item, ...favorites];
    }
    await storage.saveFavorites(favorites);
    notifyListeners();
  }

  WatchHistoryEntry? findHistory(VodItem item) {
    return history
        .where((h) => h.vod.id == item.id && h.vod.siteKey == item.siteKey)
        .firstOrNull;
  }

  Future<void> recordProgress({
    required VodItem vod,
    required int routeIndex,
    required int episodeIndex,
    required String episodeTitle,
    required int positionMs,
    required int durationMs,
  }) async {
    final entry = WatchHistoryEntry(
      vod: vod,
      routeIndex: routeIndex,
      episodeIndex: episodeIndex,
      episodeTitle: episodeTitle,
      positionMs: positionMs,
      durationMs: durationMs,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    history = [
      entry,
      ...history.where(
        (h) => !(h.vod.id == vod.id && h.vod.siteKey == vod.siteKey),
      ),
    ].take(100).toList();

    await storage.saveHistory(history);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    history = [];
    await storage.saveHistory([]);
    notifyListeners();
  }

  Future<void> setDefaultSpeed(double speed) async {
    defaultSpeed = speed;
    await storage.savePlaybackSpeed(speed);
    notifyListeners();
  }

  @override
  void dispose() {
    vodService.dispose();
    super.dispose();
  }
}
