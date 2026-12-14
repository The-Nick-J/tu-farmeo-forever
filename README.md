# Tu Farmeo Forever

Alfa de desarrollo para WoW Forever (interfaz 16001). Compatible con el mapa base y el modo continuo de OpenMap.

## Instalar

Copia la carpeta del addon a `Interface/AddOns/TuFarmeoForever` dentro de la instalación de WoW Forever. El archivo `TuFarmeoForever.toc` debe quedar directamente dentro de esa carpeta. Reinicia WoW si está abierto y activa el addon. Para verificar el ZIP sin borrar tu historial, consulta [Instalar y probar en Forever](Data/Prueba-en-Forever.md).

## Usar

- Abre el mapa con M. Pasa el cursor por un contorno para resaltarlo y consultar el farmeo. La moneda abre el HUD. En OpenMap, acércate para ver los contornos. El buscador también incluye farmeos que todavía carecen de contorno. La casilla **Farmeos** y `/tf mapa on` o `/tf mapa off` controlan la visibilidad.
- `/tf` abre el HUD. Usa **Buscar farmeos** o `/tf buscar` para buscar por material o consultar opciones para conseguir oro. **Mi zona actual** filtra por la zona del personaje.
- Abre **Materiales** en el minimapa o escribe `/tf materiales paño de seda`. Selecciona un icono para comparar hasta tres rutas según tu nivel, ver el precio unitario de Auctionator y distinguir el rendimiento estimado del observado. Las menas y hierbas muestran puntos documentados, no spawns activos. **A pie** y **Montura** comparan escenarios del mismo recorrido; **Solo nodos** vuelve a los datos sin proyección. Desde Buscar, usa ↑/↓ para elegir y Tab o Enter para pasar a Cantidad. Con **Cantidad** puedes comparar el tiempo activo para tu meta y cuánto costaría al precio del escaneo, sin garantizar stock. Si partes con material, activa **Contar bolsas** para calcular sólo lo que te falta. Usa **Medir** para abrir el HUD de la ruta y registrar tus vueltas.
- Si no aparece una tasa o un precio, prueba `/tf materiales diagnóstico 4306`. Muestra el estado de datos, zona, profesión y Auctionator sin listar tu inventario ni tu identidad.
- Pulsa la moneda del minimapa para abrir el panel central y elige **Top farmeos**, o escribe `/tf top`. La lista abre con el nivel del personaje, separa sectores con requisitos distintos y permite consultar rutas que necesitan profesión. Ordena por oro/h estimado y usa tus sesiones completas del mismo personaje y nivel cuando existen; las cotizaciones personales se recalculan con Auctionator actual. Los resultados identifican botín parcial, referencia Classic, combate exigente y sesiones pequeñas. Escribe una zona, enemigo o botín en el buscador (por ejemplo, `/tf top arathi`). **Solo con oro/h** oculta rutas sin estimación ni medición. **Mapa** centra el sector; **Abrir HUD** prepara la ruta sin iniciar una sesión. También funcionan el clic izquierdo y derecho sobre la fila. Si escribes el nombre exacto o ID de un material del catálogo, puedes abrir su ficha de Materiales y volver a Top sin perder los filtros.
- Elige **Cómo empezar** en el menú del minimapa o escribe `/tf ayuda` para volver a abrir una guía breve del flujo.
- Los nombres de objetos en el mapa, la ficha de farmeo y las cotizaciones usan el español latino (esMX) de WoW Forever. El buscador acepta esos nombres y conserva las coincidencias con los nombres anteriores.
- La ficha y el tooltip muestran los nombres esMX de los enemigos identificados en el catálogo. Si falta un nombre, muestran el ID del PNJ y «nombre esMX pendiente». Las rutas con indicaciones generales muestran esas indicaciones.
- El buscador ordena los resultados por requisitos conocidos y oro/h disponible. **Equipo sin validar** indica que faltan datos para evaluar el equipo. El oro/h personal usa las sesiones guardadas, con la parte de subastas como estimación.
- El HUD de `/tf` muestra el tiempo activo, el total estimado y el oro/h estimado (desde el primer minuto). Puedes pausar o continuar la sesión con un botón, abrir **Buscar farmeos**, **Top** o **Historial**, y ver el progreso de la meta sin entrar a Detalles.
- Pulsa **Iniciar** para registrar automáticamente las monedas y el botín propio. El HUD separa monedas recogidas del valor potencial por vendedor y AH neta; ese valor no significa que el objeto ya se haya vendido. El reloj se pausa al abrir correo, vendedor, intercambio o subastas, y también cuando el personaje está AFK. Las muertes se anotan en el historial. **Meta** abre los comandos de objetivos de oro o materiales. Pulsa **Detener** para guardar. Una recarga de interfaz reanuda la sesión si vuelves dentro de 15 minutos con el mismo personaje. Si vuelves más tarde o cambias de personaje, la sesión previa se guarda en el historial sin contar el tiempo desconectado.
- Usa `/tf pausa` para hacer un descanso sin detener la sesión. Mientras dure, no se cuentan el tiempo, el botín, las monedas ni las muertes. `/tf continuar` desactiva la pausa manual, pero mantiene la pausa automática si sigues AFK o con una transacción abierta. La pausa manual se conserva al recargar la interfaz.
- En la casa de subastas, pulsa **Escanear con Auctionator** y luego **Escaneo completo** en la pestaña nativa. Auctionator gestiona la disponibilidad del escaneo y avisa cuando actualiza las cotizaciones. Un nuevo escaneo actualiza las estimaciones activas.
- El menú del minimapa **Historial** y `/tf historial` muestran tus últimas sesiones. Selecciona una para ver las monedas y los tres objetos más valiosos con su precio guardado, sin recalcularlo con el escaneo actual. `/tf competido on` marca el farmeo seleccionado como concurrido durante 30 minutos y lo baja en el Top; `/tf competido off` lo libera. `/tf meta oro 50` fija una meta de 50 oro; `/tf meta objeto Tierra elemental 10` fija una meta de 10 materiales; `/tf meta borrar` la quita.
- Si necesitas reportar un fallo, copia el mensaje con el prefijo **Tu Farmeo Forever** del chat. `/tf diagnostico` muestra el estado del mapa, catálogo, marcas y Auctionator.
- El oro/h de referencia combina tasas públicas de botín de WoW Forever con los precios recientes de Auctionator. Si falta una muestra de Forever, la ficha identifica la referencia histórica de Classic 1.12. Se calcula para un ritmo de referencia indicado en la ficha y descuenta un 5 % de comisión de subasta si el objeto se vende.

