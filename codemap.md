# 豚鼠键盘代码地图

Windows 使用 C# 和 WPF，macOS 使用 Swift 和 AppKit。两端共用仓库中的美术资源、键位布局和打瞌睡帧表，各自实现窗口、输入和联机。按下面的功能找入口，或在仓库根目录运行 `node tools/codemap.cjs` 列出章节。查询支持功能名、文件名和方法名，例如 `node tools/codemap.cjs SetAccessory`。

## 启动、窗口与设置

| 改动 | Windows | macOS |
| --- | --- | --- |
| 启动和退出 | `Program.Main` 启动应用，`PetWindow` 创建场景、托盘和定时器，在窗口关闭时保存设置并释放输入和联机资源。[App.cs](src/App.cs) | `WheekKeysApp.main` 启动应用，`AppDelegate.applicationDidFinishLaunching` 恢复设置、创建面板并绑定输入与联机回调。[main.swift](macos/main.swift) |
| 调整大小、拖动、鼠标穿透 | `PetWindow.ApplySize` 调整场景视口，`WindowPlacement` 处理工作区、拖动和吸附。[App.cs](src/App.cs) · [WindowPlacement.cs](src/WindowPlacement.cs) | `AppDelegate.resizeWindow` 和 `updateWindowAppearance` 更新面板大小、透明度和鼠标响应。[main.swift](macos/main.swift) |
| 加设置项 | 装扮、桌面、房间、关于及底部常驻的爱发电、QQ 群和退出入口从[面板导航](src/PetSettings.Panel.cs)进入。毛色和饰品选择、[独立预览与告示牌草稿](src/PetSettings.Preview.cs)经 `PetWindow` 改状态。读写入口是 `RestoreSettings` 和 `SaveSettings`。[PetSettings.cs](src/PetSettings.cs) · [App.cs](src/App.cs) | `PetSettingsViewController` 通过回调交给 `AppDelegate`，后者更新场景和 `UserDefaults`。[PetSettings.swift](macos/PetSettings.swift) · [main.swift](macos/main.swift) |
| 开机自启和版本更新 | 注册项和更新逻辑分别在 [StartupRegistration.cs](src/StartupRegistration.cs) 和 [AppUpdater.cs](src/AppUpdater.cs)。 | 自启入口是 `LoginAtStartup`，[版本检查](macos/PetUpdateChecker.swift)读取官方发布信息，[安装器](macos/MacUpdateInstaller.swift)校验安装包、替换应用并在启动失败时回退。[main.swift](macos/main.swift) · [PetSettings.swift](macos/PetSettings.swift) |

Windows 的 `%LOCALAPPDATA%\WheekKeys\settings.txt` 按行保存。从 0 起算，第 6、12 槽保留给旧版，第 15 槽存饰品，第 16 槽存告示牌，第 17 槽存私密房间的动作分享偏好。Mac 的对应键是 `shareActivity`。新增字段时在末尾追加，验证旧档缺字段时的默认值、新档重启和写入失败后的界面状态。[Windows 旧档和写入失败测试](tools/PixelSkinSmokeTest.cs)

## 键鼠输入与动作动画

- Windows 从 `DesktopInput` 进 `PetWindow.OnKey` 或 `OnClick`，一条路径更新计数和本机场景，另一条交给 `LocalPeers` 判断是否发送。数位板走独立的 `PenInput`。[DesktopInput.cs](src/DesktopInput.cs) · [App.cs](src/App.cs) · [PixelPetScene.cs](src/PixelPetScene.cs) · [PenInput.cs](src/PenInput.cs)
- macOS 的具体键位由 `AppDelegate.handleEvent` 交给 `PetView` 和 `LocalPeers`。[数位板输入](macos/TabletInput.swift)接收笔事件及鼠标事件携带的笔压。HID 补充通道通过 `AnonymousKeyboardInput` 去重，只触发本机匿名敲击动画。[main.swift](macos/main.swift) · [AnonymousKeyboardInput.swift](macos/AnonymousKeyboardInput.swift) · [PetView.swift](macos/PetView.swift)
- 改键帽位置、标签或左右爪时，改生成器再运行 `node tools/generate-keyboard-layout.cjs`。两端渲染读取生成的布局。改联机键位还要核对 Mac 键码与 Windows 扫描码的转换。[生成器](tools/generate-keyboard-layout.cjs) · [共享布局](assets/keyboard-layout.txt) · [Windows 布局读取](src/KeyboardArt.cs) · [macOS 键码转换](macos/NetworkKeyCodes.swift)
- 改嘴型、睡眠或惊跳时，从场景调用处定位状态变化。两端共用打瞌睡帧表。Mac 的笔压、睡眠字母和唤醒淡出见 [PetMotion.swift](macos/PetMotion.swift)。Windows 把嘴型、睡眠和特殊反应拆在独立文件中。[帧表](assets/pixel/doze.txt) · [MouthAnimation.cs](src/MouthAnimation.cs) · [IdleSleepAnimation.cs](src/IdleSleepAnimation.cs) · [PetReactions.cs](src/PetReactions.cs) · [PetView.swift](macos/PetView.swift)

