class_name CharacterScreen
extends CanvasLayer
## Экран персонажей и инвентаря по клавише C (только в исследовании —
## решение за GameFlow). Показывает уровень/опыт/свободные очки каждого
## игрока, пять атрибутов с кнопками «+» (трата очков через
## progression.spend_point, apply_attribute_bonuses пересчитывает max HP)
## и накопленный лут. При открытии в FPS-режиме курсор временно становится
## видимым (кнопки кликабельны), при закрытии — восстанавливается.

const ATTR_NAMES := {
	"vitality": "Выносл.",
	"dexterity": "Ловк.",
	"strength": "Сила",
	"intelligence": "Интел.",
	"luck": "Удача",
}

var _root: Control
var _content: VBoxContainer
var _visible: bool = false
var _saved_mouse_mode: int = -1
var _players: Array[Combatant] = []
var _inventory: Inventory = null
## Журнал квестов GameFlow (null — секция «Квесты» не показывается).
var _quest_log: QuestLog = null


func _ready() -> void:
	layer = 5  # ниже BattleTransition (10), выше UI боя (1) и 3D-мира
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.visible = false

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -420
	panel.offset_top = -320
	panel.offset_right = 420
	panel.offset_bottom = 320
	_root.add_child(panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.13, 0.96)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.4, 0.45, 0.55)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)

	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)


func toggle(players: Array[Combatant], inventory: Inventory, quest_log: QuestLog = null) -> void:
	_players = players
	_inventory = inventory
	_quest_log = quest_log
	if _visible:
		_close()
	else:
		_open()


func _open() -> void:
	_saved_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rebuild()
	_root.visible = true
	_visible = true


func _close() -> void:
	_root.visible = false
	_visible = false
	if _saved_mouse_mode >= 0:
		Input.mouse_mode = _saved_mouse_mode
		_saved_mouse_mode = -1


func _rebuild() -> void:
	for ch in _content.get_children():
		ch.queue_free()

	var title := Label.new()
	title.text = "Персонажи и инвентарь"
	title.add_theme_font_size_override("font_size", 24)
	_content.add_child(title)

	for c in _players:
		_add_character_row(c)
	_add_inventory_section()
	_add_quest_section()

	var close := Button.new()
	close.text = "Закрыть (C)"
	close.pressed.connect(_close)
	_content.add_child(close)


func _add_character_row(c: Combatant) -> void:
	if c.progression == null:
		return
	var prog := c.progression
	var header := Label.new()
	header.text = "%s — ур. %d, опыт %d/%d" % [
		c.display_name, prog.level, prog.experience, prog.experience_to_next]
	header.add_theme_font_size_override("font_size", 18)
	_content.add_child(header)

	var pts := Label.new()
	pts.text = "Свободных очков: %d" % prog.attribute_points
	if prog.attribute_points > 0:
		pts.modulate = Color(1.0, 0.9, 0.4)
	_content.add_child(pts)

	var attrs_hb := HBoxContainer.new()
	_content.add_child(attrs_hb)
	for attr in ATTR_NAMES:
		var col := VBoxContainer.new()
		attrs_hb.add_child(col)
		var lbl := Label.new()
		lbl.text = ATTR_NAMES[attr]
		col.add_child(lbl)
		var row := HBoxContainer.new()
		col.add_child(row)
		var val := Label.new()
		val.text = "%d" % int(prog.attributes[attr])
		val.custom_minimum_size = Vector2(24, 0)
		row.add_child(val)
		var btn := Button.new()
		btn.text = "+"
		btn.disabled = prog.attribute_points <= 0
		btn.pressed.connect(_on_spend.bind(c, attr))
		row.add_child(btn)

	_add_equipment_section(c)
	_add_skills_section(c)


## Умения персонажа: изученные (SkillBook) и ближайшее, которое откроется
## следующим уровнем класса.
func _add_skills_section(c: Combatant) -> void:
	if c.progression == null:
		return
	var prog := c.progression
	var known: Array[String] = []
	for sid in prog.unlocked_skills:
		known.append(SkillBook.skill_display_name(String(sid)))
	var line := Label.new()
	if known.is_empty():
		line.text = "Умения: базовый набор класса"
	else:
		line.text = "Умения: " + ", ".join(known)
	_content.add_child(line)
	var next_skill := SkillBook.next_locked_skill(prog)
	if not next_skill.is_empty():
		var act: ActionData = next_skill["action"]
		var locked := Label.new()
		locked.text = "  Откроется на ур. %d: %s" % [int(next_skill["level"]), act.display_name]
		locked.modulate = Color(0.65, 0.7, 0.8)
		_content.add_child(locked)