## Cómo calcula el Top

El oro/h efectivo multiplica el valor de botín por baja por las bajas estimadas o medidas en una hora completa. Cuando existen sesiones completas de al menos cinco minutos para esa ruta, nivel y personaje, se calcula el ritmo observado con monedas y botín revalorados a precios actuales. Los resultados medidos muestran el número de sesiones y minutos usados. Las filas por sector conservan sus estimaciones: el historial personal no identifica en qué sector se obtuvo el botín. Los precios de AH siguen siendo potenciales y dependen de la cotización exacta actual de Auctionator.

Si falta una medición comparable, el cálculo toma el nivel más alto de los objetivos y reduce el ritmo de referencia a medida que aumenta la dificultad. Estima por separado la proporción del tiempo que se pierde al recuperar salud o maná. La curva es una heurística conservadora y puede variar con la clase, el equipo y el recorrido. Los niveles de los enemigos y las tasas de botín se atribuyen a la ruta completa. Una estimación por sector necesitaría datos de enemigos y de botín del mismo sector.

Los nombres de enemigos provienen de las [capturas esMX de WoW Forever recopiladas por QuestieDB](https://github.com/Questie/QuestieDB/blob/3d6ad7a607cb17a693858dca58f9e08303402aec/l10n/Forever/traces/lookupNpcs/esMX.lua). Para agregar objetivos, registra sus IDs de PNJ en `enemyIDs` y deja las indicaciones del recorrido en `target`. Los modelos de botín también admiten `enemyIDs` para el crédito del tooltip y conservan `targets` como texto alternativo.

## Efectos de botín

Al recoger botín durante una sesión, el HUD agrupa las recogidas cercanas, anima el acumulado y reproduce los sonidos de moneda breve y lluvia de monedas. Las recogidas destacadas lanzan monedas que suben, caen y rebotan dos veces sobre un halo dorado; el total sigue contando mientras ocurre el efecto. Los sonidos vienen activados por defecto y el botón **SFX** ajusta su volumen desde el addon sin cambiar los controles globales de WoW. **FX** activa o desactiva juntos el sonido y las animaciones. Las rachas cuentan recogidas agrupadas y se reinician tras siete segundos. Los avisos destacados comparan con la mediana de recogidas recientes de la misma sesión después de seis muestras con valor. Al detener, se conserva la mejor recogida junto a los totales. Usa `/tf efectos off` para desactivar las animaciones, `/tf sonido off` para silenciar las recompensas, `/tf sonido on` para volver a activarlas y `/tf sonido probar` para comprobar el audio.

Los audios `CoinDrop` y `CoinShower` proceden de Survivor UI, de morderous, y se incluyen bajo GPL-3.0 con su licencia y atribución en `Sounds/`. Las variantes del slider se generan a partir de esos WAV fuente mediante `tools/generate-reward-sounds.js`.

## Registro y valoración de sesiones

Se registran las líneas de chat de botín propio que emite Forever durante una sesión, incluida la parte de monedas que recibe el personaje si está en grupo. Cada línea identificada cuenta una vez. El HUD marca el registro como parcial cuando llegan datos ilegibles o sin identificador. Si la ventana de correo, comerciante, intercambio o subastas está abierta, se omiten los mensajes de botín ambiguos y el reloj se pausa automáticamente. Una recarga reanuda la sesión por hasta 15 minutos para el mismo personaje; si no se reanuda, queda guardada en el historial.

Al guardar se conserva, por enlace de objeto y variante, la cantidad, la cotización unitaria de Auctionator en cobre, su antigüedad en días cuando está disponible, los importes bruto y neto y el precio de vendedor por separado. Se usa una cotización de hasta tres días que Auctionator clasifique como exacta para el enlace. La API define qué variantes distingue. Si falta una cotización vigente o datos del objeto al cerrar, el historial conserva esa condición y aplica el precio de vendedor disponible. El total estimado elige vendedor o la subasta neta, según el mayor valor aplicable. Las valoraciones guardadas quedan fijas al detener la sesión.

## Pruebas locales

Ejecuta desde la raíz del repositorio con Lua 5.1.

- **Sesión y Auctionator** con `lua tests/session.lua`. Cubre botín propio esMX, stacks, transacciones, deduplicación, carga diferida, cierre, precios históricos y acceso al control nativo de escaneo.
- **Ranking e integración del HUD** con `lua tests/ranking.lua`.
- **Localización y buscador** con `lua tests/localization.lua`.
- **Navegación y mapas simulados** con `lua tests/navigation.lua`.
