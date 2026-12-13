# FR-155 — Esc en un `Dialog` abierto sobre un `Window` cierra también la ventana

**Solicitante:** QuantumDungeonTools (Historial, detalle de la run), 2026-11-21.
**Componente:** `Craft/components/Dialog.lua` (registro en `UISpecialFrames`, `closeOnEscape`) y su
relación con `Craft/components/Window.lua` (también en `UISpecialFrames`).
**Tipo:** bug.
**Prioridad:** Media (el consumidor tiene fallback, pero cualquier diálogo sobre un `Craft.Window`
lo sufre).
**Estado:** ✅ implementado y verificado in-game (2026-12-13), release v2.52.0.

## Síntoma

Un `Craft.Dialog` con `modal = "window"` abierto encima de un `Craft.Window` (ambos con
`closeOnEscape` por defecto): al pulsar Esc se cierran **el diálogo y la ventana** a la vez. En
shadcn (Radix Dialog) Esc cierra solo el diálogo de arriba y la ventana sigue abierta.

## Causa

Los dos se registran en `UISpecialFrames`. `CloseSpecialWindows()` de Blizzard (Esc) oculta **todos**
los marcos de esa lista que estén visibles, sin orden ni pila: no hay forma de que solo cierre el
de arriba.

## Propuesta

- Un `Dialog` abierto (al menos con `modal = "screen"` o `"window"`) **no** va en `UISpecialFrames`:
  captura Esc él mismo (`EnableKeyboard` + `OnKeyDown`, `SetPropagateKeyboardInput(true)` para
  las demás teclas y `false` solo para `ESCAPE`) y se cierra con `onClose` como con la X.
- Pila de modales: con varios abiertos, Esc cierra solo el de más arriba.
- Combate: `SetPropagateKeyboardInput` no se puede cambiar en combate desde código de addon. Fijar
  la propagación a `true` al crear (fuera de combate) y, si en combate no se puede bloquear Esc,
  degradar al comportamiento de hoy (se cierra todo) antes que comerse teclas. Si el diálogo se
  crea en combate, sin teclado.
- Alternativa mínima: que `Window` no se cierre con Esc mientras tenga un `Dialog` hijo abierto
  (por ejemplo, el `Dialog` lo saca de `UISpecialFrames` al abrirse y lo devuelve al cerrarse).

## Fallback en el consumidor (mientras tanto)

QDT crea el diálogo con `closeOnEscape = false` y captura Esc con `OnKeyDown` en el marco del diálogo
(`modules/InstanceTracker/wow/HistoryTab.lua`, `buildDialog`), con la regla de combate de arriba. Al
cerrarse este FR, QDT quita su fallback y vuelve a `closeOnEscape` por defecto.
