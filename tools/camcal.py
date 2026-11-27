#!/usr/bin/env python3
"""Calibración de color del teclado con una cámara.

Muestra patrones en el teclado (modo directo), los fotografía y mide cómo se ven.
Requiere: cámara fija apuntando al teclado, con exposición y balance de blancos
manuales; habitación a oscuras; Keyglow cerrada.

    .venv/bin/python tools/camcal.py shot NOMBRE          # foto del estado actual
    .venv/bin/python tools/camcal.py geometry             # ubica las teclas en la imagen
    .venv/bin/python tools/camcal.py measure              # mide la respuesta de los LEDs
    .venv/bin/python tools/camcal.py fit                  # calcula la corrección
"""
import ctypes
import json
import subprocess
import sys
import threading
import time
from pathlib import Path

import hid
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WORK = Path("/private/tmp/keyglow-camcal")
WORK.mkdir(parents=True, exist_ok=True)
CAMERA = "0"  # índice de ffmpeg/avfoundation (Logitech BRIO)

sys.path.insert(0, str(ROOT / "tools"))
import probe  # noqa: E402

# --- Layout: centro de cada tecla en unidades (sale del layout de la app) -----------------
# Generado con: swift - (ver dump_layout en este archivo) para no duplicar la geometría.
LAYOUT_JSON = WORK / "layout.json"


def load_layout():
    if not LAYOUT_JSON.exists():
        src = r'''
import Foundation
let keys = AlloyFPSLayout.keys.map { k -> [String: Any] in
    ["id": Int(k.id), "label": k.label, "x": Double(k.frame.midX), "y": Double(k.frame.midY),
     "w": Double(k.frame.width), "h": Double(k.frame.height), "row": k.row]
}
let names = AlloyFPSLayout.keyNames.mapValues { Int($0) }
var themes: [String: [String: [Int]]] = [:]
let dir = URL(fileURLWithPath: CommandLine.arguments[2])
for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
    let t = try! JSONDecoder().decode(Theme.self, from: Data(contentsOf: f))
    themes[f.deletingPathExtension().lastPathComponent] = Dictionary(uniqueKeysWithValues:
        try! t.colors().map { (String($0.key), [Int($0.value.r), Int($0.value.g), Int($0.value.b)]) })
}
let data = try! JSONSerialization.data(withJSONObject: ["keys": keys, "names": names, "themes": themes])
FileManager.default.createFile(atPath: CommandLine.arguments[1], contents: data)
'''
        main = WORK / "main.swift"
        main.write_text(src)
        exe = WORK / "dump_layout"
        lib = ROOT / "Sources/AlloyFPSKit"
        subprocess.run(["swiftc", "-O", str(lib / "RGB.swift"), str(lib / "KeyboardLayout.swift"),
                        str(lib / "Theme.swift"), str(main), "-o", str(exe)], check=True)
        subprocess.run([str(exe), str(LAYOUT_JSON), str(ROOT / "Themes")], check=True)
    return json.loads(LAYOUT_JSON.read_text())


# --- Teclado: modo directo sostenido ------------------------------------------------------
class Keyboard:
    def __init__(self):
        ctypes.CDLL(hid.__file__).hid_darwin_set_open_exclusive(0)
        self.dev = probe.open_device()
        self.frame = None
        self.all_keys = [k["id"] for k in load_layout()["keys"]]
        self.lock = threading.Lock()
        self.alive = True
        threading.Thread(target=self._keepalive, daemon=True).start()

    def show(self, colors: dict):
        """colors: offset -> (r, g, b) en valores crudos 0–255 (sin corrección).
        Las teclas no indicadas quedan apagadas (y se sostiene igual: si no, el
        teclado vuelve a su perfil a los dos segundos)."""
        with self.lock:
            self.frame = {off: (0, 0, 0) for off in self.all_keys}
            self.frame.update(colors)
            self._send()

    def _send(self):
        for ch in (1, 2, 3):
            buf = probe.packet(0x16, ch, 0xA0)
            for off, c in self.frame.items():
                buf[off] = c[ch - 1]
            probe.send(self.dev, buf)
            time.sleep(0.004)

    def _keepalive(self):
        while self.alive:
            time.sleep(0.3)
            with self.lock:
                if self.frame is not None:
                    self._send()

    def close(self):
        """Sale del modo directo: vuelve al perfil activo."""
        self.alive = False
        time.sleep(0.4)  # dejar que el hilo de reenvío termine
        with self.lock:
            try:
                probe.send(self.dev, probe.packet(0x81, 1)); time.sleep(0.08)
                active = bytes(self.dev.get_feature_report(7, 264))[2] or 1
                probe.select_profile(self.dev, active)
            finally:
                self.dev.close()


