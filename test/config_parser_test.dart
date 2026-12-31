import 'package:cinevault_player/models/repo_models.dart';
import 'package:cinevault_player/services/config_parser.dart';
import 'package:cinevault_player/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ConfigParser', () {
    test('strips // and /* */ comments without corrupting URLs inside strings', () {
      const raw = '''
      // 影视仓多仓示例
      {
        /* 块注释 */
        "storeHouse": [
          {
            "sourceName": "主仓库",
            "sourceUrl": "https://example.com/repo.json", // 行尾注释
          },
        ],
      }
      ''';

      final payload = ConfigParser.parseAnyConfig(raw, sourceUrl: 'https://root.test/multi.json');
      expect(payload.kind, ConfigKind.storeHouse);
      expect(payload.storeHouses, hasLength(1));
      expect(payload.storeHouses.first.sourceName, '主仓库');
      expect(payload.storeHouses.first.sourceUrl, 'https://example.com/repo.json');
    });

    test('parses 影视仓 multi-line urls JSON and resolves relative paths', () {
      const raw = '''
      {
        "urls": [
          { "name": "线路一", "url": "./sub/line1.json" },
          { "name": "线路二", "url": "https://cdn.example.com/line2.json" }
        ]
      }
      ''';

      final payload = ConfigParser.parseAnyConfig(
        raw,
        sourceUrl: 'https://host.example.com/configs/index.json',
      );
      expect(payload.kind, ConfigKind.multiLine);
      expect(payload.lines, hasLength(2));
      expect(payload.lines[0].url, 'https://host.example.com/configs/sub/line1.json');
      expect(payload.lines[1].url, 'https://cdn.example.com/line2.json');
    });

    test('parses TVBox single-repo sites and lives', () {
      const raw = '''
      {
        "sites": [
          { "key": "cms1", "name": "标准采集站", "type": 1, "api": "https://api.example.com/api.php/provide/vod/" },
          { "key": "spider1", "name": "扩展源", "type": 3, "api": "csp_Demo" }
        ],
        "lives": [
          { "name": "测试直播", "url": "./live.txt" }
        ]
      }
      ''';

      final payload = ConfigParser.parseAnyConfig(
        raw,
        sourceUrl: 'https://host.example.com/tvbox/config.json',
      );
      expect(payload.kind, ConfigKind.singleRepo);
      expect(payload.singleRepo!.sites, hasLength(2));
      expect(payload.singleRepo!.sites[0].isNativeSupported, isTrue);
      expect(payload.singleRepo!.sites[1].isNativeSupported, isFalse);
      expect(payload.singleRepo!.lives.first.url, 'https://host.example.com/tvbox/live.txt');
    });

    test('parses MacCMS vod_play_from and vod_play_url separators', () {
      final routes = ConfigParser.parsePlaySources(
        r'线路A$$$线路B',
        r'第1集$https://a.test/1.m3u8#第2集$https://a.test/2.m3u8$$$HD$https://b.test/hd.mp4',
      );
      expect(routes, hasLength(2));
      expect(routes[0].name, '线路A');
      expect(routes[0].episodes, hasLength(2));
      expect(routes[0].episodes[1].title, '第2集');
      expect(routes[0].episodes[1].url, 'https://a.test/2.m3u8');
      expect(routes[1].name, '线路B');
      expect(routes[1].episodes.single.url, 'https://b.test/hd.mp4');
    });

    test('parses M3U playlists and merges duplicate channel backup URLs', () {
      const m3u = '''
#EXTM3U
#EXTINF:-1 tvg-logo="https://logo.test/1.png" group-title="新闻",测试台 1
https://stream.test/ch1_main.m3u8
#EXTINF:-1 group-title="新闻",测试台 1
https://stream.test/ch1_backup.m3u8
#EXTINF:-1 group-title="影院",开源电影频道
https://stream.test/movie.m3u8
''';

      final groups = ConfigParser.parseLiveText(m3u);
      expect(groups, hasLength(2));
      expect(groups[0].name, '新闻');
      expect(groups[0].channels.single.urls, hasLength(2));
      expect(groups[1].name, '影院');
      expect(groups[1].channels.single.name, '开源电影频道');
    });

    test('parses TVBox #genre# TXT live playlists with # separated streams', () {
      const txt = '''
公开测试,#genre#
测试频道A,https://a.test/1.m3u8#https://a.test/2.m3u8
测试频道B,https://b.test/live.m3u8
''';

      final payload = ConfigParser.parseAnyConfig(txt);
      expect(payload.kind, ConfigKind.livePlaylist);
      expect(payload.liveGroups, hasLength(1));
      expect(payload.liveGroups.first.name, '公开测试');
      expect(payload.liveGroups.first.channels, hasLength(2));
      expect(payload.liveGroups.first.channels.first.urls, hasLength(2));
    });
  });

  group('UpdateService', () {
    test('compares semantic versions with v prefix and build metadata', () {
      expect(UpdateService.compareVersions('v1.0.6', '1.0.5'), greaterThan(0));
      expect(UpdateService.compareVersions('1.0.5+5', 'v1.0.5'), 0);
      expect(UpdateService.compareVersions('1.0.4', 'v1.0.10'), lessThan(0));
      expect(UpdateService.compareVersions('v1.1.0', '1.0.99'), greaterThan(0));
    });
  });

  group('ConfigParser edge cases', () {
    test('sanitizes raw tab/control chars inside JSON strings and supports type=4', () {
      const raw = '{\n'
          '  "sites": [\n'
          '    { "key": "t4", "name": "T4\t远程站", "type": 4, "api": "https://t4.test/vod" }\n'
          '  ]\n'
          '}';
      final payload = ConfigParser.parseAnyConfig(raw);
      expect(payload.kind, ConfigKind.singleRepo);
      final site = payload.singleRepo!.sites.single;
      expect(site.type, 4);
      expect(site.isNativeSupported, isTrue);
      expect(site.typeLabel, 'T4 远程接口');
    });
  });
}
