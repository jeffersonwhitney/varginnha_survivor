class_name ProjectileFx
extends Node3D

## Visible automatic fire. Purely cosmetic: pooled additive tracers drawn with two
## MultiMeshes (capsule pool = bolts and arc beams, sphere pool = plasma orbs and
## bursts). The host emits EventBus.shot_fired locally and broadcasts 9 bytes;
## clients receive the RPC and emit the same signal, so every peer sees the same
## shots while the hit-scan simulation stays untouched.

const CAPSULE_CAPACITY := 128
const ORB_CAPACITY := 32
const MUZZLE_HEIGHT := 1.0
const HIT_HEIGHT := 0.85
const BOLT_TRAIL := 1.9
const ARC_LIFE := 0.11
const ARC_LINES := 3

enum Style { BOLT, ORB, ARC, BURST }

var _cap_mm: MultiMesh = null
var _orb_mm: MultiMesh = null
var _caps: Array = []
var _orbs: Array = []
var _weapons: Dictionary = {}
var _spawn_count: int = 0


func _ready() -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.075
	capsule.height = 1.0
	capsule.radial_segments = 6
	capsule.rings = 1
	_cap_mm = _add_pool("ShotBolts", capsule, CAPSULE_CAPACITY)

	var orb := SphereMesh.new()
	orb.radius = 0.5
	orb.height = 1.0
	orb.radial_segments = 8
	orb.rings = 4
	_orb_mm = _add_pool("ShotOrbs", orb, ORB_CAPACITY)


