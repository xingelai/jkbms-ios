# JKBMS iOS（极空 BMS 苹果客户端）

把开源安卓客户端 [mazemingw/JKBMS-Android](https://github.com/mazemingw/JKBMS-Android) 的协议与算法移植到 iOS，用 SwiftUI + CoreBluetooth + Swift Charts 重写，不采集、不上传任何数据。

产物是**未签名 IPA**，用 Sideloadly / AltStore 自行签名安装，需要 iOS 16 或更新。

## 功能

- BLE 直连极空（JK）保护板，FFE0/FFE1，0.5s 轮询
- 32 串单体电压、压差、最高/最低串、总电压、电流、功率、SOC、SOH
- MOS 温度与 T1–T5、充电/放电/预充/均衡/加热状态
- 31 项告警位解析
- Swift Charts 实时曲线（电压/电流/功率/SOC/速度）
- GPS 测速 + 电流积分算 km/Ah 与剩余里程（可选，纯储能场景建议关）
- 主题、仪表数据源、自动重连、设备密码与 TOTAL/TRIP 本地持久化

## 本地构建（macOS + Xcode）

```bash
brew install xcodegen
xcodegen generate
open JKBMS.xcodeproj
```

在 Xcode 里选自己的 Apple ID 开发者账号，真机运行即可。Bundle ID 默认 `com.yiming.jkbms.ios`，自己改掉才能签。

## 云端构建（GitHub Actions，无需 Mac）

推送到 `main` 或在 Actions 页手动运行 `build-ipa`：

1. `xcodegen generate` 生成工程
2. `xcodebuild` 以 `CODE_SIGNING_ALLOWED=NO` 编译 arm64
3. 打包 `Payload/` 为 `JKBMS-unsigned.ipa`
4. 发布到 Releases（tag `build-<编号>`），附 `.sha256`

失败了会把编译日志推到 `build-error-<编号>` 分支。

## 用 Sideloadly 自签安装

1. Windows 装 Sideloadly 与 iTunes（或 Apple 设备驱动）
2. 接上 iPhone，把 `JKBMS-unsigned.ipa` 拖进 Sideloadly
3. 填 Apple ID 与密码（免费账号 7 天有效期，最多 3 个 App）
4. Start，输入验证码，等待安装完成
5. 若提示不受信任：设置 → 通用 → VPN 与设备管理 → 信任开发者
6. 首次连接保护板：蓝牙页扫描 → 连接 → 输入保护板密码 → 保存

## 协议要点

- 服务 `0000FFE0-…`，特征 `0000FFE1-…`（通知 + 无响应写）
- 请求帧 20 字节：`AA 55 90 EB | cmd | 00 … | counter@16 | sum8@19`（前 19 字节逐字节加和取低 8 位）
- 数据帧固定 300 字节，帧头 `55 AA EB 90`，type 位于 offset 4，末字节为前 299 字节的 sum8
- type `0x02` 电芯信息、`0x03` 设备信息（设备名 @46、密码 @62，各 16 字节）、`0x01` 设置
- 拉取命令：安卓源码用 `0x96` 拉电芯、`0x97` 拉设备；标准协议 `0x92` 也是电芯帧请求。应用默认“自动”交替尝试，收到 `0x02` 帧后锁定可用命令，设置页可手动固定

字段偏移（以电芯帧 0 开始）：32 节电压 @6，使能掩码 @70，maxCell @78，minCell @79，MOS 温度 @144，总电压 @150，电流 @158（负为放电），温度1 @162、温度2 @164，告警位 @166，均衡电流 @170，SOC @173，剩余容量 @174，满充容量 @178，循环次数 @182，累计循环容量 @186，SOH @190，运行时间 @194，充电MOS @198、放电MOS @199、预充 @200、均衡 @201，加热 @215，应急倒计时 @218，T5 @254 / T4 @256 / T3 @258，充电状态 @280。

## 已知限制

- 未在真机上验证过（开发环境无 Mac 与设备），首次连接若“连上但无数据”，在设置里把数据命令切到 `0x92` 或 `0x96` 手动固定
- 只读不写：不支持修改参数、开关 MOS、升级固件
- 仓库首版未包含自定义 AppIcon（二进制图标无法通过接口上传），IPA 会显示系统默认图标，需要图标时自行加入 `Resources/Assets.xcassets/AppIcon.appiconset` 并在 `project.yml` 里配 `ASSETCATALOG_COMPILER_APPICON_NAME`

## 许可

Apache-2.0，与上游一致。协议与算法来自 JKBMS-Android，UI 为 iOS 重写。
