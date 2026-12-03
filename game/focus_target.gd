extends Node3D

# The inspection carriage gives the continuous autofocus a moving subject.
const RUN := 10.5
const START := -17.0
var elapsed := 0.0


func _physics_process(delta: float) -> void:
	elapsed += delta
	var travel := 0.5 - 0.5 * cos(elapsed * 0.61)
	position.z = START + travel * RUN
	position.x = 0.56 + sin(elapsed * 0.68) * 0.19
	rotation.y = sin(elapsed * 0.66) * 0.11
