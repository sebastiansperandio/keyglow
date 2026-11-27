<img src="docs/images/icon.png" width="96" alt="Ícono de Keyglow">

# Keyglow

App nativa para macOS que controla la iluminación del teclado **HyperX Alloy FPS RGB**. Pintas tecla por tecla, eliges el brillo y lo guardas **en la memoria del teclado**: los colores quedan aunque cierres la app o conectes el teclado en otra computadora. No hace falta nada corriendo en segundo plano.

![Keyglow](docs/images/keyglow.png)

> **English:** Keyglow is a native macOS app for the HyperX Alloy FPS RGB keyboard. Paint per-key colors, set the brightness and save them to the keyboard's onboard profiles (Fn+F1/F2/F3), so no background process is needed. The USB protocol was reverse-engineered and is documented in [`docs/PROTOCOL.md`](docs/PROTOCOL.md) (in Spanish).

## Qué hace

- **Colores por tecla** guardados en los 3 perfiles del teclado (Fn+F1, Fn+F2, Fn+F3).
- **Vista previa en vivo:** ves cada cambio en el teclado mientras pintas, antes de guardarlo.
- **Brillo por perfil**, con cualquier valor de 5 a 100 % (con Fn+↑/↓ el teclado solo tiene 4 niveles).
- **Temas:** Minecraft, Mario Bros., GTA Vice City, Cyberpunk 2077, Fortnite, Pac-Man, Zelda, Valorant, Counter-Strike y Matrix *Inspiration*, más ambientes como Fuego, Océano y Aurora. Cada uno combina los colores del juego con sus teclas importantes.
- **El tema siempre a la vista:** la vista previa del tema del perfil queda en el panel lateral, con la opción de restaurarlo si lo modificaste.
- **Desde una imagen:** elige o arrastra una imagen y cada tecla toma el color de lo que queda debajo.
- **Colores fieles a la pantalla:** la app convierte los colores para que los tonos oscuros no se vean igual de fuertes que los claros, conservando el tono. Esta corrección se calibró fotografiando el teclado (ver `docs/PROTOCOL.md`).
- **Zonas rápidas:** WASD, letras, números, símbolos, edición, F1–F12, modificadores, navegación, flechas y teclado numérico.
- **Leyendas según tu distribución de teclado** (Ñ, ¿, Ç…), tomadas de la configuración de macOS.
- **Sigue al teclado:** si cambias de perfil con Fn+F1/F2/F3, la app se entera.
- Deshacer y rehacer, colores recientes y ⌥ clic para tomar el color de una tecla.

## Compatibilidad

| | |
|---|---|
| Teclado | HyperX Alloy FPS RGB (USB `0951:16DC`), distribución **ISO** |
| Sistema | macOS 14 o posterior |

- **Distribución ANSI (EE. UU.):** los colores se guardan igual, pero el dibujo de la app no coincide y la tecla `\` no está mapeada. Ver [Contribuir](#contribuir).
- **Otros modelos de HyperX** (Alloy Elite, Origins, etc.) usan otros protocolos y **no son compatibles**.

## Instalación

### Descargar

1. En la [última versión](https://github.com/sebastiansperandio/keyglow/releases/latest), dentro de *Assets*, descarga **`Keyglow-x.y.z.zip`**. No descargues *Source code*: es el código fuente, no la app.
2. Descomprímelo y mueve **Keyglow.app** a la carpeta Aplicaciones.
3. Ábrelo.

La app está firmada y notarizada por Apple. Funciona en Mac con Apple Silicon y con Intel.

### Compilar desde el código

Hace falta Xcode 16 o posterior (Swift 6). La compilación local se llama **Keyglow Dev** (queda en `build/` y aparece en Spotlight como "Keyglow Dev") y usa otro identificador, para no mezclarse con la versión instalada. Necesita su propio permiso de Monitorización de entrada.

```sh
git clone https://github.com/sebastiansperandio/keyglow.git
cd keyglow
scripts/build-app.sh --open
```

**Permiso:** la primera vez, macOS pide permiso de **Monitorización de entrada** (Ajustes del Sistema → Privacidad y seguridad). Es necesario porque el teclado se comunica por la misma interfaz USB que usa para las teclas. Keyglow solo interpreta los mensajes de cambio de perfil: **no registra lo que escribes**.

Después de dar el permiso, cierra y vuelve a abrir Keyglow.

> **Firma de la app:** si tienes un certificado "Apple Development" en el llavero, el script lo usa para firmar la app y macOS recuerda el permiso entre compilaciones. Sin certificado, la firma es ad hoc y macOS pide el permiso de nuevo en cada compilación.

**OpenRGB:** si está abierto, tiene el teclado tomado en exclusiva y Keyglow no puede conectarse. Ciérralo antes de usar Keyglow.

## Cómo funciona

El teclado guarda 3 perfiles en su memoria. Keyglow le escribe a cada perfil:

- **Los colores de cada tecla.**
- **Un efecto estático con su brillo.**

Para la vista previa usa el "modo directo" del teclado, que muestra colores sin guardarlos. El detalle del protocolo, qué está confirmado y qué falta descifrar está en [`docs/PROTOCOL.md`](docs/PROTOCOL.md).

## Estructura

| Ruta | Contenido |
|---|---|
| `Sources/AlloyFPSKit` | Librería: protocolo USB, layout de teclas y conexión con el teclado. Sin interfaz. |
| `Sources/Keyglow` | La app SwiftUI. |
| `Tests/AlloyFPSKitTests` | Tests del protocolo (`swift test`). |
| `tools/calibrate.swift` | Calibración: enciende un LED por vez y registra qué tecla es. |
| `tools/probe.py` | Herramienta de exploración del protocolo (Python + hidapi). |
| `tools/camcal.py` | Calibración de color con una cámara: muestra patrones, los fotografía y mide cómo se ven. |
| `scripts/` | Compilar la app (`build-app.sh`), publicar una versión firmada y notarizada (`release.sh`) y generar el ícono (`make-icon.swift`). |
| `Themes/` | Temas incluidos en la app (JSON, ver `docs/THEMES.md`). |
| `calibration/` | Resultado de la calibración (posición de cada LED → tecla). |
| `docs/PROTOCOL.md` | Protocolo documentado. |

## Contribuir

Lo que más falta:

- **Temas nuevos:** son archivos JSON en `Themes/`, sin necesidad de saber Swift. El formato y los consejos están en [`docs/THEMES.md`](docs/THEMES.md).
- **Efectos animados:** ola, respiración, ciclo de color y reactivos. Ya se sabe dónde va el modo, pero faltan los parámetros (ver `docs/PROTOCOL.md`).
- **Layout ANSI:** si tienes la versión ANSI del teclado, corre la calibración y abre un PR con el JSON generado:
  ```sh
  swift tools/calibrate.swift
  ```
  Se enciende una tecla por vez y presionas la que se iluminó. Tarda unos 10 minutos.

## Créditos

- [OpenRGB](https://gitlab.com/CalcProgrammer1/OpenRGB): referencia para el modo directo de este teclado.
- [Grabulosaure/hyperx_alloy_fps_rgb](https://github.com/Grabulosaure/hyperx_alloy_fps_rgb): captura anotada del software oficial, clave para entender los perfiles.

El mapa de LEDs y el resto del protocolo se obtuvieron con pruebas propias.

## Aviso

Proyecto independiente, sin relación con HyperX, HP ni Kingston. "HyperX" y "Alloy" son marcas de sus respectivos dueños. Keyglow solo envía comandos de iluminación y no modifica el firmware, pero lo usas bajo tu propia responsabilidad.

## Licencia

[MIT](LICENSE)