W, H = 1920, 1080


def capture(name: str, settle: float = 0.6, frames: int = 1) -> np.ndarray:
    """Foto de la cámara. Con `frames` > 1 promedia varios cuadros de video: los LEDs
    parpadean (PWM y barrido por filas) y una sola foto los corta en distintos momentos."""
    time.sleep(settle)
    proc = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "avfoundation",
                           "-framerate", "30", "-video_size", f"{W}x{H}", "-i", CAMERA,
                           "-ss", "0.8", "-frames:v", str(frames), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                          check=True, capture_output=True)
    data = np.frombuffer(proc.stdout, dtype=np.uint8)
    n = len(data) // (W * H * 3)
    lut = srgb_to_linear(np.arange(256)).astype(np.float32)
    acc = np.zeros((H, W, 3), dtype=np.float32)
    for f in data[: n * W * H * 3].reshape(n, H, W, 3):
        acc += lut[f]
    img = linear_to_srgb(acc / n)  # promedio en luz lineal, devuelto en sRGB 0–255
    Image.fromarray(img.round().clip(0, 255).astype(np.uint8)).save(WORK / f"{name}.png")
    return img


def linear_to_srgb(v):
    v = np.clip(np.asarray(v, dtype=np.float64), 0, 1)
    return 255.0 * np.where(v <= 0.0031308, v * 12.92, 1.055 * v ** (1 / 2.4) - 0.055)


def srgb_to_linear(v):
    v = np.asarray(v, dtype=np.float64) / 255.0
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


# --- Geometría ----------------------------------------------------------------------------
ANCHORS = ["esc", "f4", "f9", "pause", "grave", "backspace", "home", "numlock", "num-",
           "caps", "nonushash", "num4", "lshift", "rshift", "up", "num1", "numenter",
           "lctrl", "space", "rctrl", "left", "right", "num0", "num."]


def homography(src, dst):
    a = []
    for (x, y), (u, v) in zip(src, dst):
        a.append([-x, -y, -1, 0, 0, 0, u * x, u * y, u])
        a.append([0, 0, 0, -x, -y, -1, v * x, v * y, v])
    _, _, vt = np.linalg.svd(np.asarray(a))
    h = vt[-1].reshape(3, 3)
    return h / h[2, 2]


def project(h, pts):
    pts = np.asarray(pts, dtype=np.float64)
    p = np.c_[pts, np.ones(len(pts))] @ h.T
    return p[:, :2] / p[:, 2:3]


