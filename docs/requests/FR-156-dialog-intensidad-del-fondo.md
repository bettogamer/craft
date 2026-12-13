# FR-156 — Intensidad configurable del fondo (`overlay`) de `Dialog`

**Solicitante:** QuantumDungeonTools (Historial, detalle de la run), 2026-11-21.
**Componente:** `Craft/components/Dialog.lua` (backdrop `_overlay`, `SetColorTexture(0, 0, 0, 0.10)`).
**Tipo:** mejora.
**Prioridad:** Baja (el consumidor tiene fallback).
**Estado:** ✅ implementado y verificado in-game (2026-12-13), release v2.52.0.

## Necesidad

Con `modal = "window"` el fondo del diálogo oscurece solo la ventana bloqueada, al 10 % fijo
(shadcn `bg-black/10`). Sobre una ventana con mucho contenido (una tabla) ese 10 % apenas separa el
diálogo de lo de detrás: el owner de QDT lo quiere al 25 % en total. Hoy no hay forma de pedirlo sin
tocar el marco privado `_overlay`.

## Propuesta

- Opción de config `overlayAlpha` (número 0..1, por defecto `0.10`, el de shadcn) que fija el alfa
  del color del fondo. Opcionalmente un setter `SetOverlayAlpha(a)` para cambiarlo con el diálogo ya
  creado.
- No cambia el comportamiento por defecto ni la animación (el fondo sigue siendo solo fade).
- Con `modal = "none"` no hay fondo: la opción se ignora.

## Fallback en el consumidor (mientras tanto)

QDT añade una textura negra propia al 17 % **dentro** del `dlg._overlay` de Craft (solo lo lee, con
guarda), así hereda posición, fade y visibilidad: 1 − 0,9 · 0,83 ≈ 25 % en total
(`modules/InstanceTracker/wow/HistoryTab.lua`, `buildDialog`; `S.dlgDim` en `core/Style.lua`). Al
cerrarse este FR, QDT quita la textura y pasa `overlayAlpha = 0.25`.
