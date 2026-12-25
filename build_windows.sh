#!/bin/bash
# 组装 Windows / 跨平台兼容版：毛毛-Windows.zip（解压双击 start_maomao.bat）
set -e
cd "$(dirname "$0")"
OUT="build-win/Maomao-Windows"
rm -rf build-win
mkdir -p "$OUT/frames"
# 帧：中文目录 → ASCII 目录名（压缩包内全部 ASCII 文件名，Windows 上最稳）
for pair in "lick:舔爪子" "cute:撒娇" "stretch:伸懒腰" "hiss:哈气"; do
  ascii="${pair%%:*}"; cn="${pair##*:}"
  cp -R "build/Resources/frames/$cn" "$OUT/frames/$ascii"
done
cp windows/maomao_pet.py windows/start_maomao.bat windows/requirements.txt windows/README-Windows.txt "$OUT/"
cp build/Resources/menu_icon.png "$OUT/"
rm -f 毛毛-Windows.zip
( cd build-win && zip -rq -X ../毛毛-Windows.zip Maomao-Windows )
rm -rf build-win
echo "built 毛毛-Windows.zip"
