extends CharacterBody3D

## One ET. Host authoritative: only the host simulates movement, damage and XP.
## Clients receive the replicated state (MultiplayerSynchronizer built at runtime)
## and smooth the visual child towards it.

const SYNC_PROPERTIES := [
	".:position", ".:rotation", ".:anim_state",
	".:hp", ".:max_hp", ".:level", ".:xp", ".:xp_to_next", ".:hurt_serial",
	".:hurt_from_x", ".:hurt_from_z",
]

const LIGHT_COLOR := Color(0.55, 1.0, 0.72)
const LIGHT_HURT_COLOR := Color(1.0, 0.30, 0.24)
const LIGHT_ENERGY := 1.7
const LIGHT_RANGE := 11.0

## PROCEDURAL = alien glide: keeps the idle clip and moves with a procedural
## hop/lean/sway (hides the rough free run clip). ANIMATION = plays the run clip
## with a light procedural lean/bob layer on top.
enum Locomotion { PROCEDURAL, ANIMATION }

@export var gravity: float = 26.0
@export var body_height_offset: float = 1.1
@export var locomotion: Locomotion = Locomotion.ANIMATION
@export var lean_degrees: float = 13.0
@export var sway_degrees: float = 6.0
@export var hop_height: float = 0.15
@export var hop_hz: float = 2.7

# ------------------------------------------------------------ replicated state
var hp: float = Consts.PLAYER_MAX_HP
var max_hp: float = Consts.PLAYER_MAX_HP
var level: int = 1
var xp: int = 0
var xp_to_next: int = 10
var anim_state: int = Consts.PLAYER_ANIM_IDLE
## Bumped by the host on every hit; every peer turns the change into a red flash.
var hurt_serial: int = 0
## Where the last hit came from (replicated so clients can point at the attacker).
var hurt_from_x: float = 0.0
var hurt_from_z: float = 0.0

# ------------------------------------------------------------ identity / runtime
var peer_id: int = 1
var slot: int = 0
var display_name: String = "ET"
var loadout: LoadoutConfig = null
var stats: PlayerStats = PlayerStats.new()
var auto_attack: AutoAttackController = null

var _horde: Node = null
var _smoothed_pos: Vector3 = Vector3.ZERO
var _smoothed_yaw: float = 0.0
var _last_anim: int = -1
var _down_timer: float = 0.0
var _skin_material: ShaderMaterial = null
var _accessory_nodes: Array[Node3D] = []
var _light: OmniLight3D = null
var _hurt_serial_seen: int = 0
var _hurt_timer: float = 0.0
var _hurt_applied: float = -1.0
var _accessory_material: StandardMaterial3D = null
var _move_blend: float = 0.0
var _bob_time: float = 0.0

const ANIM_IDLE_ONLY := -2

@onready var tilt_pivot: Node3D = %TiltPivot
@onready var skeleton: Skeleton3D = %Skeleton3D
@onready var anim_player: AnimationPlayer = %AnimationPlayer


func _ready() -> void:
	if loadout != null:
		display_name = loadout.display_name
	stats = PlayerStats.new(loadout.starting_weapon_id if loadout != null else &"pulse_rifle")
	max_hp = stats.max_hp
	hp = stats.max_hp
	xp_to_next = stats.xp_to_next

	tilt_pivot.top_level = true
	_smoothed_pos = global_position
	_smoothed_yaw = rotation.y

	_setup_sync()
	_setup_visuals()
	_setup_light()
	_setup_combat()

	if is_host() and anim_player != null and anim_player.has_animation("idle"):
		anim_player.play("idle")


## Called before add_child() so _ready() can build visuals from the loadout.
func configure(p_peer_id: int, p_slot: int, p_loadout: LoadoutConfig) -> void:
	peer_id = p_peer_id
	slot = p_slot
	loadout = p_loadout
	display_name = p_loadout.display_name if p_loadout != null else "ET"


func is_host() -> bool:
	return NetworkManager.is_host()


func is_local() -> bool:
	return peer_id == NetworkManager.local_id()


func _setup_sync() -> void:
	# Built in code (instead of baked in the .tscn) so the property list lives
	# next to the variables it mirrors.
	var sync := MultiplayerSynchronizer.new()
	sync.name = "StateSync"
	sync.root_path = NodePath("..")
	sync.replication_interval = Consts.PLAYER_SYNC_INTERVAL
	var cfg := SceneReplicationConfig.new()
	for prop in SYNC_PROPERTIES:
		cfg.add_property(NodePath(prop))
	for prop in cfg.get_properties():
		cfg.property_set_spawn(prop, true)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)


