# Finanzas — instrucciones para Claude

App nativa de macOS (SwiftUI + SwiftData). Ver `README.md` para la estructura.

## Regla obligatoria: reflejar cada cambio en la app instalada

La app que usa el propietario es `/Applications/Finanzas.app`. **Después de cualquier cambio de código,
recursos, icono o configuración que se pida, hay que reinstalarla**, sin esperar a que lo pida:

1. `./build.sh` — comprobar que compila (si se tocó lógica: `swift test --scratch-path /tmp/finlogic-build`).
2. `./install.sh` — compila en Release, firma ad hoc y reemplaza `/Applications/Finanzas.app`
   (la copia anterior va a la Papelera; si la app está abierta, se cierra).
3. Avisar al usuario de que la app instalada ya incluye el cambio (y de que debe reabrirla).

Si la compilación o los tests fallan, no instalar: informar del error.

## Otras reglas del proyecto

- Los datos son locales; nunca enviar extractos ni datos financieros a servicios externos.
- Los traspasos entre cuentas propias (BBVA ↔ Revolut) no son ingresos ni gastos (`isInternalTransfer`).
- Textos de interfaz: `loc("English text")` y traducir en `Finanzas/Resources/es.lproj/Localizable.strings`
  (`python3 extract_keys.py --missing` lista lo que falte).
- La lógica va en `Models/`, `Services/`, `Utilities/` (sin UI) y se prueba en `FinanzasTests/`.
- Salida de compilación fuera de iCloud (`/tmp`), ya configurada en los scripts.
