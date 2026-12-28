class_name NetState
extends RefCounted
## Bir oyuncunun ağda taşınan durumu: sabit boyda (SIZE bayt) ikili paket.
## Gönderen kendi saatini (t, msec) yazar; alıcı oyuncuyu bu zaman çizgisinde yumuşatarak oynatır.

const SIZE := 42
const WORLD_LIMIT := 6000.0   # bunun dışındaki konumlar geçersiz sayılır

# bayraklar
const SIREN := 1
const HORN := 2
const BRAKE := 4
const AIM := 8
const DOWN := 16
const PAUSED := 32
const POLICE := 64
const NITRO := 128
const WRECK := 256
const WHEELIE := 512
const BOAT := 2048       # tekne: tür baytı Vehicle.BOAT_TYPES sırasıdır (eski sürümler onu araba gibi gösterir)
const MOTO := 1024       # motosiklet: tür kompakt olarak yazılır, eski sunucu ve oyunlar paketi geri çevirmesin

const AIR := 4096        # helikopter, deniz uçağı (eski sürümler onu helikopter gösterir): tür baytı Vehicle.AIR_TYPES sırasıdır
const CHUTE := 8192      # yaya paraşütle iniyor
const TOP := 16384       # yaya bir aracın üstünde; altındaki araç "type"tadır (steer < 0: araç zaten görünen bir oyuncununki)
const HOME := NITRO      # yaya evinin içinde (yayada nitro olmaz; eski sürümler yalnızca PAUSED bayrağını görür)
const BACK := 32768      # yaya bir aracın arkasına tutunmuş


static func pack(s: Dictionary) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SIZE)
	b.encode_u8(0, 1 if s.car else 0)
	var bike: bool = s.type == "moto"
	var boat := Vehicle.BOAT_TYPES.find(s.type)
	var air := Vehicle.AIR_TYPES.find(s.type)
	b.encode_u8(1, boat if boat >= 0 else air if air >= 0 else maxi(Vehicle.TYPE_ORDER.find("hatch" if bike or s.type == "carpisan" else ("truck" if s.type in ["itfaiye", "tir"] else s.type)), 0))
	b.encode_u16(2, int(s.flags) | (MOTO if bike else 0) | (BOAT if boat >= 0 else 0) | (AIR if air >= 0 else 0))
	b.encode_u32(4, int(s.t) & 0xFFFFFFFF)
	b.encode_u32(8, (s.color as Color).to_rgba32() if s.car else int(s.get("look", PlayerLook.UNKNOWN)))  # yayada renk yerine görünüm
	var p: Vector3 = s.pos
	b.encode_float(12, p.x)
	b.encode_float(16, p.y)
	b.encode_float(20, p.z)
	var q: Quaternion = s.rot
	var qv := Vector4(q.x, q.y, q.z, q.w)
	for i in 4:
		b.encode_s16(24 + i * 2, roundi(clampf(qv[i], -1.0, 1.0) * 32767.0))
	var v: Vector3 = s.vel
	for i in 3:
		b.encode_s16(32 + i * 2, roundi(clampf(v[i], -320.0, 320.0) * 100.0))
	b.encode_s8(38, roundi(clampf(float(s.steer), -1.0, 1.0) * 127.0))
	b.encode_u8(39, clampi(ceili(float(s.health)), 0, 100))
	b.encode_s8(40, clampi(int(s.weapon), -1, 2))
	b.encode_u8(41, int(s.shots) & 0xFF)
	return b


static func unpack(b: PackedByteArray, o := 0) -> Dictionary:
	var q := Quaternion(b.decode_s16(o + 24), b.decode_s16(o + 26), b.decode_s16(o + 28), b.decode_s16(o + 30))
	var fl := b.decode_u16(o + 2)
	var order: Array = Vehicle.BOAT_TYPES if fl & BOAT else Vehicle.AIR_TYPES if fl & AIR else Vehicle.TYPE_ORDER
	return {
		"car": b.decode_u8(o) == 1,
		"type": "moto" if fl & MOTO else String(order[mini(b.decode_u8(o + 1), order.size() - 1)]),
		"flags": fl & ~(MOTO | BOAT | AIR),  # tür bilgisi; oyuna "type" olarak verilir
		"t": b.decode_u32(o + 4),
		"color": Color.hex(b.decode_u32(o + 8)),
		"look": b.decode_u32(o + 8),  # yalnızca yayada anlamlı (PlayerLook.decode)
		"pos": Vector3(b.decode_float(o + 12), b.decode_float(o + 16), b.decode_float(o + 20)),
		"rot": q.normalized() if q.length_squared() > 1.0 else Quaternion.IDENTITY,
		"vel": Vector3(b.decode_s16(o + 32), b.decode_s16(o + 34), b.decode_s16(o + 36)) / 100.0,
		"steer": b.decode_s8(o + 38) / 127.0,
		"health": b.decode_u8(o + 39),
		"weapon": b.decode_s8(o + 40),
		"shots": b.decode_u8(o + 41),
	}


## Sunucu denetimi: boy, tür ve sayılar geçerli mi (sonsuz / NaN konum öteki oyuncuların oyununu bozar).
static func valid(b: PackedByteArray) -> bool:
	if b.size() != SIZE or b.decode_u8(0) > 1 or b.decode_u8(1) >= Vehicle.TYPE_ORDER.size():
		return false
	for o: int in [12, 16, 20]:
		var f := b.decode_float(o)
		if not is_finite(f) or absf(f) > WORLD_LIMIT:
			return false
	return b.decode_s8(40) >= -1 and b.decode_s8(40) <= 2
