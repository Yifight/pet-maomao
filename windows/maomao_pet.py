#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""毛毛 · 桌面宠物（Windows 兼容版，基于 PySide6）

互动规则与 macOS 原生版一致：
  · 左键连点计数（相邻两下间隔 ≤ 0.75 秒）：
      第 1 下 → 撒娇打滚，第 2 下 → 伸懒腰，第 3 下 → 哈气，随后计数清零
  · 按住拖动：移动超过 3px 视为拖动，松手停在原地（不吸底、不落回底部）；拖动不算点击
  · 右键：菜单（显示/隐藏、四个动作、自动活动、大小、开机自启动、关于、退出）
  · 自动活动：每 8–22 秒投一次；仅在未拖动且不在一次性动作时触发，且只在原地做动作
  · 没有文字气泡；走路素材补齐前不启用横向移动

启动：python maomao_pet.py   或双击 start_maomao.bat
自检：python maomao_pet.py --selftest
"""
from __future__ import annotations

import json
import os
import random
import sys
import time
from collections import OrderedDict
from pathlib import Path

try:
    from PySide6.QtCore import QPoint, QRect, Qt, QTimer
    from PySide6.QtGui import QAction, QActionGroup, QIcon, QPainter, QPixmap
    from PySide6.QtWidgets import QApplication, QMenu, QMessageBox, QSystemTrayIcon, QWidget
except ImportError:  # pragma: no cover
    sys.stderr.write("缺少 PySide6：请先执行  python -m pip install PySide6\n")
    raise SystemExit(1)

BASE_DIR = Path(__file__).resolve().parent
CONFIG_PATH = Path.home() / ".maomao_pet.json"
DESIGN_W, DESIGN_H = 301, 320          # 设计像素（2x）
DESIGN_TO_POINT = 0.5                  # 与 macOS 版一致：设计像素 × 0.5
CLIP_ORDER = ("lick", "cute", "stretch", "hiss")
CLIP_CN = {"lick": "舔爪子", "cute": "撒娇", "stretch": "伸懒腰", "hiss": "哈气"}
CLIP_TITLE = {"lick": "舔爪子", "cute": "撒娇打滚", "stretch": "伸懒腰", "hiss": "哈气"}
CLIP_FPS = {"lick": 30, "cute": 33, "stretch": 36, "hiss": 36}
CLICK_GAP = 0.75                       # 连点间隔阈值（秒）
DRAG_THRESHOLD = 3                     # 拖动位移阈值（逻辑像素，曼哈顿距离）
SIZES = (("小", 0.8), ("中", 1.0), ("大", 1.25))
AUTOSTART_KEY = "MaomaoPet"


# ---------------- 帧资源 ----------------
def find_frames_root() -> Path:
    for cand in (BASE_DIR / "frames",
                 BASE_DIR.parent / "build" / "Resources" / "frames",
                 BASE_DIR.parent / "Resources" / "frames"):
        if cand.is_dir():
            return cand
    sys.stderr.write("找不到 frames 文件夹（应为 frames/lick、frames/cute、frames/stretch、frames/hiss）\n")
    raise SystemExit(1)


class FrameStore:
    def __init__(self, root: Path, cache_limit: int = 120):
        self.root = root
        self.cache_limit = cache_limit
        self._cache: "OrderedDict[tuple[str, int], QPixmap]" = OrderedDict()
        self._dirs: dict[str, Path | None] = {}
        self._counts: dict[str, int] = {}

    def clip_dir(self, clip: str) -> Path | None:
        if clip not in self._dirs:
            found = None
            for name in (clip, CLIP_CN[clip]):          # 兼容 ASCII 与中文文件夹名
                cand = self.root / name
                if cand.is_dir():
                    found = cand
                    break
            self._dirs[clip] = found
        return self._dirs[clip]

    def count(self, clip: str) -> int:
        if clip not in self._counts:
            d = self.clip_dir(clip)
            n = 0
            if d is not None:
                n = sum(1 for p in d.iterdir() if p.name.startswith("f_") and p.suffix.lower() == ".png")
            self._counts[clip] = n
        return self._counts[clip]

    def pixmap(self, clip: str, index: int) -> QPixmap:
        key = (clip, index)
        pm = self._cache.get(key)
        if pm is not None:
            self._cache.move_to_end(key)
            return pm
        d = self.clip_dir(clip)
        if d is None:
            return QPixmap()
        pm = QPixmap(str(d / f"f_{index:04d}.png"))
        self._cache[key] = pm
        while len(self._cache) > self.cache_limit:
            self._cache.popitem(last=False)
        return pm


# ---------------- 开机自启动（Windows 注册表） ----------------
def autostart_enabled() -> bool:
    if sys.platform != "win32":
        return False
    import winreg
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Run") as k:
            winreg.QueryValueEx(k, AUTOSTART_KEY)
            return True
    except OSError:
        return False


def set_autostart(on: bool) -> None:
    if sys.platform != "win32":
        return
    import winreg
    run_key = r"Software\Microsoft\Windows\CurrentVersion\Run"
    try:
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, run_key) as k:
            if on:
                if getattr(sys, "frozen", False):
                    cmd = f'"{sys.executable}"'
                else:
                    exe = sys.executable
                    if exe.lower().endswith("python.exe"):
                        cand = Path(exe).with_name("pythonw.exe")
                        if cand.exists():
                            exe = str(cand)
                    cmd = f'"{exe}" "{Path(__file__).resolve()}"'
                winreg.SetValueEx(k, AUTOSTART_KEY, 0, winreg.REG_SZ, cmd)
            else:
                try:
                    winreg.DeleteValue(k, AUTOSTART_KEY)
                except FileNotFoundError:
                    pass
    except OSError as exc:  # pragma: no cover
        sys.stderr.write(f"设置开机自启动失败：{exc}\n")


# ---------------- 桌宠窗口 ----------------
class PetWidget(QWidget):
    def __init__(self, store: FrameStore):
        super().__init__()
        self.store = store
        flags = Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
        if sys.platform == "win32":
            flags |= Qt.WindowDoesNotAcceptFocus
        self.setWindowFlags(flags)
        self.setAttribute(Qt.WA_TranslucentBackground, True)
        self.setAttribute(Qt.WA_ShowWithoutActivating, True)

        self.scale = 1.0
        self.auto_enabled = True
        self.clip = "lick"
        self.frame_i = 0
        self.one_shot = False
        self.next_frame = 0.0
        self.dragging = False
        self.drag_moved = False
        self.press_global = QPoint()
        self.press_origin = QPoint()
        self.last_click = 0.0
        self.rapid = 0
        self.tray: QSystemTrayIcon | None = None
        self.tray_menu: QMenu | None = None
        self._saved_pos = None

        self.tick_timer = QTimer(self)
        self.tick_timer.setInterval(16)
        self.tick_timer.timeout.connect(self.tick)
        self.auto_timer = QTimer(self)
        self.auto_timer.setSingleShot(True)
        self.auto_timer.timeout.connect(self.auto_tick)

    # ---------- 配置 ----------
    def load_config(self) -> None:
        data = {}
        try:
            loaded = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                data = loaded
        except Exception:
            pass
        s = data.get("scale", 1.0)
        try:
            s = float(s)
        except (TypeError, ValueError):
            s = 1.0
        self.scale = s if 0.5 <= s <= 2.0 else 1.0
        self.auto_enabled = bool(data.get("auto", True))
        pos = data.get("pos")
        self._saved_pos = pos if isinstance(pos, list) and len(pos) == 2 else None

    def save_config(self) -> None:
        data = {"scale": self.scale, "auto": self.auto_enabled,
                "pos": [int(self.x()), int(self.y())]}
        try:
            CONFIG_PATH.write_text(json.dumps(data), encoding="utf-8")
        except Exception:
            pass

    def window_size(self) -> tuple[int, int]:
        return (max(1, round(DESIGN_W * DESIGN_TO_POINT * self.scale)),
                max(1, round(DESIGN_H * DESIGN_TO_POINT * self.scale)))

    def place_initially(self) -> None:
        w, h = self.window_size()
        self.setFixedSize(w, h)
        pos = None
        if self._saved_pos:
            x, y = int(self._saved_pos[0]), int(self._saved_pos[1])
            rect = QRect(x, y, w, h)
            for scr in QApplication.screens():
                if scr.availableGeometry().intersects(rect):
                    pos = QPoint(x, y)
                    break
        if pos is None:
            geo = QApplication.primaryScreen().availableGeometry()
            pos = QPoint(geo.x() + (geo.width() - w) // 2, geo.y() + geo.height() - h - 2)
        self.move(pos)

    # ---------- 动画 ----------
    def play(self, clip: str, one_shot: bool) -> None:
        if self.store.count(clip) == 0:
            return
        self.clip = clip
        self.one_shot = one_shot
        self.frame_i = 0
        self.next_frame = time.monotonic() + 1.0 / CLIP_FPS[clip]
        self.update()

    def advance(self) -> None:
        n = self.store.count(self.clip)
        if n == 0:
            return
        self.frame_i += 1
        if self.frame_i >= n:
            if self.one_shot:            # 一次性动作播完 → 回到舔爪子循环
                self.play("lick", False)
                return
            self.frame_i = 0
        self.update()

    def tick(self) -> None:
        now = time.monotonic()
        if not self.dragging and now >= self.next_frame:
            self.advance()
            self.next_frame = now + 1.0 / CLIP_FPS[self.clip]

    def paintEvent(self, event) -> None:
        painter = QPainter(self)
        painter.setRenderHint(QPainter.SmoothPixmapTransform, True)
        pm = self.store.pixmap(self.clip, self.frame_i)
        if pm.isNull():
            return
        h = self.height()
        w = max(1, round(pm.width() * h / pm.height()))
        x = (self.width() - w) // 2
        painter.drawPixmap(QRect(x, 0, w, h), pm, pm.rect())

    # ---------- 鼠标：点击计数 + 拖动 ----------
    def mousePressEvent(self, ev) -> None:
        if ev.button() == Qt.LeftButton:
            self.dragging = True
            self.drag_moved = False
            self.press_global = ev.globalPosition().toPoint()
            self.press_origin = self.pos()
            ev.accept()
        elif ev.button() == Qt.RightButton:
            self.show_context_menu(ev.globalPosition().toPoint())
            ev.accept()
        else:
            super().mousePressEvent(ev)

    def mouseMoveEvent(self, ev) -> None:
        if self.dragging:
            delta = ev.globalPosition().toPoint() - self.press_global
            if abs(delta.x()) + abs(delta.y()) > DRAG_THRESHOLD:
                self.drag_moved = True
            self.move(self.press_origin + delta)
            ev.accept()

    def mouseReleaseEvent(self, ev) -> None:
        if ev.button() == Qt.LeftButton and self.dragging:
            self.dragging = False
            if self.drag_moved:
                # 拖到哪就停在哪：不吸底、不落回底部
                self.save_config()
                return
            self.register_click()
            ev.accept()

    def register_click(self) -> None:
        now = time.monotonic()
        if now - self.last_click > CLICK_GAP:
            self.rapid = 0
        self.rapid += 1
        self.last_click = now
        if self.rapid >= 3:
            self.rapid = 0
            self.last_click = 0.0
            self.play("hiss", True)
        elif self.rapid == 2:
            self.play("stretch", True)
        else:
            self.play("cute", True)

    # ---------- 自动活动 ----------
    def schedule_auto(self) -> None:
        self.auto_timer.start(random.randint(8000, 22000))

    def auto_tick(self) -> None:
        self.schedule_auto()
        if not self.auto_enabled or self.dragging or self.one_shot:
            return
        r = random.random()
        if r < 0.62:                       # 22%
            self.play("stretch", True)
        elif r < 0.74:                     # 12%
            self.play("hiss", True)
        elif r < 0.86:                     # 12%
            self.play("cute", True)
        # 其余 54%：什么也不做，继续舔爪子

    # ---------- 大小 ----------
    def apply_scale(self, s: float) -> None:
        mid_x = self.x() + self.width() / 2
        self.scale = s
        w, h = self.window_size()
        self.setFixedSize(w, h)
        self.move(round(mid_x - w / 2), self.y())
        self.save_config()
        self.update()

    # ---------- 菜单 ----------
    def fill_menu(self, menu: QMenu) -> None:
        menu.clear()
        act = QAction("隐藏毛毛" if self.isVisible() else "显示毛毛", menu)
        act.triggered.connect(self.toggle_visibility)
        menu.addAction(act)
        menu.addSeparator()
        for c in CLIP_ORDER:
            a = QAction(CLIP_TITLE[c], menu)
            a.triggered.connect(lambda checked=False, cc=c: self.play(cc, cc != "lick"))
            menu.addAction(a)
        menu.addSeparator()
        a_auto = QAction("自动活动", menu)
        a_auto.setCheckable(True)
        a_auto.setChecked(self.auto_enabled)
        a_auto.triggered.connect(self.toggle_auto)
        menu.addAction(a_auto)
        menu.addSeparator()
        size_menu = menu.addMenu("大小")
        group = QActionGroup(size_menu)
        group.setExclusive(True)
        for title, s in SIZES:
            a = QAction(title, size_menu)
            a.setCheckable(True)
            a.setChecked(abs(self.scale - s) < 0.01)
            a.triggered.connect(lambda checked=False, ss=s: self.apply_scale(ss))
            group.addAction(a)
            size_menu.addAction(a)
        if sys.platform == "win32":
            a_login = QAction("开机自启动", menu)
            a_login.setCheckable(True)
            a_login.setChecked(autostart_enabled())
            a_login.triggered.connect(lambda checked: set_autostart(bool(checked)))
            menu.addAction(a_login)
        menu.addSeparator()
        a_about = QAction("关于毛毛", menu)
        a_about.triggered.connect(self.show_about)
        menu.addAction(a_about)
        a_quit = QAction("退出毛毛", menu)
        a_quit.triggered.connect(self.quit_app)
        menu.addAction(a_quit)
        menu.addSeparator()

    def show_context_menu(self, global_pos: QPoint) -> None:
        menu = QMenu(self)
        self.fill_menu(menu)
        menu.exec(global_pos)

    def show_about(self) -> None:
        QMessageBox.information(None, "毛毛",
                                "毛毛永远陪着你。\n\n用毛毛的视频做的逐帧抠像桌面宠物。\n"
                                "左键摸摸、双击伸懒腰、连点三下哈气、右键菜单。")

    def toggle_visibility(self) -> None:
        if self.isVisible():
            self.hide()
        else:
            self.show()

    def toggle_auto(self) -> None:
        self.auto_enabled = not self.auto_enabled
        self.save_config()

    def quit_app(self) -> None:
        self.save_config()
        if self.tray:
            self.tray.hide()
        QApplication.quit()

    # ---------- 托盘图标 ----------
    def setup_tray(self) -> None:
        if not QSystemTrayIcon.isSystemTrayAvailable():
            return
        icon = QIcon()
        for cand in (self.store.root.parent / "menu_icon.png",
                     BASE_DIR / "menu_icon.png",
                     BASE_DIR.parent / "build" / "Resources" / "menu_icon.png"):
            if cand.exists():
                icon = QIcon(str(cand))
                break
        if icon.isNull():
            pm = self.store.pixmap("lick", 0)
            if not pm.isNull():
                icon = QIcon(pm)
        self.tray = QSystemTrayIcon(icon, self)
        self.tray.setToolTip("毛毛")
        self.tray_menu = QMenu()
        self.tray_menu.aboutToShow.connect(lambda: self.fill_menu(self.tray_menu))
        self.tray.setContextMenu(self.tray_menu)
        self.tray.activated.connect(self.tray_activated)
        self.tray.show()

    def tray_activated(self, reason) -> None:
        if reason == QSystemTrayIcon.ActivationReason.DoubleClick:
            self.toggle_visibility()

    # ---------- 启动 ----------
    def start(self) -> None:
        self.load_config()
        self.place_initially()
        self.show()
        self.setup_tray()
        self.play("lick", False)
        self.schedule_auto()
        self.tick_timer.start()


# ---------------- 自检 ----------------
def run_selftest(w: PetWidget) -> int:
    counts = {c: w.store.count(c) for c in CLIP_ORDER}
    assert all(counts.values()), f"缺少帧: {counts}"
    w.next_frame = 0.0
    w.clip, w.frame_i = "lick", 0
    w.tick()
    assert w.frame_i == 1, w.frame_i
    w.last_click = 0.0
    w.register_click()
    assert w.clip == "cute" and w.one_shot and w.rapid == 1
    w.register_click()
    assert w.clip == "stretch" and w.one_shot and w.rapid == 2
    w.register_click()
    assert w.clip == "hiss" and w.one_shot and w.rapid == 0
    w.play("stretch", True)
    for _ in range(counts["stretch"] + 2):
        w.advance()
    assert w.clip == "lick" and not w.one_shot
    # 间隔超过 0.75 秒重新计数
    w.last_click, w.rapid = time.monotonic() - 5.0, 2
    w.register_click()
    assert w.rapid == 1 and w.clip == "cute"
    print("selftest ok:", counts)
    return 0


def main() -> int:
    selftest = "--selftest" in sys.argv
    if selftest:
        os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
        sys.argv = [a for a in sys.argv if a != "--selftest"]
    app = QApplication(sys.argv)
    app.setApplicationName("毛毛")
    app.setQuitOnLastWindowClosed(False)
    store = FrameStore(find_frames_root())
    missing = [c for c in CLIP_ORDER if store.count(c) == 0]
    if missing:
        sys.stderr.write("缺少帧：" + "、".join(missing) + "\n")
        return 1
    w = PetWidget(store)
    if selftest:
        return run_selftest(w)
    w.start()
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