func _add_pool(node_name: String, mesh: Mesh, capacity: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/shot_instanced.gdshader") as Shader
	mat.set_shader_parameter("intensity", 2.6)
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instances are rewritten every frame: skip AABB recomputation and never cull
	# the pool by its (identity) initial bounds.
	mmi.custom_aabb = AABB(Vector3(-80.0, -4.0, -80.0), Vector3(160.0, 24.0, 160.0))
	add_child(mmi)
	return mm


# ------------------------------------------------------------------ spawning

func spawn_shot(origin: Vector3, target: Vector3, weapon_id: StringName) -> void:
	var def := _weapon(weapon_id)
	var color: Color = def.fx_color if def != null else Color(1.0, 0.62, 0.18)
	var style: int = def.fx_style if def != null else Style.BOLT
	var speed: float = maxf(def.fx_speed, 1.0) if def != null else 70.0
	var from := Vector3(origin.x, MUZZLE_HEIGHT, origin.z)
	var to := Vector3(target.x, HIT_HEIGHT, target.z)
	var delta := to - from
	var dist := delta.length()
	if dist < 0.05 or dist > 48.0:
		return
	var dir := delta / dist
	_spawn_count += 1
	_spawn_burst(from + dir * 0.25, color, 0.18, 0.42, 0.07)
	match style:
		1:
			_spawn_arc(from, dir, dist, color)
		2:
			if _orbs.size() < ORB_CAPACITY:
				_orbs.append({
					"style": Style.ORB, "from": from, "dir": dir, "dist": dist, "to": to,
					"speed": speed, "age": 0.0, "color": color, "radius": 0.19,
				})
		_:
			if _caps.size() < CAPSULE_CAPACITY:
				_caps.append({
					"style": Style.BOLT, "from": from, "dir": dir, "dist": dist,
					"speed": speed, "trail": BOLT_TRAIL, "age": 0.0, "color": color, "radius": 1.0,
				})


## Enemy attack feedback: red bolt for ranged archetypes (drone, APC), short
## slash for melee ones. Called through EventBus.enemy_attacked on every peer.
func spawn_enemy_attack(origin: Vector3, target: Vector3, ranged: bool, color: Color) -> void:
	var from := Vector3(origin.x, 1.0, origin.z)
	var to := Vector3(target.x, 0.95, target.z)
	var delta := to - from
	var dist := delta.length()
	if dist < 0.05 or dist > 48.0:
		return
	var dir := delta / dist
	_spawn_count += 1
	_spawn_burst(from + dir * 0.25, color, 0.16, 0.38, 0.07)
	if ranged:
		if _caps.size() < CAPSULE_CAPACITY:
			_caps.append({
				"style": Style.BOLT, "from": from, "dir": dir, "dist": dist,
				"speed": Consts.ENEMY_PROJ_SPEED, "trail": 1.4, "age": 0.0,
				"color": color, "radius": 1.1, "impact": true,
			})
		return
	# Melee: quick slash from the enemy towards the victim + impact burst.
	if _caps.size() < CAPSULE_CAPACITY:
		_caps.append({
			"style": Style.ARC, "from": from, "dir": dir, "dist": minf(dist, 1.5),
			"age": 0.0, "life": 0.14, "color": color, "radius": 0.95,
		})
	_spawn_burst(to, color, 0.24, 0.74, 0.14)


func _spawn_arc(from: Vector3, dir: Vector3, dist: float, color: Color) -> void:
	var perp := dir.cross(Vector3.UP)
	if perp.length_squared() < 0.001:
		perp = Vector3.RIGHT
	perp = perp.normalized()
	for i in ARC_LINES:
		if _caps.size() >= CAPSULE_CAPACITY:
			return
		var offset := 0.0 if i == 0 else (0.10 if i == 1 else -0.10)
		_caps.append({
			"style": Style.ARC, "from": from + perp * offset, "dir": dir, "dist": dist,
			"age": 0.0, "life": ARC_LIFE * (1.0 if i == 0 else 0.75), "color": color,
			"radius": 1.0 if i == 0 else 0.55,
		})


func _spawn_burst(pos: Vector3, color: Color, radius_start: float, radius_end: float, life: float) -> void:
	if _orbs.size() >= ORB_CAPACITY:
		return
	_orbs.append({
		"style": Style.BURST, "from": pos, "dir": Vector3.FORWARD, "dist": 0.0, "to": pos,
		"speed": 0.0, "age": 0.0, "life": life, "color": color,
		"radius": radius_start, "radius_end": radius_end,
	})


func _weapon(weapon_id: StringName) -> WeaponDef:
	if _weapons.has(weapon_id):
		return _weapons[weapon_id]
	var path := Consts.DATA_WEAPONS_DIR + String(weapon_id) + ".tres"
	var def: WeaponDef = null
	if ResourceLoader.exists(path):
		def = load(path) as WeaponDef
	_weapons[weapon_id] = def
	return def


# ------------------------------------------------------------------ per-frame integration

func _process(delta: float) -> void:
	_update_capsules(delta)
	_update_orbs(delta)


func _update_capsules(delta: float) -> void:
	if _cap_mm == null:
		return
	var n := 0
	var i := _caps.size() - 1
	while i >= 0:
		var e: Dictionary = _caps[i]
		var age: float = float(e["age"]) + delta
		e["age"] = age
		var keep := true
		var xf := Transform3D.IDENTITY
		var alpha := 1.0
		if int(e["style"]) == Style.BOLT:
			var dist: float = float(e["dist"])
			var trail: float = float(e["trail"])
			var travelled: float = age * float(e["speed"])
			if travelled >= dist + trail:
				keep = false
			else:
				var dir: Vector3 = e["dir"]
				var from: Vector3 = e["from"]
				if travelled >= dist and not bool(e.get("impacted", false)):
					e["impacted"] = true
					if bool(e.get("impact", false)):
						_spawn_burst(from + dir * dist, e["color"], 0.22, 0.60, 0.12)
				var head_t: float = minf(travelled, dist)
				var tail_t: float = maxf(0.0, head_t - trail)
				var head: Vector3 = from + dir * head_t
				var tail: Vector3 = from + dir * tail_t
				xf = Transform3D(_aim(dir, maxf(head_t - tail_t, 0.08), float(e["radius"])), (head + tail) * 0.5)
		else:
			var k: float = age / maxf(float(e["life"]), 0.001)
			if k >= 1.0:
				keep = false
			else:
				var dir: Vector3 = e["dir"]
				var dist: float = float(e["dist"])
				xf = Transform3D(_aim(dir, dist, float(e["radius"])), (e["from"] as Vector3) + dir * dist * 0.5)
				alpha = 1.0 - k
		if keep:
			var color: Color = e["color"]
			_cap_mm.set_instance_transform(n, xf)
			_cap_mm.set_instance_custom_data(n, Color(color.r, color.g, color.b, alpha))
			n += 1
		else:
			_caps.remove_at(i)
		i -= 1
	_cap_mm.visible_instance_count = n


func _update_orbs(delta: float) -> void:
	if _orb_mm == null:
		return
	var n := 0
	var i := _orbs.size() - 1
	while i >= 0:
		var e: Dictionary = _orbs[i]
		var age: float = float(e["age"]) + delta
		e["age"] = age
		var keep := true
		var xf := Transform3D.IDENTITY
		var alpha := 1.0
		var color: Color = e["color"]
		if int(e["style"]) == Style.ORB:
			var dist: float = float(e["dist"])
			var travelled: float = age * float(e["speed"])
			if travelled >= dist:
				keep = false
				_spawn_burst(e["to"] as Vector3, color, 0.45, 2.4, 0.24)
			else:
				var pos: Vector3 = (e["from"] as Vector3) + (e["dir"] as Vector3) * travelled
				xf = Transform3D(Basis.from_scale(Vector3.ONE * float(e["radius"]) * 2.0), pos)
		else:
			var k: float = age / maxf(float(e["life"]), 0.001)
			if k >= 1.0:
				keep = false
			else:
				var r: float = lerpf(float(e["radius"]), float(e["radius_end"]), k)
				xf = Transform3D(Basis.from_scale(Vector3.ONE * r * 2.0), e["from"] as Vector3)
				alpha = 1.0 - k
		if keep:
			_orb_mm.set_instance_transform(n, xf)
			_orb_mm.set_instance_custom_data(n, Color(color.r, color.g, color.b, alpha))
			n += 1
		else:
			_orbs.remove_at(i)
		i -= 1
	_orb_mm.visible_instance_count = n


## Capsule meshes are Y-aligned: aim Y along `dir` and stretch it to `length`.
static func _aim(dir: Vector3, length: float, radius_scale: float) -> Basis:
	var y := dir.normalized()
	var ref := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x * radius_scale, y * length, z * radius_scale)


func spawn_count() -> int:
	return _spawn_count


func debug_active() -> int:
	return _caps.size() + _orbs.size()
