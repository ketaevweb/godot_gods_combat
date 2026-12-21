class_name BattleUI
extends CanvasLayer
## UI боя: панели бойцов (HP/AP/защита), меню действий, журнал, баннер конца
## боя и — по флагу debug_mode — отладочная панель калибровки правил.

signal rewards_closed

var bm: BattleManager
var arena: Node
var menu: ActionMenu
var debug_panel: DebugPanel
var panels: Array[CombatantPanel] = []
var turn_label: Label
var round_label: Label
var log_box: RichTextLabel
var banner: Label
var restart_button: Button
var _player_column: VBoxContainer
var _enemy_column: VBoxContainer
var _last_active: Combatant = null
var _ui_root: Control
## Текущая панель наград (null — нет); новая постройка освобождает старую.
var _rewards_panel: PanelContainer = null
## false — арена в интеграции с GameFlow: кнопка «Новый бой» не нужна,
## после боя мир сам возвращается в исследование.
var restart_enabled: bool = true


func setup(p_bm: BattleManager, players: Array[Combatant], enemies: Array[Combatant],
		p_arena: Node, debug_mode: bool = false, allow_restart: bool = true) -> void:
	bm = p_bm
	arena = p_arena
	restart_enabled = allow_restart
	_build_static(debug_mode)
	menu.setup(bm)
	_connect_once(menu.action_requested, _on_action_requested)
	_connect_once(menu.end_turn_requested, _on_end_turn_requested)
	_connect_once(bm.turn_started, _on_turn_started)
	_connect_once(bm.round_started, _on_round_started)
	_connect_once(bm.action_resolved, _on_action_resolved)
	_connect_once(bm.battle_ended, _on_battle_ended)
	_connect_once(bm.combatants_added, _on_combatants_added)
	if debug_panel != null:
		debug_panel.setup(bm.rules)
		_connect_once(debug_panel.restart_requested, _on_restart_requested)
	rebuild_panels(players, enemies)
	_append_log("Бой начался. Старт AP: %d, +AP за защиту: %d, кап: %d." % [
		bm.rules.start_ap, bm.rules.defend_ap_gain, bm.rules.max_ap])


## Полная пересборка панелей (используется при перезапуске боя).
func rebuild_panels(players: Array[Combatant], enemies: Array[Combatant]) -> void:
	menu.close()
	banner.visible = false
	restart_button.visible = false
	for p in panels:
		p.queue_free()
	panels.clear()
	for c in players:
		var panel := CombatantPanel.new()
		_player_column.add_child(panel)
		panel.setup(c)
		panels.append(panel)
	for c in enemies:
		var panel := CombatantPanel.new()
		_enemy_column.add_child(panel)
		panel.setup(c)
		panels.append(panel)


func _build_static(debug_mode: bool) -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_ui_root = root

	var top := HBoxContainer.new()
	_anchor_region(top, 0.0, 0.0, 1.0, 0.0, 12, 10, -12, 46)
	root.add_child(top)
	turn_label = Label.new()
	top.add_child(turn_label)
	round_label = Label.new()
	round_label.modulate = Color(0.75, 0.75, 0.75)
	top.add_child(round_label)

	_player_column = VBoxContainer.new()
	_player_column.add_theme_constant_override("separation", 8)
	_anchor_region(_player_column, 0.0, 0.14, 0.0, 0.52, 12, 0, 264, 0)
	root.add_child(_player_column)

	_enemy_column = VBoxContainer.new()
	_enemy_column.add_theme_constant_override("separation", 8)
	_anchor_region(_enemy_column, 1.0, 0.14, 1.0, 0.52, -264, 0, -12, 0)
	root.add_child(_enemy_column)

	var log_panel := PanelContainer.new()
	_style_panel(log_panel, Color(0.06, 0.07, 0.1, 0.85))
	_anchor_region(log_panel, 0.0, 0.55, 0.45, 1.0, 12, 0, -12, -12)
	root.add_child(log_panel)
	log_box = RichTextLabel.new()
	log_box.scroll_following = true
	log_panel.add_child(log_box)

	menu = ActionMenu.new()
	_anchor_region(menu, 0.45, 0.55, 1.0, 1.0, 12, 0, -12, -12)
	root.add_child(menu)

	banner = Label.new()
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 44)
	banner.visible = false
	_anchor_region(banner, 0.5, 0.0, 0.5, 0.0, -260, 100, 260, 160)
	root.add_child(banner)

	restart_button = Button.new()
	restart_button.text = "Новый бой"
	restart_button.visible = false
	restart_button.pressed.connect(_on_restart_requested)
	_anchor_region(restart_button, 0.5, 0.0, 0.5, 0.0, -110, 175, 110, 215)
	root.add_child(restart_button)

	if debug_mode:
		debug_panel = DebugPanel.new()
		debug_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		debug_panel.offset_left = -310
		debug_panel.offset_right = -12
		debug_panel.offset_top = 56
		debug_panel.offset_bottom = 470
		root.add_child(debug_panel)


