# FR-159 — La sonda de media de FR-158 da falso negativo en WoW Forever: la media completa se declara rota

**Solicitante:** Spotter (M1/F4, Craft v2.53.0 build 55 vendoreado), 2026-12-14.
**Componente:** `Craft/Craft.lua` (`probeMedia`, `Craft._pickMedia`, `MEDIA_SENTINEL`, `warnMedia`).
**Tipo:** bug (regresión de FR-158).
**Prioridad:** Alta. En Forever, cualquier addon cuya copia de Craft gane LibStub se queda sin las fuentes
ni los iconos de Craft. Si no hay otro addon con Craft cuya fuente ya esté cargada, cae a las fuentes del juego.
**Estado:** 🟡 implementado en dev (2026-12-14), sin release; falta verificarlo in-game en Forever.

## Síntoma

WoW Forever 1.60.1 (`## Interface: 16001`), con Spotter (Craft build 55) y QuantumDungeonTools (Craft build 53)
instalados. Gana la copia de Spotter. **Tras un reinicio completo del cliente**, sin redesplegar nada, el chat dice
al entrar:

```
Craft: Spotter trae Craft sin media (falta Inter-Regular.ttf); fuentes del juego en su lugar (sin iconos).
```

En otra sesión el mismo aviso salió como `…; usando la de QuantumDungeonTools.` (estado `rebased`).

**La media está completa.** `Spotter/libs/Craft/media/` tiene los mismos 80 archivos que la de QDT, e
`Inter-Regular.ttf` es idéntico byte a byte (md5 `fdb50e0d48cdcf775fa1ac0dc3c33bd4`, 407 056 bytes). Los atributos y
las ACL son iguales, no hay enlaces ni juntions, y las rutas de `_MEDIA` son correctas.

## Medidas (sonda de Spotter `/spotter check font`, `dev/CheckCraft.lua`)

La sonda crea un `FontString` nuevo **ya dentro del juego** (mucho después de `PLAYER_LOGIN`) y llama a
`SetFont(ruta, 12, "")` una vez por ruta:

| Ruta (`Interface\AddOns\<host>\libs\Craft\media\…`) | `SetFont` devuelve |
|---|---|
| `Spotter/Inter-Regular.ttf` | `false` |
| `QuantumDungeonTools/Inter-Regular.ttf` | `true` |
| `Spotter/Inter-Medium.ttf` | `false` |
| `Spotter/Inter-Bold.ttf` | `false` |
| `Spotter/BettoGeo-Medium.ttf` | `false` |

Hecho tras un reinicio completo y sin desplegar nada (el mismo resultado se vio en dos sesiones). Estado de Craft al
medir: `build 55, mediaState = fallback` (en la otra sesión, `rebased`). El mismo archivo, desde otra carpeta,
carga.

## Causa (hipótesis, sin aislar)

**Principal: `SetFont` con una TTF que el cliente aún no ha cargado devuelve `false` mientras la carga va en
segundo plano.** `Theme.lua` ya dice que las TTF «cargan async» (`_armFontProbes` y su sondeo de anchos). Encaja
con todas las medidas:
- La de QDT da `true` porque la copia de Craft del propio QDT (build 53, sin sonda) ya la había pedido y cargado.
- Las de Spotter dan `false` porque nadie las había pedido antes. FR-158 evita a propósito pedir fuentes de una
  carpeta «rota», así que nunca llegan a cargarse.
- La sonda de `_pickMedia` hace **un solo** `SetFont` síncrono al cargar el archivo y guarda el resultado en
  `Craft._mediaProbe[root]` para toda la sesión. Un `false` transitorio queda como «rota» para siempre.
- En la sesión que salió `fallback`, también falló la de QDT: en ese momento tampoco estaba cargada.

**Sin descartar:** que el cliente de Forever guarde en caché el «file not found» de la primera petición de una ruta.
En ese caso también sobra el `false` de una sola llamada, pero un segundo intento no lo arreglaría. Para distinguir
las dos hipótesis: llamar `SetFont` a la misma ruta de Spotter dos veces, separadas unos segundos, sin `/reload`. Si
la segunda da `true`, la carga es asíncrona. Esta medida **no se ha hecho** porque el owner prefirió llevarse el
fallo a Craft directamente.

