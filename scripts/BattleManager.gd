class_name BattleManager
extends Node
## Ядро боя: очередь ходов, валидация действий и целей, применение эффектов.

signal turn_started(combatant: Combatant)
signal turn_ended(combatant: Combatant)
signal action_resolved(actor: Combatant, action: ActionData, target: Combatant, effect: int)
signal round_started(round_number: int)
signal battle_ended(player_won: bool)
## Мид-боевое пополнение (отложенные подкрепления патрулей, GameFlow).
signal combatants_added(combatants: Array[Combatant])

var rules: BattleRules
var formation: Formation
var combatants: Array[Combatant] = []
var turn_order: Array[Combatant] = []
var current_index: int = 0
var current_combatant: Combatant = null
var round_number: int = 1
var is_battle_over: bool = false

var _seed: Dictionary = {}  # Combatant -> номер в стартовом списке (tie-break скорости)

## Боевая хореография: подход→удар→возврат и снаряды. В headless-прогонах
## выключена (тесты проверяют логику синхронно), в игре — включена.
## ВАЖНО: OS.has_feature("headless") истинно только в headless-СБОРКЕ движка,
## а `--headless` на обычной сборке отсекается только через DisplayServer.
var animations_enabled := DisplayServer.get_name() != "headless"
## Твин текущей последовательности действия (null — последовательности нет).
var _action_sequence: Tween = null

const MELEE_STRIKE_DISTANCE := 1.0   # дистанция удара от центра цели
const MELEE_APPROACH_SPEED := 6.0    # м/с — рывок к цели
const MELEE_RETURN_SPEED := 5.0      # м/с — возврат в слот
const MELEE_MIN_TIME := 0.25
const MELEE_MAX_TIME := 0.75
const STRIKE_LEAN := 0.35            # наклон корпуса в ударе, рад
const STRIKE_HOLD := 0.15            # пауза «контакт» после удара
const CAST_DELAY := 0.2              # замах перед выстрелом/кастом
const PROJECTILE_SPAWN_Y := 1.2      # высота «руки» стрелка/мага
const PROJECTILE_AIM_Y := 1.0        # высота груди цели


## Играет ли сейчас хореография действия (подход/полёт снаряда).
func is_animating() -> bool:
        return _action_sequence != null and _action_sequence.is_valid()


## Фаза подготовки: расстановка, инициализация, порядок ходов. НЕ эмитит
## round_started/turn_started — используется заставкой перехода (экран ещё
## чёрный, камера облетает арену, первый ход ещё не начался).
func prepare_battle(players: Array[Combatant], enemies: Array[Combatant],
                p_formation: Formation) -> void:
        _kill_action_sequence()
        formation = p_formation
        combatants.clear()
        combatants.append_array(players)
        combatants.append_array(enemies)
        is_battle_over = false
        round_number = 1
        _seed.clear()
        formation.clear()
        var order := 0
        for c in combatants:
                c.initialize(rules)
                _seed[c] = order
                order += 1
                if not formation.register(c):
                        push_warning("Formation: нет свободного слота для %s (%s ряд)" % [
                                c.display_name, "передний" if c.row == Combatant.Row.FRONT else "задний"])
        _build_turn_order()
        current_index = 0


## Старт первого хода: эмитит round_started и открывает ход быстрейшего.
## GameFlow вызывает это после заставки: до этого current_combatant == null,
## perform_action отклоняется — клики в момент затемнения ничего не делают.
func begin_first_turn() -> void:
        if is_battle_over or turn_order.is_empty():
                return
        round_started.emit(round_number)
        _begin_turn()


func start_battle(players: Array[Combatant], enemies: Array[Combatant],
                p_formation: Formation) -> void:
        prepare_battle(players, enemies, p_formation)
        begin_first_turn()


## Мид-боевое добавление подкреплений (из GameFlow._on_battle_round —
## в обработчике round_started). Новые бойцы инициализируются и ставятся
## в свободные слоты формации; очередь пересобирается. current_index НЕ
## трогаем: round_started эмитится в end_turn ДО сброса индекса — после
## возврата из сигнала end_turn поставит current_index = 0 и _begin_turn
## возьмёт turn_order[0] уже из пересобранной очереди (быстрейший из
## новоприбывших может открыть раунд). Перезапись индекса здесь сломала
## бы это.
func add_combatants_late(new_combatants: Array[Combatant]) -> void:
        if new_combatants.is_empty() or is_battle_over:
                return
        for c in new_combatants:
                c.initialize(rules)
                _seed[c] = combatants.size()
                combatants.append(c)
                if not formation.register(c):
                        push_warning("Formation: нет свободного слота для %s (%s ряд)" % [
                                c.display_name, "передний" if c.row == Combatant.Row.FRONT else "задний"])
        # rebuild_order_each_round правит только пересборку В НАЧАЛЕ раунда;
        # вставка подкрепления обязана обновить очередь один раз — иначе
        # новые бойцы никогда не получат ход.
        _build_turn_order()
        combatants_added.emit(new_combatants)


