class_name DebugSession
extends RefCounted
## Lo que se eligió en el menú debug (debug_menu.gd). Es estático para que sobreviva al
## reiniciar la sala (tecla 8) y al volver al menú (F5).

static var room: RoomData = null
## Id de la oleada a probar ("" = sin enemigos)
static var wave_id: String = ""
## Última selección del menú, para recordarla
static var all_waves: bool = false
