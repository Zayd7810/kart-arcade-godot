class_name SurfaceDef
extends Resource
## How one kind of ground affects driving (docs §4.4): road, grass, sand,
## booster pads, ice, mud... Factors scale the kart's own stats, 1.0 meaning no effect.
## A kart averages the surfaces under its four wheels.

@export var display_name: String = "Route"
@export_range(0.1, 2.0, 0.01) var speed_factor: float = 1.0
@export_range(0.1, 2.0, 0.01) var acceleration_factor: float = 1.0
@export_range(0.1, 2.0, 0.01) var grip_factor: float = 1.0
## Extra deceleration in m/s², on top of the kart's own.
@export_range(0.0, 30.0, 0.1) var drag: float = 0.0
## Seconds of boost given while a wheel touches it (booster pads), 0 for none.
@export_range(0.0, 5.0, 0.05) var boost_duration: float = 0.0
## Colour on screen; transparent keeps the look of road (or of sand when it
## slows the kart down).
@export var color := Color(0.0, 0.0, 0.0, 0.0)
## Sound heard rolling on it (a loop of SoundBank, played by RaceAudio,
## louder with the speed); empty for none. Changes nothing in the driving.
@export var rolling_sound: StringName = &""
