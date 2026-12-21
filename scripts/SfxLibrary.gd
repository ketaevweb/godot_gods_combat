class_name SfxLibrary
extends RefCounted
## Боевые звуки: только данные — потоки и рекомендованные громкости (dB).
## Воспроизведение — Combatant.play_sfx(); логика боя не менялась, точки
## вызова стоят у существующих событий (см. README, «Звук боя»).
##
## Источник: Soundza «Game Sound Pack 200+ Free SFX» (Soundza Standard
## License — free for commercial, no attribution; текст — assets/sfx/
## LICENSE_Soundza.txt, происхождение файлов — assets/sfx/SOURCES.txt).
## Файлы сведены в моно (стандарт позиционного звука), уровни оригинала
## не тронуты — тихие события поднимаются db-константами ниже.

# --- Потоки ---
const MELEE_SWING := preload("res://assets/sfx/melee_swing.wav")
const MELEE_HIT := preload("res://assets/sfx/melee_hit.wav")
const BOW_RELEASE := preload("res://assets/sfx/bow_release.wav")
const ARROW_IMPACT := preload("res://assets/sfx/arrow_impact.wav")
const FIREBALL_CAST := preload("res://assets/sfx/fireball_cast.wav")
const EXPLOSION := preload("res://assets/sfx/explosion.wav")
const DEATH_FALL := preload("res://assets/sfx/death_fall.wav")
const SHIELD_BLOCK := preload("res://assets/sfx/shield_block.wav")
const HEAL := preload("res://assets/sfx/heal.wav")

# --- Громкости (dB): удары −6..−3, взрывы −3, «фоновые» замахи тише.
# Тише/громче — правьте здесь, не в точках вызова.
const DB_MELEE_SWING := -9.0
const DB_MELEE_HIT := -3.0
const DB_BOW_RELEASE := -6.0
const DB_ARROW_IMPACT := -6.0
const DB_FIREBALL_CAST := -6.0
const DB_EXPLOSION := -3.0
const DB_DEATH_FALL := -3.0
const DB_SHIELD_BLOCK := -6.0
const DB_HEAL := -6.0