# ------------------------------------------------------------------ visuals

func _setup_visuals() -> void:
	# The baked-in reference model (Mixamo skeleton + one mesh) is only a
	# fallback. Replace it with the selected character's rigged GLB, which shares
	# the same skeleton so the AnimationPlayer clips keep working unchanged.
	var idx := 0
	if loadout != null:
		idx = clampi(loadout.skin_id, 0, CharacterCatalog.CHARACTERS.size() - 1)
	var def: Dictionary = CharacterCatalog.CHARACTERS[idx]
	var scene := load(def["model"]) as PackedScene
	if scene == null:
		push_warning("CharacterCatalog: failed to load %s" % def["model"])
		return  # keep the baked-in fallback so the ET is never invisible
	var model := scene.instantiate() as Node3D
	if model == null:
		push_warning("CharacterCatalog: %s did not instantiate" % def["model"])
		return
	model.name = "CharacterModel"
	tilt_pivot.add_child(model)
	var new_skeleton := _find_skeleton(model)
	if new_skeleton == null:
		push_warning("CharacterCatalog: %s has no Skeleton3D" % def["model"])
		model.free()
		return
	# Success: drop the baked-in fallback model (and its skeleton) now.
	if skeleton != null and is_instance_valid(skeleton):
		var embedded := skeleton.get_parent()
		skeleton = null
		if embedded != null and is_instance_valid(embedded):
			embedded.free()
	skeleton = new_skeleton
	_normalize_model(model)
	var mi := _find_mesh_instance()
	if mi != null:
		var base := mi.get_active_material(0) as StandardMaterial3D
		var albedo: Texture2D = base.albedo_texture if base != null else null
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/et_skin.gdshader") as Shader
		if albedo != null:
			mat.set_shader_parameter("albedo_tex", albedo)
		# Each character's colours are already baked in its own texture: keep the
		# tint neutral and only add the per-character rim glow (future ability colour).
		mat.set_shader_parameter("tint", Color.WHITE)
		mat.set_shader_parameter("rim_color", def["rim"])
		mat.set_shader_parameter("rim_strength", 0.9)
		mi.material_override = mat
		_skin_material = mat
	_apply_accessories()
	if anim_player != null and skeleton != null:
		# The imported GLB wraps the armature in a Node3D (e.g. "Skeleton3D2");
		# the shared clips use "Skeleton3D:mixamorig_*" tracks, so root_node must
		# be the direct parent of the Skeleton3D node.
		anim_player.root_node = anim_player.get_path_to(skeleton.get_parent())


func _find_skeleton(root: Node) -> Skeleton3D:
	for c in root.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null


## Stands the character on the ground and centres it on X/Z.
##
## The bounds have to come from the SKINNED rest pose: MeshInstance3D.get_aabb()
## only reports the raw vertex bounds, i.e. the T-pose the mesh was modelled in
## (feet at y=-1 m, hips at the origin). The skeleton's rest pose - the idle
## stance, whose feet already sit at y=0 - comes from `bone_rest * IBM`, so the
## raw bounds would lift the character ~1 m into the air.
func _normalize_model(model: Node3D) -> void:
	var mi := _find_mesh_instance()
	if mi == null:
		return
	var to_model := model.global_transform.affine_inverse() * mi.global_transform
	var local := _skinned_rest_aabb(mi, skeleton)
	if local.size == Vector3.ZERO:
		local = mi.get_aabb()  # no skin (or a degenerate mesh): raw bounds
	var aabb: AABB = to_model * local
	var min := aabb.position
	var size := aabb.size
	# Guard against a mis-exported model: a sane character is under ~4 m tall.
	# If the AABB is absurd (e.g. a 35 km GLB), leave the model where it is
	# instead of teleporting it out of frame.
	if size.y <= 0.0 or size.y > 5.0 or size.x > 8.0 or size.z > 8.0:
		push_warning("player: character AABB %.2f x %.2f x %.2f out of range, skipping normalize"
			% [size.x, size.y, size.z])
		return
	model.position = Vector3(-(min.x + size.x * 0.5), -min.y, -(min.z + size.z * 0.5))


