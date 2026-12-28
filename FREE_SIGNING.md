# LocSim 免费个人签名使用指南

本仓库默认分支针对**免费个人 Apple ID（7 天签名）**自用场景改造：无需购买 99 美元/年的 Apple Developer 账号，也不需要越狱。

---

## 本版本与上游原版的区别

1. **零付费权限（Entitlements）**：移除了 `Network Extensions`、`App Groups` 和 `iCloud Key-Value Storage`。
2. **仅保留 1 个主 App（1 个 App ID）**：去掉了 `LocSimTunnel` 与 `LocSimWidgets` 两个 Extension Target，最大程度节省免费 Apple ID 的 App ID 配额（7 天内最多 10 个 App ID、同时最多激活 3 个自签 App），显示名称为 `LocSim WG`。
3. **关闭实时活动与小组件/iCloud 同步界面**：避免了无权限时的系统报错与设置项误导；Siri / 快捷指令与本机收藏夹仍保留在本地。
4. **内置 WireGuard 本地回环（无需 StosVPN / LocalDevVPN）**：`Packages/WGLoopback` 在 App 内监听 `127.0.0.1:51820` 并反射 `10.7.0.0 -> 10.7.0.1` 的 IPv4 TCP 数据包；在 App 中一键导出 `LocSim.conf` 到 App Store 官方 **WireGuard** App 即可使用（若已连接其他路由 `10.7.0.1` 的回环 VPN，仍会自动兼容复用）。
5. **无 Wi-Fi 飞行模式连接（LS-210）**：仅蜂窝网络下 iOS 会拒绝访问本地配对服务，LocSim 会引导开启飞行模式并自动重试连接，成功定位后提示可关闭飞行模式（详情见 [README.md](README.md)）。

---

## 一、构建与安装

### 方式 A：在装有 Xcode 27.1+ 的 Mac 上直接编译运行（推荐）
1. 按 [README.md](README.md#方式一使用-xcode-直接编译安装推荐配合自动续签) 下载 `IDevice.xcframework` 并运行 `./tools/build-wgloopback.sh`（需已安装 Go 与 XcodeGen）。
2. 在 `Config/Local.xcconfig` 中填入免费 Apple ID 对应的 `DEVELOPMENT_TEAM = <YOUR_TEAM_ID>`（如需更换 Bundle ID，也可覆盖 `LOCSIM_BUNDLE_ID = com.yourname.locsim`）。
3. 运行 `xcodegen generate && open LocSim.xcodeproj`，选中你的 iPhone 直接运行安装即可。

### 方式 B：在 Mac 上打包未签名 `.ipa`
```bash
./tools/build-free-ipa.sh
```
成功后会在 `build/LocSim-FreeSign.ipa` 生成未签名 IPA（脚本会自动下载 `IDevice.xcframework` 并编译 `libwgloopback.a`）。

### 方式 C：通过 GitHub Actions 云端编译（本机未装 Xcode 时推荐）
1. 在 GitHub 仓库的 **Actions → build** 中等待构建完成（支持 `main`、`preview`、`free-signing` 分支）。
2. 在构建详情页底部的 **Artifacts** 下载 `LocSim-FreeSign-ipa`，解压得到 `LocSim-FreeSign.ipa`。

---

## 二、首次配置与配对

1. **信任开发者证书并开启开发者模式**：
   - 在 iPhone **设置 → 通用 → VPN 与设备管理** 信任你的 Apple ID 开发者证书。
   - 在 iPhone **设置 → 隐私与安全性 → 开发者模式** 开启开发者模式并按提示重启。
2. **导入回环隧道到 WireGuard App（仅需一次）**：
   - 在 App Store 安装免费的官方 **WireGuard** App。
   - 打开 **LocSim WG**，在欢迎页或 **设置 → WireGuard** 点击 **导出隧道到 WireGuard**，在共享菜单选择 **WireGuard** 并允许添加 VPN。
   - **安全提醒**：导出的 `LocSim.conf` 包含本机 WireGuard 私钥，请勿发给他人或提交到 Git。
   - 后续修改定位前，先在 WireGuard App 中连接 `LocSim` 隧道。
3. **生成并导入配对文件**：
   - **iOS 27+ 设备端配对**：直接在 LocSim 内按照指引完成配对即可。
   - **电脑 USB 一次配对**：
     - macOS / Linux：运行 `./tools/make-pairing.sh`（如修改过 Bundle ID，先 `export LOCSIM_BUNDLE_ID=...`）。
     - Windows PowerShell：运行 `powershell -NoProfile -ExecutionPolicy Bypass -File tools\make-pairing.ps1`（如修改过 Bundle ID，先 `$env:LOCSIM_BUNDLE_ID="..."`）。
     - 若未能自动写入 App 文档目录，按脚本提示将生成的 `rppairing.plist` 通过隔空投送 / 文件导入 LocSim，并在导入后删除电脑本地副本。

---

## 三、每 7 天自动续签方案

### 方案 1：Mac + 同局域网 Wi-Fi 自动续签（推荐）

使用仓库内置的 [`tools/refresh-install.sh`](tools/refresh-install.sh) 配合 macOS `launchd` 每 2 小时检测一次：签名满 4 天（可用 `REFRESH_AFTER_DAYS` 调整）且 iPhone 与 Mac 在同一 Wi-Fi 下时，会自动刷新 Provisioning Profile、重新编译并覆盖安装，**保留配对文件与收藏数据**。

完整的环境变量说明与 `~/Library/LaunchAgents/local.locsim.refresh.plist` 配置模板请见 [README.md](README.md#7-天自动续签macos-wi-fi--launchd)。

### 方案 2：无常驻 Mac 时，使用 SideStore + iOS 快捷指令

> 注意：iOS 系统本身不允许未越狱 App 在后台无限期自签；免电脑手机内续签依赖 **SideStore + 回环 VPN + iOS 快捷指令定时自动化**。由于 StosVPN / LocalDevVPN 可能已从部分地区 App Store 下架，若使用 SideStore 续签，请确保已自备兼容的回环 VPN（如 StosVPN 或 SideStore 官方支持的本地回环工具）。

1. 首次使用电脑（AltServer / Sideloadly 等工具）将 **SideStore** 安装到 iPhone，并完成登录与回环 VPN 配置。
2. 先连接回环 VPN 并保持 Wi-Fi 连接，将 `LocSim-FreeSign.ipa` 导入 SideStore 安装。
3. 打开 **快捷指令 → 自动化 → `+`**：
   - 选择 **特定时间（Time of Day）**，建议设为**每天**或**每 3 天**在家连着 Wi-Fi 的时段，勾选 **立即运行（Run Immediately）**。
   - 依次添加动作：
     1. **连接 VPN**（启动回环 VPN）。
     2. **等待（Wait）**：3～5 秒，确保回环隧道就绪。
     3. **SideStore 的「Refresh All Apps（刷新所有 App）」动作**。
     4. *(可选)* **断开 VPN**。

### 实操限制与注意事项
- **App 数量上限**：免费 Apple ID 同时只能激活 **3 个**自签 App（App Store 下载的 WireGuard 不占名额）。
- **7 天内的 App ID 上限**：免费账号每 7 天最多注册 10 个 App ID。本版本剥离扩展后 **只占 1 个 App ID**，不会挤占配额。
- **如果超过 7 天过期打不开**：**不要卸载 App**，重新覆盖安装即可恢复，数据与配对文件不会丢失。
