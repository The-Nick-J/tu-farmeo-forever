# Datos de combate en campo abierto

Fuente y atribución: Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables

Los datos derivados de esta fuente en CombatLevels.lua y OnlineDrops.lua se comparten bajo [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Se conservan los avisos adicionales en [LICENSE-material-drops.txt](LICENSE-material-drops.txt).

Se utilizó [shared.json](https://github.com/valcheffnet/DropTables/blob/df2977c5b4df55bbe4afdf0b325719205774dbc5/data/shared.json) con SHA-256 `990516DD05563B9FA4B03D1C5D5E5C52F40940610E75BA846FDE392106E56B4F` y su [documentación](https://github.com/valcheffnet/DropTables/blob/df2977c5b4df55bbe4afdf0b325719205774dbc5/data/README.md).

## Puntos de búsqueda

Se cruzaron los objetivos de 73 rutas con su mapa. De las 71 coincidencias, 69 tenían una concentración suficiente para proponer un punto. Darkshore Twilight y Devilsaur Leather quedaron sin punto nuevo por escasez de observaciones. Formula Deadwind y Recipe Nature conservan su referencia histórica. Las siete rutas de mazmorra conservan las entradas.

En la cuadrícula de 50 × 50 se toma el centro de cada celda observada. Para una clave k, las coordenadas porcentuales son 2 × floor(k / 50) + 1 y 2 × (k % 50) + 1. Se consideran zonas con al menos tres registros y un 10 % del total localizado del objetivo. Se busca la celda observada con más registros dentro de un radio de seis puntos porcentuales. En los empates se priorizan la menor suma ponderada de distancias cuadráticas y luego la frecuencia de la propia celda. Se exigen al menos tres celdas y seis registros de apoyo. El campo support representa observaciones cercanas. No mide cuántos enemigos hay vivos ni su tiempo de reaparición.

Las rutas de naga del sur y múrlocs Branquiazul usan los objetivos 1907 y 1024/1027, respectivamente. En Tierras Inhóspitas se separaron los elementales menores (2735), mayores (2736, x > 10 %) y normales (92, x > 30 %) según el sector. El índice 0 corresponde a la ruta completa.

## Niveles y botín

Se ajustaron intervalos y categorías de élite según los objetivos de cada ruta. Se recalcularon cuatro perfiles con observaciones individuales del grupo 1. Para cada objeto se suma, por enemigo, el número de cadáveres con botín multiplicado por la cantidad observada y dividido por los cadáveres abiertos. El resultado se divide por las bajas totales. Las monedas usan la misma operación en cobre. Los perfiles seleccionan objetos recurrentes con al menos dos unidades observadas y datos de valoración disponibles.

| Ruta | Bajas | Cadáveres abiertos |
| --- | ---: | ---: |
| Elementales de Tierras Inhóspitas | 605 | 434 |
| Lobos de Riverglades | 162 | 96 |
| Naga del sur | 290 | 221 |
| Tortugas de Tanaris | 477 | 466 |

Los naga se valoran con la almeja cerrada. Los perfiles no pronostican el precio al que se conseguirá vender el botín.

## Conciliación de Top y Materiales

En Top se reemplazaron los perfiles de Tierras Inhóspitas y los Jadefire del sur por el mismo [snapshot 0ff0c81e](https://github.com/valcheffnet/DropTables/blob/0ff0c81ea041c9570dc76cf7384b70c13b4ec1a1/data/shared.json) de Materiales (SHA-256 `6681eb2eb0bb52d0bb157997b0d79b322b4baa318da0efff270a3d2342e0d51b`). No se suman los dos snapshots ni las aportaciones de EG Link y Everloot por separado. También se verificó el snapshot anterior: los datos de Tierras Inhóspitas pasaron de 605/434 a 258/219 bajas/aperturas en el nuevo corte. Es un cambio de muestra, no una caída observada del rendimiento.

| Campamento | NPC | Bajas | Abiertos | Apariciones del material |
| --- | --- | ---: | ---: | --- |
| Oeste, elementales menores | 2735 | 134 | 105 | Tierra elemental 11; sal de roca profunda 23 |
| Suroeste, elementales superiores | 2736 | 70 | 63 | Tierra elemental 2; núcleo de tierra 2; sal 15 |
| Sur, elementales de roca | 92 | 54 | 51 | Tierra elemental 6; sal 8 |
| Ruinas de Constellas, Frondavil | 7106, 7110 | 48 | 38 | Paño de tejido mágico 6; paño rúnico 7; tela vil 1 (3 unidades) |

La ruta sur ya se puede consultar en **Materiales**, sin duplicar la ruta general. Las tasas son **unidades por baja**, calculadas con la misma corrección de aperturas que Materiales. Se usa el bucket solitario de cada NPC y el mapa documentado corrobora la asociación; las tablas públicas no separan el botín dentro de un mismo mapa por celda. Las monedas se recalculan del mismo bucket. Para entrar a la valoración se exige un mínimo de tres cadáveres abiertos con el ítem y un objeto de la selección con metadatos verificables. Eso no convierte la muestra en exhaustiva. Los materiales con evidencia limitada o ausentes del perfil curado se enumeran sin valor en `coverageFocus`; no se agregan como gotas de tasa cero. El combo sur de Jadefire recupera el valor de los paños y separa la tela vil (muestra de un cadáver). No se confunde con Jadefire Run al norte (7107/7108).

Se cotejaron además los NPC exactos de Materiales contra los modelos curados de Top. Las diferencias sin conciliación numérica se señalan en Arathi Secacorteza, ogros de Bosque del Ocaso, Esencia viva de Frondavil, gnolls de Crestagrana y fúrbolgs Nevada. Se dejan fuera mezclas de NPC distintos y tasas Classic. Los campos `pace` de estos registros se conservan como referencias históricas de Materiales/generadores; no son evidencia de rendimiento en Top.

Para reproducir el dato (desde el repositorio):

```sh
python3 tools/reconcile-combat-drops.py /tmp/DropTables/data/shared.json Data/OnlineDrops.lua --check
```

Debe ser el snapshot indicado. Las tablas derivadas de Drop Tables siguen CC BY-SA 4.0 con los [avisos completos](LICENSE-material-drops.txt).
