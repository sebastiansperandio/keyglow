# Protocolo USB del HyperX Alloy FPS RGB

Notas de ingeniería inversa. **Confirmado** = probado en un teclado real desde macOS.
**Sin verificar** = visto en capturas de terceros, todavía no probado.

## Dispositivo

| Campo | Valor |
|---|---|
| VID / PID | `0x0951` (Kingston) / `0x16DC` |
| Interfaz de control | interfaz 2, usage page `0xFF01` |
| MCU / driver LED | NXP LPC11U35 / SONIX SLED1734 (según Grabulosaure) |

- Todos los comandos son **feature reports de 264 bytes**, report ID `0x07`.
- Tras cada comando el teclado manda un **input report de 9 bytes**: `09 00 00 <cmd> 00 <dato> 00 00 00`.
  Ejemplo: tras `0x81`, `<dato>` = perfil activo.
- En macOS, hidapi abre el dispositivo en **modo exclusivo**. Si OpenRGB está abierto, nadie más puede abrirlo.
- Para esta interfaz no hizo falta el permiso de "Monitorización de entrada".

## Perfiles

- Hay 3 perfiles en la memoria del teclado: **1, 2 y 3 = Fn+F1, Fn+F2 y Fn+F3**.
  NGENUITY también usa un perfil `4` ("interno") (sin verificar).
- **El brillo se guarda por perfil** (confirmado). Es el byte `0x0B` del paquete de efecto (`0x02`), en porcentaje de 0 a 100. Con Fn+↑/↓ se pasa por 4 niveles (apagado, bajo, medio y alto). No aparece en el estado que devuelve `0x81`.
- **Avisos del teclado** (input reports de 9 bytes en la interfaz de control, confirmados):
  - `09 04 04 <perfil> 01 00 <x> 01 00`: se cambió de perfil con Fn+F1…F3. No se envía si ya estaba en ese perfil. `<x>` vale `0a`/`14`/`1e` para los perfiles 1/2/3 (significado desconocido).
  - `09 f6 01 <col> <fila> <1=presionada|0=soltada>`: eventos de la matriz de teclas, por ejemplo Fn = `08 05`, F1/F2/F3 = `01 00`/`02 00`/`03 00`. Keyglow los descarta.
  - `09 00 00 <cmd> 00 <dato> …`: respuesta a cada comando.
- El byte 2 del estado (`07 81 <perfil>`) refleja el perfil activo, también cuando se cambia desde el teclado (confirmado).
- Lo escrito **persiste al desconectar el teclado**, incluso sin la transacción `0x17` (confirmado).

## Comandos

Notación: `cmd b2 b3 …` = bytes desde el offset 1 (el offset 0 es siempre `07`).

| Cmd | Formato | Uso | Estado |
|---|---|---|---|
| `0x16` | `16 <canal> A0` + 106 valores | Modo directo (colores en vivo, no persiste) | Confirmado |
| `0x81` | `81 <p>` | Consulta/preparación. El feature report siguiente devuelve `07 81 <perfil activo> 00 00 00 04 <x>` | Confirmado |
| `0x01` | `01 <p> 00 00 00 04 01` | Activar perfil `p` | Confirmado |
| `0x06` | `06 02 <canal 1-3>` + 106 valores | Colores por tecla del **perfil activo** (byte 2 siempre `02`) | Confirmado |
| `0x06` | `06 02 04` + LEDs extendidos | 22 valores por canal en offsets fijos (ver `tools/probe.py`) | Confirmado (color sólido) |
| `0x02` | `02 <p>` + bloque de efecto | Efecto del perfil `p`. NGENUITY lo envía 2 veces | Confirmado (estático) |
| `0x03` | `03 <p> <página 0/1>` | Mapa de teclas (códigos HID). Página 1 = capa Fn | Sin verificar. **No enviar sin respaldo** |
| `0x17` | `17 01` … `17 00` | Inicio/fin de transacción que usa NGENUITY | Sin verificar |

Canales: `01` rojo, `02` verde, `03` azul.

### Mapa de LEDs

Lo obtuvimos con `tools/calibrate.swift`: encendimos una posición por vez y leímos por HID la tecla presionada. El resultado está en `calibration/fps-rgb-leds.json`.

- En un teclado **ISO** hay 105 LEDs en el rango `0x08–0x95` del paquete principal, uno por tecla, incluida **Fn** (`0x8D`, sin código HID).
- `0x8E` no se enciende en ISO. Probablemente es la `\` de la variante ANSI (sin verificar en un teclado ANSI).
- El paquete extendido (`06 02 04` / `16 04 A0`) **no enciende nada en modo directo**. Para qué sirve sigue pendiente.

### Bloque de efecto (`0x02`)

| Offset | Contenido |
|---|---|
| `0x09` | `01` |
| `0x0A` | modo: `00` ola, `01` ciclo de color, `02` estático, `03` respiración |
| `0x0B` | **brillo del perfil, 0–100 (%)**. Con `00` el perfil queda apagado (confirmado) |
| `0x1C–0x24` | `FF` |
| `0x25–0x3F` / `0x40–0x5A` / `0x5B–0x75` | R / G / B (27 bytes cada uno) |
| `0x76–0x7E` | `05 04 09 04 04 05 05 05 09` en estático. Varía con la velocidad y el modo (sin descifrar) |

El formato del Alloy Elite (OpenRGB) **no** sirve en este teclado: allí `0x01` es "estático" y en el FPS es "ciclo de color".

## Color

Medido con una cámara (Logitech BRIO, exposición y balance de blancos manuales) en una habitación a oscuras, con `tools/camcal.py`:

- Rojo y verde responden casi lineal al valor. El azul es más curvo: con la mitad del valor da alrededor de un cuarto de luz.
- El blanco (255, 255, 255) tira a azul.
- Mandar los colores de pantalla sin corregir da el **tono** correcto, pero comprime el **brillo**: los colores oscuros se ven casi tan fuertes como los claros.
- Aplicar la curva sRGB a cada canal arregla el brillo, pero desplaza los naranjas hacia el rojo.
- **Lo que funciona: aplicar la curva solo a la intensidad y conservar la proporción entre canales.** En el tema de Mario, ladrillo y piso quedan en 21° y 14° de tono (objetivo 24° y 20°), con un contraste de brillo de 1,68 (objetivo 1,62). Es lo que hace `RGB.ledCorrected`.
- La luz sale sobre todo por la leyenda de cada tecla y por una línea en su borde inferior, que se mezcla con la de las teclas vecinas.

## Pendiente

- Velocidad, dirección y colores de ola, respiración y ciclo. También los efectos reactivos (trigger, explosión).
- Para qué sirve el paquete extendido (`06 02 04`). ¿Explica las teclas WASD/1-4 que se veían blancas?
- Para qué sirven `0x17` y el perfil 4.
- Comando de restauración de fábrica (Grabulosaure menciona "select 5").

## Fuentes

- OpenRGB, `Controllers/HyperXKeyboardController`: referencia para el modo directo. No copiamos código ni tablas: el mapa de LEDs es nuestro (ver arriba).
- [Grabulosaure/hyperx_alloy_fps_rgb](https://github.com/Grabulosaure/hyperx_alloy_fps_rgb): captura anotada de NGENUITY (`Analyse.ods`).