## 小猪的内置外观与饰品

- 新增毛色先查两端 `PetSkin` 的内置 ID、旧 ID 别名、姿势和联机 ID。Windows 在 `PixelPetScene` 选绘制路径，正面像素外观与手绘趴姿的眼睛、饰品定位分开。Mac 从 `PetView.draw` 查对应姿势。[Windows 登记](src/PetSkin.cs) · [场景](src/PixelPetScene.cs) · [像素眼睛与饰品](src/EyeArt.cs) · [手绘趴姿](src/DrawnProneArt.cs) · [macOS 登记](macos/PetSkin.swift) · [Mac 绘制](macos/PetView.swift)
- 加饰品可沿墨镜走一遍。Windows 从 `BuildAccessoriesCard` 到 `SetAccessory`，Mac 从 `changeAccessories` 到 `onAccessoriesChange`。两端的 `PetAccessories` 将组合编码给存档和房间消息 `WE1`。当前解码只接受 0–3，增加新位时要验证旧客户端能显示哪些已有饰品。[Windows 编码](src/PetAccessories.cs) · [设置](src/PetSettings.cs) · [保存](src/App.cs) · [Mac 编码](macos/PetSkin.swift) · [设置](macos/PetSettings.swift) · [保存](macos/main.swift)
- 装扮和托盘提供 22 款内置毛色。面板从[毛色缩略图集](assets/pixel/panel-coats.png)按内置顺序取图，每行八格，每格 72 × 64 像素。更换毛色素材后，先构建 Windows 客户端，再运行[图集生成脚本](tools/render-panel-coats.ps1)更新双端共用的图片。选过外部外观的旧存档回退到三花。好友发来的旧外观编号按联机基础毛色显示。

## 键鼠皮肤与系统指针

- 两端共用四套横向键盘和直放鼠标。键盘图集上半张是静止帧，下半张按共享键位裁出按下效果。鼠标使用同一张图，朝向小猪，按下时在对应按钮绘制主题色高亮。[Windows 主题](src/DeskSkin.cs) · [Windows 键帽绘制](src/PixelKeyboardArt.cs) · [Windows 鼠标绘制](src/PixelPetScene.cs) · [Mac 绘制](macos/PetView.swift)
- 两端的回归会逐文件对照打包资源和仓库原图，覆盖宠物、键鼠、饰品、指针 PNG、ANI 及共享数据表。[Windows 资源校验](tools/test-pixel-skins.ps1) · [Mac 安装包校验](macos/test-package.sh)
- 改系统指针，看 `CursorTheme` 中的主题 ID、指针角色和热点，再对照资源目录。两端从[同一张表](assets/cursor-roles.txt)读取系统角色和热点，打包同一套 PNG、ANI。Mac 将 [ANI 帧序和时长](macos/CursorAnimation.swift)转换为系统指针动画。手写、向上箭头、位置和联系人四种 Windows 角色在表中标记为 Mac 无对应项。验证切换和恢复时覆盖横向、纵向和两个对角线缩放指针。[Windows 指针](src/CursorTheme.cs) · [Mac 指针](macos/CursorTheme.swift) · [指针素材](assets/cursors)

## 联机房间、好友与告示牌

| 入口 | Windows | macOS |
| --- | --- | --- |
| 创建、发现和加入 | [联机设置](src/PetSettings.Network.cs) · [公开目录](src/RoomDirectory.cs) · [成员名单](src/RoomMembership.cs) | [联机设置](macos/PetSettings.swift) · [公开目录](macos/RoomDirectory.swift) · [成员名单](macos/RoomMembership.swift) |
| 发送、接收和回放 | `LocalPeers.Tick`、`ReadPeer` 维护好友状态，`FriendDesktop.Update` 消费动作。[LocalPeers.cs](src/LocalPeers.cs) · [RoomTransport.cs](src/RoomTransport.cs) · [FriendDesktop.cs](src/FriendDesktop.cs) | `statePackets`、`apply` 维护好友状态，传输层的 `validPlaintext` 也会筛选消息。[LocalPeers.swift](macos/LocalPeers.swift) · [RoomTransport.swift](macos/RoomTransport.swift) · [FriendDesktop.swift](macos/FriendDesktop.swift) |
| 戳一戳和投喂 | 好友列表按钮和双击好友头像共用 `TrySendInteraction`，主窗口消费收到的互动。[联机设置](src/PetSettings.Network.cs) · [桌面好友](src/FriendDesktop.cs) · [主窗口](src/App.cs) | 对应入口为 `trySendInteraction` 和 `onInteraction`，好友窗口可显示发送结果。[联机设置](macos/PetSettings.swift) · [桌面好友](macos/FriendDesktop.swift) · [主窗口](macos/main.swift) |
| 告示牌与房间告示 | `TrySetSignText` 保存房间告示，`DisplaySign` 决定本机牌面。两端共用[告示牌边框](assets/pixel/carrot-lamp-frame.png)和[预览像素窗](assets/pixel/garden-window.png)。[App.cs](src/App.cs) · [文本规则](src/PetName.cs) · [牌子绘制与点击范围](src/PixelPetScene.Sign.cs) | `saveSign`、`onSaveSign` 保存房间告示，`displaySign` 和 `PetView` 负责本机牌面与点击。[PetSettings.swift](macos/PetSettings.swift) · [main.swift](macos/main.swift) · [PetView.swift](macos/PetView.swift) |
| 一句话待办与回看 | [本机待办存储](src/DeskTodos.cs) · [录入与日月年待办表](src/PetSettings.Todos.cs) · [桌面、历史与房间隔离回归](tools/PixelSkinSmokeTest.cs) | [本机待办存储](macos/DeskTodos.swift) · [录入与日月年待办表](macos/TodoEditorView.swift) · [面板与历史回归](macos/SmokeTest.swift) |