func _build_turn_order() -> void:
        turn_order.clear()
        for c in combatants:
                if c.is_alive():
                        turn_order.append(c)
        turn_order.sort_custom(_compare_speed_desc)


func _compare_speed_desc(a, b) -> bool:
        var sa := _effective_speed(a)
        var sb := _effective_speed(b)
        if sa != sb:
                return sa > sb
        return _seed.get(a, 0) < _seed.get(b, 0)


## Эффективная скорость: ловкость выше 5 даёт +1 за очко (инициатива).
## У врагов (прогрессии нет) и при дефолтных атрибутах — ровно c.speed.
## Параметр нетипизирован, как в _compare_speed_desc: поэтому sp объявлен
## явным int — := от динамического c.speed тип не выведет (parse error).
func _effective_speed(c) -> int:
        var sp: int = c.speed
        if c.progression != null:
                sp += int(c.progression.attributes.get("dexterity", 5)) - 5
        return sp


## Урон действия с бонусами атрибутов атакующего (только у игроков есть
## прогрессия): сила — ближний ATTACK, ловкость — дальний ATTACK,
## интеллект — SPELL. Дефолтные атрибуты (все 5) дают +0 — поведение
## существующих тестов не меняется.
func _compute_damage(actor: Combatant, action: ActionData) -> int:
        var damage := action.power
        if actor.progression != null:
                match action.type:
                        ActionData.Type.ATTACK:
                                var attr := "dexterity" if action.range_type == ActionData.RangeType.RANGED else "strength"
                                damage += (int(actor.progression.attributes.get(attr, 5)) - 5) * 2
                        ActionData.Type.SPELL:
                                damage += (int(actor.progression.attributes.get("intelligence", 5)) - 5) * 2
        return maxi(damage, 1)


func _begin_turn() -> void:
        if is_battle_over or turn_order.is_empty():
                return
        current_combatant = turn_order[current_index]
        current_combatant.reset_defend_flag()
        turn_started.emit(current_combatant)


func end_turn() -> void:
        if is_battle_over or current_combatant == null:
                return
        # Хореография сама закроет ход после возврата бойца: ранний end_turn
        # перескочил бы через чужой ход.
        if is_animating():
                return
        turn_ended.emit(current_combatant)
        if _check_battle_end():
                return
        if turn_order.is_empty():
                return
        var next := current_index + 1
        if next >= turn_order.size():
                next = 0
                round_number += 1
                round_started.emit(round_number)
                if rules.rebuild_order_each_round:
                        _build_turn_order()
        current_index = next
        # Пропуск мёртвых. guard — страховка от неконсистентного состояния
        # (например, расхождения флагов при отладочном вмешательстве).
        var guard := 0
        while turn_order[current_index].hp <= 0 and guard < turn_order.size():
                current_index = (current_index + 1) % turn_order.size()
                guard += 1
        if turn_order[current_index].hp <= 0:
                return  # живых не осталось — не начинаем ход мёртвому
        _begin_turn()


func _check_battle_end() -> bool:
        var players_alive := false
        var enemies_alive := false
        for c in combatants:
                if not c.is_alive():
                        continue
                if c.team == Combatant.Team.PLAYER:
                        players_alive = true
                else:
                        enemies_alive = true
        if players_alive and enemies_alive:
                return false
        # Обоюдная смерть (все мертвы) трактуется как поражение игрока:
        # players_alive == false -> battle_ended(false). Если появятся механики,
        # способные убить обе стороны одним действием (AoE, отражение урона),
        # добавьте здесь явный третий исход «ничья» и обработайте его в UI.
        is_battle_over = true
        battle_ended.emit(players_alive)
        return true


func get_alive_players() -> Array[Combatant]:
        var out: Array[Combatant] = []
        for c in combatants:
                if c.is_alive() and c.team == Combatant.Team.PLAYER:
                        out.append(c)
        return out


## Есть ли у команды живой боец в переднем ряду.
func _has_alive_frontliner(team: Combatant.Team) -> bool:
        for c in combatants:
                if c.is_alive() and c.team == team and c.row == Combatant.Row.FRONT:
                        return true
        return false


## Правило формации (симметричное): ближний бой из заднего ряда невозможен;
## по заднему ряду нельзя бить, пока в переднем есть живые.
func _is_melee_valid(attacker: Combatant, target: Combatant) -> bool:
        if attacker.row == Combatant.Row.BACK:
                return false
        if target.row == Combatant.Row.BACK and _has_alive_frontliner(target.team):
                return false
        return true


