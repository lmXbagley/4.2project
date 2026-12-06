class_name AttackData
extends Resource
## Data for one melee attack move.

@export var move_id: String = "slash"
@export var display_name: String = "Slash"
@export var damage: float = 25.0
@export var range_m: float = 3.2
@export var arc_deg: float = 90.0
@export var cooldown: float = 0.32
@export var knockback: float = 6.0
@export var style_points: float = 40.0
@export var forward_momentum: float = 2.0
@export var sound: String = "whoosh"
@export var shake: float = 0.08
@export var hits_airborne_only := false
@export var aoe := false
