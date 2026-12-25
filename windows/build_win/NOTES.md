# Windows 独立 exe 交叉构建记录（macOS → Windows）

产物：`赛博毛毛/Maomao-Pet.exe`（PyInstaller onefile + windowed，约 105 MB），打包为 `赛博毛毛/毛毛-Windows-独立版.zip`。

## 实际成功的步骤

1. 在 macOS 上用 pip 下载 Windows wheel（不安装，只解包进 `winsp683/`，挂载为 wine 的 site-packages）：
   ```bash
   python3 -m pip download --no-deps --only-binary=:all: \
     --platform win_amd64 --python-version 3.11 --implementation cp \
     -i https://pypi.tuna.tsinghua.edu.cn/simple -d wheels683 \
     "PySide6-Essentials==6.8.3" "shiboken6==6.8.3" "pyinstaller==6.22.3" \
     "pyinstaller-hooks-contrib" "altgraph" "pefile" "pywin32-ctypes" "packaging"
   for w in wheels683/*.whl; do unzip -q -o "$w" -d winsp683; done
   ```
2. 镜像 `maomao-winbuild`（见 Dockerfile：debian bookworm + wine + Python 3.11.9 embeddable + xvfb）里跑 PyInstaller：
   ```bash
   docker run --rm --platform linux/amd64 \
     -v "$PWD/stage:/work" -v "$PWD/out:/out" \
     -v "$PWD/winsp683:/wineprefix/drive_c/py/Lib/site-packages" \
     maomao-winbuild bash -c 'export WINEDEBUG=-all; cd /work && \
       xvfb-run -a wine /wineprefix/drive_c/py/python.exe -m PyInstaller \
       --noconfirm --clean --onefile --windowed --name Maomao-Pet --icon maomao.ico \
       --add-data "frames;frames" --add-data "menu_icon.png;." maomao_pet.py'
   ```

## 踩过的坑

- **容器里 pip 装不上**：`wine python -m pip install` 能下载 wheel 却装不进 site-packages。改为宿主机下载 + 解包 + 挂载。
- **PySide6 6.10.3 在 wine 里加载失败**：`Qt6Core.dll` 静态导入 `icuuc.dll`（Wine 没有实现，wheel 里也不带）。改用 6.8.3 的 Qt6Core 不再依赖 icuuc.dll，`import QtWidgets` 通过。
- **PyInstaller 缺依赖**：pip 的 `--platform` 不重算环境标记，`pefile` / `pywin32-ctypes` 要手动加进下载列表。
- **wine 内重定向 stdout**：`python -m PyInstaller ... > log` 会报 `init_sys_streams: can't initialize sys standard streams / [WinError 6] Invalid handle`。改成不重定向、直接管道输出即可。
- **GUI 窗口无法在 wine/rosetta 下起窗口**（`QApplication` 构造时 wine 报 `Unable to open monitor interface to \\\\.\\DISPLAY1` 并退出码 3，连最小 QLabel 都复现），属环境限制；`--selftest`（offscreen）在 exe 内通过：`selftest ok: {'lick': 241, 'cute': 241, 'stretch': 241, 'hiss': 241}`。
