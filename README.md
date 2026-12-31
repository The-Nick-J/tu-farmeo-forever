# Tu Farmeo Forever

Addon **2.0 beta** para WoW Forever. Te ayuda a elegir rutas de farmeo, comparar materiales y registrar sesiones.

## Instalación

1. Cierra el juego y copia `TuFarmeoForever` en `World of Warcraft/_forever_/Interface/AddOns/`.
2. Abre WoW Forever y activa el addon en la lista de addons del personaje.

Funciona con el mapa normal y con OpenMap. Auctionator es opcional y se necesita para consultar precios de subasta.

## Idioma / Language

- El idioma sigue al de WoW. Para cambiarlo abre el icono del minimapa, pulsa la rueda dentada y elige **Automático**, **Español** o **English**. Confirma con **Aplicar y recargar**. También puedes usar `/tf ajustes`.
- The addon uses Spanish on Spanish clients and English on other clients. Click the minimap icon, then the gear, or type `/tf settings`. Select a language and click **Apply and reload**.

## Quick start in English

Open `/tf top` for farms at your level or `/tf materials` to compare gathering routes. Search in English or Spanish. Click **Map** to locate a farm or **Open HUD** and **Start** to track loot. Use **Compact** to shrink the HUD and `/tf history` to review sessions by route. Auctionator is optional. A scan updates auction prices, and estimated sales are separate from coins collected.

## Uso básico

- Pulsa el icono del minimapa para abrir **Top farmeos**, **Materiales**, **Buscar farmeos** o **Historial**. También puedes usar `/tf`, `/tf top`, `/tf materiales` y `/tf buscar`.
- En **Top**, usa **Fijar** para guardar una ruta o sector y encuéntralo en **Favoritas**. La pestaña respeta tu nivel, búsqueda y filtros. Pulsa **Fijada** para quitarla.
- En el mapa, pasa el cursor por una zona para ver detalles; selecciónala para abrir su ficha o centrar el mapa.
- Inicia una sesión desde una ruta para registrar monedas y botín. El HUD separa las monedas del valor estimado del botín. Pulsa **Compactar** para reducirlo o abre **Historial** para comparar sesiones por ruta.
- En la casa de subastas, pulsa **Actualizar precios · Tu Farmeo Forever**. En Top, usa la rueda sobre una ruta para recorrer su botín y comparar precios unitarios.

El precio de subasta es una estimación: el addon no puede saber si un objeto se vendió. Algunas rutas o precios pueden estar incompletos durante la beta.

## Opciones de la beta

- En **Top**, **Mi historial** ordena por oro/h potencial de sesiones propias en solitario. **Estimaciones** muestra el valor por baja sin inventar bajas/h. Abre **Ver sectores** para comparar los campamentos de Tierras Inhóspitas sin mezclarlos. Las pestañas mantienen tu búsqueda.
- En **Top**, compara primero las rutas con más evidencia. El oro por hora depende de tu ritmo y de los precios del último escaneo.
- En **Historial**, **Copiar resumen** prepara texto de la sesión seleccionada con tiempo activo, monedas, valores potenciales al guardar y botín destacado. No publica nada en el chat.
- En **Top farmeos**, **Mi zona** limita la lista al mapa donde estás, sin borrar tu búsqueda ni cambiar el farmeo activo. **Todas las zonas** vuelve a mostrar opciones globales.
- En el HUD ampliado, **Detalles** muestra todo el botín, incluso el que aún no tiene precio. Usa **Botín anterior/siguiente** para recorrerlo sin parar el cronómetro. **Ver unidades/h** ordena por cantidad y muestra el ritmo por objeto desde un minuto activo, sin depender de precios de subasta.
- En **Materiales**, **Ver recetas** aparece si el material es ingrediente de alguna receta del catálogo. Compara venderlo tal cual con fabricar y vuelve al mismo material sin perder la cantidad ingresada.
- Con `/tf materiales navidad` puedes buscar huevo pequeño, sal de roca y nieve de temporada.
- Para ver solo rutas de inicio, escribe `/tf catalogo inicial` y luego `/reload`. Vuelve con `/tf catalogo completo` y `/reload`. Se conserva tu historial.

## Si algo falla

Escribe `/tf diagnostico` y copia al reportar el mensaje que aparece en el chat con el prefijo **Tu Farmeo Forever**.

La moneda del minimapa se mueve con **Shift + arrastrar**; el clic normal abre el menú centrado. Puedes restablecer la posición desde **Ajustes**.
