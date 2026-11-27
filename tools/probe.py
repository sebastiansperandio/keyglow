#!/usr/bin/env python3
"""Herramienta de exploración del protocolo del HyperX Alloy FPS RGB.

Uso (desde la raíz del repo):
    .venv/bin/python tools/probe.py read
    .venv/bin/python tools/probe.py direct 255 0 0
    .venv/bin/python tools/probe.py profile-color 0 255 0 --profile 1
    .venv/bin/python tools/probe.py select-profile 1

Protocolo: ver docs/PROTOCOL.md.
Todos los paquetes son feature reports de 264 bytes con report ID 0x07
enviados a la interfaz 2 (usage page 0xFF01).
"""
import argparse
import json
import sys
import time
from pathlib import Path

import hid

VID = 0x0951
PID = 0x16DC
REPORT_ID = 0x07
REPORT_LEN = 264

PKT_SELECT_PROFILE = 0x01
PKT_SET_EFFECT = 0x02
PKT_SET_COLOR = 0x06
PKT_DIRECT = 0x16

CH_RED, CH_GREEN, CH_BLUE = 0x01, 0x02, 0x03

# Offsets de los 105 LEDs, obtenidos con tools/calibrate.swift.
_CALIBRATION = Path(__file__).resolve().parent.parent / "calibration" / "fps-rgb-leds.json"
KEY_OFFSETS = [
    e["offset"] for e in json.loads(_CALIBRATION.read_text())["entries"]
    if e["packet"] == "main" and e["result"] in ("key", "nohid")
]
NUM_LEDS = len(KEY_OFFSETS)


def open_device() -> hid.device:
    candidates = [
        d for d in hid.enumerate(VID, PID)
        if d["interface_number"] == 2 and d["usage_page"] == 0xFF01
    ]
    if not candidates:
        sys.exit("No encontré la interfaz de control del teclado (¿está conectado?).")
    dev = hid.device()
    try:
        dev.open_path(candidates[0]["path"])
    except OSError as e:
        sys.exit(
            f"No pude abrir el teclado ({e}).\n"
            "- ¿OpenRGB u otro programa lo tiene abierto? Ciérralo.\n"
            "- ¿La terminal tiene permiso de 'Monitorización de entrada'?"
        )
    return dev


def packet(cmd: int, b2: int = 0, b3: int = 0) -> bytearray:
    buf = bytearray(REPORT_LEN)
    buf[0] = REPORT_ID
    buf[1] = cmd
    buf[2] = b2
    buf[3] = b3
    return buf


def fill_channel(buf: bytearray, values: list[int]) -> None:
    for off, v in zip(KEY_OFFSETS, values):
        buf[off] = v


def send(dev: hid.device, buf: bytearray) -> None:
    n = dev.send_feature_report(bytes(buf))
    if n < 0:
        raise OSError(f"send_feature_report falló: {dev.error()}")


def solid(r: int, g: int, b: int) -> tuple[list[int], list[int], list[int]]:
    return [r] * NUM_LEDS, [g] * NUM_LEDS, [b] * NUM_LEDS


def cmd_read(dev, args):
    data = dev.get_feature_report(REPORT_ID, REPORT_LEN)
    print(f"{len(data)} bytes:")
    raw = bytes(data)
    for i in range(0, len(raw), 16):
        print(f"{i:04x}  {raw[i:i+16].hex(' ')}")


def cmd_direct(dev, args):
    reds, greens, blues = solid(args.r, args.g, args.b)
    t0 = time.time()
    while True:
        for ch, vals in ((CH_RED, reds), (CH_GREEN, greens), (CH_BLUE, blues)):
            buf = packet(PKT_DIRECT, ch, 0xA0)
            fill_channel(buf, vals)
            send(dev, buf)
            time.sleep(0.01)
        if not args.keepalive or time.time() - t0 > args.keepalive:
            break
        time.sleep(0.05)
    print("Modo directo enviado. Observa cuánto tarda en volver al efecto anterior.")


