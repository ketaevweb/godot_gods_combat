class_name CombatantPanel
extends PanelContainer
## Панель бойца: имя, ряд, HP, AP, статус защиты.

var combatant: Combatant
var _name_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _ap_label: Label
var _defend_label: Label


func setup(c: Combatant) -> void:
	combatant = c
	var team_color := Color(0.5, 0.68, 1.0) if c.team == Combatant.Team.PLAYER else Color(1.0, 0.55, 0.5)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.12, 0.88)
	sb.border_color = team_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(240, 0)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	add_child(box)

	_name_label = Label.new()
	_name_label.add_theme_color_override("font_color", team_color)
	box.add_child(_name_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	box.add_child(_hp_bar)

	_hp_label = Label.new()
	box.add_child(_hp_label)

	_ap_label = Label.new()
	box.add_child(_ap_label)

	_defend_label = Label.new()
	_defend_label.text = "[ ЗАЩИТА ]"
	_defend_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_defend_label.visible = false
	box.add_child(_defend_label)

	_refresh_name()
	_hp_bar.max_value = combatant.max_hp
	_hp_bar.value = combatant.hp
	_hp_label.text = "HP %d/%d" % [combatant.hp, combatant.max_hp]
	if combatant.rules != null:
		_ap_label.text = "AP %d/%d" % [combatant.current_ap, combatant.rules.max_ap]
	else:
		_ap_label.text = "AP --/--"

	combatant.hp_changed.connect(_on_hp_changed)
	combatant.ap_changed.connect(_on_ap_changed)
	combatant.defending_changed.connect(_on_defending_changed)
	combatant.row_changed.connect(_on_row_changed)
	combatant.died.connect(_on_died)


func _refresh_name() -> void:
	var row_name := "передний" if combatant.row == Combatant.Row.FRONT else "задний"
	_name_label.text = "%s · %s ряд" % [combatant.display_name, row_name]


func _on_hp_changed(hp: int, max_hp: int) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_hp_label.text = "HP %d/%d" % [hp, max_hp]


func _on_ap_changed(ap: int, max_ap: int) -> void:
	_ap_label.text = "AP %d/%d" % [ap, max_ap]


func _on_defending_changed(active: bool) -> void:
	_defend_label.visible = active


func _on_row_changed(_row: Combatant.Row) -> void:
	_refresh_name()


func _on_died(_c: Combatant) -> void:
	_name_label.text = "%s (пал)" % combatant.display_name
	modulate = Color(0.55, 0.55, 0.55, 0.6)
