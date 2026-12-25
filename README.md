# 毛毛 · 桌面宠物（赛博毛毛）

用毛毛的四段视频逐帧抠像做成的桌面宠物。黑白猫毛毛会待在你的屏幕上，舔爪子、伸懒腰、撒娇，偶尔哈你一下。
提供两个版本，**互动规则完全一致**：

| 版本 | 位置 | 怎么运行 |
|---|---|---|
| macOS 原生版（AppKit，推荐） | `毛毛.app`（备份 `毛毛.zip`） | 双击 `毛毛.app` |
| Windows 兼容版（PySide6，macOS 也能跑） | `windows/`、打包 `毛毛-Windows.zip` | 解压后双击 `start_maomao.bat` |

---

## 打开方式

### macOS

双击 `毛毛.app` 即可。第一次打开如果系统提示“未验证的开发者”，请右键点 `毛毛.app` → 打开。

启动后：
- 屏幕底部居中出现毛毛，菜单栏多出一个猫图标。
- 它只做动作，不弹任何文字。

### Windows

**不想装 Python：** 解压 `毛毛-Windows-独立版.zip`，直接双击 `Maomao-Pet.exe` 即可（内置 Python、PySide6 与全部帧素材）。

或者用源码版：

1. 解压整个 `毛毛-Windows.zip`（解压后得到 `Maomao-Windows` 文件夹；不要只拖出里面的文件）。
2. 先装 Python 3.9 或更新版本（python.org），安装时勾选 **Add python.exe to PATH**。
3. 双击文件夹里的 `start_maomao.bat`。第一次运行会自动用 pip 安装界面库 PySide6（需要联网，等一会儿），之后直接启动。
4. 毛毛出现在屏幕底部居中，任务栏右下角（系统托盘）出现猫图标。
5. 退出：右键毛毛 →「退出毛毛」，或托盘图标 →「退出毛毛」。

更详细的 Windows 说明见 `windows/README-Windows.txt`。

---

## 互动规则（macOS 与 Windows 一致）

| 操作 | 反应 |
|---|---|
| 左键点一下 | 撒娇打滚（一次性，播完回到舔爪子） |
| 左键连点两下 | 伸懒腰 |
| 左键连点三下 | 哈你一下，然后连击计数清零 |
| 按住拖动 | 拖到哪就停在哪，不会吸底、不会落回底部 |
| 右键 | 菜单：显示/隐藏、四个动作、自动活动、大小、自启动、关于、退出 |
| 菜单栏猫图标（macOS）/ 系统托盘猫图标（Windows） | 同样的菜单 |

### 点击计数规则

- 程序**自己数连击次数**，不用系统的 `clickCount`（系统给双击/三击的 `clickCount` 会 ≥2，会把三连击吞掉）。
- 左键松手算一次点击（按下后拖动超过 3px 的不算点击）。
- 相邻两下之间超过 **0.75 秒**就从 1 重新计数。
- 第 1 下 → 撒娇打滚；第 2 下 → 伸懒腰；第 3 下 → 哈气，随后计数清零。

### 拖动逻辑

- 左键按下时记录鼠标位置和窗口起点；松开前鼠标移动超过 **3px**（|dx|+|dy|）才算拖动，否则算点击。
- 拖动时窗口跟着鼠标走；**松手停在原地**：不做吸底、不做落回底部、没有“掉下去”的动画。
- 拖完的这一次操作不会触发点击动作。
- macOS 每次启动回到屏幕底部居中；Windows 会把最后拖动的位置存进 `%USERPROFILE%\.maomao_pet.json`，重启后只要还在屏幕内就回到那里。

### 自动活动

- 「自动活动」开着、不在拖动、不在播一次性动作时，每 **8–22 秒** 投一次。
- 结果：伸懒腰 22% / 哈气 12% / 撒娇打滚 12% / 其余 54% 什么也不做（继续舔爪子）。
- 全程原地，不会移动窗口。

### 其他行为

- **没有文字气泡**（macOS 与 Windows 都没有）。唯一的弹窗是菜单里的「关于毛毛」信息框。
- **走路暂时关闭**：横向位移、自动散步、翻转都已关闭（`Sources/App/main.swift` 里 `kWalkEnabled = false`，Windows 版同样没有走路逻辑）。等补上「往左走 / 往右走」的视频后再加回来。
- 起始位置：屏幕底部居中（macOS 取 `visibleFrame`，Windows 取 `availableGeometry`，会自动避开任务栏）。
- 大小：小 0.8 / 中 1.0 / 大 1.25，缩放时保持水平中心不动。
- 自启动：macOS 写 `~/Library/LaunchAgents/com.maomao.pet.plist`；Windows 写注册表 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 的 `MaomaoPet` 值。