两端在各自的 WheekKeys 用户数据目录保存 `todos.tsv`。队列按写入顺序推进，历史按记录时的本地日期归档，跨日完成的条目同时显示完成时间。房间消息 `WB1` 只发送桌面正在显示的牌面，沿用 24 个 Unicode 码点的限制。队列清空后回到单独保存的房间告示。[待办与鼠标让路设计](docs/design/sign-todos-and-hover.md)

好友窗口自动跟随主宠。手动拖开后保留位置，成员进出会复用空位。开启鼠标穿透时，Windows 按住 Alt、Mac 按住 Option 可临时拖动。大小或透明度为零时始终穿透，恢复显示时丢弃隐藏期间积累的好友动作。

公开目录用 `WD2`，请求入房与名单用 `WJ2`、`WM2`。入房后，`WK1` 建立兼容旧版的基础毛色和计数，`WS1` 补充精确内置外观和分享开关。收到旧版 `wheek-*` 外观时，显示最近一次 `WK1` 的毛色，后续基础毛色更新也会生效。

`WN1`、`WE1`、`WB1` 分别更新昵称、饰品和牌子。`WA1` 回放键鼠动作，旧版匿名敲击用 `k511`。私密房间首次默认分享，之后记住选择。每次进入公开房间默认关闭，房间类型待确认时也保持关闭。`WI1` 用于戳一戳和投喂，独立于动作分享开关。接收端按发送者去重，发送端对同一对象间隔 1.2 秒，本地发送失败可立即重试。

新增好友状态时，沿“本机修改 → 状态包 → 传输层校验 → 对端成员 → 好友窗口”检查晚加入、修改、清空和旧客户端缺字段四种情况。把跨端消息和预期结果写进[共享用例](tools/fixtures/room-peer-cases.txt)，两端分别由 [Windows 离线房间测试](tools/FriendNetworkSmokeTest.cs) 和 [Mac 协议测试](macos/PeerProtocolSmokeTest.swift) 回放。好友窗口的断言在 [Windows 桌面测试](tools/FriendDesktopSmokeTest.cs) 和 [Mac 应用冒烟](macos/SmokeTest.swift)。

## 构建、打包与回归

命令从仓库根目录运行。Windows 用 .NET Framework 4.x 编译器，`./build.ps1` 收集 `src/` 顶层的 C# 文件并输出 `dist/WheekKeys.exe`。Mac 在 `macos/build.sh` 显式列出 Swift 源文件和资源，新拆出来的文件需要加入编译命令。[Windows 构建](build.ps1) · [macOS 构建](macos/build.sh)

| 要验证的改动 | 命令和覆盖范围 |
| --- | --- |
| Windows 房间和好友桌面 | 构建后运行 [./tools/test-friend-network.ps1](tools/test-friend-network.ps1)。覆盖内存中继、入房、动作和好友窗口。真实 Windows ↔ Mac 收发另需两端同房验证。 |
| Windows 外观、设置或数位板 | [./tools/test-pixel-skins.ps1](tools/test-pixel-skins.ps1) 检查设置往返、外观包、资源、窗口行为和笔输入模拟。 |
| Windows 动画 | [./tools/test-mouth-animation.ps1](tools/test-mouth-animation.ps1) 覆盖嘴型和饰品组合的实际渲染。[./tools/test-sleep-animation.ps1](tools/test-sleep-animation.ps1) 覆盖睡醒。[./tools/test-drawn-prone.ps1](tools/test-drawn-prone.ps1) 覆盖手绘趴姿四爪。 |
| macOS 安装包 | 在 Mac 上依次运行 `bash macos/build.sh` 和 `bash macos/test-package.sh dist/WheekKeys-macOS.zip`。从 ZIP 解包，检查双架构、签名和应用启动。内置冒烟覆盖笔压、睡眠与指针动画，并在临时目录验证[更新、校验失败和启动回退](macos/UpdatePackageSmokeTest.swift)。[打包验收](macos/test-package.sh) · [内置冒烟](macos/SmokeTest.swift) |

Windows CI 运行联机、像素皮肤、嘴型、睡眠和手绘趴姿五组脚本。Mac CI 分别在 Apple Silicon 和 Intel 上运行同一份安装包及共享联机用例。[GitHub Actions 工作流](.github/workflows/windows.yml)