## Bounds of the drawn mesh at the skeleton's rest pose, in the mesh's local
## space (the space `MeshInstance3D.get_aabb()` reports its raw bounds in).
## Walks every vertex through `bone_rest * bind_pose` weighted by its skin
## weights; only runs once per spawn.
func _skinned_rest_aabb(mi: MeshInstance3D, skel: Skeleton3D) -> AABB:
	var mesh := mi.mesh
	var skin := mi.skin
	if mesh == null or skin == null:
		return AABB()
	var xf: Array[Transform3D] = []
	for bi in skin.get_bind_count():
		var bone := skin.get_bind_bone(bi)
		if bone < 0:
			bone = skel.find_bone(skin.get_bind_name(bi))
		xf.append(skel.get_bone_global_rest(bone) * skin.get_bind_pose(bi)
			if bone >= 0 else Transform3D())
	var out := AABB()
	var has := false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if verts.is_empty():
			continue
		if bones == null or weights == null or bones.size() % verts.size() != 0:
			for v in verts:  # unskinned surface: the raw vertices are drawn
				if has:
					out = out.expand(v)
				else:
					out = AABB(v, Vector3.ZERO)
					has = true
			continue
		var per := int(bones.size() / verts.size())
		for i in verts.size():
			var p := Vector3.ZERO
			for k in per:
				var w: float = weights[i * per + k]
				if w != 0.0:
					p += (xf[bones[i * per + k]] * verts[i]) * w
			if has:
				out = out.expand(p)
			else:
				out = AABB(p, Vector3.ZERO)
				has = true
	return out


func _find_mesh_instance() -> MeshInstance3D:
	if skeleton == null:
		return null
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			return child
	return null


func _apply_accessories() -> void:
	if loadout == null or skeleton == null:
		return
	# Bone attachments inherit the model scale; compensate on the item root so the
	# metre-sized primitives keep their intended dimensions.
	var skel_scale: float = maxf(skeleton.global_transform.basis.get_scale().x, 0.0001)
	for raw_id in loadout.accessory_ids:
		var id := StringName(raw_id)
		var bone := AccessoryCatalog.bone_for(id)
		if bone == &"":
			continue
		var attach := BoneAttachment3D.new()
		attach.name = "Accessory_" + String(id)
		attach.bone_name = String(bone)
		skeleton.add_child(attach)
		var item := _build_accessory_node(id)
		if item != null:
			item.scale = Vector3.ONE / skel_scale
			attach.add_child(item)
		_accessory_nodes.append(attach)


