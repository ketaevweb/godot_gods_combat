class_name ActionData
extends Resource
## Описание одного боевого действия. Resource: балансируется в инспекторе
## (resources/actions/*.tres) без правки кода.

enum RangeType { MELEE, RANGED, SELF, ALLY }
enum Type { ATTACK, SPELL, ITEM, MOVE, DEFEND }

@export var display_name: String = "Действие"
@export var ap_cost: int = 1
@export var range_type: RangeType = RangeType.MELEE
@export var type: Type = Type.ATTACK
@export var power: int = 0

func needs_target() -> bool:
	return type == Type.ATTACK or type == Type.SPELL
