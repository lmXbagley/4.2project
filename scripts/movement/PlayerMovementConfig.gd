class_name PlayerMovementConfig
extends Resource
## Tunable movement parameters for the player controller.

# Ground movement.
@export var max_ground_speed: float = 12.0
@export var ground_accel: float = 70.0
@export var ground_friction: float = 9.0
@export var max_air_speed: float = 16.0
@export var air_accel: float = 30.0
@export var air_friction: float = 0.4

# Jumping. Jump fires on Space RELEASE; holding 0.3..1.0s charges extra height.
@export var jump_velocity: float = 12.5
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.14
@export var jump_charge_start: float = 0.3
@export var jump_charge_max: float = 1.0
@export var jump_max_multiplier: float = 2.8

# Dash.
@export var dash_speed: float = 26.0
@export var dash_min_speed: float = 25.0
@export var dash_duration: float = 0.14
@export var dash_cooldown: float = 1.1
@export var dash_charges: int = 3
@export var dash_vertical: float = 4.0
@export var dash_keep_speed_min: float = 15.0

# Slide. Ctrl: instant 90 along the camera on ground, wall ride at speed in air.
@export var slide_speed: float = 90.0
@export var slide_min_entry_speed: float = 4.0
@export var slide_boost: float = 5.0
@export var slide_max_speed: float = 120.0
@export var slide_friction: float = 1.2
@export var slide_steer: float = 10.0
@export var slide_forward_accel: float = 9.0

# Wall slide / walljump. Walljump is strictly perpendicular + up.
@export var wallrun_max_time: float = 3.5
@export var walljump_push: float = 14.0
@export var walljump_up: float = 12.0

# Grapple.
@export var grapple_range: float = 75.0
@export var grapple_pull: float = 46.0
@export var grapple_boost_speed: float = 20.0
