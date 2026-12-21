class_name Projectile
extends Node3D
## Снаряд дальнего боя (стрела лучника, фаербол мага). Чисто визуальный:
## урон НЕ наносит — его применяет BattleManager по таймеру полёта, чтобы
## осталась единая точка ответственности (take_damage + formation.remove).
## Типы боя не подключаются: цель — просто Node3D с методом is_alive().

enum Kind { NONE, ARROW, FIREBALL }

const ARROW_SPEED := 18.0
const FIREBALL_SPEED := 12.0
const ARRIVE_RADIUS := 0.35
const MAX_LIFETIME := 5.0

@export var kind: Kind = Kind.ARROW

var target: Node3D = null
var aim_point := Vector3.ZERO
var speed := ARROW_SPEED
var _arrived := false
var _lifetime := 0.0


static func default_speed(k: Kind) -> float:
	return FIREBALL_SPEED if k == Kind.FIREBALL else ARROW_SPEED


func _ready() -> void:
	speed = default_speed(kind)
	_build_visual()


## Запуск: точка прицеливания; цель нужна для самоликвидации, если её
## добили в полёте (мульти-режим) — в неё снаряд не «втыкается» сам.
func launch(p_target: Node3D, p_aim: Vector3) -> void:
	target = p_target
	aim_point = p_aim
	if global_position.distance_to(aim_point) > 0.01:
		look_at(aim_point, Vector3.UP)


func _physics_process(delta: float) -> void:
	if _arrived:
		return
	_lifetime += delta
	if target == null or not is_instance_valid(target) \
			or not (target.has_method("is_alive") and target.call("is_alive")) \
			or _lifetime > MAX_LIFETIME:
		# Цель пала в полёте — снаряд растворяется без попадания.
		queue_free()
		return
	var to_aim := aim_point - global_position
	if to_aim.length() < ARRIVE_RADIUS:
		return  # дотянули: висим до arrive() от BattleManager
	global_position += to_aim.normalized() * speed * delta


## Попадание: вызывается BattleManager'ом в момент применения урона
## (прямой полёт с постоянной скоростью = время прибытия детерминировано).
func arrive() -> void:
	if _arrived:
		return
	_arrived = true
	if kind == Kind.FIREBALL:
		_explode()
	else:
		queue_free()


func _build_visual() -> void:
	if kind == Kind.FIREBALL:
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.18
		sphere.height = 0.36
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.45, 0.1)
		mat.emission_energy_multiplier = 3.0
		sphere.material = mat
		ball.mesh = sphere
		add_child(ball)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.6, 0.2)
		light.omni_range = 3.0
		light.light_energy = 1.6
		add_child(light)
	else:
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color(0.45, 0.3, 0.15)
		var shaft := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.025
		cyl.bottom_radius = 0.025
		cyl.height = 0.7
		cyl.material = wood
		shaft.mesh = cyl
		# Древо по оси Z: после look_at(-Z на цель) стрела летит «головой» вперёд.
		shaft.rotation_degrees.x = 90.0
		add_child(shaft)
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.05
		cone.height = 0.16
		cone.material = wood
		tip.mesh = cone
		tip.rotation_degrees.x = -90.0  # остриё к -Z
		tip.position = Vector3(0, 0, -(0.7 / 2.0 + 0.08))
		add_child(tip)


## Взрыв фаербола: расширяющаяся затухающая вспышка вместо снаряда.
func _explode() -> void:
	for ch in get_children():
		if ch is OmniLight3D:
			(ch as OmniLight3D).light_energy = 0.0
		elif ch is MeshInstance3D:
			(ch as MeshInstance3D).queue_free()
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.15)
	mat.emission_energy_multiplier = 4.0
	sphere.material = mat
	flash.mesh = sphere
	add_child(flash)
	var t := create_tween()
	t.tween_property(flash, "scale", Vector3.ONE * 2.6, 0.28).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(flash, "transparency", 1.0, 0.28)
	t.tween_callback(queue_free)