## Placeholder item geometry built from primitives (see AccessoryCatalog).
## Bone-local metres: +Y up, +Z forward (the ET faces +Z), -Z behind the back.
## Offsets are measured from the bone origin: Head sits at the neck (~0.61 m),
## Spine2 at the upper back (~0.41 m).
func _build_accessory_node(id: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "Mesh_" + String(id)
	match id:
		&"antenna":
			_part(root, _cylinder(0.008, 0.012, 0.30), Vector3(0.0, 0.56, 0.0))
			_part(root, _sphere(0.030), Vector3(0.0, 0.72, 0.0))
		&"backpack":
			_part(root, _box(Vector3(0.28, 0.34, 0.16)), Vector3(0.0, 0.02, -0.24))
			_part(root, _box(Vector3(0.04, 0.30, 0.05)), Vector3(-0.13, 0.02, -0.16))
			_part(root, _box(Vector3(0.04, 0.30, 0.05)), Vector3(0.13, 0.02, -0.16))
		&"visor":
			_part(root, _box(Vector3(0.18, 0.05, 0.03)), Vector3(0.0, 0.25, 0.14))
		&"hat":
			_part(root, _cylinder(0.105, 0.105, 0.12), Vector3(0.0, 0.46, 0.0))
			_part(root, _cylinder(0.20, 0.20, 0.03), Vector3(0.0, 0.40, 0.0))
		&"glasses":
			_part(root, _box(Vector3(0.06, 0.06, 0.015)), Vector3(-0.058, 0.25, 0.14))
			_part(root, _box(Vector3(0.06, 0.06, 0.015)), Vector3(0.058, 0.25, 0.14))
			_part(root, _box(Vector3(0.05, 0.014, 0.014)), Vector3(0.0, 0.25, 0.14))
		&"cape":
			_part(root, _box(Vector3(0.40, 0.55, 0.03)), Vector3(0.0, -0.10, -0.28))
		&"armor":
			_part(root, _box(Vector3(0.34, 0.30, 0.12)), Vector3(0.0, 0.0, 0.16))
			_part(root, _sphere(0.10), Vector3(-0.20, 0.10, 0.05))
			_part(root, _sphere(0.10), Vector3(0.20, 0.10, 0.05))
		_:
			root.free()
			return null
	return root


func _part(root: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _get_accessory_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


func _get_accessory_material() -> StandardMaterial3D:
	if _accessory_material != null:
		return _accessory_material
	var mat := StandardMaterial3D.new()
	var accent: Color = loadout.accent_color if loadout != null else Color.WHITE
	mat.albedo_color = accent
	mat.roughness = 0.55
	mat.emission_enabled = true
	mat.emission = accent * 0.5
	_accessory_material = mat
	return mat


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _cylinder(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_radius
	m.bottom_radius = bottom_radius
	m.height = height
	m.radial_segments = 12
	m.rings = 1
	return m


static func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 5
	return m


func _setup_light() -> void:
	# Small personal light so the ET stays readable inside the dark fog. The
	# green rim glow of the skin shader is untouched; only range/energy went up.
	var light := OmniLight3D.new()
	light.name = "EtLight"
	light.light_color = LIGHT_COLOR
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 1.25
	light.shadow_enabled = false
	light.position = Vector3(0.0, body_height_offset, 0.0)
	tilt_pivot.add_child(light)
	_light = light


# ------------------------------------------------------------------ combat wiring

func _setup_combat() -> void:
	if not is_host():
		return
	auto_attack = AutoAttackController.new()
	auto_attack.name = "AutoAttack"
	add_child(auto_attack)


func bind_horde(horde: Node) -> void:
	_horde = horde
	if auto_attack != null:
		auto_attack.bind(self, horde)
		auto_attack.refresh_weapons(stats)


# ------------------------------------------------------------------ host simulation

func _physics_process(delta: float) -> void:
	if not is_host():
		return
	if _down_timer > 0.0:
		_tick_down(delta)
		return

	var inp: PlayerInputState = NetworkManager.get_input_for(peer_id)
	var speed := stats.move_speed
	var dir := Vector3(inp.move_dir.x, 0.0, inp.move_dir.y)
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(delta * 14.0, 0.0, 1.0))
		anim_state = Consts.PLAYER_ANIM_RUN
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 12.0 * delta)
		anim_state = Consts.PLAYER_ANIM_IDLE

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()

	if stats.regen_per_sec > 0.0 and hp < max_hp:
		hp = minf(max_hp, hp + stats.regen_per_sec * delta)


func _tick_down(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 40.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 40.0 * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()
	anim_state = Consts.PLAYER_ANIM_IDLE
	_down_timer -= delta
	if _down_timer <= 0.0:
		_down_timer = 0.0
		hp = maxf(1.0, max_hp * Consts.PLAYER_DOWN_REVIVE_RATIO)
		EventBus.player_downed.emit(peer_id, false)


func is_downed() -> bool:
	return _down_timer > 0.0


# ------------------------------------------------------------------ visuals (all peers)

func _process(delta: float) -> void:
	if is_host():
		_smoothed_pos = global_position
		_smoothed_yaw = rotation.y
	else:
		# Snapshots arrive at PLAYER_SYNC_INTERVAL: smooth towards the last one
		# instead of fighting the synchronizer for the node transform.
		var t := 1.0 - exp(-Consts.PLAYER_VISUAL_SMOOTH_SPEED * delta)
		_smoothed_pos = _smoothed_pos.lerp(global_position, t)
		_smoothed_yaw = lerp_angle(_smoothed_yaw, rotation.y, t)
	_update_locomotion(delta)
	_update_animation()
	_update_hurt(delta)


## Procedural movement layer (all peers): blends in when the ET is running,
## leans into the facing direction, sways and hops. The tilt pivot is top_level,
## so this is applied on top of the smoothed replicated position.
func _update_locomotion(delta: float) -> void:
	var target := 1.0 if anim_state == Consts.PLAYER_ANIM_RUN else 0.0
	_move_blend = lerpf(_move_blend, target, clampf(delta * 9.0, 0.0, 1.0))
	_bob_time += delta * hop_hz * (0.45 + 0.55 * _move_blend)
	if tilt_pivot == null:
		return
	# Parabolic hop (ground -> peak -> ground -> brief contact) so it reads as a
	# real jump instead of a stiff glide.
	var cycle := fposmod(_bob_time, 1.0)
	var hop := 0.0
	if cycle < 0.55:
		hop = sin(cycle / 0.55 * PI)
	hop *= hop_height * _move_blend
	var hop_norm := hop / maxf(hop_height, 0.001)
	tilt_pivot.global_position = _smoothed_pos + Vector3(0.0, hop, 0.0)
	tilt_pivot.rotation = Vector3(
		deg_to_rad(lean_degrees) * _move_blend,
		_smoothed_yaw,
		sin(_bob_time * PI) * deg_to_rad(sway_degrees) * _move_blend)
	# Squash on landing / stretch at the peak so the body keeps some life.
	if _move_blend > 0.02:
		var sy := 1.0 + 0.09 * hop_norm - 0.07 * (1.0 - hop_norm)
		var sxz := 1.0 - 0.05 * hop_norm
		tilt_pivot.scale = Vector3(sxz, sy, sxz)
	else:
		tilt_pivot.scale = Vector3.ONE


## Red flash on damage (all peers): the host bumps `hurt_serial`, every peer
## turns the change into a short red tint of the skin, the rim emission and the
## personal light. Downed (hp == 0) stays saturated red.
func _update_hurt(delta: float) -> void:
	if hurt_serial != _hurt_serial_seen:
		_hurt_serial_seen = hurt_serial
		_hurt_timer = Consts.PLAYER_HURT_FLASH_TIME
		if is_local():
			AudioManager.play(&"hurt", -4.0, 0.05)
			EventBus.player_damaged.emit(peer_id, Vector3(hurt_from_x, 0.0, hurt_from_z))
	_hurt_timer = maxf(0.0, _hurt_timer - delta)
	var k := clampf(_hurt_timer / Consts.PLAYER_HURT_FLASH_TIME, 0.0, 1.0)
	if hp <= 0.001:
		k = 1.0
	if absf(k - _hurt_applied) < 0.004:
		return
	_hurt_applied = k
	if _skin_material != null:
		_skin_material.set_shader_parameter("hurt", k)
	if _light != null:
		_light.light_color = LIGHT_COLOR.lerp(LIGHT_HURT_COLOR, k)
		_light.light_energy = LIGHT_ENERGY * (1.0 + 0.9 * k)
		_light.omni_range = LIGHT_RANGE * (1.0 + 0.2 * k)


func _update_animation() -> void:
	if anim_player == null:
		return
	if locomotion == Locomotion.PROCEDURAL:
		# Alien glide: keep the idle clip, the hop/lean layer carries the motion.
		if _last_anim != ANIM_IDLE_ONLY:
			_last_anim = ANIM_IDLE_ONLY
			if anim_player.has_animation("idle") and not (anim_player.is_playing() and anim_player.current_animation == &"idle"):
				anim_player.play("idle")
		return
	if anim_state == _last_anim:
		return
	_last_anim = anim_state
	var running := anim_state == Consts.PLAYER_ANIM_RUN
	var anim := "run" if running else "idle"
	if anim_player.has_animation(anim):
		anim_player.play(anim)
		anim_player.speed_scale = 1.12 if running else 1.0


func get_visual_position() -> Vector3:
	return _smoothed_pos


# ------------------------------------------------------------------ progression (host)

func add_xp(amount: int) -> void:
	if not is_host() or amount <= 0:
		return
	var gained := stats.add_xp(amount)
	xp = stats.xp
	xp_to_next = stats.xp_to_next
	if gained > 0:
		_apply_level_up(gained)


func _apply_level_up(gained: int) -> void:
	level = stats.level
	max_hp = stats.max_hp
	hp = minf(max_hp, hp + max_hp * 0.10)
	for i in gained:
		var indices := UpgradePool.roll_indices(3, stats, Game.run_rng)
		NetworkManager.send_level_up(peer_id, indices)


func apply_upgrade_index(index: int) -> void:
	if not is_host():
		return
	var def := UpgradePool.def_by_index(index)
	if def == null:
		return
	stats.apply_upgrade(def)
	max_hp = stats.max_hp
	hp = minf(max_hp, hp + def.max_hp_add)
	if auto_attack != null:
		auto_attack.refresh_weapons(stats)
	NetworkManager.broadcast_upgrade_applied(peer_id, index)


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO) -> void:
	if not is_host() or _down_timer > 0.0 or amount <= 0.0:
		return
	var dmg := amount * (1.0 - clampf(stats.armor, 0.0, 0.85))
	hp = maxf(0.0, hp - dmg)
	if from_pos != Vector3.ZERO:
		hurt_from_x = from_pos.x
		hurt_from_z = from_pos.z
	hurt_serial += 1
	if hp <= 0.0:
		_down_timer = Consts.PLAYER_DOWN_TIME
		EventBus.player_downed.emit(peer_id, true)
