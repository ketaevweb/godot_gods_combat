class_name ActionMenu
extends VBoxContainer
## Меню действий игрока: выбор действия, затем выбор цели (для атак/заклинаний).
## «Защита» доступна всегда — «аварийный клапан» при 0 AP (правило оригинала).

signal action_requested(action: ActionData, target: Combatant)
signal end_turn_requested

var bm: BattleManager
var actor: Combatant = null

var _title: Label
var _buttons_box: VBoxContainer
var _target_box: VBoxContainer
var _end_turn_button: Button


func setup(p_bm: BattleManager) -> void:
	bm = p_bm
	_title = Label.new()
	add_child(_title)
	_buttons_box = VBoxContainer.new()
	_buttons_box.add_theme_constant_override("separation", 4)
	add_child(_buttons_box)
	_target_box = VBoxContainer.new()
	_target_box.add_theme_constant_override("separation", 4)
	add_child(_target_box)
	_end_turn_button = Button.new()
	_end_turn_button.text = "Завершить ход"
	_end_turn_button.pressed.connect(_on_end_turn_pressed)
	add_child(_end_turn_button)
	hide()


func open(c: Combatant) -> void:
	actor = c
	_rebuild_buttons()
	show()


func close() -> void:
	actor = null
	_clear_children(_target_box)
	hide()


func _rebuild_buttons() -> void:
	_clear_children(_target_box)
	_clear_children(_buttons_box)
	_buttons_box.show()
	_title.text = "Действия — %s (AP %d/%d)" % [actor.display_name, actor.current_ap, actor.rules.max_ap]
	_end_turn_button.visible = not bm.rules.one_action_per_turn
	for action in actor.actions:
		var b := Button.new()
		if action.ap_cost > 0:
			b.text = "%s (%d AP)" % [action.display_name, action.ap_cost]
		else:
			b.text = action.display_name
		b.disabled = not bm.can_perform(actor, action)
		if action.needs_target() and not b.disabled:
			b.pressed.connect(_on_action_chosen.bind(action))
		else:
			b.pressed.connect(_on_self_action.bind(action))
		_buttons_box.add_child(b)


func _on_action_chosen(action: ActionData) -> void:
	_clear_children(_target_box)
	var hint := Label.new()
	hint.text = "Цель для «%s»:" % action.display_name
	_target_box.add_child(hint)
	var targets := bm.get_valid_targets(actor, action)
	targets.sort_custom(func(a, b): return a.hp < b.hp)
	for t in targets:
		var b := Button.new()
		b.text = "%s — HP %d/%d" % [t.display_name, t.hp, t.max_hp]
		b.pressed.connect(_on_target_chosen.bind(action, t))
		_target_box.add_child(b)
	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.pressed.connect(_on_cancel)
	_target_box.add_child(cancel)
	_buttons_box.hide()


func _on_self_action(action: ActionData) -> void:
	action_requested.emit(action, actor)


func _on_target_chosen(action: ActionData, target: Combatant) -> void:
	action_requested.emit(action, target)


func _on_cancel() -> void:
	_clear_children(_target_box)
	_buttons_box.show()


func _on_end_turn_pressed() -> void:
	end_turn_requested.emit()


func _clear_children(box: Node) -> void:
	for child in box.get_children():
		child.queue_free()
