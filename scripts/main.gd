extends Node3D
## Builds the village in code. Placeholder geometry for commissioned art later,
## in the game's living painted look (toon.gd): every surface brushed by
## element, no outlines on the world, everything gently moving.
##
## Layout (top of the map is north, -Z):
##
##          shrine hill        north lane: five houses along a path
##      ~~~~ (old, forgotten)  field behind the kids' house
##      ~~~~ stream            kids' house · Great Hero statue · houses · well
##      ~~~~ two bridges       market square ─ main path ─ east wall │ orchard
##                             south lane: houses · training post · festival stage

const Toon = preload("res://scripts/toon.gd")
const Brush = Toon.Brush
const Grass = preload("res://scripts/grass.gd")
const Player = preload("res://scripts/player.gd")
const NPC = preload("res://scripts/npc.gd")
const FieldStone = preload("res://scripts/field_stone.gd")
const WallGap = preload("res://scripts/wall_gap.gd")
const TrainingPost = preload("res://scripts/training_post.gd")
const EarthPatch = preload("res://scripts/earth_patch.gd")
const VoxelField = preload("res://scripts/voxel_field.gd")

# Palette: saturated, warm, painted
const GRASS := Color(0.38, 0.66, 0.24)
const GRASS_DARK := Color(0.28, 0.55, 0.2)
const PATH := Color(0.93, 0.7, 0.4)
const PLAZA := Color(0.86, 0.62, 0.44)
const SOIL := Color(0.62, 0.38, 0.22)
const PLASTERS := [Color(0.95, 0.8, 0.58), Color(0.96, 0.7, 0.52), Color(0.9, 0.78, 0.62), Color(0.97, 0.84, 0.66)]
const ROOF_GREEN := Color(0.22, 0.56, 0.34)
const ROOF_CLAY := Color(0.9, 0.42, 0.2)
const TRIM := Color(0.1, 0.58, 0.6)
const WOOD := Color(0.52, 0.31, 0.17)
const STONE := Color(0.72, 0.67, 0.6)
const WALL := Color(0.8, 0.6, 0.42)
const MESA := Color(0.9, 0.48, 0.24)
const LEAF := Color(0.3, 0.64, 0.28)
const WATER := Color(0.16, 0.66, 0.76)
const CLOTHS := [Color(0.92, 0.22, 0.2), Color(1.0, 0.82, 0.3), Color(0.1, 0.6, 0.66), Color(0.98, 0.55, 0.12), Color(0.58, 0.28, 0.66), Color(0.2, 0.6, 0.3)]

const STREAM_X := -34.0
# The rocky field behind the kids' house is real, shapeable earth.
const FIELD_CENTER := Vector3(-8, 0, -16)
const FIELD_SIZE := Vector2(14, 10)

# Ground the grass tufts stay off: paths, the plaza, the stream, footprints
var _grass_holes: Array[Rect2] = []


func _ready() -> void:
	_environment()
	_ground()
	_paths()
	_kids_house()
	_house(Vector3(6, 0, -8), Vector3(5, 2.8, 4), 0, ROOF_CLAY)
	_house(Vector3(-1, 0, -11), Vector3(4.5, 2.6, 4), 1, ROOF_GREEN)
	_house(Vector3(11, 0, -4), Vector3(4, 2.6, 4.5), 2, ROOF_GREEN)
	_north_lane()
	_south_lane()
	_well(Vector3(4, 0, 0.5))
	_statue(Vector3(1, 0, -5))
	_festival_stage(Vector3(2, 0, 8))
	_market(Vector3(-21, 0, 3))
	_east_wall()
	_field()
	_stream()
	_shrine_hill(Vector3(-48, 0, -10))
	_orchard()
	_lanterns()
	_banners()
	_props()
	_trees()
	_outcrops()
	_mesas()
	_bounds()
	_grass()

	var post := TrainingPost.new()
	add_child(post)
	post.position = Vector3(-3.6, 0, 6.2)

	var friend := NPC.new()
	friend.display_name = "Friend"
	friend.role = "friend"
	friend.colors = {
		"tunic": Color(0.95, 0.45, 0.16), "pants": Color(0.45, 0.28, 0.18),
		"skin": Color(0.8, 0.55, 0.36), "hair": Color(0.22, 0.13, 0.08),
		"sash": Color(0.98, 0.92, 0.78), "shoe": Color(0.35, 0.22, 0.14),
	}
	add_child(friend)
	friend.position = Vector3(-4.5, 0, 3.2)
	friend.rotation.y = PI * 0.5

	var woman := NPC.new()
	woman.display_name = "Woman at the well"
	woman.role = "woman"
	woman.long_hair = true
	woman.colors = {
		"tunic": Color(0.62, 0.32, 0.7), "pants": Color(0.38, 0.22, 0.45),
		"skin": Color(0.9, 0.64, 0.45), "hair": Color(0.18, 0.11, 0.08),
		"sash": Color(0.98, 0.72, 0.25), "shoe": Color(0.4, 0.25, 0.18),
	}
	add_child(woman)
	woman.position = Vector3(5.6, 0, 1.8)
	woman.rotation.y = PI * 0.75

	var player := Player.new()
	player.yaw = -PI * 0.5
	add_child(player)
	player.global_position = Vector3(-8, 0.1, 2.6)

	Quest.objective_changed.connect(Hud.set_objective)
	Quest.toast_requested.connect(Hud.toast)
	Hud.set_objective(Quest.objective_text())
	Hud.title_card("Day One\nThe First Morning")