---

## 素材与实现

- 视频来源：`../photos/` 里的四个去水印视频（舔爪子、躺下撒娇、毛毛伸懒腰、哈气毛毛），已裁掉首尾并去水印。
- 逐帧抠像：macOS Vision 的 `VNGenerateForegroundInstanceMaskRequest`，四段各 241 帧透明 PNG，缩放到高度 320 设计像素。
- 动作与帧率：舔爪子 30fps（循环）、撒娇打滚 33fps（一次性）、伸懒腰 36fps（一次性）、哈气 36fps（一次性），一次性播完自动回到舔爪子。
- macOS 版：原生 AppKit，无边框透明窗口，60Hz 定时器逐帧播放。
- Windows 版：PySide6（Qt6），无边框透明置顶窗口，同一套帧数据（`frames/lick` 等 ASCII 目录名），同样的规则。

## 仓库与大文件说明

GitHub 单文件上限为 100 MB，因此大体积产物不直接入库，统一放在 **GitHub Releases**：

- `毛毛-Windows-独立版.zip`（约 105 MB，含 `Maomao-Pet.exe` + `README-Windows.txt`）：Windows 免安装版，下载解压后双击 `Maomao-Pet.exe`。
- `Maomao-Pet.exe`（约 101 MB）：同上独立 exe 单文件。
- `毛毛-Windows.zip`（约 81 MB）：Windows 源码版（含 964 帧 PNG，需本机 Python 3.9+）。
- `毛毛.zip`（约 69 MB）：macOS 版 `毛毛.app` 备份。
- `maomao-frames.zip`（964 帧 PNG + `menu_icon.png`，约 69 MB）：供重新构建使用；下载后把 `frames/` 与 `menu_icon.png` 放到 `build/Resources/` 即可执行 `./build.sh` 或 `./build_windows.sh`。

仓库里只保存源码、文档、图标、构建脚本与 `.gitignore`，克隆后需从 Releases 补下帧素材才能打包。

## 源码与重新构建

```
赛博毛毛/
├── Sources/App/main.swift      # macOS 桌宠 App 本体（AppKit）
├── Sources/Cutout.swift        # 单帧抠像工具
├── Sources/CutoutBatch.swift   # 批量抠像工具
├── make_frames.py              # 抠像结果 → 桌宠帧（裁切 / 缩放 / 图标素材）
├── windows/maomao_pet.py       # Windows 兼容版（PySide6），macOS 上也能运行
├── windows/start_maomao.bat    # Windows 双击启动（自动检查/安装 PySide6）
├── windows/requirements.txt    # PySide6 依赖
├── windows/README-Windows.txt  # Windows 版说明
├── Info.plist
├── build.sh                    # 编译打包成 毛毛.app
├── build_windows.sh            # 组装 毛毛-Windows.zip
├── 毛毛.app
├── 毛毛.zip
└── 毛毛-Windows.zip
```

重新构建：

```bash
cd 赛博毛毛
./build.sh           # macOS：编译 + 打包 毛毛.app
./build_windows.sh   # Windows 兼容包：毛毛-Windows.zip
```

直接运行 Windows 版脚本（任何平台装了 PySide6 都能跑）：

```bash
python3 -m pip install PySide6
python3 windows/maomao_pet.py            # 启动
python3 windows/maomao_pet.py --selftest # 无窗口自检（帧数、连击、单次播放回舔爪子）
```

（macOS 版需要 macOS 14+ 和 Xcode Command Line Tools。新视频素材要先走一遍去水印和抠像流程，详见 `../视频处理/`。）

## 已知限制

- 抠像去掉了胡须，毛边略生硬（Vision 抠像的普遍情况）。
- 走路素材还没补：横向位移和自动散步已关闭，补充左右走视频后再开启。
- 体积约 69 MB，主要是 964 张 320px 高的 PNG。
- Windows 版需要本机有 Python 3.9+ 并第一次联网安装 PySide6；想做成独立 exe 的方法见 `windows/README-Windows.txt`（用 PyInstaller，在 Windows 上打包）。

—— 毛毛在呢。
