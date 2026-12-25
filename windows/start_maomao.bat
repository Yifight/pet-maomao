@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
set "PY="
set "PYW="
where py >nul 2>nul
if not errorlevel 1 (
  set "PY=py -3"
  set "PYW=pyw -3"
) else (
  where python >nul 2>nul
  if not errorlevel 1 (
    set "PY=python"
    set "PYW=pythonw"
  )
)
if not defined PY (
  echo.
  echo  找不到 Python。请先安装 Python 3.9 或更新版本：https://www.python.org/downloads/
  echo  安装时记得勾选 "Add python.exe to PATH"，装好后再双击 start_maomao.bat。
  echo.
  pause
  exit /b 1
)
%PY% -c "import PySide6" >nul 2>nul
if errorlevel 1 (
  echo  第一次运行：正在安装界面库 PySide6（需要联网，稍等一会儿）...
  %PY% -m pip install --user -r "%~dp0requirements.txt"
  if errorlevel 1 (
    echo.
    echo  安装失败。可以手动执行： %PY% -m pip install PySide6
    pause
    exit /b 1
  )
)
start "" %PYW% "%~dp0maomao_pet.py"
endlocal
