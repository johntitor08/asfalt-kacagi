class_name PursuerAI
extends PoliceAI
## Hikâyede oyuncunun peşine düşen araç: polis gibi kovalar ve yakından ateş eder ama polis değildir
## (siren yok, inmez, aranma getirmez). calm() ile kovalamayı bırakıp trafiğe karışır.


func setup(c: Vehicle, cty: City, a: Vector2i, b: Vector2i) -> void:
	super.setup(c, cty, a, b)
	chasing = true
	stars = 3


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	car.siren_on = false


func calm() -> void:
	stars = 0
	resume_patrol()
