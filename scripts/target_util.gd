class_name TargetUtil
extends RefCounted
## Oyuncu bazen araç (RigidBody3D), bazen yaya (CharacterBody3D). Polis ve aranma
## sistemi ikisine de bu yardımcılarla aynı şekilde bakar.


static func velocity(n: Node3D) -> Vector3:
	if not is_instance_valid(n):
		return Vector3.ZERO
	if n is RigidBody3D:
		return (n as RigidBody3D).linear_velocity
	if n is CharacterBody3D:
		return (n as CharacterBody3D).velocity
	return Vector3.ZERO


static func is_dead(n: Node3D) -> bool:
	if not is_instance_valid(n):
		return true
	return n.get("is_destroyed") == true


static func on_foot(n: Node3D) -> bool:
	return is_instance_valid(n) and n is Humanoid