# --- Escritura de perfiles (formato FPS, según captura de NGENUITY) ---------
# Paquete 0x06 con canal 0x04: LEDs "extendidos". Offsets donde va cada canal.
EXT_R = [8, 9, 10, 11, 12, 13, 14, 15, 18, 19, 72, 79, 136, 137, 138, 139, 140, 141, 142, 143, 146, 147]
EXT_G = [25, 26, 27, 28, 29, 30, 31, 34, 35, 40, 41, 110, 111, 120, 121, 122, 123, 124, 125, 126, 130, 131]
EXT_B = [42, 43, 44, 45, 46, 47, 50, 51, 56, 57, 58, 93, 94, 95, 104, 105, 106, 107, 108, 109, 114, 115]

FPS_MODES = {"wave": 0x00, "cycle": 0x01, "static": 0x02, "breathing": 0x03}


def select_profile(dev, profile: int) -> None:
    send(dev, packet(0x81, profile))
    time.sleep(0.1)
    buf = packet(PKT_SELECT_PROFILE, profile)
    buf[0x06] = 0x04
    buf[0x07] = 0x01
    send(dev, buf)
    time.sleep(0.1)


def write_colors(dev, r: int, g: int, b: int) -> None:
    """Colores por tecla del perfil activo (byte 2 = 0x02 siempre en NGENUITY)."""
    for ch, v in ((CH_RED, r), (CH_GREEN, g), (CH_BLUE, b)):
        buf = packet(PKT_SET_COLOR, 0x02, ch)
        fill_channel(buf, [v] * NUM_LEDS)
        send(dev, buf)
        time.sleep(0.05)
    buf = packet(PKT_SET_COLOR, 0x02, 0x04)
    for offs, v in ((EXT_R, r), (EXT_G, g), (EXT_B, b)):
        for o in offs:
            buf[o] = v
    send(dev, buf)
    time.sleep(0.05)


def write_effect(dev, profile: int, mode: str, r: int, g: int, b: int, brightness: int = 100) -> None:
    buf = packet(PKT_SET_EFFECT, profile)
    buf[0x09] = 0x01
    buf[0x0A] = FPS_MODES[mode]
    buf[0x0B] = max(0, min(100, brightness))  # brillo del perfil, en %
    buf[0x1C:0x25] = b"\xff" * 9
    buf[0x25:0x40] = bytes([r]) * 27
    buf[0x40:0x5B] = bytes([g]) * 27
    buf[0x5B:0x76] = bytes([b]) * 27
    buf[0x76:0x7F] = bytes([0x05, 0x04, 0x09, 0x04, 0x04, 0x05, 0x05, 0x05, 0x09])
    for _ in range(2):  # NGENUITY lo envía dos veces
        send(dev, buf)
        time.sleep(0.1)


def cmd_write_profile(dev, args):
    if args.transaction:
        send(dev, packet(0x17, 0x01)); time.sleep(0.05)
    select_profile(dev, args.profile)
    write_colors(dev, args.r, args.g, args.b)
    write_effect(dev, args.profile, "static", args.r, args.g, args.b)
    if args.transaction:
        send(dev, packet(0x17, 0x00)); time.sleep(0.1)
    print(f"Perfil {args.profile}: estático ({args.r},{args.g},{args.b}).")


def cmd_select_profile(dev, args):
    select_profile(dev, args.profile)
    print(f"Perfil {args.profile} activado.")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)

    sub.add_parser("read", help="Lee el feature report actual (no modifica nada)")

    d = sub.add_parser("direct", help="Color sólido en modo directo")
    for c in "rgb":
        d.add_argument(c, type=int)
    d.add_argument("--keepalive", type=float, default=0, help="segundos reenviando")

    wp = sub.add_parser("write-profile", help="Escribe un color estático en un perfil (1-3 = Fn+F1..F3)")
    wp.add_argument("profile", type=int, choices=[1, 2, 3, 4])
    for c in "rgb":
        wp.add_argument(c, type=int)
    wp.add_argument("--transaction", action="store_true", help="envolver en 0x17 01 / 0x17 00")

    sp = sub.add_parser("select-profile", help="Activa un perfil del teclado")
    sp.add_argument("profile", type=int, choices=[1, 2, 3, 4])

    args = p.parse_args()
    dev = open_device()
    try:
        {"read": cmd_read, "direct": cmd_direct,
         "write-profile": cmd_write_profile, "select-profile": cmd_select_profile}[args.cmd](dev, args)
    finally:
        dev.close()


if __name__ == "__main__":
    main()
