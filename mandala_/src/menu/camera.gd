extends Node3D

@onready var origin = $"."
var speed = 0.05

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if not preload("res://src/vr/vr.gd").active:   # в очках вращение мира укачивает
		origin.rotate_y(-delta * speed)
