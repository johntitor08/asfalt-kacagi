extends Node
## Otomatik görev testi (-- --mission-test). Oyuncuyu hedeflere ışınlayarak dört görevi
## ve boya-tamir atölyesini sırayla dener, sonuçları yazdırıp oyunu kapatır. Kayıt dosyasına dokunmaz.

var game: Game


func _ready() -> void:
	_run()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _tp(pos: Vector3) -> void:
	var car := game.player
	if is_instance_valid(car):
		var fwd := -car.global_transform.basis.z
		fwd.y = 0.0
		car.place(Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), pos + Vector3.UP * 0.9))
	elif is_instance_valid(game.walker):
		game.walker.global_position = pos + Vector3.UP * 0.3


func _run() -> void:
	var m := game.missions
	var eco := game.economy
	eco.money = 500
	await _wait(1.5)

	m.start(MissionManager.Type.COURIER)
	await _wait(0.3)
	_tp(m.target_pos)
	await _wait(0.4)
	print("[mtest] kurye: asama=%d (%s)" % [m.stage, m.objective])
	_tp(m.target_pos)
	await _wait(0.4)
	print("[mtest] kurye: aktif=%s para=%d" % [m.active, eco.money])

	m.start(MissionManager.Type.RACE)
	for k in 8:
		await _wait(0.35)
		_tp(m.target_pos)
	await _wait(0.4)
	print("[mtest] yaris: aktif=%s para=%d" % [m.active, eco.money])

	game.player.take_damage(50.0)
	game.wanted.add_heat(1.0, "")
	var before := eco.money
	_tp(eco.shops[0].global_position)
	await _wait(0.5)
	print("[mtest] atolye: can=%d yildiz=%d odenen=%d" % [roundi(game.player.health), game.wanted.stars, before - eco.money])

	m.start(MissionManager.Type.THEFT)
	await _wait(0.4)
	game._exit_car()
	await _wait(0.3)
	game.walker.global_position = m._car.global_position + m._car.global_transform.basis.x * 2.2 - Vector3.UP * 0.8
	await _wait(0.2)
	print("[mtest] hirsizlik: bindi=%s" % game._try_enter())
	await _wait(0.4)
	print("[mtest] hirsizlik: asama=%d yildiz=%d" % [m.stage, game.wanted.stars])
	game.wanted.clear("")
	_tp(m.target_pos)
	await _wait(1.0)
	print("[mtest] hirsizlik: aktif=%s para=%d yaya=%s" % [m.active, eco.money, is_instance_valid(game.walker)])

	m.start(MissionManager.Type.HEIST)
	await _wait(0.3)
	_tp(m.target_pos)
	await _wait(6.0)
	print("[mtest] soygun: asama=%d yildiz=%d" % [m.stage, game.wanted.stars])
	game.wanted.clear("")
	_tp(m.target_pos)
	await _wait(0.5)
	print("[mtest] soygun: aktif=%s para=%d" % [m.active, eco.money])
	get_tree().quit()