Contexto: FR-158 nació con un error real, `Invalid font asset (…Spotter…Inter-Regular.ttf): file not found`, cuando
a esa copia le faltaba la media de verdad. La sonda distinguía bien ese caso, pero confunde «aún no cargada» con
«no existe».

## Causa confirmada (medido in-game, Forever 1.60.1, 2026-12-14)

Un addon de prueba hizo `SetFont` desde código de addon sobre TTF nuevas (rutas en Spotter, QDT y una carpeta suelta):
`false` al cargar el archivo y en `PLAYER_LOGIN`, **`true` en todas a los 5 s**. El cliente convierte cada TTF nueva a su
caché (`_forever_\Fonts\override_<hash>.slug`, una por ruta) y mientras tanto `SetFont` devuelve `false` **sin error**.
Un archivo que de verdad falta **lanza** `Invalid font asset (…): file not found`. FR-158 tomaba el `false` por «rota»,
así que la copia nunca volvía a pedir sus fuentes, no se convertían y el falso negativo se repetía en cada reinicio.
(Las pruebas con `/run` daban `false` siempre: corren bajo `ForceTaint_Strong`, no sirven para medir esto.)
Una vez convertida, la ruta carga a la primera en sesiones siguientes: en esta máquina Spotter ya no lo reproduce;
para reproducirlo hay que borrar `_forever_\Fonts\override_*` (se regeneran solos).

## Solución aplicada

`probeMedia` hace `pcall(SetFont)`: solo un **error** marca la carpeta como rota; un `false` cuenta como cargable
(Theme ya re-mide cuando la fuente asienta, bug #4). Sin temporizadores. El error de la sonda ya no se propaga
(antes salía en BugSack una vez por carpeta rota). Mock: `MockMissingFiles` lanza, `MockLoadingFiles` devuelve `false`.
Tests en `tests/media_spec.lua` (2 nuevos).

## Propuesta (original)

1. **No decidir «rota» con un `SetFont` síncrono.** Opciones, de más a menos robusta:
   - Comprobar si el archivo existe sin cargarlo, si el cliente lo permite. Por ejemplo, `GetFileIDFromPath` o una
     textura de la misma carpeta (`lucide.tga`) con `SetTexture` y `GetTexture`/`GetTextureFilePath`. Hay que medir
     en Forever cuál da un resultado fiable.
   - Dar a la sonda un plazo: con `false`, reintentar con `C_Timer` (como `_armFontProbes`) antes de declarar la
     carpeta rota, y aplicar `rebased`/`fallback` solo al vencer el plazo. Si la carpeta propia carga dentro del
     plazo, volver a `ok` y notificar al tema (`_pickMedia` ya sabe avisar a Theme de un cambio).
   - Como mínimo, no guardar un `false` en `_mediaProbe` como definitivo: volver a probar en `PLAYER_LOGIN` y en la
     siguiente llamada a `resolveMedia`.
2. **El aviso `warnMedia` solo cuando el resultado sea definitivo** (tras el plazo), para no acusar a un consumidor
   bien empaquetado.
3. Mantener lo que FR-158 sí acertaba: una copia a la que de verdad le falta `media/` no contagia a las demás.

## Verificación pedida

- **Forever 1.60.1:** Spotter + QDT, reinicio completo. Sin aviso de Craft, `Craft.mediaState == "ok"` y
  `mediaPath` en la carpeta de Spotter.
- **Forever, Spotter SOLO (QDT desactivado):** mismo resultado. Es el caso de un usuario final, donde hoy cae a las
  fuentes del juego.
- **Regresión de FR-158:** una copia con `media/` incompleta (sin `Inter-Regular.ttf`) sigue cayendo a la de otra
  copia, con el aviso.
- **Retail 12.1.5:** sin medir en Spotter. Comprobar si la sonda síncrona también da falso negativo allí.

## Fallback en el consumidor (mientras tanto)

Spotter no hace nada: la copia vendoreada es de solo lectura. Con QDT instalado, Craft usa su media (`rebased`) y no
se nota. Sin QDT, las ventanas de Craft salen con las fuentes del juego y sin iconos. El panel de Spotter apenas lo
nota: sus botones usan iconos del juego. Al cerrar este FR se re-vendorea el build nuevo con
`scripts/vendor-libs.ps1`.
