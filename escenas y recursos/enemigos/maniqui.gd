class_name Maniqui
extends EnemyBase
## Maniquí de práctica para probar daño y puntería. No es un enemigo de oleada: no tiene vida, no
## muere y no cierra puertas. Recibe los golpes (destello, sacudida, número de daño) y se queda quieto.

## Cuánto se sacude al recibir un golpe (radianes)
@export var wobble: float = 0.22

var _wobble_tween: Tween


func _ready() -> void:
	can_climb = false
	contact_damage = 0.0
	show_health_bar = false
	super._ready()


## No pierde vida: solo muestra el daño.
func take_damage(amount: float) -> void:
	DamageNumber.spawn(self, amount, Vector2(0.0, -170.0))
	_flash()
	_on_hurt()


func _ai(_delta: float, _player: Node2D) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 1200.0 * _delta)


func _on_hurt() -> void:
	if _visual == null:
		return
	if _wobble_tween != null:
		_wobble_tween.kill()
	_visual.rotation = 0.0
	_wobble_tween = create_tween()
	_wobble_tween.tween_property(_visual, "rotation", wobble * facing, 0.06)
	_wobble_tween.tween_property(_visual, "rotation", -wobble * 0.5 * facing, 0.1)
	_wobble_tween.tween_property(_visual, "rotation", 0.0, 0.12)
