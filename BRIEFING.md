# Briefing — Finanzas (macOS)

*Redactado el 19 de noviembre de 2026 y actualizado el 20 de noviembre de 2026 a partir del código del repositorio (rama `main`, commit `a6a242c`).*

## 1. Qué es

**Finanzas** es una app nativa de macOS para gestionar las finanzas personales de un único usuario (su propietario). Es **local y sin backend**: no hay cuenta, ni login, ni servidor. Los datos viven en el Mac. La única conexión de red opcional es la consulta de cotizaciones diarias de símbolos públicos a Yahoo Finance, que no envía posiciones, importes ni movimientos.

| Dato | Valor |
|---|---|
| Plataforma | macOS 26+ (Package lógico: macOS 15+) |
| Stack | SwiftUI, SwiftData, Swift Charts, CryptoKit, AppIntents, AppKit (Touch Bar) |
| Dependencia externa | `CoreXLSX` (lectura de extractos `.xlsx`) |
| Bundle ID / versión | `com.finanzas.app` · 1.1.0 (build 2) |
| Idiomas | Inglés (clave) y español (`es.lproj`, ~1.460 cadenas) |
| Tamaño | ~250 archivos versionados; ~25.400 líneas de Swift (~20.500 de app, ~4.800 de tests) |
| Sandbox | Activo; red cliente y acceso a ficheros elegidos por el usuario |
| Instalación | `/Applications/Finanzas.app` (firma ad hoc, vía `./install.sh`) |
| Repositorio | `github.com/alefoncu/Finanzas` |

## 2. Para qué sirve (funcionalidad)

Navegación lateral con seis secciones (`AppRouter`): **Resumen, Movimientos, Gastos fijos, Préstamos y tarjetas, Inversiones, Planificación**. Más Ajustes.

- **Resumen (dashboard):** tarjeta «seguro para gastar» (*safe to spend*, por día), comparativa del mes frente al mismo tramo del mes anterior, gráfico de «marea» del mes (*month tide*), patrimonio neto, presupuestos, insights automáticos, curiosidad semanal, gráfico por categorías y mensual, alta rápida y recordatorio de copia de seguridad.
- **Movimientos:** búsqueda sobre todo el histórico (texto o importe), selección múltiple y edición en bloque (categoría, etiquetas, borrado), etiquetas, movimientos divididos (*splits*), divisa extranjera con tipo de cambio manual, mes de imputación distinto a la fecha.
- **Importación de extractos (CSV/XLSX):** asistente con vista previa obligatoria (nada se importa sin revisar). Detecta banco, cabeceras y columnas, normaliza, categoriza (comercios conocidos, reglas propias y aprendizaje personal), detecta duplicados por huella SHA-256 y **traspasos entre cuentas propias**. Hay también importación de extractos de inversión.
- **Gastos fijos / recurrentes:** detección automática de pagos periódicos y vista de suscripciones.
- **Préstamos y tarjetas:** cuadros de amortización, pagos ordinarios y extraordinarios, analítica de tarjetas de crédito.
- **Inversiones:** posiciones y libro de operaciones, precios manuales o cierres diarios opcionales (Yahoo Finance con símbolo configurado por posición), cripto, asignación de cartera. Nunca se mezclan con el efectivo gastable.
- **Planificación:** metas y ahorro (fondo de emergencia, escenarios de aportación, reparto entre metas), oportunidades de gasto (señales de revisión, no prueba de despilfarro), planes de deuda (bola de nieve, avalancha, híbrido), análisis de ingresos (concentración por pagador, guiones de negociación salarial, proyectos paralelos) e **independencia financiera** (escenarios editables, TAE/TIN y cashback).
- **Presupuestos:** con arrastre de saldo no gastado y aviso al 80 %.
- **Informes y exportación:** PDF por periodo, Excel (`XLSXWriter` propio) y exportación de datos.
- **Integración con el sistema:** elemento en la barra de menús con la cifra diaria, **App Intents / Atajos** («seguro para gastar hoy», «añadir gasto»), notificaciones locales (sin importes), **Touch Bar nativa** contextual con AppKit, resumen hablado, accesibilidad.
- **Ajustes y datos propios:** idioma (ES/EN), apariencia clara/oscura/sistema con icono del Dock adaptado, cuentas propias y nombre(s) en traspasos (solo se guardan los 4 últimos dígitos), saldo inicial, objetivo de ahorro mensual, reglas de categorización, exportación JSON/Excel/PDF, exportar/importar ajustes, borrado total con copia previa, guía de bienvenida y atajo ⌘N.
- **Patrimonio e ideas:** patrimonio neto, insights automáticos y curiosidad semanal en el Resumen. Avisos locales: presupuesto al 80 %, próximos pagos de préstamos y suscripciones y recordatorios.
- **Seguridad y privacidad:** bloqueo opcional con Touch ID/contraseña (al abrir, tras 1/5/15 min y al bloquear pantalla), **modo privacidad** (ocultar importes), registro de diagnóstico local y redactado.

