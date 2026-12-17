# 暮光 TV · iPhone 版

暮光 TV 的原生 iPhone 工程使用 SwiftUI 和 AVKit，最低支持 iOS 16。当前源码维护在 `ios/native-app` 分支，随工程附带可离线试用的演示片库。该版本已通过 iPhone 模拟器测试，真机安装需要使用自己的 Apple 账号签名。[模拟器测试记录与六张实测截图](https://github.com/HivsDev/Screenlight-TV-Android9/actions/runs/49998073295)

- [运行截图](#运行截图)
- [功能与演示内容](#功能与演示内容)
- [在 Mac 上构建](#在-mac-上构建)
- [安装到 iPhone](#安装到-iphone)
- [接入自己的片库](#接入自己的片库)
- [测试与验收](#测试与验收)
- [目录结构](#目录结构)
- [常见问题](#常见问题)

## 运行截图

以下六张图来自 Xcode UI 测试在 iPhone 模拟器上的实际运行，使用内置演示片库。点击图片可打开原图。[GitHub Actions 测试记录](https://github.com/HivsDev/Screenlight-TV-Android9/actions/runs/49998073295)

| 影视首页 | 搜索结果 | 影片详情 |
| --- | --- | --- |
| <a href="Screenshots/01-home.png"><img src="Screenshots/01-home.png" width="250" alt="影视首页，显示轮播、榜单和片库栏目"></a> | <a href="Screenshots/02-search.png"><img src="Screenshots/02-search.png" width="250" alt="搜索结果，显示关键词、片库来源和匹配影片"></a> | <a href="Screenshots/03-detail.png"><img src="Screenshots/03-detail.png" width="250" alt="图样合集的影片详情，显示剧集和推荐"></a> |

| 选集面板 | 播放控制 | 我的 |
| --- | --- | --- |
| <a href="Screenshots/04-episodes.png"><img src="Screenshots/04-episodes.png" width="250" alt="图样合集的选集面板，包含第 1 集和第 2 集"></a> | <a href="Screenshots/06-playback-controls.png"><img src="Screenshots/06-playback-controls.png" width="250" alt="测试片段结束时的播放页，显示进度、重播和底部控制栏"></a> | <a href="Screenshots/05-profile.png"><img src="Screenshots/05-profile.png" width="250" alt="我的页面，提供最近观看、收藏和片库设置"></a> |

## 功能与演示内容

| 模块 | 当前功能 |
| --- | --- |
| 影视首页 | 轮播、栏目、榜单、三列海报、继续观看 |
| 分类和搜索 | 按类型、地区、语言、年份和集数筛选，支持排序、片名搜索和搜索历史 |
| 影片详情 | 简介、多线路、选集、收藏、推荐 |
| 播放 | 进度条、上一集、播放和暂停、下一集、倍速、自动连播、续播、控制栏锁定、全屏和横屏全屏 |
| 弹幕和评论 | 本机保存，弹幕随时间显示，可设置开关、透明度、显示区域和速度 |
| 投屏及下载 | 系统 AirPlay，支持保存直接提供的 HTTPS MP4、MOV 或 M4V 视频文件 |
| 我的 | 昵称、设置、收藏和观看历史，可全选、批量删除或清除记录 |
| 片库来源 | 内置片库或自定义 HTTPS JSON，支持在搜索页查看和切换来源 |

工程参考特狗 Android 1.2.8 的影视页面和控制顺序，使用暮光品牌与独立片库。与原版仍有界面和功能差异，尤其是片源、账号、在线评论和弹幕、催更、网赚及 VPN。收藏、最近观看和搜索历史按片库分别保存在本机，最近观看最多保留 24 部影片。

| 演示影片 | 适合验证 |
| --- | --- |
| 《运动图样》 | 两条本地测试线路之间切换，验证倍速和进度 |
| 《图样合集》 | 一条本地线路、两集，验证选集、首尾集和自动连播 |
| 《大雄兔》《辛特尔》《钢铁之泪》 | 随应用打包的有声预览，以及需要联网的完整影片线路 |

影片、剧照的来源和授权见 [FilmCredits.md](FilmCredits.md)。

## 在 Mac 上构建

需要 macOS、Xcode 和 XcodeGen。若要运行模拟器，在 Xcode 设置中安装一套 iOS 模拟器运行时。若要连接真机，使用支持手机当前 iOS 版本的 Xcode。

```sh
git clone --branch ios/native-app --single-branch https://github.com/HivsDev/Screenlight-TV-Android9.git
cd Screenlight-TV-Android9/ios
brew install xcodegen
xcodegen generate
open Screenlight.xcodeproj
```

在 Xcode 顶部选 `Screenlight` scheme 和一台 iPhone 模拟器，按 **⌘R**。工程用 `project.yml` 管理，生成的 `Screenlight.xcodeproj` 不纳入版本控制。更新源码或工程配置后，可重新执行 `xcodegen generate`。

## 安装到 iPhone

以 iPhone 17 为例，先按上面的步骤生成工程。

1. 在 Xcode 的 **Settings → Accounts** 添加自己的 Apple 账号。
2. 用数据线连接 iPhone，解锁手机并按提示信任电脑。需要时在 **设置 → 隐私与安全性 → 开发者模式** 开启开发者模式，再按手机提示完成重启和确认。
3. 选择 `Screenlight` 应用 target，在 **Signing & Capabilities** 开启 **Automatically manage signing**，选择自己的开发团队。免费账号一般显示 **Personal Team**。
4. 如果默认标识 `com.screenlight.iphone` 无法注册，改成自己团队可用的唯一 Bundle Identifier。需要长期保留时，把该值写进自己的 `project.yml` 或签名配置，避免重新生成工程时丢失设置。
5. 在运行目标里选中已连接的 iPhone，按 **⌘R** 安装。若手机提示信任开发者，按系统指引在 **设置 → 通用 → VPN 与设备管理** 处理。

GitHub 分支中的 ZIP 是源码。当前没有可直接安装到 iPhone 的已签名 IPA。

| 使用方式 | 有效期及要求 |
| --- | --- |
| 免费账号通过 Xcode 安装 | 开发配置通常 7 天有效，到期后可重新用 Xcode 安装 |
| 付费开发者账号签名到已登记设备 | 有效期取决于签名证书和描述文件，通常最长约一年 |
| TestFlight | 每个构建最多可测试 90 天，需要 Apple Developer Program，并通过 App Store Connect 上传新构建 |

## 接入自己的片库

1. 将你有权使用的片库 JSON 放在可访问的 HTTPS 地址上，也可先部署 [完整示例片库](Examples/catalog.json)。
2. 在 App 中打开 **我的 → 片库来源**，或从搜索页点 **换源**。输入地址并点 **连接片库**。
3. 连接后先核对栏目，再搜索一部影片并逐条切换线路。使用原地址可刷新，加载失败时可继续使用当前片库，或切回内置离线片库。

片库需要在一个请求中返回完整分区和影片。应用在加载后的数据内搜索和筛选。下面的示例提供一条公开镜像线路。要添加备用线路，在同一数组中加入另一个有不同名称和有效播放地址的线路对象。

```json
{
  "data": [
    {
      "name": "开源短片",
      "vlist": [
        {
          "vod_id": 101,
          "vod_name": "大雄兔",
          "vod_year": 2008,
          "vod_area": "荷兰",
          "vod_genre": "动画 / 喜剧",
          "vod_lang": "无对白",
          "vod_remarks": "Blender Foundation · CC BY 3.0",
          "vod_url_with_player": [
            {
              "name": "W3C",
              "url": "正片$https://media.w3.org/2010/05/bunny/movie.mp4"
            }
          ]
        }
      ]
    }
  ]
}
```

| 字段 | 约定 |
| --- | --- |
| `data[].name` / `vlist` | 栏目名称及其影片数组 |
| `vod_id` / `vod_name` | 每部影片使用稳定的正整数 ID 和非空名称，ID 也接受数字字符串。片库内重复 ID 只保留首个有效条目 |
| `vod_pic` / `vod_remarks` / `vod_blurb` | 可选的 HTTPS 封面、简短标签和简介 |
| `vod_year` / `vod_area` | 年份和地区。年份接受整数或字符串 |
| `vod_genre` / `vod_lang` | 类型和语言。兼容 `vod_class`、`type_name` 和 `vod_language` |
| `vod_url_with_player` | 线路数组，每条线路含 `name` 和 `url`。源数据顺序决定线路显示顺序 |

单集可用直接 HTTPS 媒体地址，或使用 `集名$地址`。多集在同一个 `url` 字符串内用 `#` 分隔。跨线路保持同一集的名称一致，便于换线时匹配播放进度。没有有效 HTTPS 播放线路的影片会被跳过。请使用 AVKit 可直接播放的链接，地址中避免嵌入密钥或临时凭证。

## 测试与验收

接受验收前，可在模拟器或真机上按下面顺序操作。

1. 从首页进入搜索，输入「运动」并打开《运动图样》，检查色彩图样已从搜索结果中排除。
2. 播放《运动图样》数秒后切换线路，检查进度恢复。试播倍速、拖动进度、锁定、竖屏展开和横屏全屏。控制栏在较窄的屏幕上可横滑。
3. 打开《图样合集》，从选集面板选第二集，检查最后一集的「下一集」不可用。再回到第一集，打开自动连播并等待切到下一集。
4. 收藏影片，在播放一段时间后返回首页。检查「继续观看」，重启 App 后再从「收藏/历史」进入并续播。
5. 发送一条本机弹幕，再回退到发送时间前，观察弹幕随视频重新经过。换集后检查弹幕是否隔离。
6. 在内置片库选一部开源电影的「在线正片」，完成下载后从同一线路再次进入。确认可读本机文件，再点「下载」可删除该文件。外部站点的可用性和速度取决于网络。

### Linux 或 macOS 核心检查

从仓库根目录运行，覆盖片库解析、元数据、剧集、来源隔离和历史记录。

```sh
swiftc -swift-version 5 ios/App/Catalog.swift ios/App/WatchHistory.swift ios/Tests/main.swift \
  -o /tmp/screenlight-ios-tests
/tmp/screenlight-ios-tests ios/App
swiftc -frontend -parse ios/App/*.swift ios/UITests/*.swift
```

### Xcode 与 GitHub Actions

生成工程后，在 Xcode 选择 `Screenlight` scheme 和 iPhone 模拟器，按 **⌘U** 运行 UI 测试。测试覆盖搜索、进入详情、选集、播放按钮位置和收藏重启持久化。

仓库默认分支包含工作流后，可从 GitHub Actions 的 **iOS simulator smoke test → Run workflow** 选择要测的分支。成功后下载 `ios-page-screenshots`，里面有首页、搜索、详情、选集、我的页面和播放控制栏六张模拟器原图。[工作流定义](../.github/workflows/ios.yml)

## 目录结构

| 路径 | 用途 |
| --- | --- |
| [App/](App/) | SwiftUI 界面、AVKit 播放、来源配置和应用资源 |
| [App/demo.json](App/demo.json) | 内置演示片库，包含应用资源中的本地片段和公开线上线路 |
| [Examples/catalog.json](Examples/catalog.json) | 可部署到 HTTPS 静态站点的远程片库示例 |
| [project.yml](project.yml) | XcodeGen 工程定义、最低系统版本、Bundle Identifier 和测试 scheme |
| [Tests/](Tests/) | 在 Swift 命令行运行的核心检查 |
| [UITests/](UITests/) | 需要 iPhone 模拟器的 UI 测试和截图采集 |
| [FilmCredits.md](FilmCredits.md) | 影片、预览片段和剧照的署名与许可 |

## 常见问题

**为什么显示「本地线路」，或和安卓看到的片源不同？**

本地线路来自随 App 打包的测试片目。例如《图样合集》只有一条线路，用来测试两集之间的切换。真实影片的片源名称、数量和顺序来自所连接的片库。当前版本没有接入特狗的线上片库。

**为什么能在线播放，却不能下载？**

当前下载功能仅保存 HTTPS 直链 MP4、MOV 或 M4V。HLS 流和需要网页解析的链接不支持下载。远程片库在重新加载目录时仍需联网。随 App 打包的测试视频可直接离线播放。

**Xcode 无法签名，或找不到 iPhone？**

先确认 Xcode 版本支持手机系统、设备已信任 Mac，并按提示打开开发者模式。签名时使用自己的团队和可用的 Bundle Identifier。只在模拟器运行时，可以跳过真机签名流程。

**换片库后为什么看不到原先的收藏或历史？**

记录按片库来源保存。同一影片的 ID 可能被不同片库重复使用，因此 App 不会跨来源合并记录。切回原来的来源可继续使用之前的记录。
