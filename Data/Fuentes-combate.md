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