## 3. Reglas de negocio no negociables

1. Inversiones separadas del dinero gastable.
2. Los extractos se procesan en local; no se suben ni se guardan; siempre hay vista previa.
3. Los duplicados nunca se importan en silencio.
4. Se conserva siempre la descripción bancaria original.
5. **Traspasos propios (BBVA ↔ Revolut) no son ingreso ni gasto** (`isInternalTransfer`): palabras clave, nombre del titular, recargas/cambios/«pockets» de Revolut y emparejamiento de importes opuestos entre bancos.
6. Las previsiones se presentan como estimaciones; la app no es un bróker y no da consejo financiero.
7. Ningún dato financiero se envía a servicios externos.

## 4. Arquitectura

```
Finanzas/
  App/          Entrada, router, bloqueo, copias, Intents, barra de menús, almacén compartido
  Models/       Modelos SwiftData + tipos de valor de importación
  Services/     Analytics · Import · Investments · Planning · Backup · Export · Report
                Notifications · Security · Diagnostics   (sin UI)
  Utilities/    Formato de moneda, fechas, localización, huellas, borradores…  (sin UI)
  Views/        Dashboard, Transactions, Import, Budgets, Goals, Loans, Investments,
                Recurring, Planning, Settings, Report, Onboarding
  Components/   Tarjetas, filas, Touch Bar nativa, utilidades de UI
  Theme/        AppTheme
  Resources/    Assets, en/es Localizable.strings
FinanzasTests/  ~37 archivos de pruebas (Swift Testing)
```

- **Separación lógica/UI:** `Models/`, `Services/` y `Utilities/` no dependen de la UI. `Package.swift` (paquete `FinanceLogic`) compila solo esas carpetas para ejecutar las pruebas con `swift test` sin Xcode UI. El proyecto de Xcode se genera con **XcodeGen** desde `project.yml`.
- **Persistencia:** SwiftData con 12 modelos registrados en `SchemaRegistry` (movimientos, presupuestos, préstamos y pagos, posiciones y operaciones de inversión, precios, reglas de comercio, recurrentes, metas y aportaciones, registros de planificación). CloudKit desactivado, pero los modelos ya cumplen sus requisitos. Sin plan de esquema versionado: migración ligera automática. La ruta del almacén (`Application Support/default.store`) **no debe cambiarse jamás**. Antes de cambiar el diseño de datos se hace una instantánea (`StoreSnapshot`) con huella del esquema.
- **Copias de seguridad:** JSON rotatorio (semanal por defecto) en carpeta elegible; formato v5 (v1–v4 legibles); restaurar = combinar o reemplazar, siempre con copia de seguridad previa; se rechazan UUID duplicados y cargas de planificación malformadas antes de tocar datos.
- **Localización:** la clave es el texto en inglés (`loc("…")`); el español va en `es.lproj`. `python3 extract_keys.py --missing` lista las que faltan.
- **Pruebas:** 352 pruebas en 66 suites (`swift test`, 20-11-2026): parsers, importación, analítica, traspasos, copias, planificación, Touch Bar nativa, rendimiento y regresiones de cálculo.

## 5. Flujo de trabajo y comandos