# --- light and sky -------------------------------------------------------------

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	# Painted sky: air's light, sweeping strokes drifting with the wind
	sky.sky_material = Toon.sky_material(Color(0.14, 0.38, 0.86), Color(0.98, 0.76, 0.5), Color(0.98, 0.78, 0.55))
	env.sky = sky
	# Shadows lean violet, not grey
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.78)
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.78
	# Bright things light up the air around them: a wide, soft bloom, like
	# wet paint bleeding into the paper around a lantern
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(1, 0.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(5, 0.6)
	# Darker where things touch: soft contact shading under eaves, at the
	# foot of walls and where people stand (screen-space ambient occlusion)
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.4
	env.ssao_power = 1.3
	env.ssao_detail = 0.4
	env.ssao_light_affect = 0.3
	# Water mirrors the painted sky (only surfaces painted with a mirror: the
	# stream and the well). True reflections of the street (screen-space
	# reflections) are only on the Ultra graphics level, see paint_world.gd
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ssr_enabled = false
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.2
	env.ssr_fade_out = 2.0
	# Light you can see: a thin, warm haze in the air that the sun shines
	# through in shafts, and that lantern light glows in at night
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0045
	env.volumetric_fog_albedo = Color(1.0, 0.9, 0.78)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_ambient_inject = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.35
	env.adjustment_contrast = 1.12
	env.fog_enabled = true
	env.fog_light_color = Color(1.0, 0.86, 0.68)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	# Soft shadow edges: a wider blur so shadows feather like a wash
	sun.shadow_blur = 1.6
	sun.light_volumetric_fog_energy = 1.0
	add_child(sun)
	PaintWorld.attach(env, sun)


# --- ground and paths ------------------------------------------------------------

func _ground() -> void:
	# The grass is four slabs around a hole where the field's shapeable earth sits
	var x0 := FIELD_CENTER.x - FIELD_SIZE.x * 0.5
	var x1 := FIELD_CENTER.x + FIELD_SIZE.x * 0.5
	var z0 := FIELD_CENTER.z - FIELD_SIZE.y * 0.5
	var z1 := FIELD_CENTER.z + FIELD_SIZE.y * 0.5
	_box(Vector3(x0 + 60.0, 1, 120), Vector3((x0 - 60.0) * 0.5, -0.5, 0), GRASS, true, Brush.GROUND)
	_box(Vector3(60.0 - x1, 1, 120), Vector3((x1 + 60.0) * 0.5, -0.5, 0), GRASS, true, Brush.GROUND)
	_box(Vector3(x1 - x0, 1, z0 + 60.0), Vector3(FIELD_CENTER.x, -0.5, (z0 - 60.0) * 0.5), GRASS, true, Brush.GROUND)
	_box(Vector3(x1 - x0, 1, 60.0 - z1), Vector3(FIELD_CENTER.x, -0.5, (z1 + 60.0) * 0.5), GRASS, true, Brush.GROUND)
	# Darker grass patches break up the green
	var patches := [
		[Vector3(-14, 0, 12), 7.0], [Vector3(10, 0, -18), 6.0], [Vector3(-26, 0, -16), 8.0],
		[Vector3(26, 0, 30), 9.0], [Vector3(-46, 0, 20), 10.0], [Vector3(30, 0, -30), 8.0],
	]
	for p in patches:
		var mi := _cylinder(p[1], 0.03, p[0] + Vector3(0, 0.015, 0), GRASS_DARK, false, Brush.GROUND)
		mi.scale = Vector3(1.0, 1.0, 0.65)


func _paths() -> void:
	# Main street, market to the east wall
	_strip(Vector3(-15, 0, 3), Vector3(15.5, 0, 3), 1.8, PATH)
	# Main street on through the market to the west bridge
	_strip(Vector3(-36.5, 0, 3), Vector3(-27, 0, 3), 1.8, PATH)
	# The old path to the field behind the kids' house
	_strip(Vector3(-2.5, 0, -10.2), Vector3(-2.5, 0, 1), 1.6, PATH)
	# Up to the north lane, past the statue
	_strip(Vector3(2.5, 0, -23), Vector3(2.5, 0, 3), 1.6, PATH)
	# The north lane itself, out to the north bridge
	_strip(Vector3(-36.5, 0, -23), Vector3(18, 0, -23), 1.6, PATH)
	# Down to the south lane
	_strip(Vector3(-6.5, 0, 3), Vector3(-6.5, 0, 14), 1.6, PATH)
	_strip(Vector3(-20, 0, 14), Vector3(16, 0, 14), 1.6, PATH)
	# Over the bridge and across the meadow to the shrine stairs
	_strip(Vector3(-38.2, 0, 3), Vector3(-36.5, 0, 3), 1.4, PATH.darkened(0.06))
	_strip(Vector3(-38.2, 0, 3), Vector3(-38.2, 0, -10), 1.4, PATH.darkened(0.06))


func _strip(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var length := a.distance_to(b)
	var mid := (a + b) * 0.5
	var horizontal := absf(b.x - a.x) > absf(b.z - a.z)
	var size := Vector3(length + width, 0.04, width) if horizontal else Vector3(width, 0.04, length + width)
	_box(size, mid + Vector3(0, 0.02, 0), color, false, Brush.GROUND)
	_grass_holes.append(Rect2(mid.x - size.x * 0.5 - 0.2, mid.z - size.z * 0.5 - 0.2, size.x + 0.4, size.z + 0.4))


# --- buildings -------------------------------------------------------------------

func _kids_house() -> void:
	var c := Vector3(-8, 0, -2)
	_box(Vector3(7, 3.2, 5), c + Vector3(0, 1.6, 0), PLASTERS[0])
	_roof(c + Vector3(0, 3.2, 0), Vector3(7.6, 1.8, 5.6), ROOF_GREEN)
	_box(Vector3(1.2, 2.1, 0.1), c + Vector3(0, 1.05, 2.52), TRIM, false)
	for x in [-2.2, 2.2]:
		_box(Vector3(1.0, 0.8, 0.1), c + Vector3(x, 1.9, 2.52), Color(0.22, 0.16, 0.14), false)
		_box(Vector3(0.25, 0.9, 0.12), c + Vector3(x - 0.65, 1.9, 2.54), TRIM, false)
		_box(Vector3(0.25, 0.9, 0.12), c + Vector3(x + 0.65, 1.9, 2.54), TRIM, false)
	# Sleeping mats drying outside: it's the kids' house
	for i in 4:
		_box(Vector3(0.8, 0.06, 1.6), c + Vector3(-3.3 + i * 0.95, 0.03, 4.2), CLOTHS[i], false, Brush.CLOTH)


## A house: plaster walls, a tiled roof, a painted door and shuttered windows.
## `face` turns the front: 0 = south (+Z), 1 = north (-Z).
func _house(c: Vector3, size: Vector3, tint: int, roof: Color, face: int = 0, two_story: bool = false) -> void:
	var plaster: Color = PLASTERS[tint % PLASTERS.size()]
	var h := size.y
	_box(size, c + Vector3(0, h * 0.5, 0), plaster)
	if two_story:
		# Upper floor set back, with a little balcony
		var up := Vector3(size.x * 0.75, h * 0.8, size.z * 0.8)
		_box(up, c + Vector3(-size.x * 0.1, h + up.y * 0.5, 0), plaster.darkened(0.04))
		_roof(c + Vector3(-size.x * 0.1, h + up.y, 0), Vector3(up.x + 0.6, 1.3, up.z + 0.6), roof)
		var fz := (size.z * 0.5 + 0.3) * (1 if face == 0 else -1)
		_box(Vector3(size.x * 0.6, 0.12, 0.7), c + Vector3(0, h + 0.06, fz), WOOD, false)
		_box(Vector3(size.x * 0.6, 0.5, 0.08), c + Vector3(0, h + 0.35, fz + 0.3 * (1 if face == 0 else -1)), WOOD.darkened(0.1), false)
	else:
		_roof(c + Vector3(0, h, 0), Vector3(size.x + 0.6, 1.5, size.z + 0.6), roof)
	var s := 1.0 if face == 0 else -1.0
	var front := c + Vector3(0, 0, (size.z * 0.5 + 0.03) * s)
	_box(Vector3(1.0, 1.9, 0.1), front + Vector3(0, 0.95, 0), TRIM, false)
	_box(Vector3(1.3, 0.18, 0.14), front + Vector3(0, 2.0, 0), WOOD, false)
	for x in [-size.x * 0.3, size.x * 0.3]:
		if absf(x) < 1.0:
			continue
		_box(Vector3(0.75, 0.7, 0.1), front + Vector3(x, 1.6, 0), Color(0.22, 0.16, 0.14), false)
		_box(Vector3(0.2, 0.8, 0.12), front + Vector3(x - 0.5, 1.6, 0.01 * s), TRIM, false)
		_box(Vector3(0.2, 0.8, 0.12), front + Vector3(x + 0.5, 1.6, 0.01 * s), TRIM, false)
		# A flower box under the window
		_box(Vector3(0.8, 0.18, 0.22), front + Vector3(x, 1.18, 0.1 * s), WOOD, false)
		for f in 3:
			var bloom := _sphere(0.08, front + Vector3(x - 0.25 + f * 0.25, 1.32, 0.12 * s), CLOTHS[(f + tint) % 4])
			bloom.scale = Vector3(1, 0.8, 1)


func _roof(base: Vector3, size: Vector3, color: Color = ROOF_CLAY) -> void:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(size.z, size.y, size.x)
	mi.mesh = pm
	mi.material_override = Toon.world(color, Brush.BUILT)
	mi.rotation.y = PI * 0.5
	add_child(mi)
	mi.position = base + Vector3(0, size.y * 0.5, 0)
	# Ridge beam
	_box(Vector3(size.x + 0.2, 0.16, 0.2), base + Vector3(0, size.y + 0.02, 0), color.darkened(0.3), false)


func _north_lane() -> void:
	var houses := [
		[Vector3(-24, 0, -28), Vector3(5.5, 3.0, 4.5), true],
		[Vector3(-15, 0, -28), Vector3(5.0, 2.8, 4.5), false],
		[Vector3(-6, 0, -28.5), Vector3(6.0, 3.2, 5.0), true],
		[Vector3(7, 0, -28), Vector3(5.0, 2.7, 4.5), false],
		[Vector3(15, 0, -28), Vector3(5.5, 3.0, 4.5), false],
	]
	for i in houses.size():
		var h: Array = houses[i]
		_house(h[0], h[1], i, ROOF_GREEN if i % 2 == 0 else ROOF_CLAY, 0, h[2])


func _south_lane() -> void:
	var houses := [
		[Vector3(-17, 0, 19), Vector3(5.5, 2.9, 4.5), false],
		[Vector3(-9, 0, 19.5), Vector3(6.0, 3.1, 5.0), true],
		[Vector3(9, 0, 19), Vector3(5.0, 2.8, 4.5), false],
		[Vector3(16, 0, 19.5), Vector3(5.5, 3.0, 4.5), true],
	]
	for i in houses.size():
		var h: Array = houses[i]
		_house(h[0], h[1], i + 2, ROOF_CLAY if i % 2 == 0 else ROOF_GREEN, 1, h[2])


func _well(c: Vector3) -> void:
	_cylinder(0.9, 0.9, c + Vector3(0, 0.45, 0), STONE, true)
	_cylinder(0.65, 0.05, c + Vector3(0, 0.92, 0), WATER, false, Brush.WATER)
	_box(Vector3(0.15, 1.6, 0.15), c + Vector3(-0.8, 1.5, 0), WOOD)
	_box(Vector3(0.15, 1.6, 0.15), c + Vector3(0.8, 1.5, 0), WOOD)
	_roof(c + Vector3(0, 2.3, 0), Vector3(2.2, 0.7, 1.4), ROOF_GREEN)
	_cylinder(0.18, 0.3, c + Vector3(1.2, 0.15, 0.4), WOOD, false)


## The Great Hero. Nobody remembers his face.
func _statue(c: Vector3) -> void:
	_box(Vector3(1.8, 0.8, 1.8), c + Vector3(0, 0.4, 0), STONE)
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35
	cm.bottom_radius = 0.75
	cm.height = 2.4
	body.mesh = cm
	body.material_override = Toon.world(STONE, Brush.BUILT)
	add_child(body)
	body.position = c + Vector3(0, 2.0, 0)
	_sphere(0.38, c + Vector3(0, 3.5, 0), STONE.darkened(0.08))
	var arms := _box(Vector3(2.6, 0.25, 0.3), c + Vector3(0, 2.75, 0), STONE, false)
	arms.rotation_degrees.z = 6.0
	# Offerings and garlands left for the festival
	for i in 5:
		var a := TAU * i / 5.0
		_sphere(0.12, c + Vector3(cos(a) * 1.1, 0.12, sin(a) * 1.1), CLOTHS[i])


func _festival_stage(c: Vector3) -> void:
	_box(Vector3(5, 0.5, 3), c + Vector3(0, 0.25, 0), WOOD)
	for x in [-2.3, 2.3]:
		for z in [-1.3, 1.3]:
			_box(Vector3(0.18, 2.6, 0.18), c + Vector3(x, 1.8, z), WOOD.darkened(0.1))
	# Half-finished banner and a pile of planks: prep is under way
	_box(Vector3(4.8, 0.7, 0.05), c + Vector3(0, 2.8, -1.3), Color(0.98, 0.9, 0.7), false, Brush.CLOTH)
	_box(Vector3(1.2, 1.2, 0.06), c + Vector3(0, 2.8, -1.34), CLOTHS[3], false, Brush.CLOTH)
	for i in 5:
		_box(Vector3(2.4, 0.1, 0.3), c + Vector3(3.8, 0.05 + i * 0.1, -0.6 + i * 0.06), WOOD, false)
	# Bunting along the top
	for i in 9:
		var flag := _box(Vector3(0.36, 0.42, 0.03), c + Vector3(-2.1 + i * 0.52, 2.95, 1.3), CLOTHS[i % CLOTHS.size()], false, Brush.CLOTH)
		flag.rotation.z = PI * 0.25
		flag.set("material_override", Toon.swaying(CLOTHS[i % CLOTHS.size()], Brush.CLOTH, 0.06, 0.42, true))


# --- market square ---------------------------------------------------------------

func _market(c: Vector3) -> void:
	_box(Vector3(12, 0.06, 11), c + Vector3(0, 0.03, 0), PLAZA, false)
	for i in 6:
		_box(Vector3(12, 0.07, 0.08), c + Vector3(0, 0.035, -5 + i * 2), PLAZA.darkened(0.12), false)
	# A dry fountain in the middle, a planter now
	_cylinder(1.4, 0.6, c + Vector3(0, 0.3, 0), STONE, true)
	_cylinder(1.15, 0.12, c + Vector3(0, 0.62, 0), SOIL, false, Brush.EARTH)
	for i in 5:
		var a := TAU * i / 5.0
		_sphere(0.35, c + Vector3(cos(a) * 0.6, 0.85, sin(a) * 0.6), LEAF.lightened(0.05 * (i % 2)), Brush.FOLIAGE)
	# Stalls with striped awnings
	var stalls := [
		[c + Vector3(-3.6, 0, -3.8), 0], [c + Vector3(3.6, 0, -3.8), 2],
		[c + Vector3(-3.6, 0, 3.8), 4], [c + Vector3(3.6, 0, 3.8), 1],
	]
	for st in stalls:
		_stall(st[0], st[1])


func _stall(c: Vector3, color_i: int) -> void:
	for x in [-1.4, 1.4]:
		for z in [-0.9, 0.9]:
			_box(Vector3(0.12, 2.4, 0.12), c + Vector3(x, 1.2, z), WOOD)
	_box(Vector3(2.8, 0.9, 1.0), c + Vector3(0, 0.45, 0), WOOD.lightened(0.1))
	# Striped awning, two colors
	var a: Color = CLOTHS[color_i % CLOTHS.size()]
	var b := Color(0.99, 0.95, 0.85)
	for i in 6:
		var stripe := _box(Vector3(0.5, 0.06, 2.3), c + Vector3(-1.25 + i * 0.5, 2.45, 0), a if i % 2 == 0 else b, false, Brush.CLOTH)
		stripe.rotation.x = 0.18
	# Goods on the counter: fruit, pots, cloth
	for i in 5:
		_sphere(0.13, c + Vector3(-1.0 + i * 0.5, 1.02, -0.15), CLOTHS[(i + color_i) % 4])
	_cylinder(0.18, 0.35, c + Vector3(1.1, 1.08, 0.2), Color(0.8, 0.45, 0.25), false)


# --- edges of town ---------------------------------------------------------------

func _east_wall() -> void:
	var x := 16.0
	_box(Vector3(0.6, 1.6, 6.3), Vector3(x, 0.8, -0.85), WALL)
	_box(Vector3(0.6, 1.6, 4.3), Vector3(x, 0.8, 5.85), WALL)
	# A few loose stones by the hole
	_box(Vector3(0.4, 0.3, 0.5), Vector3(x - 0.7, 0.15, 2.2), WALL.darkened(0.1), false)
	_box(Vector3(0.3, 0.25, 0.3), Vector3(x - 0.9, 0.12, 3.9), WALL.darkened(0.1), false)
	var gap := WallGap.new()
	add_child(gap)
	gap.position = Vector3(x, 0.8, 3.0)


func _field() -> void:
	# Real earth: stomp it, punch it, throw stones into it, and it moves.
	# With the Voxel Tools add-on it's carvable voxel earth (tunnels and all);
	# without it, the spring-sheet version, so the game always opens.
	var patch = VoxelField.new() if VoxelField.available() else EarthPatch.new()
	patch.set("size", FIELD_SIZE)
	patch.position = FIELD_CENTER
	add_child(patch)
	for p in [Vector3(-11, 0, -13.5), Vector3(-6, 0, -12.8), Vector3(-9.5, 0, -18), Vector3(-4, 0, -19)]:
		var s := FieldStone.new()
		add_child(s)
		s.position = p


## A shallow stream down the west side of town, with two wooden bridges.
func _stream() -> void:
	_box(Vector3(4.0, 0.04, 92), Vector3(STREAM_X, 0.03, -2), WATER, false, Brush.WATER)
	# Glints of light on the water
	for i in 30:
		var z := -46.0 + i * 3.0
		var g := _box(Vector3(0.5, 0.01, 0.08), Vector3(STREAM_X + randf_range(-1.4, 1.4), 0.06, z + randf_range(-1, 1)), Color(1, 1, 1), false)
		g.set("material_override", Toon.glow(Color(0.85, 0.97, 1.0), 0.6, Brush.WATER))
	# Rocky banks
	for i in 24:
		var z := -46.0 + i * 4.0 + randf_range(-1, 1)
		for side in [-1, 1]:
			var r := MeshInstance3D.new()
			r.mesh = Toon.rock_mesh(randf_range(0.25, 0.5), i * 7 + side, Vector3(1.3, 0.6, 1.0))
			r.material_override = Toon.earth(STONE.darkened(randf_range(0.0, 0.15)))
			add_child(r)
			r.position = Vector3(STREAM_X + side * 2.15, 0.08, z)
	for z in [3.0, -23.0]:
		_bridge(Vector3(STREAM_X, 0, z))


func _bridge(c: Vector3) -> void:
	_box(Vector3(5.6, 0.25, 2.2), c + Vector3(0, 0.22, 0), WOOD.lightened(0.08))
	for x in [-2.6, 2.6]:
		for z in [-1.0, 1.0]:
			_box(Vector3(0.14, 1.1, 0.14), c + Vector3(x, 0.75, z), WOOD.darkened(0.1), false)
	for z in [-1.0, 1.0]:
		_box(Vector3(5.4, 0.1, 0.1), c + Vector3(0, 1.15, z), WOOD.darkened(0.1), false)
	for i in 9:
		_box(Vector3(0.05, 0.05, 2.15), c + Vector3(-2.4 + i * 0.6, 0.36, 0), WOOD.darkened(0.2), false)


## The old shrine on the hill west of the stream. Nobody tends it, and nobody
## remembers what it was for. (A forgotten Avatar Shrine.)
func _shrine_hill(c: Vector3) -> void:
	var rock := Color(0.7, 0.62, 0.52)
	# Two terraces with stairs up the east face
	_box(Vector3(14, 2.4, 14), c + Vector3(0, 1.2, 0), rock, true, Brush.EARTH)
	_box(Vector3(8, 2.0, 8), c + Vector3(0, 3.4, 0), rock.darkened(0.05), true, Brush.EARTH)
	for i in 6:
		_box(Vector3(0.7, 0.4 * (i + 1), 2.6), c + Vector3(10.2 - i * 0.7, 0.2 * (i + 1), 0), STONE)
	for i in 5:
		_box(Vector3(0.6, 2.4 + 0.4 * (i + 1), 2.2), c + Vector3(6.6 - i * 0.6, (2.4 + 0.4 * (i + 1)) * 0.5, 0), STONE.darkened(0.04))
	# Grass on top
	_box(Vector3(13.6, 0.06, 13.6), c + Vector3(0, 2.43, 0), GRASS_DARK, false, Brush.GROUND)
	_box(Vector3(7.6, 0.06, 7.6), c + Vector3(0, 4.43, 0), GRASS_DARK, false, Brush.GROUND)
	# The shrine: worn stone, greyer than everything else in town
	var worn := Color(0.6, 0.6, 0.66)
	var top := c + Vector3(0, 4.4, 0)
	_box(Vector3(5.0, 0.3, 5.0), top + Vector3(0, 0.15, 0), worn)
	var pillars := [[Vector3(-2, 0, -2), 3.2], [Vector3(2, 0, -2), 1.4], [Vector3(-2, 0, 2), 2.6], [Vector3(2, 0, 2), 0.8]]
	for p in pillars:
		_cylinder(0.28, p[1], top + p[0] + Vector3(0, 0.3 + p[1] * 0.5, 0), worn, true)
	# A fallen pillar
	var fallen := _cylinder(0.28, 2.6, top + Vector3(3.6, 0.3, 1.0), worn, false)
	fallen.rotation = Vector3(0, 0.4, PI * 0.5)
	# The seated figure at the center: worn smooth, no face left
	_box(Vector3(1.2, 0.5, 1.0), top + Vector3(0, 0.55, 0), worn.darkened(0.05))
	var robe := _cylinder(0.45, 1.1, top + Vector3(0, 1.35, 0), worn.darkened(0.03), true)
	robe.scale = Vector3(1.0, 1.0, 0.8)
	_sphere(0.28, top + Vector3(0, 2.1, 0), worn)
	# Vines creeping over everything
	for i in 14:
		var v := _sphere(randf_range(0.12, 0.22), top + Vector3(randf_range(-2.3, 2.3), randf_range(0.3, 1.8), randf_range(-2.3, 2.3)), LEAF.darkened(0.1), Brush.FOLIAGE)
		v.scale = Vector3(1.4, 0.7, 1.0)
	# A faint grey haze drifting up: the first sign of the mist
	var motes := CPUParticles3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.06
	mm.height = 0.12
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.albedo_color = Color(0.72, 0.7, 0.8, 0.45)
	# drawn after the painted screen pass, or that pass paints over it
	mmat.render_priority = 120
	mm.material = mmat
	motes.mesh = mm
	motes.amount = 40
	motes.lifetime = 6.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(3, 0.5, 3)
	motes.direction = Vector3.UP
	motes.spread = 25.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.1
	motes.initial_velocity_max = 0.3
	add_child(motes)
	motes.position = top + Vector3(0, 1.0, 0)
	PaintWorld.slow_with_mist(motes)


func _orchard() -> void:
	# Fruit trees in rows beyond the east wall
	for row in 5:
		for col in 4:
			var p := Vector3(21 + col * 4.5, 0, -12 + row * 7.0 + (col % 2) * 1.5)
			_tree(p, 2.0, 1.2, LEAF.lightened(0.04), true)


# --- festival dressing -----------------------------------------------------------

func _lanterns() -> void:
	# Strings of paper lanterns across the main street and the market
	for x in [-11.5, -0.5, 8.5, -24.0, -18.0]:
		var z1 := 1.4
		var z2 := 4.6
		for z in [z1, z2]:
			_cylinder(0.08, 3.4, Vector3(x, 1.7, z), WOOD, true)
		_box(Vector3(0.03, 0.03, z2 - z1), Vector3(x, 3.25, (z1 + z2) * 0.5), Color(0.2, 0.14, 0.1), false)
		for i in 4:
			var lz := z1 + (i + 0.5) * (z2 - z1) / 4.0
			var lamp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.17
			sm.height = 0.4
			lamp.mesh = sm
			lamp.material_override = Toon.glow(CLOTHS[(i + int(x)) % 4].lightened(0.2), 0.9)
			add_child(lamp)
			lamp.position = Vector3(x, 3.0 - sin(PI * (i + 0.5) / 4.0) * 0.25, lz)
		# The lanterns really light the street: one warm light per string
		# (no shadows, to keep it cheap), flickering on fire's beat
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.68, 0.4)
		glow.light_energy = 2.6
		glow.omni_range = 6.5
		glow.omni_attenuation = 1.4
		glow.light_volumetric_fog_energy = 2.0
		glow.shadow_enabled = false
		add_child(glow)
		glow.position = Vector3(x, 2.7, (z1 + z2) * 0.5)
		PaintWorld.add_lantern(glow)


func _banners() -> void:
	# Tall poles with hanging cloth along the main street
	for i in 6:
		var x := -13.5 + i * 5.0
		var z := 0.7 if i % 2 == 0 else 5.3
		if absf(x - 2.5) < 1.5 or Vector2(x - (-3.6), z - 6.2).length() < 2.0:
			continue
		_cylinder(0.07, 4.2, Vector3(x, 2.1, z), WOOD, true)
		_box(Vector3(0.7, 0.05, 0.05), Vector3(x + 0.35, 4.1, z), WOOD, false)
		var cloth := _box(Vector3(0.6, 1.8, 0.03), Vector3(x + 0.38, 3.15, z), CLOTHS[i % CLOTHS.size()], false, Brush.CLOTH)
		cloth.rotation.y = PI * 0.5
		cloth.set("material_override", Toon.swaying(CLOTHS[i % CLOTHS.size()], Brush.CLOTH, 0.14, 1.8, true))
		_box(Vector3(0.62, 0.15, 0.035), Vector3(x + 0.38, 2.3, z), Color(1.0, 0.85, 0.3), false)


func _props() -> void:
	# Barrels, crates and pots around houses and the market
	var barrels := [Vector3(-4, 0, 1.3), Vector3(9.5, 0, -1.4), Vector3(-27.5, 0, -2.0), Vector3(-14.2, 0, 8.2),
		Vector3(13.5, 0, -25.4), Vector3(-21, 0, -25.2), Vector3(-12.5, 0, 16.4), Vector3(12, 0, 16.5)]
	for b in barrels:
		_cylinder(0.38, 0.9, b + Vector3(0, 0.45, 0), WOOD.lightened(0.05), true)
		_cylinder(0.4, 0.07, b + Vector3(0, 0.75, 0), Color(0.3, 0.25, 0.22), false)
		_cylinder(0.4, 0.07, b + Vector3(0, 0.15, 0), Color(0.3, 0.25, 0.22), false)
	var crates := [Vector3(-3.6, 0, 0.9), Vector3(-26.8, 0, 8.6), Vector3(-15.3, 0, -2.3), Vector3(5.2, 0, -25.3), Vector3(18.5, 0, 16.6)]
	for c in crates:
		_box(Vector3(0.8, 0.8, 0.8), c + Vector3(0, 0.4, 0), WOOD.lightened(0.15))
		_box(Vector3(0.6, 0.6, 0.6), c + Vector3(0.15, 1.1, -0.1), WOOD.lightened(0.1))
	var pots := [Vector3(-5.5, 0, 0.9), Vector3(-10.5, 0, 0.9), Vector3(-22.5, 0, -1.7), Vector3(-19.5, 0, 7.7), Vector3(0.6, 0, -25.4)]
	for i in pots.size():
		var pot := _sphere(0.32, pots[i] + Vector3(0, 0.3, 0), Color(0.82, 0.45, 0.25))
		pot.scale = Vector3(1, 1.15, 1)
		_sphere(0.22, pots[i] + Vector3(0, 0.72, 0), LEAF, Brush.FOLIAGE)


func _trees() -> void:
	var spots := [
		Vector3(-14, 0, 6), Vector3(-15, 0, -6), Vector3(9, 0, 9), Vector3(13, 0, 10),
		Vector3(-3, 0, 11), Vector3(18, 0, -10), Vector3(-17, 0, -20), Vector3(3, 0, -18),
		Vector3(-28, 0, -18), Vector3(-29, 0, 14), Vector3(-41, 0, 12), Vector3(-50, 0, 6),
		Vector3(-44, 0, -28), Vector3(-52, 0, -24), Vector3(24, 0, 30), Vector3(10, 0, 30),
		Vector3(-8, 0, 30), Vector3(-24, 0, 28), Vector3(22, 0, -36), Vector3(-10, 0, -38),
		Vector3(5, 0, -38), Vector3(-30, 0, -38), Vector3(35, 0, 26), Vector3(-46, 0, 30),
	]
	for i in spots.size():
		_tree(spots[i], 2.2 + float(i % 3) * 0.5, 1.3 + float(i % 2) * 0.3, LEAF.lightened(float(i % 3) * 0.05), false)


func _tree(p: Vector3, h: float, r: float, leaf: Color, fruit: bool) -> void:
	_cylinder(0.22, h, p + Vector3(0, h * 0.5, 0), WOOD, true)
	var top := _sphere(r, p + Vector3(0, h + 0.8, 0), leaf, Brush.FOLIAGE)
	top.scale = Vector3(1.0, 0.85, 1.0)
	# Detailed crowns: many leafy lumps instead of a faceted ball
	top.mesh = Toon.crown_mesh(r, int(p.x * 31.0 + p.z * 17.0))
	top.material_override = Toon.swaying(leaf, Brush.FOLIAGE, 0.09, r * 2.0)
	# A second, smaller clump for a fuller shape
	var clump := _sphere(r * 0.7, p + Vector3(r * 0.5, h + 0.4, r * 0.3), leaf.darkened(0.08), Brush.FOLIAGE)
	clump.mesh = Toon.crown_mesh(r * 0.7, int(p.x * 13.0 - p.z * 7.0))
	clump.material_override = Toon.swaying(leaf.darkened(0.08), Brush.FOLIAGE, 0.07, r * 1.4)
	if fruit:
		for i in 6:
			var a := TAU * i / 6.0
			_sphere(0.09, p + Vector3(cos(a) * r * 0.85, h + 0.6 + (i % 2) * 0.4, sin(a) * r * 0.85), Color(1.0, 0.5, 0.1))


## Big earthy rock outcrops around the edges of town.
func _outcrops() -> void:
	var spots := [
		[Vector3(-54, 0, -40), 3.0], [Vector3(-52, 0, 34), 2.5], [Vector3(36, 0, -42), 3.2], [Vector3(38, 0, 38), 2.6],
		[Vector3(-26, 0, -42), 2.2], [Vector3(12, 0, -44), 2.8], [Vector3(-10, 0, 40), 2.4], [Vector3(30, 0, 8), 1.6],
		[Vector3(-40, 0, -2), 1.4], [Vector3(-55, 0, -8), 2.0],
	]
	for i in spots.size():
		var r := MeshInstance3D.new()
		var size: float = spots[i][1]
		r.mesh = Toon.rock_mesh(size, 300 + i, Vector3(1.3, 0.8, 1.1))
		r.material_override = Toon.earth(Color(0.82, 0.58, 0.4).darkened(0.05 * (i % 3)))
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = size * 0.9
		cs.shape = shape
		sb.add_child(cs)
		sb.add_child(r)
		add_child(sb)
		sb.position = spots[i][0] + Vector3(0, size * 0.35, 0)


func _mesas() -> void:
	var mesas := [
		[Vector3(-80, 0, -95), Vector3(40, 26, 20)],
		[Vector3(10, 0, -120), Vector3(60, 36, 24)],
		[Vector3(95, 0, -60), Vector3(30, 22, 30)],
		[Vector3(-110, 0, 20), Vector3(24, 18, 50)],
		[Vector3(100, 0, 55), Vector3(30, 16, 40)],
		[Vector3(-20, 0, 110), Vector3(50, 20, 24)],
	]
	for m in mesas:
		var pos: Vector3 = m[0]
		var size: Vector3 = m[1]
		_box(size, pos + Vector3(0, size.y * 0.5, 0), MESA, false, Brush.EARTH)
		_box(size * Vector3(0.7, 0.25, 0.7), pos + Vector3(size.x * 0.1, size.y + size.y * 0.125, 0), MESA.lightened(0.08), false, Brush.EARTH)
		_box(size * Vector3(1.02, 0.08, 1.02), pos + Vector3(0, size.y * 0.35, 0), MESA.darkened(0.12), false, Brush.EARTH)


## Tufts of grass that lean and ripple in the wind (bible: the healthy world
## is always gently moving).
func _grass() -> void:
	var holes := _grass_holes.duplicate()
	holes.append(Rect2(FIELD_CENTER.x - FIELD_SIZE.x * 0.5, FIELD_CENTER.z - FIELD_SIZE.y * 0.5, FIELD_SIZE.x, FIELD_SIZE.y))
	holes.append(Rect2(STREAM_X - 2.6, -50, 5.2, 100))
	var g := Grass.new()
	g.area = Rect2(-56, -47, 96, 90)
	g.holes = holes
	add_child(g)


func _bounds() -> void:
	var x0 := -57.0
	var x1 := 41.0
	var z0 := -48.0
	var z1 := 44.0
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	for data in [
		[Vector3(cx, 2, z0), Vector3(x1 - x0, 4, 1)],
		[Vector3(cx, 2, z1), Vector3(x1 - x0, 4, 1)],
		[Vector3(x0, 2, cz), Vector3(1, 4, z1 - z0)],
		[Vector3(x1, 2, cz), Vector3(1, 4, z1 - z0)],
	]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = data[1]
		cs.shape = bs
		sb.add_child(cs)
		add_child(sb)
		sb.position = data[0]


# --- builders -----------------------------------------------------------------

func _box(size: Vector3, pos: Vector3, color: Color, collide: bool = true, brush: int = Brush.BUILT) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.world(color, brush)
	if pos.y - size.y * 0.5 < 0.2 and brush != Brush.GROUND:
		_grass_holes.append(Rect2(pos.x - size.x * 0.5, pos.z - size.z * 0.5, size.x, size.z))
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		sb.add_child(mi)
		add_child(sb)
		sb.position = pos
		return sb
	add_child(mi)
	mi.position = pos
	return mi


func _cylinder(radius: float, height: float, pos: Vector3, color: Color, collide: bool, brush: int = Brush.BUILT) -> Node3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = Toon.world(color, brush)
	if pos.y - height * 0.5 < 0.2 and brush != Brush.GROUND:
		_grass_holes.append(Rect2(pos.x - radius, pos.z - radius, radius * 2.0, radius * 2.0))
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		cs.shape = shape
		sb.add_child(cs)
		sb.add_child(mi)
		add_child(sb)
		sb.position = pos
		return sb
	add_child(mi)
	mi.position = pos
	return mi


func _sphere(radius: float, pos: Vector3, color: Color, brush: int = Brush.BUILT) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = Toon.world(color, brush)
	add_child(mi)
	mi.position = pos
	return mi