def cmd_geometry(kb, layout):
    names = layout["names"]
    by_id = {k["id"]: k for k in layout["keys"]}
    kb.show({})
    dark = capture("geo-dark", settle=1.0)
    src, dst = [], []
    for name in ANCHORS:
        off = names[name]
        kb.show({off: (255, 255, 255)})
        img = capture(f"geo-{name}")
        diff = np.clip(img - dark, 0, None).sum(axis=2)
        thr = diff.max() * 0.5
        ys, xs = np.nonzero(diff > thr)
        if len(xs) < 20:
            print(f"  {name}: no se detectó (máx {diff.max():.0f})")
            continue
        w = diff[ys, xs]
        cx, cy = (xs * w).sum() / w.sum(), (ys * w).sum() / w.sum()
        k = by_id[off]
        src.append((k["x"], k["y"]))
        dst.append((cx, cy))
        print(f"  {name:10s} → ({cx:6.0f}, {cy:6.0f})  píxeles={len(xs)}")
    kb.show({})
    h = homography(src, dst)
    err = np.linalg.norm(project(h, src) - np.asarray(dst), axis=1)
    print(f"Homografía con {len(src)} teclas · error medio {err.mean():.1f}px · máximo {err.max():.1f}px")
    (WORK / "geometry.json").write_text(json.dumps({"h": h.tolist(), "anchors": len(src),
                                                    "error_mean": err.mean(), "error_max": err.max()}))
    # Verificación: todas las teclas en blanco tenue, con los centros calculados encima.
    from PIL import ImageDraw
    kb.show({k["id"]: (40, 40, 40) for k in layout["keys"]})
    capture("geo-all")
    kb.show({})
    img = Image.open(WORK / "geo-all.png").convert("RGB")
    d = ImageDraw.Draw(img)
    for (x, y) in project(h, [(k["x"], k["y"]) for k in layout["keys"]]):
        d.ellipse([x - 7, y - 7, x + 7, y + 7], outline=(0, 255, 0), width=3)
    img.save(WORK / "geometry-check.png")
    print(f"Verificación: {WORK / 'geometry-check.png'}")


# --- Muestreo -----------------------------------------------------------------------------
def key_light(img, h, layout, frac=0.75, top=0.15):
    """Color de la luz de cada tecla: promedio (lineal) del `top` más brillante de los
    píxeles dentro de la tecla. Así se mide la leyenda iluminada y no el plástico oscuro."""
    lin = srgb_to_linear(img)
    lum = lin @ np.array([0.2126, 0.7152, 0.0722])
    out = {}
    for k in layout["keys"]:
        hw, hh = 0.5 * frac * min(k["w"], 1.0), 0.5 * frac * min(k["h"], 1.0)
        corners = project(h, [(k["x"] - hw, k["y"] - hh), (k["x"] + hw, k["y"] + hh),
                              (k["x"] - hw, k["y"] + hh), (k["x"] + hw, k["y"] - hh)])
        x0, y0 = np.floor(corners.min(axis=0)).astype(int)
        x1, y1 = np.ceil(corners.max(axis=0)).astype(int)
        y0, x0 = max(0, y0), max(0, x0)
        patch, pl = lin[y0:y1, x0:x1].reshape(-1, 3), lum[y0:y1, x0:x1].ravel()
        if pl.size == 0:
            continue
        n = max(5, int(pl.size * top))
        idx = np.argpartition(pl, -n)[-n:]
        out[k["id"]] = patch[idx].mean(axis=0)
    return out


def key_samples(img, h, layout, frac=0.35):
    """Promedio (lineal) en una caja centrada en cada tecla."""
    out = {}
    lin = srgb_to_linear(img)
    for k in layout["keys"]:
        hw, hh = 0.5 * frac, 0.5 * frac  # en unidades, sobre el centro (1u de ancho)
        corners = project(h, [(k["x"] - hw, k["y"] - hh), (k["x"] + hw, k["y"] + hh)])
        x0, y0 = np.floor(corners.min(axis=0)).astype(int)
        x1, y1 = np.ceil(corners.max(axis=0)).astype(int)
        patch = lin[max(0, y0):y1, max(0, x0):x1]
        raw = img[max(0, y0):y1, max(0, x0):x1]
        if patch.size == 0:
            continue
        out[k["id"]] = {"lin": patch.reshape(-1, 3).mean(axis=0).tolist(),
                        "clip": float((raw.reshape(-1, 3) >= 250).any(axis=1).mean())}
    return out


