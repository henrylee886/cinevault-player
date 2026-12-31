/// Core data models compatible with 影视仓 (multi-warehouse) and TVBox formats.
library;

class StoreHouseEntry {
  final String sourceName;
  final String sourceUrl;

  const StoreHouseEntry({
    required this.sourceName,
    required this.sourceUrl,
  });

  factory StoreHouseEntry.fromJson(Map<String, dynamic> json) {
    return StoreHouseEntry(
      sourceName: (json['sourceName'] ?? json['name'] ?? '未命名仓库').toString().trim(),
      sourceUrl: (json['sourceUrl'] ?? json['url'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'sourceName': sourceName,
        'sourceUrl': sourceUrl,
      };
}

class RepoLineEntry {
  final String name;
  final String url;

  const RepoLineEntry({
    required this.name,
    required this.url,
  });

  factory RepoLineEntry.fromJson(Map<String, dynamic> json) {
    return RepoLineEntry(
      name: (json['name'] ?? json['sourceName'] ?? '未命名线路').toString().trim(),
      url: (json['url'] ?? json['sourceUrl'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
      };
}

class VodCategory {
  final String typeId;
  final String typeName;

  const VodCategory({
    required this.typeId,
    required this.typeName,
  });

  factory VodCategory.fromJson(Map<String, dynamic> json) {
    return VodCategory(
      typeId: (json['type_id'] ?? json['id'] ?? '').toString(),
      typeName: (json['type_name'] ?? json['name'] ?? '分类').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'type_id': typeId,
        'type_name': typeName,
      };
}

class PlayEpisode {
  final String title;
  final String url;

  const PlayEpisode({
    required this.title,
    required this.url,
  });

  factory PlayEpisode.fromJson(Map<String, dynamic> json) {
    return PlayEpisode(
      title: (json['title'] ?? json['name'] ?? '正片').toString().trim(),
      url: (json['url'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'url': url,
      };
}

class PlayRoute {
  final String name;
  final List<PlayEpisode> episodes;

  const PlayRoute({
    required this.name,
    required this.episodes,
  });

  factory PlayRoute.fromJson(Map<String, dynamic> json) {
    final rawEpisodes = json['episodes'] as List<dynamic>? ?? const [];
    return PlayRoute(
      name: (json['name'] ?? '默认线路').toString().trim(),
      episodes: rawEpisodes
          .whereType<Map<String, dynamic>>()
          .map(PlayEpisode.fromJson)
          .where((e) => e.url.isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'episodes': episodes.map((e) => e.toJson()).toList(),
      };
}

class VodItem {
  final String id;
  final String siteKey;
  final String siteName;
  final String title;
  final String poster;
  final String remarks;
  final String year;
  final String area;
  final String typeName;
  final String typeId;
  final String actor;
  final String director;
  final String description;
  final List<PlayRoute> routes;

  const VodItem({
    required this.id,
    required this.siteKey,
    required this.siteName,
    required this.title,
    this.poster = '',
    this.remarks = '',
    this.year = '',
    this.area = '',
    this.typeName = '',
    this.typeId = '',
    this.actor = '',
    this.director = '',
    this.description = '',
    this.routes = const [],
  });

  bool get hasDirectRoutes => routes.isNotEmpty && routes.any((r) => r.episodes.isNotEmpty);

  VodItem copyWith({
    String? id,
    String? siteKey,
    String? siteName,
    String? title,
    String? poster,
    String? remarks,
    String? year,
    String? area,
    String? typeName,
    String? typeId,
    String? actor,
    String? director,
    String? description,
    List<PlayRoute>? routes,
  }) {
    return VodItem(
      id: id ?? this.id,
      siteKey: siteKey ?? this.siteKey,
      siteName: siteName ?? this.siteName,
      title: title ?? this.title,
      poster: poster ?? this.poster,
      remarks: remarks ?? this.remarks,
      year: year ?? this.year,
      area: area ?? this.area,
      typeName: typeName ?? this.typeName,
      typeId: typeId ?? this.typeId,
      actor: actor ?? this.actor,
      director: director ?? this.director,
      description: description ?? this.description,
      routes: routes ?? this.routes,
    );
  }

  factory VodItem.fromJson(Map<String, dynamic> json) {
    final rawRoutes = json['routes'] as List<dynamic>? ?? const [];
    return VodItem(
      id: (json['id'] ?? json['vod_id'] ?? '').toString(),
      siteKey: (json['siteKey'] ?? '').toString(),
      siteName: (json['siteName'] ?? '').toString(),
      title: (json['title'] ?? json['vod_name'] ?? '未命名视频').toString().trim(),
      poster: (json['poster'] ?? json['vod_pic'] ?? '').toString().trim(),
      remarks: (json['remarks'] ?? json['vod_remarks'] ?? '').toString().trim(),
      year: (json['year'] ?? json['vod_year'] ?? '').toString().trim(),
      area: (json['area'] ?? json['vod_area'] ?? '').toString().trim(),
      typeName: (json['typeName'] ?? json['type_name'] ?? '').toString().trim(),
      typeId: (json['typeId'] ?? json['type_id'] ?? '').toString().trim(),
      actor: (json['actor'] ?? json['vod_actor'] ?? '').toString().trim(),
      director: (json['director'] ?? json['vod_director'] ?? '').toString().trim(),
      description: (json['description'] ?? json['vod_content'] ?? json['vod_blurb'] ?? '')
          .toString()
          .trim(),
      routes: rawRoutes
          .whereType<Map<String, dynamic>>()
          .map(PlayRoute.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'siteKey': siteKey,
        'siteName': siteName,
        'title': title,
        'poster': poster,
        'remarks': remarks,
        'year': year,
        'area': area,
        'typeName': typeName,
        'typeId': typeId,
        'actor': actor,
        'director': director,
        'description': description,
        'routes': routes.map((r) => r.toJson()).toList(),
      };
}

class SiteSource {
  final String key;
  final String name;

  /// -1: built-in embedded catalog
  ///  0: MacCMS XML VOD API
  ///  1: MacCMS JSON VOD API
  ///  3: External spider/jar (unsupported natively; displayed with status)
  final int type;
  final String api;
  final bool searchable;
  final bool quickSearch;
  final dynamic ext;
  final List<VodCategory> builtinCategories;
  final List<VodItem> builtinItems;

  const SiteSource({
    required this.key,
    required this.name,
    required this.type,
    required this.api,
    this.searchable = true,
    this.quickSearch = true,
    this.ext,
    this.builtinCategories = const [],
    this.builtinItems = const [],
  });

  bool get isNativeSupported => type == -1 || type == 0 || type == 1 || type == 4;

  String get typeLabel {
    switch (type) {
      case -1:
        return '内置片库';
      case 0:
        return 'XML 采集源';
      case 1:
        return 'JSON 采集源';
      case 3:
        return 'Spider 扩展源';
      case 4:
        return 'T4 远程接口';
      default:
        return '类型 $type';
    }
  }

  factory SiteSource.fromJson(Map<String, dynamic> json) {
    final key = (json['key'] ?? json['name'] ?? 'site').toString().trim();
    final name = (json['name'] ?? key).toString().trim();
    final rawType = json['type'];
    final type = rawType is int ? rawType : int.tryParse('$rawType') ?? 1;

    final rawCategories = json['categories'] as List<dynamic>? ?? const [];
    final categories = rawCategories
        .whereType<Map<String, dynamic>>()
        .map(VodCategory.fromJson)
        .toList();

    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final items = rawItems.whereType<Map<String, dynamic>>().map((e) {
      final item = VodItem.fromJson(e);
      return item.copyWith(
        siteKey: item.siteKey.isEmpty ? key : item.siteKey,
        siteName: item.siteName.isEmpty ? name : item.siteName,
      );
    }).toList();

    return SiteSource(
      key: key,
      name: name,
      type: type,
      api: (json['api'] ?? '').toString().trim(),
      searchable: (json['searchable'] ?? 1) != 0,
      quickSearch: (json['quickSearch'] ?? 1) != 0,
      ext: json['ext'],
      builtinCategories: categories,
      builtinItems: items,
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'name': name,
        'type': type,
        'api': api,
        'searchable': searchable ? 1 : 0,
        'quickSearch': quickSearch ? 1 : 0,
        if (ext != null) 'ext': ext,
        if (builtinCategories.isNotEmpty)
          'categories': builtinCategories.map((c) => c.toJson()).toList(),
        if (builtinItems.isNotEmpty)
          'items': builtinItems.map((i) => i.toJson()).toList(),
      };
}

class LiveChannel {
  final String name;
  final String group;
  final List<String> urls;
  final String logo;

  const LiveChannel({
    required this.name,
    required this.group,
    required this.urls,
    this.logo = '',
  });

  factory LiveChannel.fromJson(Map<String, dynamic> json) {
    final rawUrls = json['urls'] as List<dynamic>? ?? const [];
    final singleUrl = (json['url'] ?? '').toString().trim();
    final urls = [
      ...rawUrls.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
      if (singleUrl.isNotEmpty) singleUrl,
    ];
    return LiveChannel(
      name: (json['name'] ?? '未命名频道').toString().trim(),
      group: (json['group'] ?? '默认分组').toString().trim(),
      urls: urls.toSet().toList(),
      logo: (json['logo'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'group': group,
        'urls': urls,
        if (logo.isNotEmpty) 'logo': logo,
      };
}

class LiveGroup {
  final String name;
  final List<LiveChannel> channels;

  const LiveGroup({
    required this.name,
    required this.channels,
  });
}

class LiveSource {
  final String name;
  final String url;
  final List<LiveGroup> builtinGroups;

  const LiveSource({
    required this.name,
    this.url = '',
    this.builtinGroups = const [],
  });

  factory LiveSource.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? json['group'] ?? '默认直播源').toString().trim();
    final url = (json['url'] ?? '').toString().trim();
    final rawChannels = json['channels'] as List<dynamic>? ?? const [];
    final groups = <LiveGroup>[];

    if (rawChannels.isNotEmpty) {
      final first = rawChannels.first;
      if (first is Map<String, dynamic> && first.containsKey('urls')) {
        // TVBox legacy inline channels format
        final channels = rawChannels
            .whereType<Map<String, dynamic>>()
            .map((e) => LiveChannel.fromJson({...e, 'group': name}))
            .where((c) => c.urls.isNotEmpty)
            .toList();
        if (channels.isNotEmpty) {
          groups.add(LiveGroup(name: name, channels: channels));
        }
      }
    }

    final rawGroups = json['groups'] as List<dynamic>? ?? const [];
    for (final g in rawGroups.whereType<Map<String, dynamic>>()) {
      final gName = (g['name'] ?? '频道').toString().trim();
      final chList = (g['channels'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((c) => LiveChannel.fromJson({...c, 'group': gName}))
          .where((c) => c.urls.isNotEmpty)
          .toList();
      if (chList.isNotEmpty) {
        groups.add(LiveGroup(name: gName, channels: chList));
      }
    }

    return LiveSource(name: name, url: url, builtinGroups: groups);
  }
}

class RepoConfig {
  final String name;
  final String url;
  final List<SiteSource> sites;
  final List<LiveSource> lives;

  const RepoConfig({
    required this.name,
    this.url = '',
    this.sites = const [],
    this.lives = const [],
  });
}

enum ConfigKind {
  storeHouse,
  multiLine,
  singleRepo,
  livePlaylist,
}

class ParsedConfigPayload {
  final ConfigKind kind;
  final String title;
  final List<StoreHouseEntry> storeHouses;
  final List<RepoLineEntry> lines;
  final RepoConfig? singleRepo;
  final List<LiveGroup> liveGroups;

  const ParsedConfigPayload({
    required this.kind,
    required this.title,
    this.storeHouses = const [],
    this.lines = const [],
    this.singleRepo,
    this.liveGroups = const [],
  });
}

class SavedSourceProfile {
  final String id;
  final String name;
  final String url;
  final String? inlineContent;
  final bool isBuiltin;

  const SavedSourceProfile({
    required this.id,
    required this.name,
    required this.url,
    this.inlineContent,
    this.isBuiltin = false,
  });

  factory SavedSourceProfile.fromJson(Map<String, dynamic> json) {
    return SavedSourceProfile(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '自定义源').toString(),
      url: (json['url'] ?? '').toString(),
      inlineContent: json['inlineContent'] as String?,
      isBuiltin: json['isBuiltin'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        if (inlineContent != null) 'inlineContent': inlineContent,
        'isBuiltin': isBuiltin,
      };
}

class WatchHistoryEntry {
  final VodItem vod;
  final int routeIndex;
  final int episodeIndex;
  final String episodeTitle;
  final int positionMs;
  final int durationMs;
  final int updatedAtMs;

  const WatchHistoryEntry({
    required this.vod,
    required this.routeIndex,
    required this.episodeIndex,
    required this.episodeTitle,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAtMs,
  });

  double get progress {
    if (durationMs <= 0) return 0;
    return (positionMs / durationMs).clamp(0.0, 1.0);
  }

  factory WatchHistoryEntry.fromJson(Map<String, dynamic> json) {
    return WatchHistoryEntry(
      vod: VodItem.fromJson(
        Map<String, dynamic>.from(json['vod'] as Map? ?? const {}),
      ),
      routeIndex: (json['routeIndex'] as num?)?.toInt() ?? 0,
      episodeIndex: (json['episodeIndex'] as num?)?.toInt() ?? 0,
      episodeTitle: (json['episodeTitle'] ?? '').toString(),
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'vod': vod.toJson(),
        'routeIndex': routeIndex,
        'episodeIndex': episodeIndex,
        'episodeTitle': episodeTitle,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'updatedAtMs': updatedAtMs,
      };
}