## Слоты экипировки бойца + кнопки «Экипировать» для подходящих предметов
## общего инвентаря (WEAPON → weapon, ARMOR → armor) и «Снять» для занятых
## слотов. Предмет при экипировании уходит из инвентаря, при снятии —
## возвращается с полными метаданными.
func _add_equipment_section(c: Combatant) -> void:
	var weapon: Dictionary = c.equipment.get_slot(Equipment.SLOT_WEAPON)
	var armor: Dictionary = c.equipment.get_slot(Equipment.SLOT_ARMOR)
	var eq_line := Label.new()
	eq_line.text = "Экипировка: оружие — %s, броня — %s" % [
		String(weapon.get("name", "—")), String(armor.get("name", "—"))]
	_content.add_child(eq_line)

	if not weapon.is_empty():
		var uw := Button.new()
		uw.text = "Снять: %s" % String(weapon.get("name", ""))
		uw.pressed.connect(_on_unequip.bind(c, Equipment.SLOT_WEAPON))
		_content.add_child(uw)
	if not armor.is_empty():
		var ua := Button.new()
		ua.text = "Снять: %s" % String(armor.get("name", ""))
		ua.pressed.connect(_on_unequip.bind(c, Equipment.SLOT_ARMOR))
		_content.add_child(ua)

	if _inventory == null:
		return
	for item_id in _inventory.items:
		var it = _inventory.items[item_id]
		if it.quantity < 1:
			continue
		var slot := ""
		if it.type == Inventory.ItemType.WEAPON:
			slot = Equipment.SLOT_WEAPON
		elif it.type == Inventory.ItemType.ARMOR:
			slot = Equipment.SLOT_ARMOR
		if slot == "":
			continue
		var eb := Button.new()
		eb.text = "Экипировать: %s" % it.name
		eb.pressed.connect(_on_equip.bind(c, item_id))
		_content.add_child(eb)


func _on_equip(c: Combatant, item_id: String) -> void:
	if _inventory == null or _inventory.count(item_id) < 1:
		return
	var info := _inventory.get_item_info(item_id)
	if info.is_empty():
		return
	var slot := Equipment.SLOT_ARMOR \
			if int(info["type"]) == Inventory.ItemType.ARMOR else Equipment.SLOT_WEAPON
	# Прежний предмет слота возвращаем в инвентарь с его метаданными.
	var prev := c.unequip_slot(slot)
	if not prev.is_empty():
		_inventory.add_item(String(prev["id"]), 1, String(prev["name"]),
			int(prev["type"]), int(prev["rarity"]), int(prev["weight"]), int(prev["value"]))
	_inventory.remove_item(item_id, 1)
	c.equip_from_info(info, slot)
	_rebuild()


func _on_unequip(c: Combatant, slot: String) -> void:
	if _inventory == null:
		return
	var prev := c.unequip_slot(slot)
	if prev.is_empty():
		return
	_inventory.add_item(String(prev["id"]), 1, String(prev["name"]),
		int(prev["type"]), int(prev["rarity"]), int(prev["weight"]), int(prev["value"]))
	_rebuild()


func _on_spend(c: Combatant, attr: String) -> void:
	if c.progression.spend_point(attr):
		c.apply_attribute_bonuses()
		_rebuild()


func _add_inventory_section() -> void:
	var title := Label.new()
	title.text = "Инвентарь"
	title.add_theme_font_size_override("font_size", 18)
	_content.add_child(title)
	if _inventory == null or _inventory.items.is_empty():
		var empty := Label.new()
		empty.text = "  (пусто)"
		_content.add_child(empty)
		return
	for id in _inventory.items:
		var lbl := Label.new()
		# Человеческое имя лута — общий словарь GameFlow (фолбэк — item_id).
		lbl.text = "  • %s ×%d" % [GameFlow.LOOT_NAMES.get(id, id), _inventory.count(id)]
		_content.add_child(lbl)


## Журнал квестов: активные с прогрессом целей и выполненные — мотивация
## взаимодействовать с торговлей, крафтом и патрулями видна на одном экране.
func _add_quest_section() -> void:
	if _quest_log == null:
		return
	var title := Label.new()
	title.text = "Квесты"
	title.add_theme_font_size_override("font_size", 18)
	_content.add_child(title)
	if _quest_log.quests.is_empty():
		var empty := Label.new()
		empty.text = "  (журнал пуст)"
		_content.add_child(empty)
		return
	for q in _quest_log.quests.values():
		var qline := Label.new()
		match q.state:
			Quest.State.ACTIVE:
				qline.text = "  • %s — %s" % [q.title, q.progress_text()]
			Quest.State.COMPLETED:
				qline.text = "  ✓ %s — выполнено" % q.title
				qline.modulate = Color(0.6, 0.9, 0.6)
			_:
				qline.text = "  … %s — не принят" % q.title
				qline.modulate = Color(0.55, 0.58, 0.66)
		_content.add_child(qline)
		var desc := Label.new()
		desc.text = "    " + q.description
		desc.modulate = Color(0.75, 0.78, 0.85)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(desc)
