# MemoryMonitor

Monitor de memoria en tiempo real para la barra de menús de macOS, al estilo de la pestaña **Memoria** del Monitor de Actividad.

- **Barra de menús:** mini gráfico de presión de memoria (verde / amarillo / rojo) y memoria usada en GB.
  - Clic izquierdo: popover con el detalle completo.
  - Clic derecho: menú de opciones.
- Datos que muestra: presión de memoria (historial de 90 s), memoria física, memoria usada, archivos en caché, swap usado, memoria de apps, memoria con cable y memoria comprimida.
- Se actualiza cada segundo. Sin icono en el Dock.

## Instalación

1. Descarga `MemoryMonitor-x.y.z.zip` desde [Releases](https://github.com/johnlobo/MemoryMonitor/releases/latest).
2. Descomprime y mueve `MemoryMonitor.app` a `/Aplicaciones`.
3. La app no está notarizada por Apple, así que la primera vez macOS la bloqueará. Para permitirla, haz una de estas dos cosas:
   - Abre **Ajustes del Sistema → Privacidad y seguridad** y pulsa **Abrir igualmente**.
   - O ejecuta en Terminal:
     ```bash
     xattr -dr com.apple.quarantine /Applications/MemoryMonitor.app
     ```
4. Para que arranque al iniciar sesión: **Ajustes del Sistema → General → Ítems de inicio → +**.

Requiere macOS 13 o posterior. Binario universal (Apple Silicon e Intel).

## Compilar desde el código

Solo necesitas las Command Line Tools de Xcode (`xcode-select --install`):

```bash
./build.sh          # genera build/MemoryMonitor.app
./build.sh --zip    # además genera build/MemoryMonitor-<versión>.zip
```

El icono está en `Resources/icon-1024.png` y se genera con `swift Tools/make-icon.swift Resources/icon-1024.png`.

## Cómo se calculan los valores

| Valor | Fórmula (páginas de `host_statistics64`) |
|---|---|
| Memoria de apps | `internal_page_count − purgeable_count` |
| Memoria con cable | `wire_count` |
| Comprimida | `compressor_page_count` |
| Memoria usada | memoria física − archivos en caché − `speculative_count` (igual que el Monitor de Actividad; incluye memoria reservada por el sistema, por eso supera a apps + con cable + comprimida) |
| Archivos en caché | `external_page_count + purgeable_count` |
| Swap usado | `sysctl vm.swapusage` |
| Presión | `100 − kern.memorystatus_level`; el color sale de `kern.memorystatus_vm_pressure_level` |

## Licencia

[MIT](LICENSE) © 2026 johnlobo
