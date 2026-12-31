import 'dart:convert';
import '../models/repo_models.dart';

/// Universal parser supporting 影视仓 (storeHouse / urls), TVBox (sites / lives),
/// MacCMS VOD JSON, M3U/M3U8 playlists, and TVBox TXT `#genre#` live lists.
class ConfigParser {
  /// Strips `//` and `/* ... */` comments as well as trailing commas outside
  /// JSON string literals — very common in real-world TVBox / 影视仓 configs.
  static String stripJsonComments(String raw) {
    final clean = raw.replaceFirst('\uFEFF', '');
    final out = StringBuffer();
    bool inString = false;
    bool escaped = false;
    bool inLineComment = false;
    bool inBlockComment = false;

    for (int i = 0; i < clean.length; i++) {
      final ch = clean[i];
      final next = i + 1 < clean.length ? clean[i + 1] : '';

      if (inLineComment) {
        if (ch == '\n') {
          inLineComment = false;
          out.write(ch);
        }
        continue;
      }

      if (inBlockComment) {
        if (ch == '*' && next == '/') {
          inBlockComment = false;
          i++;
        }
        continue;
      }

      if (inString) {
        final code = ch.codeUnitAt(0);
        if (code < 0x20) {
          if (ch == '\t') {
            out.write(r'\t');
          } else if (ch == '\n') {
            out.write(r'\n');
          } else if (ch == '\r') {
            out.write(r'\r');
          } else {
            out.write(' ');
          }
          escaped = false;
          continue;
        }
        out.write(ch);
        if (escaped) {
          escaped = false;
        } else if (ch == '\\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        continue;
      }

      if (ch == '"') {
        inString = true;
        out.write(ch);
      } else if (ch == '/' && next == '/') {
        inLineComment = true;
        i++;
      } else if (ch == '/' && next == '*') {
        inBlockComment = true;
        i++;
      } else {
        out.write(ch);
      }
    }

    // Remove trailing commas before closing `}` or `]`
    return out.toString().replaceAllMapped(
          RegExp(r',(\s*[}\]])'),
          (m) => m.group(1)!,
        );
  }

  /// Resolves relative URLs (e.g. `./live.txt` or `sub/api.json`) against a base config URL.
  static String resolveUrl(String target, String? baseUrl) {
    final trimmed = target.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('rtmp://') ||
        trimmed.startsWith('rtsp://') ||
        trimmed.startsWith('asset://')) {
      return trimmed;
    }
    if (baseUrl == null || baseUrl.isEmpty || !baseUrl.startsWith('http')) {
      return trimmed;
    }
    try {
      return Uri.parse(baseUrl).resolve(trimmed).toString();
    } catch (_) {
      return trimmed;
    }
  }

  /// Parses MacCMS / TVBox `vod_play_from` + `vod_play_url` strings into structured routes.
  static List<PlayRoute> parsePlaySources(String playFrom, String playUrl) {
    final trimmedUrl = playUrl.trim();
    if (trimmedUrl.isEmpty) return const [];

    final routeNames = playFrom
        .split(r'$$$')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final routeBlocks = trimmedUrl.split(r'$$$');

    final routes = <PlayRoute>[];
    for (int i = 0; i < routeBlocks.length; i++) {
      final block = routeBlocks[i].trim();
      if (block.isEmpty) continue;
      final routeName = i < routeNames.length ? routeNames[i] : '线路 ${i + 1}';

      final episodes = <PlayEpisode>[];
      final rawItems = block.split('#');
      for (int j = 0; j < rawItems.length; j++) {
        final item = rawItems[j].trim();
        if (item.isEmpty) continue;
        final dollarIdx = item.indexOf(r'$');
        if (dollarIdx > 0 && dollarIdx < item.length - 1) {
          final epTitle = item.substring(0, dollarIdx).trim();
          final epUrl = item.substring(dollarIdx + 1).trim();
          if (epUrl.isNotEmpty) {
            episodes.add(PlayEpisode(
              title: epTitle.isEmpty ? '第${j + 1}集' : epTitle,
              url: epUrl,
            ));
          }
        } else if (item.startsWith('http://') || item.startsWith('https://')) {
          episodes.add(PlayEpisode(title: '第${j + 1}集', url: item));
        }
      }

      if (episodes.isNotEmpty) {
        routes.add(PlayRoute(name: routeName, episodes: episodes));
      }
    }
    return routes;
  }

