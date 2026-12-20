class_name BattleRules
extends Resource
## Правила боя. Числовые значения — ПРЕДПОЛОЖЕНИЯ, а не подтверждённые
## факты об оригинале (см. README, раздел «Калибровка»).

@export_group("AP economy")
@export var start_ap: int = 4          ## НЕ подтверждено источником
@export var defend_ap_gain: int = 3    ## НЕ подтверждено источником
@export var max_ap: int = 10           ## НЕ подтверждено источником

@export_group("Defend")
## Доля урона, проходящая сквозь защиту: 0.5 = урон уменьшается вдвое.
@export var defend_damage_multiplier: float = 0.5  ## дизайн-предположение
@export var defend_can_be_used_at_zero_ap: bool = true

@export_group("Turn rules")
@export var one_action_per_turn: bool = true       ## НЕ подтверждено источником
@export var rebuild_order_each_round: bool = false
