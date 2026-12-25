#!/bin/bash
# 在 maomao-winbuild 容器里执行：用 wine + Windows Python 跑 PyInstaller，产出独立 exe
set -e
rm -rf /work && mkdir -p /work && cp -r /src/windows/build_win/stage /work/stage
cd /work/stage
export WINEDEBUG=-all
xvfb-run -a wine /wineprefix/drive_c/py/python.exe -m PyInstaller \
  --noconfirm --clean --onefile --windowed \
  --name "Maomao-Pet" --icon maomao.ico \
  --add-data "frames;frames" --add-data "menu_icon.png;." \
  --distpath /work/dist --workpath /work/pyi-work --specpath /work/pyi-spec \
  maomao_pet.py > /work/build_exe.log 2>&1 || { tail -40 /work/build_exe.log; exit 1; }
tail -5 /work/build_exe.log
cp /work/dist/*.exe /out/ 2>/dev/null || true
ls -la /out
