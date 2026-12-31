import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import '../models/repo_models.dart';
import 'config_parser.dart';

class VodPageResult {
  final List<VodCategory> categories;
  final List<VodItem> items;
  final int page;
  final int pageCount;

  const VodPageResult({
    this.categories = const [],
    this.items = const [],
    this.page = 1,
    this.pageCount = 1,
  });
}

/// Handles HTTP retrieval and parsing for 影视仓/TVBox configs,
/// MacCMS JSON/XML VOD endpoints, aggregate multi-site search, and live playlists.
class VodService {
  static const Map<String, String> defaultHeaders = {
    'User-Agent': 'okhttp/4.12.0 CineVault/1.0',
    'Accept': '*/*',
  };

  final http.Client _client;
  final Duration timeout;

  VodService({
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
  }) : _client = client ?? http.Client();

  Future<String> fetchText(String url) async {
    final uri = Uri.parse(url);
    final response = await _client.get(uri, headers: defaultHeaders).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('请求失败 (HTTP ${response.statusCode}): $url');
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<ParsedConfigPayload> loadRemoteConfig(
    String url, {
    String? fallbackName,
  }) async {
    final text = await fetchText(url);
    return ConfigParser.parseAnyConfig(
      text,
      sourceUrl: url,
      fallbackName: fallbackName,
    );
  }

  Future<List<LiveGroup>> loadLiveSource(LiveSource source) async {
    if (source.builtinGroups.isNotEmpty) {
      return source.builtinGroups;
    }
    if (source.url.isEmpty) return const [];
    final text = await fetchText(source.url);
    return ConfigParser.parseLiveText(text);
  }

  /// Fetches categories + first page of VOD items for a site.
  Future<VodPageResult> fetchHome(SiteSource site) async {
    if (site.type == -1) {
      return VodPageResult(
        categories: site.builtinCategories,
        items: site.builtinItems,
        page: 1,
        pageCount: 1,
      );
    }

    if (!site.isNativeSupported || site.api.isEmpty) {
      return const VodPageResult();
    }

    if (site.type == 0) {
      return _fetchXmlList(site, categoryId: null, page: 1);
    }

    if (site.type == 4) {
      final text = await fetchText(site.api);
      return _parseAuto(text, site);
    }

    // MacCMS JSON: fetch categories via ac=list and posters via ac=detail
    final listUrl = _appendQuery(site.api, {'ac': 'list'});
    final detailUrl = _appendQuery(site.api, {'ac': 'detail', 'pg': '1'});

    final results = await Future.wait([
      fetchText(listUrl).catchError((_) => ''),
      fetchText(detailUrl).catchError((_) => ''),
    ]);

    VodPageResult listParsed = const VodPageResult();
    if (results[0].isNotEmpty) {
      try {
        listParsed = _parseAuto(results[0], site);
      } catch (_) {}
    }

    if (results[1].isNotEmpty) {
      try {
        final detailParsed = _parseAuto(results[1], site);
        if (detailParsed.items.isNotEmpty) {
          return VodPageResult(
            categories: listParsed.categories.isNotEmpty
                ? listParsed.categories
                : detailParsed.categories,
            items: detailParsed.items,
            page: detailParsed.page,
            pageCount: detailParsed.pageCount,
          );
        }
      } catch (_) {}
    }

    // Fallback to ac=videolist (used by many MacCMS v8/v10 endpoints)
    try {
      final vlText = await fetchText(
        _appendQuery(site.api, {'ac': 'videolist', 'pg': '1'}),
      );
      final vlParsed = _parseAuto(vlText, site);
      if (vlParsed.items.isNotEmpty) {
        return VodPageResult(
          categories: listParsed.categories.isNotEmpty
              ? listParsed.categories
              : vlParsed.categories,
          items: vlParsed.items,
          page: vlParsed.page,
          pageCount: vlParsed.pageCount,
        );
      }
    } catch (_) {}

    return listParsed;
  }

  /// Fetches paginated items for a specific category (or all if categoryId is null/empty).
  Future<VodPageResult> fetchCategory(
    SiteSource site, {
    String? categoryId,
    int page = 1,
  }) async {
    if (site.type == -1) {
      final filtered = (categoryId == null || categoryId.isEmpty || categoryId == 'all')
          ? site.builtinItems
          : site.builtinItems
              .where((i) => i.typeId == categoryId || i.typeName == categoryId)
              .toList();
      return VodPageResult(
        categories: site.builtinCategories,
        items: filtered,
        page: 1,
        pageCount: 1,
      );
    }

    if (!site.isNativeSupported || site.api.isEmpty) {
      return const VodPageResult();
    }

    if (site.type == 0) {
      return _fetchXmlList(site, categoryId: categoryId, page: page);
    }

    if (site.type == 4) {
      final params = <String, String>{
        'pg': '$page',
        if (categoryId != null && categoryId.isNotEmpty && categoryId != 'all')
          't': categoryId,
      };
      final text = await fetchText(_appendQuery(site.api, params));
      return _parseAuto(text, site);
    }

    final params = <String, String>{
      'ac': 'detail',
      'pg': '$page',
      if (categoryId != null && categoryId.isNotEmpty && categoryId != 'all')
        't': categoryId,
    };
    final text = await fetchText(_appendQuery(site.api, params));
    final parsed = _parseAuto(text, site);
    if (parsed.items.isNotEmpty) return parsed;

    // Fallback to ac=videolist
    try {
      final vlText = await fetchText(
        _appendQuery(site.api, {...params, 'ac': 'videolist'}),
      );
      return _parseAuto(vlText, site);
    } catch (_) {
      return parsed;
    }
  }

  /// Fetches full video metadata & play routes if the summary item didn't include routes.
  Future<VodItem> fetchDetail(SiteSource site, VodItem item) async {
    if (site.type == -1 || item.hasDirectRoutes || site.api.isEmpty) {
      return item;
    }

    if (site.type == 0) {
      final text = await fetchText(
        _appendQuery(site.api, {'ac': 'videolist', 'ids': item.id}),
      );
      final parsed = _parseAuto(text, site);
      return parsed.items.isNotEmpty ? parsed.items.first : item;
    }

    if (site.type == 4) {
      final text = await fetchText(_appendQuery(site.api, {'ids': item.id}));
      final parsed = _parseAuto(text, site);
      return parsed.items.isNotEmpty ? parsed.items.first : item;
    }

    final text = await fetchText(
      _appendQuery(site.api, {'ac': 'detail', 'ids': item.id}),
    );
    final parsed = _parseAuto(text, site);
    if (parsed.items.isNotEmpty) return parsed.items.first;

    try {
      final vlText = await fetchText(
        _appendQuery(site.api, {'ac': 'videolist', 'ids': item.id}),
      );
      final vlParsed = _parseAuto(vlText, site);
      return vlParsed.items.isNotEmpty ? vlParsed.items.first : item;
    } catch (_) {
      return item;
    }
  }

  /// Searches a single site.
  Future<List<VodItem>> searchSite(SiteSource site, String keyword) async {
    final q = keyword.trim();
    if (q.isEmpty || !site.searchable) return const [];

    if (site.type == -1) {
      final lower = q.toLowerCase();
      return site.builtinItems.where((item) {
        return item.title.toLowerCase().contains(lower) ||
            item.description.toLowerCase().contains(lower) ||
            item.typeName.toLowerCase().contains(lower) ||
            item.actor.toLowerCase().contains(lower);
      }).toList();
    }

    if (!site.isNativeSupported || site.api.isEmpty) return const [];

    if (site.type == 0) {
      final text = await fetchText(_appendQuery(site.api, {'ac': 'videolist', 'wd': q}));
      return _parseAuto(text, site).items;
    }

    if (site.type == 4) {
      final text = await fetchText(_appendQuery(site.api, {'wd': q}));
      return _parseAuto(text, site).items;
    }

    final text = await fetchText(_appendQuery(site.api, {'ac': 'detail', 'wd': q}));
    final detailItems = _parseAuto(text, site).items;
    if (detailItems.isNotEmpty) return detailItems;

    // Fallback: some MacCMS endpoints only return search results on ac=list
    try {
      final listText = await fetchText(_appendQuery(site.api, {'ac': 'list', 'wd': q}));
      return _parseAuto(listText, site).items;
    } catch (_) {
      return detailItems;
    }
  }

  VodPageResult _parseAuto(String raw, SiteSource site) {
    final trimmed = raw.replaceFirst('\uFEFF', '').trim();
    if (trimmed.startsWith('<')) {
      return _parseCmsXml(trimmed, site);
    }
    return _parseCmsJson(trimmed, site);
  }

  /// Concurrent aggregate search across all searchable native sites in the current repo.
  Future<Map<String, List<VodItem>>> searchAcrossSites(
    List<SiteSource> sites,
    String keyword,
  ) async {
    final results = <String, List<VodItem>>{};
    await searchAcrossSitesStream(
      sites,
      keyword,
      onSiteCompleted: (site, items, completed, total) {
        if (items.isNotEmpty) {
          results[site.name] = items;
        }
      },
    );
    return results;
  }

  /// Streams results incrementally as each site responds (with bounded concurrency)
  /// so the UI can show `搜索(done/total)` and populate results immediately.
  Future<void> searchAcrossSitesStream(
    List<SiteSource> sites,
    String keyword, {
    required void Function(
      SiteSource site,
      List<VodItem> items,
      int completed,
      int total,
    ) onSiteCompleted,
    bool Function()? isCancelled,
    int maxConcurrency = 6,
  }) async {
    final searchable = sites.where((s) => s.searchable && s.isNativeSupported).toList();
    final total = searchable.length;
    if (total == 0) return;

    int nextIndex = 0;
    int completed = 0;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() == true) return;
        if (nextIndex >= total) return;
        final site = searchable[nextIndex++];
        List<VodItem> items = const [];
        try {
          items = await searchSite(site, keyword);
        } catch (_) {
          items = const [];
        }
        if (isCancelled?.call() == true) return;
        completed++;
        onSiteCompleted(site, items, completed, total);
      }
    }

    final workerCount = total < maxConcurrency ? total : maxConcurrency;
    await Future.wait(List.generate(workerCount, (_) => worker()));
  }

  VodPageResult _parseCmsJson(String raw, SiteSource site) {
    final decoded = jsonDecode(ConfigParser.stripJsonComments(raw));
    if (decoded is! Map<String, dynamic>) return const VodPageResult();

    final rawCats = decoded['class'] as List<dynamic>? ?? const [];
    final categories = rawCats
        .whereType<Map<String, dynamic>>()
        .map(VodCategory.fromJson)
        .where((c) => c.typeId.isNotEmpty)
        .toList();

    final rawList = decoded['list'] as List<dynamic>? ?? const [];
    final items = rawList.whereType<Map<String, dynamic>>().map((m) {
      final playFrom = (m['vod_play_from'] ?? '').toString();
      final playUrl = (m['vod_play_url'] ?? '').toString();
      final routes = ConfigParser.parsePlaySources(playFrom, playUrl);

      return VodItem(
        id: (m['vod_id'] ?? m['id'] ?? '').toString(),
        siteKey: site.key,
        siteName: site.name,
        title: (m['vod_name'] ?? m['name'] ?? '未命名').toString().trim(),
        poster: (m['vod_pic'] ?? m['pic'] ?? '').toString().trim(),
        remarks: (m['vod_remarks'] ?? m['note'] ?? '').toString().trim(),
        year: (m['vod_year'] ?? m['year'] ?? '').toString().trim(),
        area: (m['vod_area'] ?? m['area'] ?? '').toString().trim(),
        typeName: (m['type_name'] ?? '').toString().trim(),
        typeId: (m['type_id'] ?? '').toString().trim(),
        actor: (m['vod_actor'] ?? '').toString().trim(),
        director: (m['vod_director'] ?? '').toString().trim(),
        description: _stripHtml((m['vod_content'] ?? m['vod_blurb'] ?? '').toString()),
        routes: routes,
      );
    }).toList();

    final page = int.tryParse('${decoded['page'] ?? 1}') ?? 1;
    final pageCount = int.tryParse('${decoded['pagecount'] ?? 1}') ?? 1;

    return VodPageResult(
      categories: categories,
      items: items,
      page: page,
      pageCount: pageCount,
    );
  }

  Future<VodPageResult> _fetchXmlList(
    SiteSource site, {
    String? categoryId,
    int page = 1,
  }) async {
    final params = <String, String>{
      'ac': 'videolist',
      'pg': '$page',
      if (categoryId != null && categoryId.isNotEmpty && categoryId != 'all')
        't': categoryId,
    };
    final text = await fetchText(_appendQuery(site.api, params));
    return _parseCmsXml(text, site);
  }

  VodPageResult _parseCmsXml(String raw, SiteSource site) {
    final doc = XmlDocument.parse(raw);
    final categories = doc.findAllElements('ty').map((el) {
      return VodCategory(
        typeId: el.getAttribute('id') ?? '',
        typeName: el.innerText.trim(),
      );
    }).where((c) => c.typeId.isNotEmpty).toList();

    final listEl = doc.findAllElements('list').firstOrNull;
    final page = int.tryParse(listEl?.getAttribute('page') ?? '1') ?? 1;
    final pageCount = int.tryParse(listEl?.getAttribute('pagecount') ?? '1') ?? 1;

    final items = doc.findAllElements('video').map((v) {
      String field(String tag) => v.findElements(tag).firstOrNull?.innerText.trim() ?? '';
      final ddElements = v.findAllElements('dd');
      final fromList = <String>[];
      final urlList = <String>[];
      for (final dd in ddElements) {
        fromList.add(dd.getAttribute('flag') ?? '默认线路');
        urlList.add(dd.innerText.trim());
      }
      final routes = ConfigParser.parsePlaySources(
        fromList.join(r'$$$'),
        urlList.join(r'$$$'),
      );

      return VodItem(
        id: field('id'),
        siteKey: site.key,
        siteName: site.name,
        title: field('name'),
        poster: field('pic'),
        remarks: field('note'),
        year: field('year'),
        area: field('area'),
        typeName: field('type'),
        typeId: field('tid'),
        actor: field('actor'),
        director: field('director'),
        description: _stripHtml(field('des')),
        routes: routes,
      );
    }).toList();

    return VodPageResult(
      categories: categories,
      items: items,
      page: page,
      pageCount: pageCount,
    );
  }

  String _appendQuery(String baseUrl, Map<String, String> params) {
    final uri = Uri.parse(baseUrl);
    final merged = Map<String, String>.from(uri.queryParameters)..addAll(params);
    return uri.replace(queryParameters: merged).toString();
  }

  String _stripHtml(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .trim();
  }

  void dispose() {
    _client.close();
  }
}