  /// Parses M3U/M3U8 or TVBox `#genre#` TXT live playlists into grouped channels.
  static List<LiveGroup> parseLiveText(String rawText) {
    final text = rawText.replaceFirst('\uFEFF', '').trim();
    if (text.isEmpty) return const [];

    if (text.contains('#EXTINF') || text.startsWith('#EXTM3U')) {
      return _parseM3u(text);
    }
    return _parseTvboxTxt(text);
  }

  static List<LiveGroup> _parseM3u(String text) {
    final lines = const LineSplitter().convert(text);
    final groupMap = <String, Map<String, _ChannelAcc>>{};

    String currentGroup = '默认频道';
    String currentName = '';
    String currentLogo = '';

    final groupReg = RegExp(r'group-title="([^"]*)"', caseSensitive: false);
    final logoReg = RegExp(r'tvg-logo="([^"]*)"', caseSensitive: false);

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF')) {
        final gMatch = groupReg.firstMatch(line);
        currentGroup = (gMatch?.group(1)?.trim().isNotEmpty ?? false)
            ? gMatch!.group(1)!.trim()
            : '默认频道';
        final lMatch = logoReg.firstMatch(line);
        currentLogo = lMatch?.group(1)?.trim() ?? '';

        final commaIdx = line.lastIndexOf(',');
        currentName = commaIdx >= 0 && commaIdx + 1 < line.length
            ? line.substring(commaIdx + 1).trim()
            : '未命名频道';
      } else if (!line.startsWith('#') &&
          (line.startsWith('http://') ||
              line.startsWith('https://') ||
              line.startsWith('rtmp://') ||
              line.startsWith('rtsp://'))) {
        final name = currentName.isEmpty ? '频道' : currentName;
        final channels = groupMap.putIfAbsent(currentGroup, () => {});
        final acc = channels.putIfAbsent(
          name,
          () => _ChannelAcc(name: name, group: currentGroup, logo: currentLogo),
        );
        if (!acc.urls.contains(line)) {
          acc.urls.add(line);
        }
        currentName = '';
        currentLogo = '';
      }
    }

    return groupMap.entries
        .map((e) => LiveGroup(
              name: e.key,
              channels: e.value.values.map((acc) => acc.toChannel()).toList(),
            ))
        .where((g) => g.channels.isNotEmpty)
        .toList();
  }

  static List<LiveGroup> _parseTvboxTxt(String text) {
    final lines = const LineSplitter().convert(text);
    final groupMap = <String, Map<String, _ChannelAcc>>{};
    String currentGroup = '默认频道';

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('//')) {
        continue;
      }

      if (line.contains(',#genre#')) {
        final g = line.split(',#genre#').first.trim();
        if (g.isNotEmpty) currentGroup = g;
        continue;
      }

      final commaIdx = line.indexOf(',');
      if (commaIdx <= 0 || commaIdx >= line.length - 1) continue;

      final name = line.substring(0, commaIdx).trim();
      final urlPart = line.substring(commaIdx + 1).trim();
      // Support TVBox `#` separated backup streams on a single line
      final urls = urlPart
          .split('#')
          .map((u) => u.trim())
          .where((u) =>
              u.startsWith('http://') ||
              u.startsWith('https://') ||
              u.startsWith('rtmp://') ||
              u.startsWith('rtsp://'))
          .toList();

      if (name.isEmpty || urls.isEmpty) continue;
      final channels = groupMap.putIfAbsent(currentGroup, () => {});
      final acc = channels.putIfAbsent(
        name,
        () => _ChannelAcc(name: name, group: currentGroup),
      );
      for (final u in urls) {
        if (!acc.urls.contains(u)) acc.urls.add(u);
      }
    }

    return groupMap.entries
        .map((e) => LiveGroup(
              name: e.key,
              channels: e.value.values.map((acc) => acc.toChannel()).toList(),
            ))
        .where((g) => g.channels.isNotEmpty)
        .toList();
  }

  /// Auto-detects and parses any 影视仓 / TVBox / MacCMS / M3U / TXT configuration text.
  static ParsedConfigPayload parseAnyConfig(
    String rawText, {
    String? sourceUrl,
    String? fallbackName,
  }) {
    final trimmed = rawText.replaceFirst('\uFEFF', '').trim();
    if (trimmed.isEmpty) {
      throw const FormatException('配置内容为空');
    }

    // 1. Check if it is a direct live playlist (M3U or TVBox TXT)
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      if (trimmed.contains('#EXTINF') ||
          trimmed.startsWith('#EXTM3U') ||
          trimmed.contains(',#genre#') ||
          trimmed.contains(',http')) {
        final groups = parseLiveText(trimmed);
        if (groups.isNotEmpty) {
          return ParsedConfigPayload(
            kind: ConfigKind.livePlaylist,
            title: fallbackName ?? '自定义直播源',
            liveGroups: groups,
          );
        }
      }
    }

    // 2. Parse as JSON (with comment & trailing-comma tolerance)
    final cleaned = stripJsonComments(trimmed);
    final decoded = jsonDecode(cleaned);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('不支持的 JSON 结构，根节点必须是对象');
    }

    // 2a. 影视仓 Multi-Warehouse (`storeHouse`)
    if (decoded['storeHouse'] is List) {
      final houses = (decoded['storeHouse'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final entry = StoreHouseEntry.fromJson(e);
            return StoreHouseEntry(
              sourceName: entry.sourceName,
              sourceUrl: resolveUrl(entry.sourceUrl, sourceUrl),
            );
          })
          .where((e) => e.sourceUrl.isNotEmpty)
          .toList();
      if (houses.isNotEmpty) {
        return ParsedConfigPayload(
          kind: ConfigKind.storeHouse,
          title: (decoded['name'] ?? fallbackName ?? '多仓配置').toString(),
          storeHouses: houses,
        );
      }
    }

    // 2b. 影视仓 Multi-Line (`urls`)
    if (decoded['urls'] is List) {
      final lines = (decoded['urls'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final entry = RepoLineEntry.fromJson(e);
            return RepoLineEntry(
              name: entry.name,
              url: resolveUrl(entry.url, sourceUrl),
            );
          })
          .where((e) => e.url.isNotEmpty)
          .toList();
      if (lines.isNotEmpty) {
        return ParsedConfigPayload(
          kind: ConfigKind.multiLine,
          title: (decoded['name'] ?? fallbackName ?? '多线路仓库').toString(),
          lines: lines,
        );
      }
    }

    // 2c. TVBox Single Repo (`sites` and/or `lives`)
    if (decoded['sites'] is List || decoded['lives'] is List) {
      final rawSites = decoded['sites'] as List<dynamic>? ?? const [];
      final sites = rawSites
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final s = SiteSource.fromJson(e);
            return SiteSource(
              key: s.key,
              name: s.name,
              type: s.type,
              api: resolveUrl(s.api, sourceUrl),
              searchable: s.searchable,
              quickSearch: s.quickSearch,
              ext: s.ext,
              builtinCategories: s.builtinCategories,
              builtinItems: s.builtinItems,
            );
          })
          .toList();

      final rawLives = decoded['lives'] as List<dynamic>? ?? const [];
      final lives = rawLives.whereType<Map<String, dynamic>>().map((e) {
        final l = LiveSource.fromJson(e);
        return LiveSource(
          name: l.name,
          url: resolveUrl(l.url, sourceUrl),
          builtinGroups: l.builtinGroups,
        );
      }).toList();

      return ParsedConfigPayload(
        kind: ConfigKind.singleRepo,
        title: (decoded['name'] ?? fallbackName ?? '单仓接口').toString(),
        singleRepo: RepoConfig(
          name: (decoded['name'] ?? fallbackName ?? '单仓接口').toString(),
          url: sourceUrl ?? '',
          sites: sites,
          lives: lives,
        ),
      );
    }

    // 2d. Direct MacCMS JSON API response (`class` / `list`)
    if ((decoded['list'] is List || decoded['class'] is List) &&
        sourceUrl != null &&
        sourceUrl.isNotEmpty) {
      final site = SiteSource(
        key: 'direct_cms',
        name: fallbackName ?? '直连采集站',
        type: 1,
        api: sourceUrl,
      );
      return ParsedConfigPayload(
        kind: ConfigKind.singleRepo,
        title: site.name,
        singleRepo: RepoConfig(
          name: site.name,
          url: sourceUrl,
          sites: [site],
        ),
      );
    }

    throw const FormatException(
      '未能识别该配置格式。支持影视仓多仓(storeHouse)、多线路(urls)、TVBox单仓(sites/lives)或 M3U/TXT 直播源。',
    );
  }
}

class _ChannelAcc {
  final String name;
  final String group;
  final String logo;
  final List<String> urls = [];

  _ChannelAcc({required this.name, required this.group, this.logo = ''});

  LiveChannel toChannel() => LiveChannel(
        name: name,
        group: group,
        urls: List.unmodifiable(urls),
        logo: logo,
      );
}
