# FR-158 — Si a la copia ganadora le falta `media/`, la fuente rota se contagia a TODOS los consumidores

**Solicitante:** Spotter (vendoreo de v2.52.0 sin la media generada), 2026-12-13.
**Componente:** `Craft/Craft.lua` (`Craft.mediaPath`) y `Craft/theme/Theme.lua` (tokens `font*`,
`Ctx.applyFont`, `_armFontProbes`).
**Tipo:** robustez (bug latente).
**Prioridad:** Alta (un solo consumidor mal empaquetado rompe la UI de todos los demás).
**Estado:** ✅ implementado y verificado in-game (2026-12-13), release v2.53.0.

## Síntoma

Con Spotter cargando una copia de Craft **build 54** cuyo `media/` solo traía los 25 archivos
versionados (faltaban Inter/Geist, `lucide*.tga` y `shape_*.tga`, que están gitignored y
`git archive` no exporta), **todos** los addons con Craft (Bis, Coffer, SMRT, QDT, Craft_Browser…)
fallaban al arrancar:

```
3x FontString:SetFont(): Invalid font asset (Interface\AddOns\Spotter\libs\Craft\media\Inter-Regular.ttf): file not found
[Spotter/libs/Craft/theme/Theme.lua]:950: in function '_armFontProbes'
[Spotter/libs/Craft/theme/Theme.lua]:970: in main chunk
```

## Causa

- El registro versionado (`Craft.register`, bug #1 de CLAUDE.md) hace que gane la copia de **build
  más alto**, y con ella su `Theme.lua` y sus tokens `font`/`fontMedium`/`fontBold`/`fontMono`, que
  apuntan a **su** `Craft.mediaPath`. Todos los consumidores pintan con las rutas de esa copia.
- No hay ninguna comprobación de que esa `media/` esté completa. El fallback de `Ctx.applyFont`
  (si `SetFont` devuelve `false`, cae a `t.font`) no sirve aquí: la que falla es justo `t.font`.
- Resultado: texto sin fuente en todos los addons, y los iconos/shapes (atlas `lucide.tga`,
  `shape_*.tga`) igual de rotos aunque sin error visible.

El fallo de empaquetado de Spotter ya está corregido en su `vendor-libs.ps1`. Este FR es para que
Craft **resista** al próximo consumidor mal empaquetado.

## Propuesta

1. **Registro de raíces de media.** Cada copia, al cargar `Craft.lua` (antes del early-return),
   añade su `mediaPath` a una lista compartida (`Craft._mediaRoots`, con su build), igual que hoy
   rellena `CRAFT_BUILD` por copia.
2. **Validar la raíz ganadora una vez.** Al armar el tema, sondear `Inter-Regular.ttf` de la raíz
   ganadora con un FontString oculto (`SetFont(...) == false` ⇒ no existe). Si falla, recorrer las
   demás raíces (de build mayor a menor) y quedarse con la primera cuya fuente cargue: los tokens
   `font*`, y también el atlas de iconos y `Shapes.lua`, se resuelven contra esa raíz.
3. **Último recurso.** Si ninguna raíz carga, usar `STANDARD_TEXT_FONT` (como ya hace
   `T.localeFont` en CJK) para que el texto se vea, y avisar **una vez** por chat con la ruta que
   falta (`Craft: media incompleta en <addon>; usando <raíz>`), para que el autor del consumidor
   lo vea.
4. **Que la sonda no dispare el error.** Si el cliente saca el «Invalid font asset» incluso cuando
   `SetFont` devuelve `false`, la validación del punto 2 tiene que hacerse una sola vez y con una
   sola ruta, no desde `_armFontProbes` con las cuatro (hoy salen «3x»).

Por decidir al implementar: si basta con validar `Inter-Regular.ttf` o hace falta un archivo
centinela por categoría (una fuente, `lucide.tga`, un `shape_*.tga`); las texturas no devuelven
`false` de forma fiable, así que puede que la validación de fuentes tenga que decidir la raíz de todo.

## Fallback en el consumidor (mientras tanto)

Ninguno posible desde fuera: el consumidor no controla qué copia gana. Lo que hay que hacer es
**vendorear la media completa**: copiar `Craft/media/` del árbol de trabajo de Craft (en el mismo
commit que el tag) además de lo que exporta `git archive`. Spotter ya lo hace
(`scripts/vendor-libs.ps1`); los demás consumidores que vendoreen con `git archive` deben
comprobarlo.

## Demo en Craft_Browser

Botón en la página de Theme (o en `/craft fontprobe`) que simula una raíz ganadora rota (ruta de
media inexistente) y muestra qué raíz se elige y el aviso de chat, sin tener que instalar un
consumidor roto.

## Implementación (2026-12-13)

- `Craft/Craft.lua`, sección «Media fallback»: `Craft._mediaRoots` (carpeta → build),
  `Craft._mediaProbe` (carpeta → carga/rota), `Craft.mediaState` (`"ok"` | `"rebased"` |
  `"fallback"`), `Craft.addMediaRoot`, `Craft.resolveMedia`, `Craft._pickMedia` y el gancho
  `Craft._setMediaBroken` (tests y demo). Centinela: `Inter-Regular.ttf`, que decide también de
  qué carpeta salen iconos y shapes (las texturas no avisan si falta el archivo).
- Cómo se conocen las carpetas: la ganadora registra la suya y la de la ganadora anterior
  (`mediaPath`/`BUILD` antes de la mejora); una copia que pierde la carrera llama a
  `addMediaRoot` desde su early return; y `Craft.register` lee de la pila (`debugstack`) la
  carpeta de la copia que registra, lo que cubre las copias anteriores a FR-158 que carguen
  después de la ganadora.
- Solo se sondean otras carpetas mientras no haya una sana: una ganadora completa no paga ningún
  error. Cada carpeta rota cuesta un «Invalid font asset», una sola vez.
- `Craft/theme/Theme.lua`: `localeFont` (y por tanto `applyFont`) y `_armFontProbes` pasan las
  rutas por `Craft.resolveMedia`; `T._onMediaChanged` re-sondea y re-aplica el tema cuando la
  carpeta cambia tras la carga.
- Límites: una copia anterior a FR-158 que carga ANTES de la ganadora y no fue la ganadora previa
  no se conoce. Los iconos ya pintados antes de un cambio de carpeta conservan su ruta hasta que
  el componente se vuelve a construir.
