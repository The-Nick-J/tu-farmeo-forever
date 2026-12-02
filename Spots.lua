local _, addon = ...
addon.spots = {
    {
        id = "condores", map = 1433, minLevel = 16, market = {},
        name = "Tough Condor Meat", zone = "Montañas Crestagrana",
        enemyIDs = {428},
        target = "Busca los cóndores al norte y al sur del lago Everstill.",
        loot = "Tough Condor Meat, Small Egg y Light Feather → Casa de subastas",
        keywords = "carne dura de cóndor huevo pequeño pluma ligera",
        color = {.57, .76, .91},
    },
    {
        id = "perlas", map = 1437, minLevel = 20, market = {}, areaMinLevels = {20, 25},
        name = "Iridescent Pearl", zone = "Los Humedales",
        enemyIDs = {1024, 1027},
        target = "Busca múrlocs costeros y abre las almejas del botín. Comprueba qué enemigos las sueltan en tu ruta.",
        loot = "Iridescent Pearl → Casa de subastas",
        keywords = "perla iridiscente",
        color = {.53, .76, .81},
    },
    {
        id = "pieles", map = 1434, minLevel = 30, market = {},
        name = "Pieles y botín gris", zone = "Norte de Vega de Tuercespina",
        target = "Mata bestias desollables cerca de Nesingwary y del lago Nazferiti.",
        loot = "Bristly Whisker → Vendedor · Cuero → Casa de subastas",
        color = {.68, .77, .48},
    },
}
