# Materiales: instalar y probar en WoW Forever

Este ZIP contiene solamente **Tu Farmeo Forever**. Auctionator y OpenMap son independientes: el addon abre sin ellos; para ver precios necesitas Auctionator y haber escaneado la casa de subastas correspondiente. Para abrir el mapa funciona el cliente base.

1. Cierra WoW. En Battle.net, selecciona **WoW Forever** y abre la ubicación de esa instalación. En la carpeta de esa versión, busca `Interface/AddOns`.
2. Si ya tienes el addon, guarda una copia de la carpeta antigua fuera de `AddOns`. Descomprime el ZIP dentro de `AddOns`: `TuFarmeoForever.toc` debe quedar directamente en `AddOns/TuFarmeoForever`, sin una segunda carpeta con el mismo nombre. No reemplaces `WTF`, donde vive tu historial.
3. Abre el juego y activa **Tu Farmeo Forever**. No hace falta activar **Cargar accesorios antiguos** para un cliente con interfaz 16001.

## Prueba rápida (sin obligación de farmear)

- **Menú:** pulsa la moneda del minimapa. Debe abrir el panel central con seis accesos; vuelve a pulsarla, usa la X o presiona Esc para cerrarlo. Abrirlo no empieza ni pausa una sesión.
- **Top:** escribe `/tf top arathi`, prueba **Solo con oro/h** y pulsa **Mapa** o **Abrir HUD**. El primero centra el sector; el segundo abre el HUD sin empezar a contar ni sustituir una sesión activa. **Limpiar** vuelve a mostrar todas las rutas que cumplen tus filtros.
- **De Top a Materiales:** escribe `/tf top paño de seda` (también sirve `4306`). Aunque la lista de combate esté vacía, se muestra el icono del objeto. Pulsa **Abrir en Materiales** y luego **Volver a Top**: se conservan búsqueda, nivel y filtros. El cambio de panel no afecta el farmeo activo.
- **Seda:** escribe `/tf materiales paño de seda`. Prueba seleccionarla con flechas y escribe `40` en **Cantidad**. Según tu nivel, aparecen hasta tres rutas. Si bien el rendimiento es orientativo, puedes comparar minutos o abrir el mapa para ver el inicio de una ruta.
- **Meta de seda:** pon `40`, activa **Contar bolsas** y elige **Usar meta y medir**. Con 12 paños en bolsas, la meta del HUD debe ser 28 paños nuevos. Pulsa **Iniciar** tú mismo. Una meta diferente ya activa se conserva; usa **Medir** si solo quieres medir la ruta. Prueba pausar, recargar durante la sesión y detener: el resumen debe mantener el progreso del botín registrado.
- **Resultado e historial:** pulsa **Detener** en el HUD para ver el resultado de esa sesión. Compara las monedas recogidas con el valor de vendedor y el de subasta (estimado, no una venta); revisa la meta y el botín guardados. Una sesión de menos de un minuto no muestra oro/h; antes de cinco minutos, la tasa aparece como preliminar. Abre otra sesión con `/tf historial` y elige **Ver en el mapa** si la ruta sigue disponible. Abrir el mapa no cambia tu sesión activa.
- **Precios:** si falta la cotización, abre la subasta y haz el escaneo en Auctionator. Vuelve a Materiales: una cotización vigente permite calcular oro/h; un precio antiguo o sin fecha no. No necesitas comprar ni vender para probarlo.
- **Hierro:** escribe `/tf materiales 2772`. Si tu personaje puede extraerlo, prueba **A pie** y abre una ruta para ver la marca inicial y, cuando exista, un tramo turquesa. Cierra el mapa y vuélvelo a abrir: el tramo anterior no debería quedar ahí. Son referencias, no waypoints ni un mapa de nodos activos.
- **Prueba opcional de calibración:** pulsa **Medir**, luego **Iniciar**, y confirma que el HUD indica el material. Sal de la zona y comprueba que el reloj se pausa; vuelve al recorrido y detén la sesión al terminar. En la ficha, **Tu ritmo** muestra dos requisitos: 2 sesiones aptas (cada una de al menos 5 min activos) y 15 min activos en total. Dos sesiones de 5 min deben marcar 2/2, pero solo 10:00/15:00. Una sesión válida sin botín suma tiempo; una en grupo no cuenta. **Detener** explica el resultado y **Volver a Materiales** abre la misma ruta si sigue siendo compatible. Ninguno de estos botones inicia una sesión por ti.

Si algo no coincide, ejecuta `/tf materiales diagnóstico 4306` (o `2772` para hierro). Copia solo las líneas con **Tu Farmeo Forever · Materiales** y cuenta qué esperabas ver. No compartas tu carpeta `WTF`, nombre de cuenta ni capturas con chat privado.

Las pruebas automatizadas cargan el addon desde el ZIP en un simulador mínimo de la interfaz. No sustituyen esta prueba en el cliente de WoW. Véase [cómo se calculan las tasas](Fuentes-materiales.md).
