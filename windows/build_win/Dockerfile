# 在 macOS 上用 Docker（linux/amd64 + wine）交叉构建 Windows 独立 exe
FROM --platform=linux/amd64 debian:bookworm-slim
ENV DEBIAN_FRONTEND=noninteractive WINEDEBUG=-all WINEPREFIX=/wineprefix WINEARCH=win64
RUN sed -i 's|http://deb.debian.org|http://mirrors.tuna.tsinghua.edu.cn|g; s|http://security.debian.org|http://mirrors.tuna.tsinghua.edu.cn|g' /etc/apt/sources.list.d/debian.sources \
 && dpkg --add-architecture i386 \
 && apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates wget curl unzip xvfb xauth wine wine64 wine32 fonts-wine \
 && rm -rf /var/lib/apt/lists/*
RUN mkdir -p /wineprefix/drive_c/py && cd /wineprefix/drive_c/py \
 && (wget -q https://www.python.org/ftp/python/3.11.9/python-3.11.9-embed-amd64.zip -O py.zip \
     || wget -q https://mirrors.huaweicloud.com/python/3.11.9/python-3.11.9-embed-amd64.zip -O py.zip) \
 && unzip -q py.zip && rm py.zip \
 && sed -i 's/^#import site/import site/' python311._pth
RUN cd /wineprefix/drive_c/py \
 && xvfb-run -a wineboot --init || true \
 && xvfb-run -a wine python.exe -V \
 && wget -q https://bootstrap.pypa.io/get-pip.py -O get-pip.py \
 && xvfb-run -a wine python.exe get-pip.py -i https://pypi.tuna.tsinghua.edu.cn/simple 2>&1 | tail -2 \
 && xvfb-run -a wine python.exe -m pip install --disable-pip-version-check -i https://pypi.tuna.tsinghua.edu.cn/simple "PySide6==6.8.3" "pyinstaller>=6.10" 2>&1 | tail -2