func _on_turn_started(c: Combatant) -> void:
	if is_instance_valid(_last_active):
		_last_active.set_active(false)
	_last_active = c
	c.set_active(true)
	turn_label.text = "Ход: %s" % c.display_name
	if c.team == Combatant.Team.PLAYER:
		menu.open(c)
	else:
		menu.close()


func _on_round_started(n: int) -> void:
	round_label.text = "   |   Раунд %d" % n


func _on_action_requested(action: ActionData, target: Combatant) -> void:
	if menu.actor == null:
		return
	bm.perform_action(menu.actor, action, target)
	# На время хореографии (подход/снаряд) меню спрятано: после удара ход
	# сменится сам, а в мульти-режиме меню переоткроет _on_action_resolved.
	if bm.is_animating():
		menu.close()


func _on_end_turn_requested() -> void:
	bm.end_turn()


func _on_action_resolved(actor: Combatant, action: ActionData, target: Combatant, effect: int) -> void:
	var at := action.type
	if at == ActionData.Type.ATTACK or at == ActionData.Type.SPELL:
		var text := "%s применяет «%s» по %s: -%d HP (осталось %d/%d)" % [
			actor.display_name, action.display_name, target.display_name, effect, target.hp, target.max_hp]
		if not target.is_alive():
			text += " — %s пал!" % target.display_name
		_append_log(text)
	elif at == ActionData.Type.ITEM:
		_append_log("%s использует «%s» для %s: +%d HP (%d/%d)" % [
			actor.display_name, action.display_name, target.display_name, effect, target.hp, target.max_hp])
	elif at == ActionData.Type.MOVE:
		var row_name := "задний" if actor.row == Combatant.Row.BACK else "передний"
		_append_log("%s меняет позицию: теперь %s ряд (AP %d/%d)" % [
			actor.display_name, row_name, actor.current_ap, actor.rules.max_ap])
	elif at == ActionData.Type.DEFEND:
		_append_log("%s защищается: +AP (теперь %d/%d)" % [
			actor.display_name, actor.current_ap, actor.rules.max_ap])
	# В режиме «несколько действий за тур» обновляем меню после каждого действия.
	if not bm.rules.one_action_per_turn and not bm.is_battle_over \
			and bm.current_combatant != null and bm.current_combatant.team == Combatant.Team.PLAYER:
		menu.open(bm.current_combatant)


## Мид-боевое подкрепление: панели новых бойцов + строка в журнале.
func _on_combatants_added(new_combatants: Array[Combatant]) -> void:
	var names: Array[String] = []
	for c in new_combatants:
		var panel := CombatantPanel.new()
		if c.team == Combatant.Team.PLAYER:
			_player_column.add_child(panel)
		else:
			_enemy_column.add_child(panel)
		panel.setup(c)
		panels.append(panel)
		names.append(c.display_name)
	_append_log("Подкрепление прибыло: %s!" % ", ".join(names))


