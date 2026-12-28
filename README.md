# LocSim Airplane

[![Build](https://github.com/jeffry029/locsim-airplane/actions/workflows/build.yml/badge.svg)](https://github.com/jeffry029/locsim-airplane/actions/workflows/build.yml)
![iOS](https://img.shields.io/badge/iOS-17.4%2B-lightgrey)
![Apple ID](https://img.shields.io/badge/Apple%20ID-Free%20Account%20Supported-0a84ff)
![Languages](https://img.shields.io/badge/languages-en%20%7C%20de%20%7C%20fr%20%7C%20es%20%7C%20it%20%7C%20pt--BR%20%7C%20nl%20%7C%20zh--Hans-lightgrey)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

On-device iOS location simulator built for free Apple IDs — embedded WireGuard loopback tunnel, Airplane Mode connection without Wi-Fi, and automated 7-day Wi-Fi re-signing.

无需连接电脑、无需付费开发者账号（99 美元/年），直接在 iPhone 本机模拟定位的开发者测试工具。基于上游开源项目 [Rockykln/locsim](https://github.com/Rockykln/locsim) 改造，默认应用显示名称为 **`LocSim WG`**。

<p align="center">
  <picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="docs/images/screenshots-dark-narrow.webp">
    <source media="(max-width: 600px)" srcset="docs/images/screenshots-light-narrow.webp">
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/screenshots-dark.webp">
    <img src="docs/images/screenshots-light.webp" alt="LocSim: 地图定位模拟界面示例" width="800">
  </picture>
</p>

<p align="center">
  <a href="#相比上游的核心增强">核心增强</a> ·
  <a href="#构建与安装">构建与安装</a> ·
  <a href="#首次配置">首次配置</a> ·
  <a href="#日常使用">日常使用</a> ·
  <a href="#7-天自动续签macos-wi-fi--launchd">自动续签</a> ·
  <a href="FREE_SIGNING.md">免费签名指南</a>
</p>

## 相比上游的核心增强

1. **免费个人 Apple ID 可用（零付费权限）**
   - 移除 `Network Extensions`、`App Groups`、`iCloud Key-Value Storage` 等付费权限。
   - 移除 `LocSimTunnel` 与 `LocSimWidgets` 两个扩展 Target，整个 App **仅占用 1 个 App ID**（免费账号 7 天内最多注册 10 个 App ID、同时最多激活 3 个自签应用），显示名称改为 `LocSim WG`。
2. **内置 WireGuard 本地回环（替代 StosVPN / LocalDevVPN）**
   - 免费签名无法使用 `Network Extensions`，且 StosVPN / LocalDevVPN 已下架。
   - 本仓库通过 `Packages/WGLoopback`（Go + `wireguard-go` 编译为 `Frameworks/libwgloopback.a`）在 App 内部运行一个仅监听 `127.0.0.1:51820` 的 WireGuard Peer，仅反射 `10.7.0.0 -> 10.7.0.1` 的 IPv4 TCP 数据包并交换源/目的地址，其余流量全部丢弃。
   - 在 App 内一键导出 `LocSim.conf` 到 App Store 官方 **WireGuard** App 即可启用回环隧道；若设备已连接其他路由 `10.7.0.1` 的回环 VPN，也会自动兼容复用。
3. **无 Wi-Fi 飞行模式连接（LS-210 自动流转）**
   - 在仅使用蜂窝网络时，iOS 会拒绝访问本地配对服务（`remotepairingd`）；但打开**飞行模式**后系统允许建立连接（iOS 27.3 实测：纯蜂窝 **0/22** 成功，飞行模式 **17/17** 成功）。
   - 仅蜂窝网络下点击定位时，LocSim 会提示打开飞行模式（**LS-210**）；停留在 App 内开启飞行模式（或连上 Wi-Fi）后自动继续连接，并在定位生效后提示可以关闭飞行模式。连接建立后，在蜂窝网络下仍可持续切换定位（仅在需要下载/安装 Developer Disk Image 时仍需联网）。
4. **个人账户 7 天自动无线续签（`tools/refresh-install.sh` + `launchd`）**
   - 附带 macOS 自动续签脚本，配合 `launchd` 每 2 小时检测一次：签名满 `REFRESH_AFTER_DAYS`（默认 **4 天**）后，在 iPhone 与 Mac 处于同一 Wi-Fi 时自动刷新 Provisioning Profile、重新编译并覆盖安装（**保留 App 数据与配对文件**）。
   - 若签名即将到期（剩余不足 24 小时）而手机不可达或续签失败，会自动弹出 macOS 系统通知提醒。
5. **地图与定位体验优化**
   - **图钉固定在屏幕中心**：拖动地图在图钉下方选点，不再需要频繁长按挪图钉；启动和点击 `Clear` 后会自动回到真实位置（除非你期间手动移动过地图）。
   - **自动命名图钉**：通过 Apple Maps 逆地理编码自动显示图钉所在位置名称（建筑、地址或道路）。
   - **定位按钮即时响应**：点击定位按钮立即跳到已知真实位置，不再最多干等 8 秒重新定位。
   - **优化 `Clear` 恢复真实位置**：`Clear` 时回写模拟前的真实位置，避免系统长时间停留在上一次的模拟位置，并提示正在等待真实定位。
   - **中国大陆 GCJ-02 偏移识别修复**：修复了比较的两次定位间隔超过 1 秒时无法识别偏移（导致定位偏差约 500 m）的问题。
   - **后台切回视角修复**：修复手动拖动地图后切到后台再回来会缩放到全球视角的问题。

## 工作原理

```text
LocSim ──TCP──▶ 10.7.0.1:<port> ──▶ WireGuard App (VPN)
                                       │ UDP 127.0.0.1:51820
                                       ▼
                        WGLoopback (内置于 LocSim, 交换源/目 IP)
                                       │
                                       ▼
                           remotepairingd (本机)
                             │ RPPairing + RemoteXPC 隧道
                             ▼
                com.apple.instruments.dtservicehub
                       (DVT LocationSimulation)
```

1. **回环隧道**：WireGuard App 将发往 `10.7.0.1/32` 的流量转发至 `127.0.0.1:51820`，App 内嵌的 `WGLoopback` 仅针对 `10.7.0.0 -> 10.7.0.1` 的 IPv4 TCP 包交换源/目的地址后送回协议栈，从而访问本机开发者服务；其他流量不经过隧道，也不离开本机。
2. **端口与配对**：优先连接默认 RPPairing 端口 `49152`，失败则通过 Bonjour（`_remotepairing._tcp`）发现端口，再由 [idevice](https://github.com/jkcoxson/idevice) 使用配对文件完成验签并建立 RemoteXPC 隧道。
3. **无 Wi-Fi 协商**：通过 `NetworkWatch` 监测 Wi-Fi / 蜂窝网络状态；仅蜂窝网络时抛出 `LS-210` 引导开启飞行模式，检测到状态变化后自动重试连接。
4. **DDI 与位置模拟**：若系统未挂载 Developer Disk Image（如重启后），提示下载（约 16 MB）或使用本地导入的镜像；随后通过 DVT 服务周期性下发位置，并在开启定位权限时监控系统是否重置。

## 环境要求

- **iPhone**：iOS 17.4 及以上，已开启**开发者模式**。
- **App Store 应用**：官方免费 **WireGuard** App。
- **Apple ID**：普通免费个人 Apple ID 即可（无需付费开发者会员）。
- **构建环境**：
  - 本地编译与 Wi-Fi 自动续签：一台 macOS 电脑，安装 **Xcode 27.1+**、**Go**（`brew install go`）与 **XcodeGen**（`brew install xcodegen`）。
  - 无本地 Xcode 环境：可使用本仓库 GitHub Actions 构建的未签名 `.ipa`，配合 SideStore / AltStore / Sideloadly 签名安装（详见 [FREE_SIGNING.md](FREE_SIGNING.md)）。
- **网络**：首次配对或安装 Developer Disk Image 时需要 Wi-Fi/联网；日常建立连接可使用 Wi-Fi 或**飞行模式**，连接建立后在蜂窝网络下也可继续修改定位。

## 构建与安装

### 方式一：使用 Xcode 直接编译安装（推荐，配合自动续签）

1. 克隆仓库并下载 `IDevice.xcframework`：
   ```bash
   git clone https://github.com/jeffry029/locsim-airplane.git
   cd locsim-airplane

   curl -fLO https://github.com/jkcoxson/idevice/releases/download/v0.1.68/idevice-xcframework-v0.1.68.zip
   echo "c9eccdd1942de756d746a2569d93302774ab0eff1cff314ec8118f768b3d8dc7  idevice-xcframework-v0.1.68.zip" | shasum -a 256 -c -
   unzip -q idevice-xcframework-v0.1.68.zip
   mkdir -p Frameworks && mv swift/IDevice.xcframework Frameworks/
   rm -rf swift idevice-xcframework-v0.1.68.zip
   ```
2. 编译内置 WireGuard 回环静态库（`Frameworks/libwgloopback.a`）：
   ```bash
   ./tools/build-wgloopback.sh
   ```
3. 创建本地签名配置 `Config/Local.xcconfig`（**已被 `.gitignore` 忽略，请勿提交**）：
   ```text
   DEVELOPMENT_TEAM = <YOUR_TEAM_ID>
   // 如需自定义 Bundle ID，取消下面注释并替换：
   // LOCSIM_BUNDLE_ID = com.yourname.locsim
   ```
   获取个人免费证书的 Team ID（`OU=` 后的 10 位字符）：
   ```bash
   security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject
   ```
4. 生成 Xcode 工程并运行到 iPhone：
   ```bash
   xcodegen generate
   open LocSim.xcodeproj
   ```
   选择你的 iPhone 运行安装即可。

### 方式二：打包未签名 IPA（SideStore / AltStore / Sideloadly）

- **本地打包**：运行 `./tools/build-free-ipa.sh`，输出位于 `build/LocSim-FreeSign.ipa`（脚本会自动拉取 `IDevice.xcframework` 并编译 `libwgloopback.a`）。
- **GitHub Actions 云端打包**：在仓库的 **Actions → build** 中下载构件 `LocSim-FreeSign-ipa`，解压得到 `LocSim-FreeSign.ipa`（工作流触发分支：`main`、`preview`、`free-signing`）。

> 若修改了 Bundle ID，请同步通过环境变量 `LOCSIM_BUNDLE_ID` 传入配对脚本与续签脚本（默认均为 `com.rockykln.locsim.freesign`）。

## 首次配置

1. **信任证书与开启开发者模式**
   - 前往 **设置 → 通用 → VPN 与设备管理** 信任你的个人开发者证书。
   - 前往 **设置 → 隐私与安全性 → 开发者模式** 开启开发者模式并按提示重启。
2. **导出隧道到 WireGuard App（仅需一次）**
   - 打开 **LocSim WG**，在欢迎页或 **设置 → WireGuard** 中点击 **导出隧道到 WireGuard**（`Export Tunnel to WireGuard`）。
   - 在共享菜单中选择 **WireGuard** 并允许添加 VPN 配置。
   - **安全提示**：导出的 `LocSim.conf` 包含本机生成的 WireGuard 私钥，仅用于连接本机回环，请勿发送给他人或提交到 Git 仓库。
   - 后续修改定位前，先在 WireGuard App 中打开 `LocSim` 隧道。
3. **生成并导入配对文件**
   - **iOS 27+ 设备端配对**：可直接在 iPhone 内按 LocSim 提示完成本机配对（本版已修复最后一条密钥消息被过早关闭导致的 `LS-203` 失败）。
   - **电脑 USB 一次配对**（支持 macOS / Linux / Windows）：
     ```bash
     # macOS / Linux（若自定义了 Bundle ID，先 export LOCSIM_BUNDLE_ID=...）
     ./tools/make-pairing.sh
     ```
     ```powershell
     # Windows PowerShell（若自定义了 Bundle ID，先 $env:LOCSIM_BUNDLE_ID="..."）
     powershell -NoProfile -ExecutionPolicy Bypass -File tools\make-pairing.ps1
     ```
     如果 LocSim 已安装，脚本会通过 USB 直接把配对文件写入 App 的 Documents 目录并删除电脑本地副本；否则按终端提示通过隔空投送 / 文件导入 LocSim 并及时删除电脑副本。

## 日常使用

1. 打开 **WireGuard** App 并连接 `LocSim` 隧道。
2. 打开 **LocSim WG**，允许本地网络权限（用于发现配对端口）以及可选的定位权限（用于后台保活、检测重置、显示真实位置与中国大陆 GCJ-02 偏移判定）。
3. **连接网络说明**：
   - **有 Wi-Fi**：直接拖动地图将图钉对准目标位置，点击 *Set Location* 即可。
   - **仅蜂窝网络（无 Wi-Fi）**：点击 *Set Location* 后 LocSim 会提示 **打开飞行模式（LS-210）**；下拉控制中心开启飞行模式并停留在 LocSim 内，它会自动完成连接并提示**可以关闭飞行模式**。连接建立后，关闭飞行模式切回蜂窝网络仍可继续切换定位。
   - **重启后需要安装 Developer Disk Image 时**：飞行模式无法联网下载镜像，请先连接一次 Wi-Fi 或导入本地 DDI。
4. 点击 *Clear* 恢复真实位置并断开连接（LocSim 会回写模拟前记录的真实位置，并提示正在等待系统更新真实定位）。

## 7 天自动续签（macOS Wi-Fi + `launchd`）

免费个人 Apple ID 的签名有效期为 **7 天**。本仓库提供 [`tools/refresh-install.sh`](tools/refresh-install.sh)，通过 `xcrun devicectl` 在同一 Wi-Fi 局域网内自动刷新签名并覆盖安装，**不会丢失配对文件与收藏数据**。

### 1. 获取 iPhone UDID

将 iPhone 连接或确保与 Mac 配对无线调试后运行：

```bash
xcrun devicectl list devices
```

记下目标 iPhone 的 Identifier（UDID）。

### 2. 支持的环境变量与参数

| 变量 / 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `LOCSIM_DEVICE` | 必填 | 目标 iPhone 的 UDID |
| `LOCSIM_BUNDLE_ID` | `com.rockykln.locsim.freesign` | 应用 Bundle ID（需与构建配置一致） |
| `REFRESH_AFTER_DAYS` | `4` | 签名满多少天后触发续签 |
| `--force` | 无 | 跳过天数检查，立即执行续签与安装 |

手动测试一次：

```bash
LOCSIM_DEVICE="<YOUR_IPHONE_UDID>" ./tools/refresh-install.sh --force
```

### 3. 配置 `launchd` 定时任务

创建 `~/Library/LaunchAgents/local.locsim.refresh.plist`（将 `<YOUR_IPHONE_UDID>` 与 `/path/to/locsim-airplane` 替换为你的实际值；**切勿把含有真实 UDID 的 plist 提交到仓库**）：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>local.locsim.refresh</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>LOCSIM_DEVICE</key>
    <string>&lt;YOUR_IPHONE_UDID&gt;</string>
    <!-- 如自定义 Bundle ID，取消注释：
    <key>LOCSIM_BUNDLE_ID</key>
    <string>com.yourname.locsim</string>
    -->
  </dict>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>/path/to/locsim-airplane/tools/refresh-install.sh</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>/tmp/locsim-refresh.log</string>
  <key>StandardErrorPath</key>
  <string>/tmp/locsim-refresh.log</string>
  <key>StartInterval</key>
  <integer>7200</integer>
</dict>
</plist>
```

> 也可以将日志路径改为 `~/Library/Logs/locsim-refresh.log`（需写绝对路径）。脚本内置文件锁与旧 Profile 自动回滚：构建失败时会将暂存的 `.mobileprovision` 恢复，并在到期前 24 小时发送系统通知。

加载并启用任务：

```bash
launchctl bootstrap "gui/$(id -u)" ~/Library/LaunchAgents/local.locsim.refresh.plist
```

> 没有 Mac 可常驻自动续签时，也可参考 [FREE_SIGNING.md](FREE_SIGNING.md) 中的 **SideStore + iOS 快捷指令**方案。

## 保留功能与免费版限制

**保留的完整功能：**
- 拖动地图选点、搜索地点、输入或粘贴坐标及主流地图链接（Apple Maps、Google Maps、Waze、OpenStreetMap、`geo:` URI）。
- 收藏夹与最近 5 条历史记录（本机保存）。
- 模拟移动（直线或 Apple Maps 道路导航，支持车行/步行、自动道路限速与速度调节）。
- GPX 导入与导出（支持将轨迹作为路线播放或导入收藏）。
- 中国大陆 GCJ-02 / WGS-84 自动偏移识别与转换设置（香港、澳门、台湾不偏移）。
- Siri 语音指令与快捷指令 Actions（设置收藏/坐标/地点、清除定位、查询当前是否模拟）。
- 后台定位保活、时区变更提醒、本地导入 Developer Disk Image。
- 8 种界面语言（en、de、fr、es、it、pt-BR、nl、zh-Hans）。

**因无付费权限而关闭的功能：**
- 内置 Packet Tunnel 扩展（改为 WireGuard App + 内置 `WGLoopback`）。
- 锁屏实时活动（Live Activity）与灵动岛。
- 主屏幕 / 锁屏小组件（Widgets）及控制中心快捷开关（Control Center controls）。
- iCloud 收藏夹同步。

## 测试与排查

### 运行单元测试与检查

```bash
# Swift 核心逻辑测试（143 个用例）
swift test --package-path Packages/LocSimCore

# Go WireGuard 回环测试
(cd Packages/WGLoopback && go test ./...)

# 翻译一致性检查（与 GitHub Actions 相同）
python3 tools/l10n.py check
```

### 排查日志与错误码

- 状态栏出现错误码（如 `LS-203`、`LS-205`、`LS-210`）时，可点击查看详情并复制诊断信息。
- 设置环境变量 `LOCSIM_DIAG=1` 启动 App 时，额外诊断日志会输出到 Mac 控制台及 App 的 `Library/Caches/diagnostics.log`。

## 项目结构

```text
LocSim/                 iOS 主应用（App、Intents、Device、Session、Views）
  Device/
    NetworkWatch.swift        Wi-Fi / 蜂窝网络监听（支撑飞行模式 LS-210 自动流转）
    WireGuardLoopback.swift   密钥生成、LocSim.conf 导出及 Go 静态库桥接
    LoopbackTunnel.swift      复用 WireGuard / 外部回环 VPN
  Session/
    RealLocation.swift        真实位置记录（Clear 回写与即时定位）
    PlaceName.swift           Apple Maps 图钉自动命名
Packages/
  LocSimCore/           纯 Swift 核心库与单元测试（坐标解析、路线、GPX、中国偏移、NetworkLinks）
  WGLoopback/           Go 实现的 127.0.0.1 WireGuard 回环对端与单元测试
tools/
  build-wgloopback.sh   编译 Frameworks/libwgloopback.a
  build-free-ipa.sh     本地构建未签名 LocSim-FreeSign.ipa
  refresh-install.sh    个人账户 7 天签名 Wi-Fi 自动续签与覆盖安装脚本
  make-pairing.sh       macOS / Linux USB 配对文件脚本（支持 LOCSIM_BUNDLE_ID）
  make-pairing.ps1      Windows PowerShell USB 配对文件脚本（支持 LOCSIM_BUNDLE_ID）
  l10n.py               String Catalog 与 translations/*.json 同步与校验
Config/                 Base.xcconfig（Local.xcconfig 与 Commit.xcconfig 已忽略）
LocSimTunnel/           保留的上游 Tunnel 源码（免费版 project.yml 不构建）
LocSimWidgets/          保留的上游 Widget 源码（免费版 project.yml 不构建）
translations/           8 种语言除英语外的翻译文件
docs/                   发布说明、路线图与 README 图片
```

## 隐私与仓库安全

- **无账号、无统计、无广告**：配对文件、收藏夹、历史记录与 WireGuard 密钥均仅保存在本机。
- **忽略的敏感文件**：`.gitignore` 已排除 `Config/Local.xcconfig`（个人 Team ID）、`Config/Commit.xcconfig`、`Frameworks/`、`*.p8`、`*.p12`、`*.mobileprovision`、`*.mobiledevicepairing`、`*.mobiledevicepair`、`*.conf`（WireGuard 导出配置含私钥）、`.env`、`.env.*`、`*.log`、`answers*.json` 以及 `.worktrees/`。
- 提交或公开 Fork 前，请确保不要把个人 `DEVELOPMENT_TEAM`、iPhone UDID、配对文件、`LocSim.conf` 或个人 `launchd` `.plist` 纳入版本控制。

## 免责声明

LocSim 是面向开发者测试定位应用的工具。模拟定位可能违反某些第三方应用或服务的条款，使用产生的风险与责任由使用者自行承担。本项目与 Apple 无关联，也未获 Apple 背书。

## 致谢

- [Rockykln/locsim](https://github.com/Rockykln/locsim) —— 上游原版项目
- [idevice](https://github.com/jkcoxson/idevice) by Jackson Coxson (MIT)
- [wireguard-go](https://git.zx2c4.com/wireguard-go) —— 内置本地回环对端实现
- [DeveloperDiskImage](https://github.com/doronz88/DeveloperDiskImage) by doronz88
- [StosVPN](https://github.com/SideStore/StosVPN) by SideStore Team（回环包反射思路来源）
- [StikDebug](https://github.com/StikDebug/StikDebug)
- [Natural Earth](https://www.naturalearthdata.com/)（中国大陆轮廓数据，Public Domain）

第三方依赖许可详情见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。

## 许可证

基于 [MIT](LICENSE) 协议开源（`design/mockups/fonts/` 中的 Inter 字体采用 SIL Open Font License 1.1）。
