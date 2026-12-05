class_name DebugManager
extends DungeonManager
## Modo DEBUG: arma un piso con UNA sola sala (la elegida en debug_menu.gd, guardada en DebugSession)
## y suelta la oleada elegida al entrar. Todo lo demás es igual que en la mazmorra.
##   8  = reinicia la sala      F5 = vuelve al menú de pruebas

## El menú se busca en la carpeta debug/ al lado de este script y, si no está, en la misma carpeta
func debug_menu_path() -> String:
	var dir: String = (get_script() as Script).resource_path.get_base_dir()
	for path in [dir + "/debug/debug_menu.tscn", dir + "/debug_menu.tscn", dir.get_base_dir() + "/debug/debug_menu.tscn"]:
		if ResourceLoader.exists(path):
			return path
	return dir + "/debug/debug_menu.tscn"


## Una sola sala, en el origen
func _make_plan() -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	if DebugSession.room == null:
		# Se abrió la escena sin pasar por el menú
		get_tree().change_scene_to_file.call_deferred(debug_menu_path())
		return plan
	plan.append({
		"coord": Vector2i.ZERO,
		"kind": DebugSession.room.kind,
		"data": DebugSession.room,
		"wave": DebugSession.wave_id,
	})
	return plan


## La primera vez, si se eligió una puerta (y la sala la tiene), el jugador aparece ahí en vez de
## en el inicio de la sala. Entrar "hacia la derecha" = aparecer en la puerta izquierda, etc.
func _enter_room(coord: Vector2i, direction: Vector2i) -> void:
	if current_room == null and direction == Vector2i.ZERO and DebugSession.entry_door != "":
		var door_side := {"left": Vector2i.LEFT, "right": Vector2i.RIGHT, "up": Vector2i.UP, "down": Vector2i.DOWN}
		var side: Vector2i = door_side.get(DebugSession.entry_door, Vector2i.ZERO)
		if side != Vector2i.ZERO and (layout[coord] as Room).door_for(side) != null:
			direction = -side
	await super._enter_room(coord, direction)


func _setup_waves() -> void:
	super._setup_waves()
	if DebugSession.room == null:
		return
	var keys := DebugKeys.new()
	keys.menu_path = debug_menu_path()
	add_child(keys)
	var layer := CanvasLayer.new()
	layer.layer = 19
	add_child(layer)
	var hint := Label.new()
	hint.text = "DEBUG  %s · %s · puerta: %s    [8] reiniciar    [F5] menú" % [
		DebugSession.room.id, DebugSession.wave_id if DebugSession.wave_id != "" else "sin oleada",
		DebugSession.entry_door if DebugSession.entry_door != "" else "inicio"]
	hint.position = Vector2(12, 8)
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_constant_override("outline_size", 6)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(hint)


## Teclas del modo debug; funcionan aunque el juego esté en pausa
class DebugKeys extends Node:
	var menu_path: String = ""

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key == null or not key.pressed or key.echo:
			return
		match key.physical_keycode:
			KEY_8, KEY_KP_8:
				get_tree().paused = false
				get_tree().reload_current_scene()
			KEY_F5:
				get_tree().paused = false
				get_tree().change_scene_to_file(menu_path)
