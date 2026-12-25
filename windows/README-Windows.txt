毛毛 · 桌面宠物（Windows 兼容版）
=====================================

零、独立 exe（推荐，不用装 Python）
解压 毛毛-Windows-独立版.zip，直接双击 Maomao-Pet.exe。第一次启动会先解压几秒，
之后就会出现在屏幕底部居中。内置了 Python、PySide6 和全部 964 帧素材。
（如果 Windows 弹出“Windows 已保护你的电脑”，点“更多信息 → 仍要运行”。）

一、源码方式运行
1. 先安装 Python 3.9 或更新版本：https://www.python.org/downloads/
   安装时勾选 "Add python.exe to PATH"。
2. 解压整个文件夹（不要只拖出 exe），双击 start_maomao.bat。
3. 第一次运行会自动用 pip 安装界面库 PySide6（需要联网，等一会儿）。
   之后每次双击就会直接出现毛毛，窗口会待在屏幕底部居中。
4. 退出：右键毛毛 → 「退出毛毛」，或点系统托盘（任务栏右下角）的毛毛图标 → 「退出毛毛」。

二、互动规则（与 macOS 版一致）
· 左键单击        → 撒娇打滚（一次性，播完回到舔爪子）
· 左键连点两下    → 伸懒腰（相邻两下间隔 ≤ 0.75 秒）
· 左键连点三下    → 哈气（相邻两下间隔 ≤ 0.75 秒），随后连击计数清零
· 按住拖动        → 移动超过 3px 才算拖动；松手停在原地，不吸底、不落回底部；拖动不会触发点击动作
· 右键            → 菜单：显示/隐藏、四个动作、自动活动开关、大小（小 0.8 / 中 1.0 / 大 1.25）、
                    开机自启动、关于毛毛、退出毛毛
· 自动活动        → 每 8–22 秒触发一次；只在未拖动、不在一次性动作时触发；
                    伸懒腰 22% / 哈气 12% / 撒娇打滚 12% / 其余 54% 什么也不做（继续舔爪子）
· 全程原地做动作，不横向移动（走路素材补齐前不启用走路）；没有文字气泡

三、设置与位置
配置保存在 %USERPROFILE%\.maomao_pet.json（大小、自动活动开关、最后拖动位置）。
重启后会回到上次拖到的位置（只要该位置还在屏幕内）。
开机自启动写在注册表 HKCU\Software\Microsoft\Windows\CurrentVersion\Run 的 "MaomaoPet" 值。

四、文件说明
maomao_pet.py      桌宠本体
start_maomao.bat   双击启动（自动检查/安装 PySide6）
requirements.txt   界面库依赖（PySide6）
frames\            四段动作的逐帧抠像 PNG（lick / cute / stretch / hiss 各 241 帧，共 964 帧）
menu_icon.png      托盘图标

五、想自己重新打包独立 exe（可选）
在 Windows 上安装 PyInstaller 后在文件夹里执行：
    python -m pip install "PySide6==6.8.3" pyinstaller
    python -m PyInstaller -F -w -n Maomao-Pet --icon maomao.ico --add-data "frames;frames" --add-data "menu_icon.png;." maomao_pet.py
生成的文件在 dist\Maomao-Pet.exe。
说明：PySide6 6.10 的 Qt6Core 在 Windows 上依赖系统的 icuuc.dll，部分环境会加载失败，
所以这里固定用 6.8.3（功能一样）。

六、排查
· 双击没反应：在文件夹空白处 Shift+右键 → “在此处打开 PowerShell 窗口”，执行 python maomao_pet.py 看报错
· 提示找不到 frames：确认 frames 文件夹和 maomao_pet.py 在同一目录
· 自检：python maomao_pet.py --selftest
