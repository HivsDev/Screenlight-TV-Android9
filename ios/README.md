# 暮光 TV · iPhone 版

使用 SwiftUI 和 AVKit，最低支持 iOS 16。影视页提供轮播、分类、搜索和继续观看。内置榜单按演示顺序显示。收藏、搜索词和最近观看按片库分别保存在本机，最近观看保留 24 部影片。

界面参考特狗 Android 1.2.8 的影视页面布局。原生版保留暮光品牌，片库与观看记录独立。昵称、评论和弹幕仅保存在本机，不会上传至特狗。未接入特狗的账号、私有服务、网赚或 VPN。Android 布局文件无法确定服务器下发的栏目、排序或动态开关。

## 在 Mac 上运行

安装 Xcode 及 iOS 模拟器运行时，然后在仓库根目录执行：

```sh
brew install xcodegen
cd ios
xcodegen generate
open Screenlight.xcodeproj
```

在 Xcode 中选择 `Screenlight` scheme 和一台 iPhone 模拟器，按 ⌘R。真机运行时，在 `Signing & Capabilities` 选择开发团队，并按需改用自己的 Bundle Identifier。

## 体验路径

1. 在首页点开一部开源电影，先播放随应用打包的有声片段，再联网切换到在线线路。外部站点的可用性、流量及加载速度取决于网络。影片出处和许可见 [FilmCredits.md](FilmCredits.md)。
2. 搜索「运动图样」并播放，在两个测试线路之间切换，检查同集进度和倍速。进入全屏后再退出。
3. 打开「图样合集」，从选集面板选择第一集，打开自动连播并等到片尾。检查是否进入第二集，以及首尾集的上、下一集按钮状态。
4. 收藏影片，播放数秒后返回，检查首页「继续观看」与「收藏/历史」。重开应用验证续播，再批量删除部分记录。
5. 在「分类」里选择 2010 年的动画，查看《辛特尔》。回到搜索页查看当前来源，切换到其他片库后核对搜索历史和收藏是否独立。
6. 在播放中发送本机弹幕，回退到发送时间前，观察弹幕能否随进度重现。切换剧集，确认上一集的弹幕不会出现在新一集。
7. 播放时点画面可收起或展开控制栏。顶部可返回、收藏或投屏，底部可拖动进度并依次操作上一集、播放或暂停、下一集、弹幕、下载、倍速、选集、全屏和横屏全屏。锁定后可点画面右侧的锁解锁。
8. 内置片库的在线正片可用「下载」保存直接提供的 HTTPS MP4、MOV 或 M4V。保存后再次从同一线路播放会优先读取本机文件。再次点「下载」可删除已保存的文件。在线片库本身仍需联网加载，HLS 下载暂未支持。

## 接入自己的片库

进入「我的」→「片库来源」，输入可公开访问的 HTTPS JSON 地址，点击「连接片库」。应用会保存地址，勿填入带密钥或临时凭证的链接。刷新失败时可继续使用当前片库，也可以切回内置片库。

片库需直接返回完整分区与播放线路。可采用如下结构，播放地址需使用有权使用的 HTTPS 媒体链接。

```json
{
  "data": [{
    "name": "短片",
    "vlist": [{
      "vod_id": 101,
      "vod_name": "大雄兔",
      "vod_url_with_player": [{
        "name": "W3C",
        "url": "短片$https://media.w3.org/2010/05/bunny/movie.mp4"
      }]
    }]
  }]
}
```

`vod_id` 为片库内稳定且唯一的正整数。可选字段包括 HTTPS 海报地址 `vod_pic`、简短标签 `vod_remarks` 和简介 `vod_blurb`。每条线路的剧集以 `#` 分隔，单集为 `集名$地址`。跨线路请保持同集名称一致。搜索在加载后的片库内完成。

[完整示例片库](Examples/catalog.json) 包含三部开放许可影片，可放到自己的 HTTPS 静态站点测试。设置 `vod_year`、`vod_area`、`vod_genre` 和 `vod_lang` 后，分类页可按年份、地区、类型和语言筛选。年份可用数字或字符串，类型也支持 `vod_class` 和 `type_name`，语言也支持 `vod_language`。

## 运行核心检查

在仓库根目录执行：

```sh
swiftc ios/App/Catalog.swift ios/App/WatchHistory.swift ios/Tests/main.swift \
  -o /tmp/screenlight-ios-tests
/tmp/screenlight-ios-tests ios/App
swiftc -frontend -parse ios/App/*.swift
```

核心检查可在 Linux 或 macOS 运行。原生 UI 测试需要 Xcode。在 Xcode 中选 iPhone 模拟器后按 ⌘U，测试会启动应用、搜索「运动」并打开「运动图样」详情。在默认分支包含工作流后，也可在 GitHub Actions 手动运行 [iOS simulator smoke test](../.github/workflows/ios.yml)。该流程不发布应用。
