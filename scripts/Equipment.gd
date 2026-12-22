class_name Equipment
extends Resource
## Экипировка бойца: слоты weapon / armor / accessory, в каждом — упрощённая
## запись предмета {id, name, value, ...} (весь dict из Inventory.get_item_info,
## чтобы «снять» можно было с полными метаданными). Эффекты:
##   weapon.value → плоский бонус урона value/10 (BattleManager._compute_damage);
##   armor.value  → плоское снижение входящего урона value/10 (Combatant.take_damage);
##   accessory    — слот зарезервирован, эффект будущий шаг.
## Пустая экипировка даёт +0/-0: поведение существующих тестов не меняется,
## CombatantFactory.create никого не экипирует.

const SLOT_WEAPON := "weapon"
const SLOT_ARMOR := "armor"
const SLOT_ACCESSORY := "accessory"

## slot → dict предмета. Пустой слот отсутствует в словаре.
var slots: Dictionary = {}


## Надеть предмет в слот (прежний, если был, затирается — «снять» возвращает
## его через unequip_slot; вызывающий код обязан вернуть его в инвентарь).
func set_slot(slot: String, info: Dictionary) -> void:
	if info.is_empty():
		slots.erase(slot)
	else:
		slots[slot] = info.duplicate(true)


## Текущий предмет слота (пустой dict — слот свободен).
func get_slot(slot: String) -> Dictionary:
	return slots.get(slot, {})


## Снять предмет слота; возвращает его запись (или пустой dict).
func unequip_slot(slot: String) -> Dictionary:
	var info: Dictionary = slots.get(slot, {})
	if not info.is_empty():
		slots.erase(slot)
	return info


## Бонус урона от оружия: value/10 (Железный меч 100 → +10, Стальной 200 → +20).
func weapon_damage_bonus() -> int:
	var weapon: Dictionary = get_slot(SLOT_WEAPON)
	if weapon.is_empty():
		return 0
	return maxi(int(weapon.get("value", 0)) / 10, 0)


## Плоское снижение входящего урона от брони: value/10 (Кольчуга 150 → -15).
func armor_damage_reduction() -> int:
	var armor: Dictionary = get_slot(SLOT_ARMOR)
	if armor.is_empty():
		return 0
	return maxi(int(armor.get("value", 0)) / 10, 0)
