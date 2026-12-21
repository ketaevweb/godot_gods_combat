class_name BattleTransition
extends CanvasLayer
## Заставка перехода «исследование → бой» в духе оригинала: затемнение
## экрана → эмблема скрещённых мечей на щите (процедурная отрисовка, без
## ассетов) → чёрный экран держится, пока GameFlow показывает арену,
## расставляет бойцов и играет облёт камеры → затемнение уходит.
## Слой 10 — выше UI боя (слой по умолчанию 1): панели не мигают сквозь
## заставку. Управление — у GameFlow: await fade_in() → сборка боя →
## await fade_out(). В headless анимации пропускаются тем же замером
## DisplayServer, что и звук/хореография: переход занимает 0 кадров,
## тесты с фиксированным ожиданием не ломаются.

const FADE_DURATION := 0.35
const EMBLEM_IN_DURATION := 0.35
const EMBLEM_HOLD := 0.35
const EMBLEM_OUT_DURATION := 0.25
const EMBLEM_SIZE := 260.0

var _rect: ColorRect
var _emblem: Control


func _ready() -> void:
	layer = 10
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.color = Color(0, 0, 0, 0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	_emblem = EmblemControl.new()
	_emblem.anchor_left = 0.5
	_emblem.anchor_top = 0.5
	_emblem.anchor_right = 0.5
	_emblem.anchor_bottom = 0.5
	_emblem.offset_left = -EMBLEM_SIZE * 0.5
	_emblem.offset_top = -EMBLEM_SIZE * 0.5
	_emblem.offset_right = EMBLEM_SIZE * 0.5
	_emblem.offset_bottom = EMBLEM_SIZE * 0.5
	# Размер эмблемы известен заранее (квадрат EMBLEM_SIZE): пивот — центр,
	# до прохода лэйаута (в _ready размер ещё нулевой).
	_emblem.pivot_offset = Vector2(EMBLEM_SIZE, EMBLEM_SIZE) * 0.5
	_emblem.modulate = Color(1, 1, 1, 0)
	_emblem.scale = Vector2(0.7, 0.7)
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_emblem)


## Затемнение → появление эмблемы. Корутина: ждёт завершения твинов.
func fade_in() -> void:
	if DisplayServer.get_name() == "headless":
		_rect.color.a = 1.0
		_emblem.modulate.a = 1.0
		return
	var t := create_tween()
	t.tween_property(_rect, "color:a", 1.0, FADE_DURATION)
	t.tween_property(_emblem, "modulate:a", 1.0, EMBLEM_IN_DURATION)
	# parallel() относится к СЛЕДУЮЩЕМУ твинеру: масштаб растёт вместе
	# с прозрачностью эмблемы.
	t.parallel().tween_property(_emblem, "scale", Vector2.ONE, EMBLEM_IN_DURATION) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(EMBLEM_HOLD)
	await t.finished


## Эмблема гаснет, чёрный экран уходит — открывает арену.
func fade_out() -> void:
	if DisplayServer.get_name() == "headless":
		_rect.color.a = 0.0
		_emblem.modulate.a = 0.0
		_emblem.scale = Vector2.ONE
		return
	var t := create_tween()
	t.tween_property(_emblem, "modulate:a", 0.0, EMBLEM_OUT_DURATION)
	t.tween_property(_rect, "color:a", 0.0, FADE_DURATION)
	await t.finished


## Процедурная эмблема: два скрещённых меча за геральдическим щитом.
## Позже можно заменить на TextureRect с CC0-текстурой — обёртка
## (fade_in/fade_out + центрирование) не изменится.
class EmblemControl extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.35
		var blade := Color(0.85, 0.87, 0.92)
		var gold := Color(0.72, 0.55, 0.30)
		var gold_dark := Color(0.55, 0.40, 0.20)
		var shield_fill := Color(0.30, 0.23, 0.13)

		# Скрещённые мечи (за щитом): клинок, остриё, гарда, навершие.
		for s in [-1.0, 1.0]:
			var dir := Vector2(sin(0.45 * s), -cos(0.45 * s))
			var p1 := c - dir * r * 1.15
			var p2 := c + dir * r * 1.15
			draw_line(p1, p2, blade, 10.0, true)
			var perp := Vector2(-dir.y, dir.x) * 12.0
			draw_colored_polygon(PackedVector2Array([
				p2 + perp, p2 - perp, p2 + dir * 30.0,
			]), blade)
			var hilt := p1 + dir * r * 0.55
			var gperp := Vector2(-dir.y, dir.x) * 18.0
			draw_line(hilt - gperp, hilt + gperp, gold, 9.0, true)
			draw_circle(p1, 9.0, gold)

		# Щит поверх мечей (геральдический, снизу заострён).
		var shield := PackedVector2Array([
			c + Vector2(-r, -r * 0.55),
			c + Vector2(r, -r * 0.55),
			c + Vector2(r, r * 0.15),
			c + Vector2(0, r * 0.95),
			c + Vector2(-r, r * 0.15),
		])
		draw_colored_polygon(shield, shield_fill)
		var outline := PackedVector2Array(shield)
		outline.append(shield[0])
		draw_polyline(outline, gold, 4.0, true)
		draw_line(c + Vector2(0, -r * 0.5), c + Vector2(0, r * 0.8), gold_dark, 3.0, true)
		draw_line(c + Vector2(-r * 0.75, -r * 0.15),
			c + Vector2(r * 0.75, -r * 0.15), gold_dark, 3.0, true)
