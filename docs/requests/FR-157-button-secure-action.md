# FR-157 — `Button` seguro (`SecureActionButtonTemplate`) para acciones protegidas

**Solicitante:** Spotter (M1, panel de botones de objetivo), 2026-12-13.
**Componente:** `Craft/components/Button.lua` (`Button:Create` → `CreateFrame("Button", nil, parent)`).
**Tipo:** Feature.
**Prioridad:** Baja (el consumidor tiene fallback; ver abajo).
**Estado:** ✅ implementado y verificado in-game (2026-12-13), release v2.52.0.

---

## Necesidad

Spotter selecciona objetivos con un click: `/cleartarget` + `/targetexact <nombre>` + `/tm ~N`. Seleccionar es
una **acción protegida**: solo la ejecuta un botón creado con `SecureActionButtonTemplate` y con atributos
(`type=macro`, `macrotext=…`). Hoy `Craft.Button` crea un `Button` normal, así que no puede hacerlo: un
`onClick` en Lua no selecciona (y `SetRaidTarget` desde código de addon tampoco marca en Forever, medido en
Spotter M0).

## Propuesta

Una opción de `Button:Create` (o un componente hermano) que cree el frame con plantilla segura y deje fijar
atributos, manteniendo toda la pinta de `Button` (variantes, tamaños, icono, tooltip):

```lua
local b = Craft.Button:Create(parent, {
  size = "icon", variant = "outline", icon = …,
  secure = true,                                  -- CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
  attributes = { type = "macro", macrotext = "/cleartarget\n/targetexact Hogger\n/tm ~8" },
})
b:SetAttributes({ ... })   -- refuses (returns false) under InCombatLockdown()
```

Requisitos para que sea seguro de verdad:
- **Nada de `SetScript("OnClick")` propio** en la variante segura: usar `HookScript("OnClick")` o
  `PostClick` para el feedback visual, para no romper la acción protegida.
- `RegisterForClicks` según el cliente: con la CVar `ActionButtonUseKeyDown` = 1 (Forever), `AnyDown`; si
  no, `AnyUp`. Si se registran los dos flancos, la macro se dispara dos veces (medido en Spotter M0).
- Atributos, `Show`/`Hide`, `SetPoint`/`SetSize` **solo fuera de combate**: el componente no debe tocar
  nada de eso desde sus reacciones (tema, hover, `disabled`) mientras `InCombatLockdown()`.
- `disabled` no puede usar `Disable()` en combate: en la variante segura, solo cambio visual.

## Fallback en el consumidor (en uso)

Spotter crea su propio `SecureActionButtonTemplate` y le pone encima la pinta de Craft como hijo visual con
el ratón desactivado (`EnableMouse(false)`), de modo que el click llega al botón seguro. Funciona, pero
duplica el hover/pressed y los tamaños de `Button`.

## Prueba esperada

Con un mob a la vista, fuera de combate: click en el botón → el mob queda seleccionado y con calavera. En
combate: el click sigue funcionando y `SetAttributes` devuelve `false` sin error.
