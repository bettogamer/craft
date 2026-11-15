# FR-154 — Barra lateral de acento en la fila activa del `Sidebar`

**Solicitante:** QuantumDungeonTools (ventana principal), 2026-11-14.
**Componente:** `Craft/components/Sidebar.lua` (`_colorItem`, `_makeItemRow`).
**Tipo:** API (opción de config).
**Prioridad:** Baja (el consumidor tiene fallback).
**Estado:** ✅ cerrado sin adopción (2026-11-14). Ninguna de las dos opciones existe en shadcn: el
`SidebarMenuButton` activo es solo `bg-sidebar-accent` + `font-medium` + `text-sidebar-accent-foreground`
(sin `border-left`; el único `border-l` del sidebar es la guía del `SidebarMenuSub`), y el margen
lateral del lavado sale del `p-2` del `SidebarGroup`. Son preferencias del consumidor, no una
restricción de WoW → el norte «shadcn en WoW» manda. **QDT alinea su diseño con shadcn**: fila activa
sin barra y con el inset del grupo, y retira su fallback (`MainWindow.lua`, `markActive`, que leía
el campo privado `_itemFrames[id].frame`). Texto original:

---

## Necesidad

El diseño aprobado de la ventana principal de QDT (lienzo, artboards «Inicio», «Ajustes generales»,
«Novedades») marca la fila activa del sidebar con el lavado de acento **y una barra vertical de
2 px en su borde izquierdo** (`border-left: 2px solid <primary>`), patrón habitual de navegación
lateral. Hoy la fila activa solo cambia fondo (`sidebarAccent`), peso y color de texto; no hay
barra. Las filas se reciclan (pool), así que el consumidor no puede colgar una textura propia de
la fila sin depender de campos privados (`_itemFrames[id].frame`).

## Propuesta

- Opción de config **`activeBar`**: `false` (por defecto, sin cambios) o `true` / `{ width = 2,
  color = <token o {r,g,b,a}> }`. Por defecto `width = 2` y color `sidebarPrimary` (o `primary`).
- Una textura por fila del pool, anclada a TOPLEFT/BOTTOMLEFT de la fila, visible solo cuando la
  fila está activa; se oculta al reciclar.
- Se anima con el mismo tween que el fondo de la fila activa, si lo hay.
- Opción hermana **`fullBleed`** (o `activeBar.fullBleed = true`): el lavado de la fila activa y la
  barra van de borde a borde del sidebar, sin el padding lateral del grupo (el artboard no lo tiene).
  Hoy el fondo de la fila queda metido ~8 px por cada lado.

## Fallback en el consumidor (mientras tanto)

QDT pinta su propia barra oro (2 px) anclada a la fila activa leyendo
`sidebar._itemFrames[id].frame` bajo `pcall`, y la recoloca en cada navegación
(`QuantumDungeonTools/wow/MainWindow.lua`, `markActive`). Se quita al vendorear la versión con
`activeBar`.

## Verificación sugerida

- `tests/sidebar_spec.lua`: con `activeBar = true`, la fila activa muestra la barra y las demás no;
  tras `SetActiveItem(otro)` y tras reciclar filas, solo la nueva activa la lleva.
- Demo: página Sidebar del Browser con `activeBar = true`.
