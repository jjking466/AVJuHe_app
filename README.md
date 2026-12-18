# AV聚合 iOS 版

SwiftUI 从头写的 iOS 版，与安卓版（`AVJuHe_fresh`，Kotlin+Compose）功能规格对齐，
不复制 Kotlin 代码。零第三方依赖，最低 iOS 16。

- Bundle ID：`com.jjking466.avjuhe`
- 版本：1.9.1 (191)，与安卓版同版本号
- 工程生成：XcodeGen（`project.yml`）

## 构建

本地（需 macOS + Xcode）：

```bash
brew install xcodegen
xcodegen generate
open AVJuHe.xcodeproj
```

CI：`.github/workflows/build-ios.yml`（macos-14 runner，XcodeGen 生成工程，
未签名构建打 IPA，上传 artifact；打 `ios-v*` 标签时发 Release）。
**尚未建 GitHub 仓库、未推送、未发 Release，等用户确认。**

## 自签安装

未签名 IPA 用 AltStore / SideStore 自签（免费 Apple ID 7 天续签）。
iPhone 测站点建议开代理/VPN（与安卓真机环境一致）。

## 功能对照（安卓 → iOS）

| 功能 | 安卓 | iOS |
|---|---|---|
| 底栏 首页/标签/写真/我的，悬浮液态玻璃只图标 | ✅ | ✅ |
| 首页搜索栏+收藏/下载圆钮、验证站卡片、分类胶囊 | ✅ | ✅ |
| 每页 10 条、分页「第 X / Y 页」填页跳转 | ✅ | ✅（总页数未知显示 —） |
| 视频 5 站 MissAV/Jable/JavDock/JavRate/XMoreX | ✅ | ✅（SupJav/AirAV 已删） |
| 写真 6 站图集/查看/保存相册 | ✅ | ✅（俊美图已删） |
| 直连优先、403/验证/无源回退 WebView、转发 Cookie | ✅ | ✅ URLSession + WKWebView |
| 播放源过滤图片/预览短流/假源、自动切源 | ✅ | ✅ |
| 原站页兜底、防广告跳转、清广告弹窗、18+ 确认 | ✅ | ✅ |
| 详情女优/标签点选筛选/预览图/收藏/下载 | ✅ | ✅ |
| 离线账号 PBKDF2、收藏按账号隔离 | ✅ | ✅ |
| 个性化：主题色/壁纸背景+模糊/流光 | ✅ | ✅ |
| 网站页原站登录、Wallhaven Key | ✅ | ✅ |
| 运行日志查看/复制/导出 | ✅ | ✅ |
| 全屏播放 | ✅ | ✅ AVPlayerViewController |
| 逐站卡片背景长按更换、站名背景取色 | ✅ | ❌ 未做 |
| 底栏滑动收缩、Mix 底栏 | ✅ | ❌ 未做 |
| XMoreX 同步网页收藏 | ✅ | ❌ 未做 |

## 已知限制（未编译验证）

- 本机无 Swift/Xcode，**源码未经编译验证**，首次 CI 构建可能报语法/API 错误，需按日志修。
- 站点解析为通用提取 + 站点特征过滤，未逐站真机核对官网 DOM；CF 验证站大概率走 WebView/原站页。
- AppIcon 只有占位 Contents.json，无图标图片，构建会警告、桌面图标为空。
- 下载为整文件下载到文件 App「AV聚合/视频」，无断点续传；m3u8 流下载可能只下到播放列表。
- 写真保存走相册（需授权），与安卓 Download 目录不同。

## 目录

```
project.yml                  XcodeGen 工程定义
.github/workflows/           CI 未签名 IPA
AVJuHe/
  AVJuHeApp.swift            入口
  Core/                      模型/站点/日志/设置/HTML/直连/WebView 提取/数据协调
  Views/                     底栏/首页/详情/标签/写真/我的/播放器/液态玻璃
```
