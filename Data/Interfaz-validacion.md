# Interfaz en revisión

La implementación local contiene una primera capa visual opcional sobre las pantallas existentes. En Ajustes, el selector cambia entre Clásico y Moderno sin recargar. Movimiento reducido desactiva las transiciones. Ambas preferencias se guardan en SavedVariables. El modo inicial es Moderno. Las selecciones y las sesiones conservan sus datos.

Visual.lua gestiona las luces, el relieve visual, la entrada escalonada y el pulso de selección. Top moderno muestra seis tarjetas en tres columnas y dos filas. La inclinación afecta solo a una franja decorativa. Los controles y el texto mantienen su posición. La API de interfaz de WoW carece de la transformación de perspectiva de Bevy. No se añaden sonidos al pasar el cursor. Los créditos de audio existentes siguen en Sounds/CREDITS.md.

Los retratos solicitan modelos de NPC al cliente y muestran un marcador cuando no se confirma su carga. El botón del retrato recorre los NPC registrados para la ruta o sector. Divine Shield requiere una prueba audible y confirmación explícita mediante /tf divine confirmar. Usa el volumen de efectos del juego; el control del addon lo silencia al 0%. Los archivos de sonido propios conservan sus niveles predefinidos. El ID 569738 requiere validación en Forever.

La referencia visual consultada fue el selector de cartas de [Azeroth Survivors](https://github.com/OutThisLife/azeroth-survivors-re/blob/main/crates/benilla-app/src/survivors/cards.rs). No se copiaron código ni recursos de ese proyecto. Sus licencias de motor MIT y Apache-2.0 no sustituyen los derechos sobre recursos del juego.

## Pruebas automatizadas

tests/visual-modes.lua comprueba el selector, las preferencias guardadas, la conservación de selección e idioma, el movimiento reducido, los callbacks y el reinicio de la animación. La suite incluye navegación, mapas, sesiones, filtros, precios y sonido con una interfaz simulada. La simulación no valida modelos ni reproducción real.

## Validación pendiente en WoW Forever

Comprobar el contraste y los textos en diferentes escalas de interfaz, el movimiento y sus FPS al abrir Top y Materiales, los controles con ratón y la convivencia con OpenMap. Alternar ambos modos durante una sesión y comprobar que no cambia el registro. Verificar la opción de movimiento reducido y guardar preferencias con /reload. La apariencia y el rendimiento dentro del cliente siguen sin comprobarse.

Las propuestas visuales adicionales permanecen como mockups externos hasta que se elija una dirección. El diseño de lista con panel lateral todavía no está implementado.
