# LocSim 免费自签版（SideStore + StosVPN）使用指南

本分支（`free-signing`）专门针对**免费个人 Apple ID（7 天签名）**自用场景改造：无需购买 \$99/年 Apple Developer 账号，也不需要越狱。

---

## 本分支与原版的区别

1. **零付费权限（Entitlements）**：移除了 `Network Extensions`、`App Groups` 和 `iCloud Key-Value Storage`。
2. **仅保留 1 个主 App（1 个 App ID）**：去掉了 `LocSimTunnel` 与 `LocSimWidgets` 两个 Extension Target，最大程度节省免费 Apple ID 的 App ID 配额（7 天内最多 10 个 App ID、同时最多激活 3 个自签 App）。
3. **关闭实时活动与小组件/iCloud 同步界面**：避免了无权限时的系统报错与设置项误导；Siri / 快捷指令与本机收藏夹仍保留在本地。
4. **使用外部回环 VPN**：每次定位前请先连接 **StosVPN**（App Store 免费提供，已创建 `10.7.0.1` 本地回环隧道），LocSim 会自动检测并复用该隧道；未连接时错误提示（LS-205）会直接提示你先打开 StosVPN。

---

## 一、获取未签名的 `.ipa`（或直接用 Xcode 编译）

### 方式 A：通过个人 GitHub Fork 的 Actions 云端编译（本机未装 Xcode 时推荐）
1. 将本仓库推到你自己的 GitHub 仓库的 `free-signing` 分支（`build.yml` 已配置触发 `free-signing` 分支）。
2. 在 GitHub 仓库的 **Actions → build** 中等待构建完成。
3. 在构建详情页底部的 **Artifacts** 下载 `LocSim-FreeSign-ipa`，解压得到 `LocSim-FreeSign.ipa`。

### 方式 B：在装有 Xcode 27.1+ 的 Mac 上本地打包
```bash
./tools/build-free-ipa.sh
```
成功后会在 `build/LocSim-FreeSign.ipa` 生成未签名 IPA。

### 方式 C：直接用 Xcode Run 到手机
1. 下载 `IDevice.xcframework` 到 `Frameworks/`（参考 `tools/build-free-ipa.sh` 或 `README.md`）。
2. 在 `Config/Local.xcconfig` 中填入你免费 Apple ID 对应的 `DEVELOPMENT_TEAM = <TEAM_ID>`（如需更换 Bundle ID，也可同时覆盖 `LOCSIM_BUNDLE_ID = com.yourname.locsim`）。
3. 运行 `xcodegen generate && open LocSim.xcodeproj`，选中你的 iPhone 直接运行即可。

---

## 二、首次安装与配对

1. **准备 StosVPN 与 SideStore（仅首次需要电脑）**：
   - 在 iPhone 的 App Store 安装免费的 **StosVPN**。
   - 仅首次使用电脑（AltServer / Sideloadly 等工具）将 **SideStore** 装到你的 iPhone，并在 iPhone 上完成 SideStore 的登录与 StosVPN 绑定配置。
2. **用 SideStore 安装 LocSim**：
   - 先连接 **StosVPN**，保持手机连上 **Wi-Fi**。
   - 将 `LocSim-FreeSign.ipa` 传到手机「文件」App，在 SideStore 中点击 `+` 导入并安装。
   - 前往 **设置 → 通用 → VPN 与设备管理** 信任你的 Apple ID 开发者证书。
3. **开启开发者模式与生成配对文件（iOS 27.2）**：
   - 在 iPhone **设置 → 隐私与安全性 → 开发者模式** 中开启开发者模式并按提示重启。
   - 若直接用电脑生成配对文件：执行 `./tools/make-pairing.sh`（如修改过 Bundle ID，可先 `export LOCSIM_BUNDLE_ID=...`）；若未能自动写入 App 文档目录，按脚本提示将生成的 `rppairing.plist` 通过隔空投送导入 LocSim。
   - iOS 27+ 也支持在 LocSim 内使用设备端配对流程（Settings → Developer Mode 配对）。

---

## 三、实现「每 7 天手机内自动续签」

> ⚠️ **注意**：iOS 系统本身不允许未越狱 App 在后台无限期自签；「手机内免电脑自动续签」依赖 **SideStore + StosVPN + iOS 快捷指令定时自动化** 组合实现。

### 配置步骤（在 iPhone 上操作一次即可）
1. 打开苹果自带的 **快捷指令（Shortcuts）** App → 切到底部 **自动化（Automation）** → 点击右上角 `+`。
2. 选择 **特定时间（Time of Day）**：
   - 建议设为**每天**或**每 3 天**一次（例如凌晨或晚上你在家连着 Wi-Fi 的时段），**不要等满 7 天再跑**，这样偶尔某天不在 Wi-Fi 下也有容错窗口。
   - 勾选 **立即运行（Run Immediately）**（关闭「运行前询问」）。
3. 新建空白自动化，按顺序添加以下动作：
   1. **连接 VPN（Connect VPN / StosVPN 的快捷指令动作）**：启动 StosVPN。
   2. **等待（Wait）**：3～5 秒，确保回环隧道就绪。
   3. **SideStore 的「Refresh All Apps（刷新所有 App）」动作**。
   4. *(可选)* **断开 StosVPN**（如果平时不需要它常驻）。

### 实操限制与注意事项
- **首次装 SideStore 必须用电脑一次**，之后只要证书未过期，续签完全在手机内完成，不需要再插电脑。
- **续签瞬间必须处于 Wi-Fi 环境**（蜂窝网络下 iOS 本地配对与 SideStore 刷新无法工作）。
- **App 数量上限**：免费 Apple ID 同时只能激活 **3 个**自签 App（SideStore 自身占 1 个，LocSim 占 1 个，还剩 1 个名额；App Store 下载的 StosVPN 不占名额）。
- **7 天内的 App ID 上限**：免费账号每 7 天最多注册 10 个 App ID。本分支剥离扩展后 **只占 1 个 App ID**，不会挤占配额。
- **如果超过 7 天忘记连 Wi-Fi 导致过期打不开**：保留 App 不卸载，用电脑重新装一次 SideStore / 覆盖安装 LocSim 即可恢复，数据不会丢失。
