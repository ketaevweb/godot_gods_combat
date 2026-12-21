class_name BattleTrigger
extends Area3D
## Зона врага в режиме исследования: при входе игрока сообщает GameFlow,
## что пора в бой. Сама бой не запускает — решение за GameFlow.

signal battle_requested(enemy_group: PackedStringArray, trigger: BattleTrigger)

## Идентификаторы врагов (ключи enemy_catalog у GameFlow), которых
## «поднимает» эта зона.
@export var enemy_group: PackedStringArray = PackedStringArray(["goblin"])
## true — после одной победы зона исчезает (лагерь зачищен);
## false — бой повторяем, враги пересобираются заново.
@export var one_shot: bool = true

var _player_inside: bool = false


func _ready() -> void:
	_build_zone_marker()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


## Полупрозрачный красный диск — чтобы демо-мир читался без подсказок.
func _build_zone_marker() -> void:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node == null:
		return
	var sphere := shape_node.shape as SphereShape3D
	if sphere == null:
		return
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = sphere.radius
	cylinder.bottom_radius = sphere.radius
	cylinder.height = 0.05
	mesh.mesh = cylinder
	mesh.position = Vector3(0, 0.05, 0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.9, 0.25, 0.2, 0.35)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cylinder.material = mat
	add_child(mesh)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerExploration and not _player_inside:
		_player_inside = true
		if one_shot:
			# Отложенно: monitoring нельзя менять посреди физического коллбека.
			set_deferred("monitoring", false)
		battle_requested.emit(enemy_group, self)


func _on_body_exited(body: Node3D) -> void:
	if body is PlayerExploration:
		_player_inside = false
