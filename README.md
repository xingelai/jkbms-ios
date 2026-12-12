# JKBMS iOS（极空保护板 iOS 客户端 · 储能向）

把 `mazemingw/JKBMS-Android`（Apache-2.0）重写为 iOS 原生 App：SwiftUI 界面 + CoreBluetooth 直连 + Swift Charts 曲线。编译在 GitHub Actions 的 macOS 机器上完成，产出**未签名 IPA**，由你自己用 Sideloadly / AltStore 签名安装。

## 它做什么

- 通过 BLE 直连极空（JK）保护板，读取 32 节电芯电压、总电压、电流、功率、SOC/SOH、5 路温度、MOS 状态、告警位
- 储能布局：首屏总电压 + SOC 圆环 + **剩余能量 kWh** + 当前功率，四张带实时走势的小卡（功率 / 电流 / 压差 / 剩余能量）
- 单串电压柱状图（最低绿、最高红）、开关状态 chips（充电 / 放电 / 预充 / 均衡 / 加热）、六路温度、充放电统计（本次与累计充入/放出 kWh、充电功率、预计充满/放空）、告警明细、20 项板上指标
- 实时曲线：总电压 / 电流 / 功率 / 电量 / 剩余容量 / 压差 / MOS 温度 / 电池温度 / 剩余能量，双图独立选指标，1 秒一个样本，最多 7200 个
- 不含 GPS、里程、续航等行车相关模块
- 不采集、不上传数据，设置与累计量只存本机 UserDefaults

## 怎么拿到 IPA

本机是 Windows，Swift 无法在此编译，所以用云端 macOS 编译：

1. 仓库是 `xingelai/jkbms-ios`，推送到 `main` 自动触发 `.github/workflows/build-ipa.yml`（`macos-latest`），约 3–6 分钟。
2. 跑完在 Release 里拿 `JKBMS-unsigned.ipa`（tag 为 `build-<run_number>`），或在 run 页面底部 `Artifacts` 下载。
3. 用 Sideloadly 拖入 ipa、填 Apple ID、Start，装完在 iPhone 上 `设置 › 通用 › VPN与设备管理` 信任证书。

## 首次连接

1. 打开「蓝牙」页 → 扫描设备（默认只显示名称含 JK 或广播 FFE0 服务的设备，可在设置里关掉过滤）
2. 点「连接」→ 订阅通知后**立刻**开始拉电芯数据，不用等密码
3. 想校验密码就在「设备密码」里填，应用会拉 `0x97` 设备信息帧做本地比对，结果只影响提示
4. 之后每次启动若「自动重连」开启，会自动连上次的设备

## 协议细节（移植要点）

- 服务 `0000FFE0`，特征 `0000FFE1`（通知 + 无响应写）
- 请求帧 20 字节：`AA 55 90 EB | cmd | 00 | … | counter@16 | sum8@19`
- 数据帧固定 300 字节：`55 AA EB 90 | type@4`，最后一字节是前 299 字节的 sum8 校验
- `type 0x02` 是电芯信息：电芯电压从偏移 6 开始、每节 2 字节小端（mV）；总电压 @150、电流 @158（有符号，负=放电）、MOS 温度 @144、温度 1/2 @162/164、告警位 @166、SOC @173、剩余容量 @174、满充容量 @178、循环次数 @182、SOH @190、运行时间 @194、MOS 状态 @198–201、加热 @215、温度 3/4/5 @258/256/254
- `type 0x03` 是设备信息：设备名 @46（16 字节）、密码 @62（16 字节）
- **命令兼容**：原安卓工程用 `0x96` 拉电芯数据，但部分固件只认 `0x92`。「自动」模式先发 `0x96`，220 ms 内没回包就换 `0x92`，收到数据后锁定可用命令，不再逐帧来回切
- **刷新节奏**：回包驱动。发出请求后收到帧才发下一次，丢包时最多再等 1.8 个周期补发；有 10 次/秒、4 次/秒、2 次/秒三档

## 目录结构

```
project.yml                     XcodeGen 工程描述（不要手改 .xcodeproj，它是生成的）
Sources/Core/JKProtocol.swift   帧解析、命令构造、校验、告警位
Sources/Core/BLEManager.swift   CoreBluetooth 扫描/连接/轮询/重连/帧率统计
Sources/Core/EnergyTracker.swift 电压×电流积分，充入/放出 kWh
Sources/Core/AppSettings.swift  UserDefaults 设置
Sources/Core/AppModel.swift     组装与数据分发
Sources/UI/…                    SwiftUI 各页面
Resources/Assets.xcassets       强调色与 AppIcon 描述（图标 PNG 由 CI 现生成）
.github/workflows/build-ipa.yml 云端编译未签名 IPA（含按 ICON_URL 生成 App 图标）
```

## 关于 App 图标

仓库里不放二进制。workflow 顶部有 `ICON_URL`（当前是那张「得偿所愿」原图），CI 用 `curl` 取回来后用 `sips` 生成 18 个尺寸塞进 `AppIcon.appiconset`；下载失败会自动降级成无图标构建，不会让构建挂掉。想换图标就改 `ICON_URL`，或者把 1024×1024 的原图放到 `icon/AppIcon-1024.jpg`，CI 会优先用它。

## 本地（Mac）编译

```bash
brew install xcodegen
xcodegen generate
open JKBMS.xcodeproj    # 选 JKBMS scheme，真机运行需在 Signing 里选自己的 Team
```

注意 App 图标是在 CI 里按 `ICON_URL` 生成的，本地直接编译前需要先按 workflow 里「生成 App 图标」那一步生成 `Resources/Assets.xcassets/AppIcon.appiconset/*.png`，否则 actool 会报找不到图标。

## 已知限制

- 免费 Apple ID 签名的 App 7 天过期，需重新签名；一个账号同时最多 3 个自签 App
- 需要 iOS 16 及以上（用了 Swift Charts）
- 后台持续读取依赖 `bluetooth-central` 后台模式，但 iOS 仍可能在系统回收时断开，回到前台会自动重连
- 未实现原安卓版的：ECharts 回读全程的交互细节、后台前台服务通知、MOCK 模拟数据、参数写入
- 告警位定义沿用原工程，个别固件的位序可能不同，界面上会同时显示原始掩码便于核对
- 电流积分按收到的帧间隔做梯形积分，断线超过 4 秒的区间不计入，避免补出虚高的充放电量

## 许可

界面与算法移植自 `mazemingw/JKBMS-Android`，遵循 Apache-2.0；本 iOS 实现同样以 Apache-2.0 提供，保留原项目署名。