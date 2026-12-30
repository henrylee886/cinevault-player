# 影仓播放器 (CineVault Player)

一款基于 **Flutter + media_kit (libmpv)** 开发的跨平台多源视频播放器，参考 **影视仓 / TVBox** 的多仓架构设计，一套代码同时支持 **Android 手机/平板** 与 **Windows 电脑桌面端**。

## 核心功能

- **多仓 / 多线路兼容**：支持影视仓多仓 (`storeHouse`)、多线路 (`urls`)、TVBox 单仓 (`sites` / `lives`)、MacCMS JSON/XML 采集接口 (`type: 0 / 1`)，以及 M3U/M3U8 与 `#genre#` TXT 直播源。
- **内置开箱片源 + 自定义内嵌**：默认内置合法开源测试片源与 HLS 直播流（位于 `assets/builtin_config.json`），安装即可播放；支持在 App「配置」页直接导入远程链接或粘贴文本。
- **跨平台专业播放器**：基于 `media_kit` (`libmpv`)，通吃 HLS (`.m3u8`)、MP4、MKV、FLV、RTMP 等格式，支持多线路换源、选集连播、0.5x–2.0x 倍速、全屏放映与 Windows 键盘快捷键。
- **聚合搜索 & 断点续播**：支持跨站点同时搜索、本地收藏夹以及自动记录播放进度的观看历史。

## 如何将你自己的合法影视源永久内嵌到 App

修改项目里的 `assets/builtin_config.json` 即可。它支持三种写法：

1. **直接写入影视仓多仓结构**：
   ```json
   {
     "storeHouse": [
       { "sourceName": "我的主仓", "sourceUrl": "https://your-domain.com/lines.json" }
     ]
   }
   ```
2. **直接写入多线路结构**：
   ```json
   {
     "urls": [
       { "name": "线路 1", "url": "https://your-domain.com/repo.json" }
     ]
   }
   ```
3. **直接写入单仓 `sites` / `lives` 结构**（如当前默认文件所示）。

修改完成后重新打包，安装包打开即默认读取你的内置源。

## 编译打包

```bash
# 安装依赖
flutter pub get

# 运行单元测试
flutter test

# 编译 Android 安装包 (APK)
flutter build apk --release
# 输出位置：build/app/outputs/flutter-apk/app-release.apk

# 编译 Windows 电脑版 (需在 Windows 环境或使用 .github/workflows/build.yml 自动构建)
flutter build windows --release
# 输出位置：build/windows/x64/runner/Release/
```
