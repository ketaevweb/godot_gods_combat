class_name DebugPanel
extends PanelContainer
## Отладочная панель калибровки правил. Включается флагом debug_mode на
## BattleArena; в релизной сборке не нужна (просто не создавайте её).
## Мгновенно применяются +AP за защиту, макс AP и множитель урона;
## «Старт AP» действует только после перезапуска боя.

signal restart_requested

var rules: BattleRules
var _start_ap: SpinBox
var _gain: SpinBox
var _max_ap: SpinBox
var _multiplier: SpinBox


func setup(p_rules: BattleRules) -> void:
	rules = p_rules
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.06, 0.92)
	sb.border_color = Color(0.45, 0.8, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var title := Label.new()
	title.text = "ОТЛАДКА · калибровка правил"
	title.add_theme_color_override("font_color", Color(0.6, 0.95, 0.65))
	box.add_child(title)

	_start_ap = _add_spin(box, "Старт AP (нужен перезапуск)", 1, 30, rules.start_ap)
	_gain = _add_spin(box, "+AP за защиту", 1, 10, rules.defend_ap_gain)
	_max_ap = _add_spin(box, "Макс AP", 1, 30, rules.max_ap)

	var mult_row := HBoxContainer.new()
	box.add_child(mult_row)
	var mult_label := Label.new()
	mult_label.text = "Урон в защите (доля)"
	mult_row.add_child(mult_label)
	_multiplier = SpinBox.new()
	_multiplier.min_value = 0.0
	_multiplier.max_value = 1.0
	_multiplier.step = 0.05
	_multiplier.value = rules.defend_damage_multiplier
	_multiplier.custom_minimum_size = Vector2(80, 0)
	mult_row.add_child(_multiplier)

	var apply := Button.new()
	apply.text = "Применить"
	apply.pressed.connect(_on_apply)
	box.add_child(apply)

	var restart := Button.new()
	restart.text = "Перезапустить бой"
	restart.pressed.connect(_on_restart)
	box.add_child(restart)

	var hint := Label.new()
	hint.text = "+AP, макс AP и множитель применяются сразу.\nСтарт AP — только после перезапуска."
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(0.7, 0.7, 0.7)
	box.add_child(hint)


func _add_spin(parent: Node, caption: String, min_value: int, max_value: int, value: int) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	row.add_child(label)
	var sb := SpinBox.new()
	sb.min_value = min_value
	sb.max_value = max_value
	sb.value = value
	sb.custom_minimum_size = Vector2(70, 0)
	row.add_child(sb)
	return sb


func _on_apply() -> void:
	rules.defend_ap_gain = int(_gain.value)
	rules.max_ap = int(_max_ap.value)
	rules.defend_damage_multiplier = _multiplier.value


## Вызывается перед перезапуском боя, чтобы применить «Старт AP».
func apply_start_ap() -> void:
	rules.start_ap = int(_start_ap.value)


func _on_restart() -> void:
	restart_requested.emit()