| Acción | Comando |
|---|---|
| Compilar (genera el `.xcodeproj` y compila) | `./build.sh` |
| Pruebas de lógica | `swift test --scratch-path /tmp/finlogic-build` |
| Instalar en `/Applications` (Release, firma ad hoc) | `./install.sh` |
| Comprobar Touch Bar | `./scripts/test-touchbar.sh` |
| Cadenas sin traducir | `python3 extract_keys.py --missing` |
| UI sin datos reales (solo Debug) | `-seedDemo`, `-appearance light\|dark`, `-importDemoFile <csv>`, `-demoDraftCurrency USD` |

**Regla obligatoria del proyecto** (`CLAUDE.md` / `AGENTS.md`): tras cualquier cambio de código, recursos, icono o configuración hay que ejecutar `./build.sh` (y los tests si se tocó lógica), después `./install.sh`, y avisar al usuario de que reabra la app. Si algo falla, no se instala. La salida de compilación va a `/tmp` (fuera de iCloud, donde vive la carpeta del proyecto).

## 6. Estado actual

- Historial git corto (4 commits); el último añadió modo privacidad, Atajos, barra de menús, gráfico de marea y accesibilidad. Árbol limpio al redactar este briefing.
- Documentación de apoyo: `README.md`, `design.md`, `REVIEW-2026-10-23.md`, y carpetas `audits/`, `auditorias/`, `docs/` con auditorías de cálculos, visual, de planificación y del vídeo de independencia financiera.
- **Cerrado en la revisión del 20-11-2026:**
  - **Errores de guardado (P2 de octubre):** revisados todos los `save()`; los de interfaz y servicios revierten y avisan (`saveOrRollback` o `do/catch` con aviso). Solo queda un `try?` en la vista previa de desarrollo (`PreviewData`). La recuperación tras una restauración fallida ya no se traga el fallo: queda en el diagnóstico local (`BackupRestoreService`).
  - **Cabecera de Movimientos (P3):** ya se compacta por debajo de 680 pt de alto (`compact` en `TransactionsView`).
  - **Plurales en español (P3):** el mecanismo `loc` admite variantes singulares `[one]` (primer argumento), `[one:N]` (N-ésimo) y `[one:1,2]` (dos cantidades a 1). Corregidos, p. ej., «1 día» en el resumen hablado y «1 año y 1 mes» en Independencia financiera. Hay pruebas del mecanismo (`LocalizationPluralTests`).
- **Pendiente de validar:** notificaciones reales, Touch ID real, actualización de cotizaciones real, PDF exportado visualmente, accesibilidad completa en modo claro / Reducir movimiento, y ver en pantalla los textos singulares nuevos (probados por lógica, no vistos en la interfaz).

## 7. Riesgos y puntos de atención

- **Datos reales en un único almacén local:** cualquier cambio de modelo exige migración ligera segura (propiedades nuevas con valor por defecto) y respetar `StoreSnapshot`. Probar con `FINANZAS_OLD_STORE=<ruta> swift test --filter realInstalledStoreMigrates`.
- **Proyecto en iCloud Drive:** evitar salidas de compilación en la carpeta (ya resuelto en los scripts) y posibles conflictos de sincronización con `.git`.
- **Firma ad hoc:** la app no está notarizada; solo sirve para uso propio en este Mac.
- **Cotizaciones:** dependen de Yahoo Finance sin garantía de disponibilidad; el símbolo y la divisa deben coincidir y no hay mapeo automático de metales/productos.
- **Swift 5 en modo lenguaje** (`SWIFT_VERSION 5.0`, `.v5` en el paquete): no hay migración a concurrencia estricta de Swift 6.
- **Cálculo fiscal/financiero:** simplificaciones (TAE/TIN, rentabilidades, escenarios) son estimaciones editables, no asesoramiento.

## 8. Ideas de siguiente paso

1. Ver en la interfaz los textos singulares nuevos (Independencia financiera con un escenario de 1 año, resumen hablado el penúltimo día del mes).
2. Valorar `.stringsdict` si aparecen más casos de plural que las variantes `[one]` no cubran.
3. Probar notificaciones, bloqueo biométrico y PDF en el entorno real.
4. Valorar CloudKit (ya compatible a nivel de modelos) si se quiere sincronizar entre dispositivos, con su impacto en privacidad.
5. Revisar accesibilidad en modo claro y con «Reducir movimiento».
