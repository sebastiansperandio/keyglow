# Temas

Cada tema es un archivo JSON en la carpeta [`Themes/`](../Themes). La app los muestra en la galería (**Teclado → Temas…**, ⌘T) y los tests verifican que todos sean válidos (`swift test`).

## Formato

```json
{
  "name": "Mario Bros. Inspiration",
  "description": "Cielo azul con nubes, bloques «?» flotando, ladrillos y un tubo verde.",
  "category": "Juegos",
  "background": "#3C8CFF",
  "gradient": { "direction": "horizontal", "colors": ["#FF2E97", "#00D5FF"], "smooth": true },
  "rows": [null, null, null, null, "#E05A00", "#8A2E00"],
  "zones": { "numpad": "#00A000" },
  "keys": { "s": "#FF0000", "num+": "#00E000" }
}
```

Las capas se aplican **en este orden**, cada una encima de la anterior. Todas son opcionales, salvo `name` y `description`:

| Campo | Qué hace |
|---|---|
| `background` | Color de todas las teclas. Sin él, empiezan apagadas. |
| `gradient` | Degradado `horizontal`, `vertical` o `diagonal` con 2 o más colores. Con `"smooth": false` se divide en franjas. |
| `rows` | Hasta 6 colores, uno por fila física: 0 = F1–F12, 1 = números, 2 = QWERTY, 3 = ASDF, 4 = ZXCV y 5 = barra espaciadora. `null` deja la fila igual. Las teclas altas (Enter, + y Enter del numérico) cuentan en su fila superior. |
| `zones` | Zona → color. |
| `keys` | Tecla → color. Es lo último que se aplica, así que gana siempre. |

`category` agrupa los temas en la galería: `Juegos`, `Películas y series` o `Ambientes`. Los colores van en formato `#RRGGBB`.

### Zonas

`letters`, `numbers`, `symbols`, `editing` (espacio, Enter y borrar), `wasd`, `function` (F1–F12), `modifiers`, `navigation`, `arrows` y `numpad`.

### Nombres de teclas

| Grupo | Nombres |
|---|---|
| Letras y números | `a`–`z`, `0`–`9` |
| Funciones | `esc`, `f1`–`f12`, `prtsc`, `scrlk`, `pause` |
| Edición | `backspace`, `tab`, `enter`, `space`, `caps` |
| Puntuación (según su posición en inglés) | `grave`, `minus`, `equal`, `lbracket`, `rbracket`, `semicolon`, `quote`, `nonushash`, `nonusbackslash`, `comma`, `period`, `slash` |
| Modificadores | `lshift`, `rshift`, `lctrl`, `rctrl`, `lalt`, `altgr`, `lwin`, `fn`, `menu` |
| Navegación | `ins`, `home`, `pgup`, `del`, `end`, `pgdn`, `up`, `down`, `left`, `right` |
| Teclado numérico | `numlock`, `num/`, `num*`, `num-`, `num+`, `numenter`, `num0`–`num9`, `num.` |

En español, `semicolon` es la Ñ, `nonusbackslash` es la tecla `<` junto a Shift y `grave` es la tecla a la izquierda del 1.

## Consejos para que se vea bien en el teclado

- **Lo que ves en pantalla es lo que vas a ver en el teclado:** Keyglow convierte los colores de la pantalla (sRGB) a la escala lineal de los LEDs, así que un verde oscuro queda oscuro y un marrón no se confunde con un naranja. La opción está en **Teclado → Ajustar colores a los LEDs**.
- **Colores saturados:** igual, los LEDs lucen más con colores intensos. Un gris se ve como blanco tenue y los tonos muy oscuros casi apagados.
- **Pensar en franjas y en teclas puntuales:** el teclado es una imagen de 23 × 6 "píxeles" irregulares. Los paisajes por filas y las teclas del juego resaltadas se reconocen mucho mejor que un dibujo.
- **`#000000` apaga la tecla:** sirve para contornos y contrastes, como los ojos del Creeper.
- **Para temas inspirados en juegos o películas,** usa sus colores y sus teclas, pero no logos ni arte oficial. La convención de nombre es *"<Juego> Inspiration"*.

## Aportar un tema

1. Crea `Themes/mi-tema.json`.
2. Corre `swift test` para validar colores, teclas y zonas.
3. Pruébalo en la app (`scripts/build-app.sh`) y abre un pull request.