## Панель наград победы (вызывает GameFlow._grant_rewards). Кнопка
## «Продолжить» эмитит rewards_closed — GameFlow после этого возвращает
## исследование (в headless сигнал не ждётся: тесты не кликают).
func show_rewards(total_xp: int, loot: Array[Dictionary],
		level_results: Array[Dictionary]) -> void:
	menu.close()
	if _rewards_panel != null:
		_rewards_panel.queue_free()
	var panel := PanelContainer.new()
	_style_panel(panel, Color(0.08, 0.09, 0.13, 0.95))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var title := Label.new()
	title.text = "ПОБЕДА — НАГРАДЫ"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color(0.55, 1.0, 0.55)
	box.add_child(title)

	var xp_label := Label.new()
	xp_label.text = "Опыт: +%d каждому герою" % total_xp
	box.add_child(xp_label)

	for entry in level_results:
		var c: Combatant = entry["combatant"]
		var res: Dictionary = entry["result"]
		var lbl := Label.new()
		if bool(res["leveled_up"]):
			lbl.text = "%s: УРОВЕНЬ %d (+%d очков характеристик)" % [
				c.display_name, c.progression.level, int(res["points_gained"])]
			lbl.modulate = Color(1.0, 0.85, 0.35)
		else:
			lbl.text = "%s: +%d опыта (до уровня %d: %d)" % [
				c.display_name, total_xp, c.progression.level + 1,
				c.progression.experience_to_next - c.progression.experience]
		box.add_child(lbl)

	if loot.is_empty():
		var no_loot := Label.new()
		no_loot.text = "Добычи нет."
		no_loot.modulate = Color(0.6, 0.6, 0.6)
		box.add_child(no_loot)
	else:
		var loot_title := Label.new()
		loot_title.text = "Добыча:"
		loot_title.modulate = Color(0.8, 0.9, 1.0)
		box.add_child(loot_title)
		for entry in loot:
			var l := Label.new()
			l.text = "• %s ×%d" % [String(entry.get("name", entry["item"])),
				int(entry["amount"])]
			box.add_child(l)

	var close := Button.new()
	close.text = "Продолжить"
	close.pressed.connect(_on_rewards_closed)
	box.add_child(close)

	_ui_root.add_child(panel)
	_anchor_region(panel, 0.5, 0.5, 0.5, 0.5, -220, -170, 220, 170)
	_rewards_panel = panel


func _on_rewards_closed() -> void:
	if _rewards_panel != null:
		_rewards_panel.queue_free()
		_rewards_panel = null
	rewards_closed.emit()


func _on_battle_ended(player_won: bool) -> void:
	menu.close()
	if is_instance_valid(_last_active):
		_last_active.set_active(false)
	banner.text = "ПОБЕДА" if player_won else "ПОРАЖЕНИЕ"
	banner.modulate = Color(0.45, 1.0, 0.45) if player_won else Color(1.0, 0.45, 0.45)
	banner.visible = true
	restart_button.visible = restart_enabled
	_append_log("Бой окончен: %s." % ("победа" if player_won else "поражение"))


func _on_restart_requested() -> void:
	if debug_panel != null:
		debug_panel.apply_start_ap()
	arena.restart_battle()


## Показ/скрытие UI боя: GameFlow прячет арену между боями, а CanvasLayer
## не скрывается через visible родителя-Node3D — прячем корень-Control.
func set_ui_visible(v: bool) -> void:
	if _ui_root != null:
		_ui_root.visible = v


## Страховка от повторного вызова setup (дублированные подключения сигналов).
func _connect_once(sig: Signal, method: Callable) -> void:
	if not sig.is_connected(method):
		sig.connect(method)


func _append_log(text: String) -> void:
	log_box.append_text(text + "\n")


func _style_panel(panel: PanelContainer, bg: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(1)
	sb.border_color = Color(0.3, 0.32, 0.4)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)


func _anchor_region(c: Control, left: float, top: float, right: float, bottom: float,
		off_l: int, off_t: int, off_r: int, off_b: int) -> void:
	c.anchor_left = left
	c.anchor_top = top
	c.anchor_right = right
	c.anchor_bottom = bottom
	c.offset_left = off_l
	c.offset_top = off_t
	c.offset_right = off_r
	c.offset_bottom = off_b