func get_valid_targets(actor: Combatant, action: ActionData) -> Array[Combatant]:
        var out: Array[Combatant] = []
        if action.range_type == ActionData.RangeType.SELF:
                out.append(actor)
                return out
        if action.range_type == ActionData.RangeType.ALLY:
                for c in combatants:
                        if not (c.is_alive() and c.team == actor.team):
                                continue
                        # Лечение полного союзника — трата AP впустую: исключаем его из
                        # целей (кнопка гаснет, «пустой» выбор не появляется).
                        if action.type == ActionData.Type.ITEM and c.hp >= c.max_hp:
                                continue
                        out.append(c)
                return out
        for c in combatants:
                if not c.is_alive() or c.team == actor.team:
                        continue
                if action.range_type == ActionData.RangeType.MELEE and not _is_melee_valid(actor, c):
                        continue
                out.append(c)
        return out


func can_perform(actor: Combatant, action: ActionData) -> bool:
        if not actor.can_afford(action):
                return false
        if action.type == ActionData.Type.MOVE:
                return formation.can_switch_row(actor)
        if action.needs_target():
                return not get_valid_targets(actor, action).is_empty()
        return true


func perform_action(actor: Combatant, action: ActionData, target: Combatant = null) -> bool:
        if is_battle_over or actor == null or actor != current_combatant:
                return false
        # Пока играет последовательность предыдущего действия, новые не принимаем:
        # AP уже списаны, урон придёт в момент удара.
        if is_animating():
                return false
        if not can_perform(actor, action):
                return false
        if action.needs_target():
                if target == null or not get_valid_targets(actor, action).has(target):
                        return false
        if not actor.spend_ap(action.ap_cost):
                return false
        var effect_target := actor if target == null else target
        var at := action.type
        # Хореография: урон и закрытие хода откладываются до удара/попадания —
        # персонаж доигрывает подход, как в оригинале.
        if animations_enabled and (at == ActionData.Type.ATTACK or at == ActionData.Type.SPELL):
                if action.is_melee_approach:
                        _start_melee_sequence(actor, action, target)
                        return true
                if action.projectile != Projectile.Kind.NONE:
                        _start_projectile_sequence(actor, action, target)
                        return true
        var effect := 0
        if at == ActionData.Type.ATTACK or at == ActionData.Type.SPELL:
                _play_hit_sfx(action, target)
                effect = target.take_damage(_compute_damage(actor, action))
                if not target.is_alive():
                        formation.remove(target)
        elif at == ActionData.Type.ITEM:
                effect_target.play_sfx(SfxLibrary.HEAL, SfxLibrary.DB_HEAL)
                effect = effect_target.heal(action.power)
        elif at == ActionData.Type.MOVE:
                formation.switch_row(actor)
        elif at == ActionData.Type.DEFEND:
                actor.play_sfx(SfxLibrary.SHIELD_BLOCK, SfxLibrary.DB_SHIELD_BLOCK)
                actor.execute_defend()
        action_resolved.emit(actor, action, effect_target, effect)
        if rules.one_action_per_turn:
                # end_turn сам проверит конец боя (и эмитит turn_ended).
                end_turn()
        else:
                # В режиме нескольких действий за тур ход не закрывается, поэтому
                # конец боя проверяем здесь — иначе бой не закончится, пока игрок
                # вручную не завершит ход.
                _check_battle_end()
        return true


# ---------- Боевая хореография (только при animations_enabled). ----------
# AP экономика и валидация — синхронно в perform_action; визуальная
# последовательность лишь откладывает урон и закрытие хода.

## Подход → замах (наклон корпуса: Attack-клипа в паке KayKit нет) →
## удар → возврат в слот. end_turn — после возврата, как в оригинале.
func _start_melee_sequence(actor: Combatant, action: ActionData, target: Combatant) -> void:
        var home := actor.global_position
        var strike := actor.get_melee_strike_point(target, MELEE_STRIKE_DISTANCE)
        var approach_time := clampf(home.distance_to(strike) / MELEE_APPROACH_SPEED,
                MELEE_MIN_TIME, MELEE_MAX_TIME)
        var return_time := clampf(home.distance_to(strike) / MELEE_RETURN_SPEED,
                MELEE_MIN_TIME, MELEE_MAX_TIME)
        actor.anim_run()
        # Замах/подход звучит у атакующего.
        actor.play_sfx(SfxLibrary.MELEE_SWING, SfxLibrary.DB_MELEE_SWING)
        var seq := actor.create_tween()
        seq.tween_property(actor, "global_position", strike, approach_time) \
                .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
        if actor.visual != null:
                seq.tween_property(actor.visual, "rotation:x", STRIKE_LEAN, 0.1)
        seq.tween_callback(func(): _apply_hit(actor, action, target))
        seq.tween_interval(STRIKE_HOLD)
        if actor.visual != null:
                seq.tween_property(actor.visual, "rotation:x", 0.0, 0.2)
        seq.tween_callback(actor.anim_walk)
        seq.tween_property(actor, "global_position", home, return_time) \
                .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
        seq.tween_callback(func(): _finish_melee(actor))
        _action_sequence = seq


