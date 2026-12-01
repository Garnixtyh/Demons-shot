class_name DungeonDirector
extends Node
## Hace aparecer las oleadas de la mazmorra en una sala (con la marca de aparición, igual que
## WaveDirector). No lleva fases: el DungeonManager decide cuándo y en qué sala.

## Segundos que se ve la marca antes de que salga cada enemigo
var spawn_delay: float = 0.5
var spawn_marker_scale: Vector2 = Vector2.ONE
var spawn_marker_texture: Texture2D = null
## Enemigos de oleada derrotados en este piso (para la pantalla de resultados)
var kills: int = 0

const SPAWN_SPRITE := "res://sprites/enemigos/penta_spawn.png"


## Cuenta los enemigos vivos de una oleada y avisa cuando mueren todos
class WaveRun extends RefCounted:
	signal cleared
	var alive: int = 0

	func one_less() -> void:
		alive -= 1
		if alive == 0:
			cleared.emit()


## Hace aparecer la oleada `wave_id` en `room`. Con wait = true espera a que mueran todos.
func spawn_wave(room: Room, wave_id: String, wait: bool = true) -> void:
	var spawns := DungeonGenerator.wave_spawns(wave_id)
	if spawns.is_empty():
		return
	var run := WaveRun.new()
	run.alive = spawns.size()
	for spawn in spawns:
		_spawn_enemy(room, spawn[0], spawn[1], run)
	if wait and run.alive > 0:
		await run.cleared


func _spawn_enemy(room: Room, enemy_id: String, local_pos: Vector2, run: WaveRun) -> void:
	var path: String = WavePool.ENEMIES.get(enemy_id, "")
	if path == "" or not ResourceLoader.exists(path):
		push_warning("DungeonDirector: no existe el enemigo '%s'." % enemy_id)
		run.one_less()
		return
	await _show_spawn_marker(room, local_pos)
	if not is_inside_tree() or not is_instance_valid(room):
		run.one_less()
		return
	var enemy := (load(path) as PackedScene).instantiate() as Node2D
	enemy.position = local_pos
	if "respawn_time" in enemy:
		enemy.set("respawn_time", 0.0)
	enemy.add_to_group("wave_enemies")
	enemy.tree_exited.connect(run.one_less)
	if enemy.has_signal("died"):
		enemy.connect("died", func(_enemy: Node) -> void: kills += 1)
	room.add_child(enemy)


func _show_spawn_marker(room: Room, local_pos: Vector2) -> void:
	if spawn_delay <= 0.0:
		return
	var marker := Sprite2D.new()
	if spawn_marker_texture != null:
		marker.texture = spawn_marker_texture
	elif ResourceLoader.exists(SPAWN_SPRITE):
		marker.texture = load(SPAWN_SPRITE)
	else:
		marker.texture = _fallback_texture()
	marker.position = local_pos
	marker.modulate.a = 0.0
	marker.scale = spawn_marker_scale * 0.4
	room.add_child(marker)
	var tween := marker.create_tween().set_parallel(true)
	tween.tween_property(marker, "modulate:a", 1.0, spawn_delay * 0.4)
	tween.tween_property(marker, "scale", spawn_marker_scale, spawn_delay * 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(marker, "rotation", 0.6, spawn_delay)
	tween.chain().tween_property(marker, "modulate:a", 0.0, 0.15)
	await get_tree().create_timer(spawn_delay).timeout
	if is_instance_valid(marker):
		marker.queue_free()


func _fallback_texture() -> Texture2D:
	var image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	for x in 96:
		for y in 96:
			var d := Vector2(x - 47.5, y - 47.5).length()
			if d < 46.0 and d > 40.0:
				image.set_pixel(x, y, Color(0.7, 0.2, 0.9, 1.0))
	return ImageTexture.create_from_image(image)