# --- Corrección de color a probar -----------------------------------------------------------
def correct(rgb, mode):
    """Convierte un color de pantalla (sRGB 0–255) a valores para los LEDs."""
    v = np.asarray(rgb, dtype=np.float64) / 255.0
    if mode == "none":
        out = v
    elif mode.startswith("vgamma"):             # curva solo sobre el brillo, conserva el tono: "vgamma2.2"
        g = float(mode[6:] or 2.2)
        m = v.max()
        out = v * (m ** (g - 1)) if m > 0 else v
    elif mode == "gamma":                       # lo que hace hoy la app
        out = v ** 2.2
    elif mode.startswith("gamma+"):             # gamma + ajustes por canal: "gamma+b0.8+bg1.0"
        out = v ** 2.2
        for part in mode.split("+")[1:]:
            ch, val = part[0], float(part[1:].lstrip("g")) if not part[1:].startswith("g") else None
            if part[1] == "g":                  # exponente propio para un canal: "bg0.5" → azul**0.5
                idx = "rgb".index(ch)
                out[idx] = out[idx] ** float(part[2:])
            else:                               # ganancia: "b0.8" → azul × 0.8
                out["rgb".index(ch)] *= float(part[1:])
    else:
        raise ValueError(mode)
    return tuple(int(round(x)) for x in np.clip(out, 0, 1) * 255)


def cmd_theme(kb, layout, name, mode, label=None):
    colors = layout["themes"][name]
    kb.show({int(k): correct(c, mode) for k, c in colors.items()})
    img = capture(f"t-{label or name + '-' + mode}", frames=10)
    print(f"{WORK / ('t-' + (label or name + '-' + mode) + '.png')} · máx {img.max():.0f}")


LEVELS = [32, 64, 96, 128, 192, 255]


def test_colors():
    """Colores de prueba: rampas de cada primario, blancos y secundarios."""
    tests = [("off", (0, 0, 0))]
    for name, mask in (("R", (1, 0, 0)), ("G", (0, 1, 0)), ("B", (0, 0, 1)), ("W", (1, 1, 1))):
        for v in (LEVELS if name != "W" else [64, 128, 255]):
            tests.append((f"{name}{v}", tuple(m * v for m in mask)))
    tests += [("Y255", (255, 255, 0)), ("C255", (0, 255, 255)), ("M255", (255, 0, 255))]
    return tests


def cmd_measure(kb, layout):
    h = np.asarray(json.loads((WORK / "geometry.json").read_text())["h"])
    results = {}
    for name, color in test_colors():
        kb.show({k["id"]: color for k in layout["keys"]})
        img = capture(f"m-{name}", frames=20)
        samples = key_samples(img, h, layout)
        lin = np.asarray([v["lin"] for v in samples.values()])
        clip = np.mean([v["clip"] for v in samples.values()])
        results[name] = {"led": color, "keys": {str(k): v["lin"] for k, v in samples.items()}}
        print(f"  {name:5s} led={color} → cámara lineal media {np.round(lin.mean(axis=0), 4)} · saturado {clip:.1%}")
    kb.show({})
    (WORK / "measure.json").write_text(json.dumps(results))
    print(f"Guardado en {WORK / 'measure.json'}")


def cmd_shot(kb, layout, name):
    img = capture(name, settle=0.2)
    print(f"{WORK / (name + '.png')} · máx {img.max():.0f}")


def main():
    cmd = sys.argv[1]
    layout = load_layout()
    kb = Keyboard()
    try:
        if cmd == "shot":
            cmd_shot(kb, layout, sys.argv[2] if len(sys.argv) > 2 else "shot")
        elif cmd == "geometry":
            cmd_geometry(kb, layout)
        elif cmd == "measure":
            cmd_measure(kb, layout)
        elif cmd == "theme":  # theme NOMBRE MODO [MODO…]
            for mode in sys.argv[3:]:
                cmd_theme(kb, layout, sys.argv[2], mode)
        else:
            sys.exit(f"Comando desconocido: {cmd}")
    finally:
        kb.close()


if __name__ == "__main__":
    main()