func _finish_melee(actor: Combatant) -> void:
        actor.anim_idle()
        _finish_action_sequence()


## Выстрел/каст: замах → снаряд (летит сам) → урон в момент прибытия.
func _start_projectile_sequence(actor: Combatant, action: ActionData, target: Combatant) -> void:
        var spawn := actor.global_position + Vector3(0, PROJECTILE_SPAWN_Y, 0)
        var aim := target.global_position + Vector3(0, PROJECTILE_AIM_Y, 0)
        # Прямой полёт с постоянной скоростью: время прибытия детерминировано.
        var travel := maxf(spawn.distance_to(aim) / Projectile.default_speed(action.projectile), 0.1)
        var projectile := Projectile.new()
        projectile.kind = action.projectile
        var seq := actor.create_tween()
        seq.tween_interval(CAST_DELAY)
        seq.tween_callback(func(): _spawn_projectile(projectile, actor, spawn, aim, target))
        seq.tween_interval(travel)
        seq.tween_callback(func(): _finish_projectile(actor, action, target, projectile))
        _action_sequence = seq


func _spawn_projectile(projectile: Projectile, actor: Combatant,
                spawn: Vector3, aim: Vector3, target: Combatant) -> void:
        # В мире снаряд живёт в текущей сцене (виден и после боя); в тестах,
        # где current_scene нет, — рядом с бойцом.
        var host := get_tree().current_scene
        if host == null:
                host = actor.get_parent()
        host.add_child(projectile)
        projectile.global_position = spawn
        projectile.launch(target, aim)
        # Выстрел/каст звучит у стрелка/мага (после CAST_DELAY-замаха).
        if projectile.kind == Projectile.Kind.ARROW:
                actor.play_sfx(SfxLibrary.BOW_RELEASE, SfxLibrary.DB_BOW_RELEASE)
        else:
                actor.play_sfx(SfxLibrary.FIREBALL_CAST, SfxLibrary.DB_FIREBALL_CAST)


func _finish_projectile(actor: Combatant, action: ActionData, target: Combatant,
                projectile: Projectile) -> void:
        if is_instance_valid(projectile):
                projectile.arrive()
        _apply_hit(actor, action, target)
        actor.anim_idle()
        _finish_action_sequence()


## Урон в момент удара/попадания. За время подхода/полёта цель могли добить
## (мульти-режим) — тогда удар «в воздух», но ход завершится корректно.
func _apply_hit(actor: Combatant, action: ActionData, target: Combatant) -> void:
        _play_hit_sfx(action, target)
        var effect := 0
        if target.is_alive():
                effect = target.take_damage(_compute_damage(actor, action))
                if not target.is_alive():
                        formation.remove(target)
        action_resolved.emit(actor, action, target, effect)


## Звук попадания — у цели, в точке контакта. Тип — по хореографии действия:
## меч в тело, стрела в дерево, взрыв фаербола; мгновенное заклинание без
## снаряда («удар с неба») звучит взрывом. Цель пала в подходе/полёте —
## удар «в воздух» не звучим.
func _play_hit_sfx(action: ActionData, target: Combatant) -> void:
        if not target.is_alive():
                return
        if action.is_melee_approach:
                target.play_sfx(SfxLibrary.MELEE_HIT, SfxLibrary.DB_MELEE_HIT)
        elif action.projectile == Projectile.Kind.ARROW:
                target.play_sfx(SfxLibrary.ARROW_IMPACT, SfxLibrary.DB_ARROW_IMPACT)
        elif action.projectile == Projectile.Kind.FIREBALL:
                target.play_sfx(SfxLibrary.EXPLOSION, SfxLibrary.DB_EXPLOSION)
        elif action.type == ActionData.Type.SPELL:
                target.play_sfx(SfxLibrary.EXPLOSION, SfxLibrary.DB_EXPLOSION)
        else:
                target.play_sfx(SfxLibrary.MELEE_HIT, SfxLibrary.DB_MELEE_HIT)


## Закрытие действия после хореографии — те же правила, что и в мгновенном
## пути perform_action, но после возврата бойца в слот.
func _finish_action_sequence() -> void:
        _action_sequence = null
        if is_battle_over:
                return
        if rules.one_action_per_turn:
                end_turn()
        else:
                _check_battle_end()


func _kill_action_sequence() -> void:
        if _action_sequence != null and _action_sequence.is_valid():
                _action_sequence.kill()
        _action_sequence = null
