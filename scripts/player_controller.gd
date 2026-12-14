class_name PlayerController
extends Node
## Klavye / gamepad girdisini ebeveyn araca aktarır.

var car: Vehicle


func _ready() -> void:
	process_physics_priority = -1  # araçtan önce çalışsın
	car = get_parent() as Vehicle


func _physics_process(_delta: float) -> void:
	car.throttle = Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
	car.steer_input = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	car.handbrake = Input.is_action_pressed("handbrake")
	car.steer_sens = Settings.steer_sens
	car.nitro_on = Input.is_action_pressed("sprint")  # Shift: nitro (takılıysa)


func _exit_tree() -> void:
	if is_instance_valid(car):
		car.steer_sens = 0.0  # sürücüsüz / yapay zekâ: eski yumuşak tepki
		car.nitro_on = false
