@tool
extends Node3D

const CELL: float = 4.0

@export var terrain: MeshInstance3D
@export var scatter_radius: float = 190.0
@export var random_seed: int = 777

@export_group("Лес")
@export var forest_frequency: float = 0.008
@export var forest_threshold: float = 0.10
@export var tree_attempts: int = 1800
@export var tree_min_forest: float = 11.0
@export var tree_min_meadow: float = 20.0

@export_group("Чаща")
@export var thicket_center: Vector2 = Vector2(45, -55)
@export var thicket_radius: float = 45.0
@export var thicket_attempts: int = 700
@export var thicket_min_dist: float = 8.5
@export var thicket_pine_ratio: float = 0.6
@export var thicket_tall_ratio: float = 0.85

@export_group("Камни")
@export var rock_attempts: int = 220
@export var rock_min_dist: float = 10.0

@export_group("Размеры")
@export var rock_size: float = 2.5
@export var tree_mult: float = 1.0
@export var pixel_size: float = 0.0625

var _grid: Dictionary = {}


func _ready() -> void:
	await get_tree().process_frame
	build()


func build() -> void:
	for c in get_children():
		c.queue_free()

	if terrain == null:
		terrain = get_parent().get_node_or_null("MeshInstance3D") as MeshInstance3D
	if terrain == null or not terrain.has_method("height_at"):
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed

	var mask := FastNoiseLite.new()
	mask.seed = random_seed + 991
	mask.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mask.frequency = forest_frequency
	mask.fractal_type = FastNoiseLite.FRACTAL_FBM
	mask.fractal_octaves = 3
	mask.fractal_gain = 0.55

	_grid = {}

	var pine_sets: Array = [[], [], []]
	var tall_sets: Array = [[], [], []]
	var broad_sets: Array = [[], [], []]
	var rock_sets: Array = [[], [], []]

	var placed_trees: int = 0

	for a in tree_attempts:
		var p := _rand_point(rng, scatter_radius)
		var m: float = mask.get_noise_2d(p.x, p.z)
		var md := tree_min_meadow

		if m > forest_threshold:
			var k: float = clampf((m - forest_threshold) / (0.55 - forest_threshold), 0.0, 1.0)
			md = lerpf(tree_min_meadow, tree_min_forest, k)

		if not _free(p.x, p.z, md):
			continue

		_mark(p.x, p.z)
		var y: float = terrain.height_at(p.x, p.z)
		var pos := Vector3(p.x, y, p.z)

		if rng.randf() < 0.42:
			var vi: int = rng.randi() % 3
			var pl: Array = pine_sets[vi]
			pl.append(pos)
		else:
			var vi2: int = rng.randi() % 3
			var bl: Array = broad_sets[vi2]
			bl.append(pos)

		placed_trees += 1

	var thicket_total: int = 0

	for a in thicket_attempts:
		var ang := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * thicket_radius
		var tx: float = thicket_center.x + cos(ang) * rr
		var tz: float = thicket_center.y + sin(ang) * rr

		var edge: float = rr / thicket_radius
		var keep: float = 1.0 - smoothstep(0.74, 1.0, edge)
		if rng.randf() > keep:
			continue

		if not _free(tx, tz, thicket_min_dist):
			continue

		_mark(tx, tz)
		var ty: float = terrain.height_at(tx, tz)
		var tpos := Vector3(tx, ty, tz)
		var ti: int = rng.randi() % 3

		if rng.randf() < thicket_tall_ratio:
			var ttl: Array = tall_sets[ti]
			ttl.append(tpos)
		elif rng.randf() < thicket_pine_ratio:
			var tpl: Array = pine_sets[ti]
			tpl.append(tpos)
		else:
			var tbl: Array = broad_sets[ti]
			tbl.append(tpos)
		thicket_total += 1

	for k in 3:
		_make_multimesh("PinesTall%d" % k, _build_pine_tall(random_seed + 300 + k * 29), tall_sets[k], rng, true)
		_make_multimesh("Pines%d" % k, _build_pine(random_seed + 500 + k * 37), pine_sets[k], rng, true)
		_make_multimesh("Broads%d" % k, _build_broad(random_seed + 900 + k * 41), broad_sets[k], rng, false)

	if grass_enabled:
		build_grass()

	var placed_rocks: int = 0

	for a in rock_attempts:
		var p := _rand_point(rng, scatter_radius)
		if not _free(p.x, p.z, rock_min_dist):
			continue
		_mark(p.x, p.z)
		var y: float = terrain.height_at(p.x, p.z)
		var pos := Vector3(p.x, y, p.z)
		var vi: int = rng.randi() % 3
		var rl: Array = rock_sets[vi]
		rl.append(pos)
		placed_rocks += 1

	for k in 3:
		_make_rocks("Rocks%d" % k, _build_rock(random_seed + k * 131), rock_sets[k], rng)

	print("props: деревьев ", placed_trees, " (в чаще ", thicket_total, "), камней ", placed_rocks)


func _make_multimesh(nm: String, mesh: ArrayMesh, list: Array, rng: RandomNumberGenerator, is_pine: bool) -> void:
	if list.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()

	for i in list.size():
		var p: Vector3 = list[i]
		var s := rng.randf_range(0.88, 1.15) * tree_mult
		if not is_pine:
			s = rng.randf_range(0.85, 1.20) * tree_mult
		mm.set_instance_transform(i, Transform3D(_basis(rng, s), p + Vector3(0.0, -0.05 * s, 0.0)))

	_add_mm(nm, mm)


func _make_rocks(nm: String, mesh: ArrayMesh, list: Array, rng: RandomNumberGenerator) -> void:
	if list.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()

	for i in list.size():
		var p: Vector3 = list[i]
		var s := rng.randf_range(0.5, 2.2) * rock_size
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		b = b.scaled(Vector3(
			s * rng.randf_range(0.85, 1.15),
			s * rng.randf_range(0.65, 0.95),
			s * rng.randf_range(0.85, 1.15)))
		mm.set_instance_transform(i, Transform3D(b, p + Vector3(0.0, -0.12 * s, 0.0)))

	_add_mm(nm, mm)


func _rand_point(rng: RandomNumberGenerator, radius: float) -> Vector3:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * radius
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


func _free(x: float, z: float, min_d: float) -> bool:
	var ix := int(floor(x / CELL))
	var iz := int(floor(z / CELL))
	var cs := int(ceil(min_d / CELL)) + 1
	for dx in range(-cs, cs + 1):
		for dz in range(-cs, cs + 1):
			var key := Vector2i(ix + dx, iz + dz)
			if not _grid.has(key):
				continue
			var arr: Array = _grid[key]
			for item in arr:
				var q: Vector2 = item
				if Vector2(q.x - x, q.y - z).length() < min_d:
					return false
	return true


func _mark(x: float, z: float) -> void:
	var key := Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))
	var arr: Array = _grid.get(key, [])
	arr.append(Vector2(x, z))
	_grid[key] = arr


func _basis(rng: RandomNumberGenerator, s: float) -> Basis:
	var yaw := Basis(Vector3.UP, rng.randf() * TAU)
	var axis := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
	if axis.length() < 0.01:
		axis = Vector3.RIGHT
	axis = axis.normalized()
	var tilt := Basis(axis, deg_to_rad(rng.randf_range(-5.0, 5.0)))
	return tilt * yaw * Basis().scaled(Vector3(s, s, s))


func _add_mm(nm: String, mm: MultiMesh) -> void:
	var node := MultiMeshInstance3D.new()
	node.name = nm
	node.multimesh = mm
	add_child(node)


func _hash3(p: Vector3, s: int) -> float:
	var qx: float = round(p.x * 512.0)
	var qy: float = round(p.y * 512.0)
	var qz: float = round(p.z * 512.0)
	var h: float = sin(qx * 12.9898 + qy * 78.233 + qz * 37.719 + float(s) * 3.71) * 43758.5453
	return h - floor(h)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _build_rock(seed_val: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.radius = 1.0
	sphere.height = 2.0

	var arr := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]

	for i in verts.size():
		var v := verts[i]
		var dir := Vector3(v.x, v.y * 1.2, v.z)
		if dir.length() < 0.001:
			dir = Vector3.UP
		dir = dir.normalized()
		var d: float = (_hash3(v, seed_val) - 0.5) * 0.65
		var nv := v + dir * d
		if nv.y < -0.28:
			nv.y = -0.28
		verts[i] = nv

	arr[Mesh.ARRAY_VERTEX] = verts

	var src := ArrayMesh.new()
	src.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(src, 0, Transform3D.IDENTITY)
	st.deindex()
	st.generate_normals()
	var out: ArrayMesh = st.commit()
	out.surface_set_material(0, _mat_stone())
	return out


# --- сосна (ель) ---------------------------------------------------------

func _fir_tier(st: SurfaceTool, y: float, r: float, h: float, seg: int, twist: float, sv: int) -> void:
	var rim: Array[Vector3] = []
	var neck: Array[Vector3] = []

	for i in seg:
		var a := TAU * float(i) / float(seg) + twist
		var h1: float = _hash3(Vector3(float(i) * 1.7, y * 2.3, twist * 5.0), sv)
		var h2: float = _hash3(Vector3(float(i) + 71.0, y * 3.7, 1.0), sv)

		var rr: float = r * (0.82 + 0.36 * h1)
		var droop: float = -h * 0.30 * h2
		rim.append(Vector3(cos(a) * rr, y + droop, sin(a) * rr))

		var rr2: float = rr * (0.16 + 0.12 * h2)
		neck.append(Vector3(cos(a) * rr2, y + h * (0.55 + 0.20 * h1), sin(a) * rr2))

	for i in seg:
		var j: int = (i + 1) % seg
		_tri(st, rim[i], rim[j], neck[j])
		_tri(st, rim[i], neck[j], neck[i])

	var c := Vector3(0.0, y + h * 0.16, 0.0)
	for i in seg:
		var j2: int = (i + 1) % seg
		_tri(st, rim[j2], rim[i], c)

func _build_pine(sv: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	var total_h := rng.randf_range(17.0, 21.5)
	var r_bot := rng.randf_range(0.30, 0.62)
	var r_top := r_bot * rng.randf_range(0.16, 0.28)
	var trunk := _cyl(r_top, r_bot, total_h, 7)

	var out := ArrayMesh.new()
	var st := SurfaceTool.new()

	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0.0, total_h * 0.5, 0.0)))
	st.deindex()
	st.generate_normals()
	st.commit(out)

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y_start := rng.randf_range(2.8, 4.0)
	var y_top := total_h - 0.6
	var R := rng.randf_range(3.4, 5.2)
	var layers := 12
	var seg := 11
	var twist := rng.randf() * TAU

	for L in layers:
		var f := float(L) / float(layers - 1)
		var y := lerpf(y_start, y_top, pow(f, 0.94))
		var r := maxf(0.34, R * pow(1.0 - f, 0.85))
		var h := (y_top - y_start) / float(layers) * 2.4
		var tw := twist + f * 0.55

		_crown_whorl(st, y, r, 12, tw, sv + L * 17)
		_crown_whorl(st, y + h * 0.30, r * 0.90, 10, tw + 0.30, sv + L * 17 + 3)

	st.deindex()
	st.generate_normals()
	st.commit(out)

	out.surface_set_material(0, _mat_bark_shader())
	out.surface_set_material(1, _mat_leaf_plane())
	return out


# --- широколистное -------------------------------------------------------

const LEAF_SHADER_PATH := "res://shaders/leaf.gdshader"

var _leaf_tex_cache: ImageTexture = null
var _leaf_mat_cache: Material = null


func _load_shader(path: String) -> Shader:
	var res: Resource = load(path)
	if res is Shader:
		return res as Shader
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var src: String = f.get_as_text()
	f.close()
	if not src.strip_edges().begins_with("shader_type"):
		return null
	var sh := Shader.new()
	sh.code = src
	return sh


func _draw_line(img: Image, x0: float, y0: float, x1: float, y1: float, col: Color, thick: int) -> void:
	var steps: int = int(maxf(absf(x1 - x0), absf(y1 - y0))) + 1
	var iw: int = img.get_width()
	var ih: int = img.get_height()

	for s in steps:
		var f: float = float(s) / float(maxi(1, steps - 1))
		var px: int = int(round(lerpf(x0, x1, f)))
		var py: int = int(round(lerpf(y0, y1, f)))
		for ox in range(-thick, thick + 1):
			for oy in range(-thick, thick + 1):
				var xx: int = px + ox
				var yy: int = py + oy
				if xx >= 0 and xx < iw and yy >= 0 and yy < ih:
					img.set_pixel(xx, yy, col)

var _bark_tex_cache: ImageTexture = null

func _bark_tex() -> ImageTexture:
	if _bark_tex_cache != null:
		return _bark_tex_cache

	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	var c_dark := Color(0.075, 0.055, 0.038)
	var c_mid := Color(0.140, 0.102, 0.068)
	var c_lite := Color(0.215, 0.160, 0.110)

	for x in s:
		var col: Color = c_dark.lerp(c_mid, rng.randf())
		for y in s:
			img.set_pixel(x, y, col)

	for i in 30:
		var x0: float = rng.randf() * float(s)
		var w: float = rng.randf_range(0.8, 2.8)
		var wob: float = rng.randf_range(0.5, 2.4)
		var ph: float = rng.randf() * TAU
		var col2: Color = c_dark.lerp(Color(0.030, 0.022, 0.016), rng.randf())
		for y in s:
			var off: float = sin(float(y) / float(s) * TAU * 2.0 + ph) * wob
			var xc: int = int(round(x0 + off))
			for ox in range(-int(ceil(w)), int(ceil(w)) + 1):
				if absf(float(ox)) <= w:
					var xx: int = posmod(xc + ox, s)
					img.set_pixel(xx, y, col2.lerp(img.get_pixel(xx, y), 0.42))

	for i in 22:
		var x0: float = rng.randf() * float(s)
		var ph: float = rng.randf() * TAU
		var amp: float = rng.randf_range(0.8, 1.9)
		for y in s:
			var off: float = sin(float(y) / float(s) * TAU * 1.7 + ph) * amp
			var xx: int = posmod(int(round(x0 + off)), s)
			img.set_pixel(xx, y, c_lite.lerp(img.get_pixel(xx, y), 0.40))

	for i in 40:
		var xx: int = rng.randi_range(0, s - 1)
		var yy: int = rng.randi_range(0, s - 1)
		img.set_pixel(xx, yy, Color(0.045, 0.030, 0.020))

	_bark_tex_cache = ImageTexture.create_from_image(img)
	return _bark_tex_cache

var _leaf_round_cache: ImageTexture = null
var _leaf_round_mat_cache: Material = null


func _fill_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, rot: float, col: Color) -> void:
	var iw: int = img.get_width()
	var ih: int = img.get_height()
	var cr: float = cos(rot)
	var sr: float = sin(rot)
	var rad: int = int(ceil(maxf(rx, ry))) + 1

	for oy in range(-rad, rad + 1):
		for ox in range(-rad, rad + 1):
			var fx: float = float(ox) * cr + float(oy) * sr
			var fy: float = -float(ox) * sr + float(oy) * cr
			if (fx * fx) / (rx * rx) + (fy * fy) / (ry * ry) <= 1.0:
				var xx: int = int(round(cx)) + ox
				var yy: int = int(round(cy)) + oy
				if xx >= 0 and xx < iw and yy >= 0 and yy < ih:
					img.set_pixel(xx, yy, col)

var _leaf_blob_cache: ImageTexture = null
var _leaf_blob_mat_cache: Material = null


func _leaf_blob_tex() -> ImageTexture:
	if _leaf_blob_cache != null:
		return _leaf_blob_cache

	var s := 192
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 5501

	var c_dark := Color(0.048, 0.082, 0.036, 1.0)
	var c_base := Color(0.102, 0.176, 0.076, 1.0)
	var c_light := Color(0.186, 0.282, 0.122, 1.0)
	var rad: float = float(s) * 0.46

	for i in 210:
		var a: float = rng.randf() * TAU
		var d: float = rad * pow(rng.randf(), 0.55)
		var cx: float = float(s) * 0.5 + cos(a) * d
		var cy: float = float(s) * 0.5 + sin(a) * d
		var rx: float = rng.randf_range(3.0, 7.0)
		var ry: float = rng.randf_range(3.5, 8.5)
		var col: Color = c_dark.lerp(c_base, rng.randf())
		if rng.randf() < 0.32:
			col = c_base.lerp(c_light, rng.randf())
		_fill_ellipse(img, cx, cy, rx, ry, rng.randf() * TAU, col)

	for y in s:
		for x in s:
			var dx: float = float(x) - float(s) * 0.5
			var dy: float = float(y) - float(s) * 0.5
			if dx * dx + dy * dy > rad * rad * 1.05:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))

	_leaf_blob_cache = ImageTexture.create_from_image(img)
	return _leaf_blob_cache

@export_group("Трава")
@export var grass_enabled: bool = true
@export var grass_center: Vector2 = Vector2(45, -55)
@export var grass_world_radius: float = 200.0
@export var grass_density: float = 1.0
@export var grass_total_cap: int = 130000
@export var grass_height_lo: float = 0.15
@export var grass_height_hi: float = 0.28
@export var grass_tall_count: int = 3500
@export var grass_tall_height: float = 0.70
@export var grass_low_radius: float = 34.0
@export var grass_paths: Array = []
@export var grass_path_width: float = 2.6

const GRASS_RINGS: Array[float] = [0.0, 20.0, 40.0, 70.0, 110.0, 150.0, 200.0]

var _grass_tex_cache: ImageTexture = null
var _grass_mat_cache: Material = null


func _grass_cell(d: float) -> float:
	var c: float = 0.26 + d * 0.0080 + d * d * 0.000030
	return clampf(c / maxf(0.25, grass_density), 0.16, 6.0)


func _grass_grow(d: float) -> float:
	return clampf(1.0 + d * 0.0042, 1.0, 2.0)


func _draw_blade(img: Image, x0: float, y0: float, hgt: float, bend: float, w0: float, col: Color) -> void:
	var iw: int = img.get_width()
	var ih: int = img.get_height()
	var steps: int = int(hgt * 1.7) + 2

	for s in steps:
		var f: float = float(s) / float(maxi(1, steps - 1))
		var x: float = x0 + bend * hgt * 0.26 * pow(f, 1.75)
		var y: float = y0 - f * hgt
		var r: float = lerpf(w0, 0.45, pow(f, 0.82))

		var yy: int = int(round(y))
		if yy < 0 or yy >= ih:
			continue

		var xa: int = int(floor(x - r))
		var xb: int = int(ceil(x + r))
		for xx in range(xa, xb + 1):
			if xx < 0 or xx >= iw:
				continue
			var c0: Color = img.get_pixel(xx, yy)
			if c0.a > 0.0:
				img.set_pixel(xx, yy, col.lerp(c0, 0.34))
			else:
				img.set_pixel(xx, yy, col)


func _grass_tex() -> ImageTexture:
	if _grass_tex_cache != null:
		return _grass_tex_cache

	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 8081

	var c_dark := Color(0.112, 0.148, 0.078, 1.0)
	var c_base := Color(0.172, 0.222, 0.104, 1.0)
	var c_light := Color(0.248, 0.296, 0.146, 1.0)

	var tufts := 7
	for t in tufts:
		var tx: float = (float(t) + rng.randf_range(0.15, 0.85)) / float(tufts) * float(s)
		var blades: int = rng.randi_range(5, 8)

		for b in blades:
			var bx: float = tx + rng.randf_range(-5.0, 5.0)
			var hgt: float = rng.randf_range(0.34, 0.98) * float(s)
			var bend: float = rng.randf_range(-0.55, 0.55)
			var w0: float = rng.randf_range(1.5, 2.6)
			var col: Color = c_dark.lerp(c_base, rng.randf())
			if rng.randf() < 0.30:
				col = c_base.lerp(c_light, rng.randf())
			_draw_blade(img, bx, float(s) - 1.0, hgt, bend, w0, col)

	_grass_tex_cache = ImageTexture.create_from_image(img)
	return _grass_tex_cache


func _mat_grass() -> Material:
	if _grass_mat_cache != null:
		return _grass_mat_cache

	var tex := _grass_tex()
	var sh := _load_shader(LEAF_SHADER_PATH)

	if sh != null:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("tint", Color(1.0, 1.04, 0.94))
		m.set_shader_parameter("cutout", 0.18)
		m.set_shader_parameter("sway_strength", 0.10)
		m.set_shader_parameter("sway_speed", 1.70)
		m.set_shader_parameter("sway_height", 1.0)
		_grass_mat_cache = m
		return m

	var sm := StandardMaterial3D.new()
	sm.albedo_texture = tex
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sm.alpha_scissor_threshold = 0.18
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.roughness = 1.0
	_grass_mat_cache = sm
	return sm


func _build_grass_mesh(sv: int, cards: int, taper: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	var out := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for c in cards:
		var a: float = TAU * float(c) / float(cards) + rng.randf_range(-0.26, 0.26)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-sin(a), 0.0, cos(a))
		var lean: float = rng.randf_range(0.02, 0.08)
		var hh: float = rng.randf_range(0.86, 1.14)
		var hw: float = 0.5 * rng.randf_range(0.88, 1.12)

		var bl: Vector3 = -side * hw
		var br: Vector3 = side * hw
		var tl: Vector3 = -side * hw * taper + Vector3(0.0, hh, 0.0) + dir * lean
		var tr: Vector3 = side * hw * taper + Vector3(0.0, hh, 0.0) + dir * lean

		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(br)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)

		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(tl)

	st.deindex()
	st.generate_normals()
	st.commit(out)
	out.surface_set_material(0, _mat_grass())
	return out


func _path_mask(x: float, z: float) -> float:
	if grass_paths.size() < 2:
		return 1.0

	var p := Vector2(x, z)
	var best := 1.0e9

	for i in grass_paths.size() - 1:
		var a: Vector2 = grass_paths[i]
		var b: Vector2 = grass_paths[i + 1]
		var ab := b - a
		var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))

	if best < grass_path_width * 0.5:
		return 0.0
	if best < grass_path_width:
		return 0.28
	return 1.0


func _spawn_mm(nm: String, mesh: ArrayMesh, list: Array[Transform3D]) -> void:
	if list.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()

	for i in list.size():
		mm.set_instance_transform(i, list[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func build_grass() -> void:
	for c in get_children():
		if c.name.begins_with("Grass"):
			remove_child(c)
			c.queue_free()

	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 313

	var cx: float = grass_center.x
	var cz: float = grass_center.y

	var low: Array[Transform3D] = []
	var lr: Array[float] = [0.0, 17.0, 34.0]
	var lc: Array[float] = [0.34, 0.46]

	for b in 2:
		var r0: float = lr[b]
		var r1: float = minf(lr[b + 1], grass_low_radius)
		if r1 <= r0:
			break
		var cell: float = lc[b]
		var n: int = int(PI * (r1 * r1 - r0 * r0) / (cell * cell))

		for i in n:
			var a: float = rng.randf() * TAU
			var rr: float = sqrt(lerpf(r0 * r0, r1 * r1, rng.randf()))
			var x: float = cx + cos(a) * rr
			var z: float = cz + sin(a) * rr

			if _path_mask(x, z) < 1.0 and rng.randf() > 0.35:
				continue

			var y: float = _height_at(x, z)
			var h: float = rng.randf_range(0.05, 0.13)
			var w: float = rng.randf_range(0.56, 0.82)
			var bb := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w))
			low.append(Transform3D(bb, Vector3(x, y - 0.02, z)))

	var main: Array[Transform3D] = []
	var Rmax: float = grass_world_radius

	for b in GRASS_RINGS.size() - 1:
		var r0: float = GRASS_RINGS[b]
		var r1: float = minf(GRASS_RINGS[b + 1], Rmax)
		if r1 <= r0:
			break

		var rc: float = (r0 + r1) * 0.5
		var cell: float = _grass_cell(rc)
		var grow: float = _grass_grow(rc)
		var n: int = int(PI * (r1 * r1 - r0 * r0) / (cell * cell))

		for i in n:
			var a: float = rng.randf() * TAU
			var rr: float = sqrt(lerpf(r0 * r0, r1 * r1, rng.randf()))
			var x: float = cx + cos(a) * rr
			var z: float = cz + sin(a) * rr

			var keep: float = _path_mask(x, z)
			if keep < 1.0 and rng.randf() > keep:
				continue

			var y: float = _height_at(x, z)
			var h: float = rng.randf_range(grass_height_lo, grass_height_hi) * (1.0 + (grow - 1.0) * 0.55)
			var w: float = rng.randf_range(0.36, 0.54) * grow
			var bb := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w))
			main.append(Transform3D(bb, Vector3(x, y - 0.03, z)))

	if main.size() > grass_total_cap:
		main.shuffle()
		main.resize(grass_total_cap)

	var tall: Array[Transform3D] = []
	for i in grass_tall_count:
		var a2: float = rng.randf() * TAU
		var rr2: float = sqrt(rng.randf()) * Rmax * 0.60
		var x2: float = cx + cos(a2) * rr2
		var z2: float = cz + sin(a2) * rr2

		if _path_mask(x2, z2) < 1.0 and rng.randf() > 0.30:
			continue

		var y2: float = _height_at(x2, z2)
		var h2: float = grass_tall_height * rng.randf_range(0.78, 1.26)
		var w2: float = h2 * rng.randf_range(1.10, 1.45)
		var bb2 := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w2, h2, w2))
		tall.append(Transform3D(bb2, Vector3(x2, y2 - 0.05, z2)))

	_spawn_mm("GrassLow", _build_grass_mesh(random_seed + 61, 2, 0.96), low)
	_spawn_mm("Grass", _build_grass_mesh(random_seed + 77, 4, 0.88), main)
	_spawn_mm("GrassTall", _build_grass_mesh(random_seed + 91, 5, 0.76), tall)

	print("props: ковёр %d, травы %d, высокой %d" % [low.size(), main.size(), tall.size()])

func _height_at(x: float, z: float) -> float:
	return terrain.height_at(x, z)

func _mat_leaf_blob() -> Material:
	if _leaf_blob_mat_cache != null:
		return _leaf_blob_mat_cache

	var tex := _leaf_blob_tex()
	var sh := _load_shader(LEAF_SHADER_PATH)

	if sh != null:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("tint", Color(1.0, 1.0, 0.90))
		m.set_shader_parameter("cutout", 0.38)
		_leaf_blob_mat_cache = m
		return m

	var sm := StandardMaterial3D.new()
	sm.albedo_texture = tex
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sm.alpha_scissor_threshold = 0.38
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.roughness = 0.95
	_leaf_blob_mat_cache = sm
	return sm


func _leaf_card(st: SurfaceTool, center: Vector3, size: float, b: Basis) -> void:
	var h: float = size * 0.5
	var ax: Vector3 = b.x * h
	var ay: Vector3 = b.y * h

	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(center - ax - ay)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(center + ax - ay)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(center + ax + ay)

	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(center - ax - ay)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(center + ax + ay)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(center - ax + ay)

func _leaf_tex_round() -> ImageTexture:
	if _leaf_round_cache != null:
		return _leaf_round_cache

	var w := 192
	var h := 192
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 7771

	var c_dark := Color(0.052, 0.086, 0.040, 1.0)
	var c_base := Color(0.104, 0.176, 0.080, 1.0)
	var c_light := Color(0.176, 0.268, 0.118, 1.0)

	var cy: float = float(h) * 0.5
	_draw_line(img, 4.0, cy, float(w) - 4.0, cy, c_dark, 1)

	var count := 58
	for i in count:
		var t: float = float(i) / float(count - 1)
		var x: float = lerpf(0.05, 0.95, t) * float(w)

		for k in 2:
			var sgn: float = -1.0 if k == 0 else 1.0
			var rx: float = rng.randf_range(3.5, 8.0)
			var ry: float = rng.randf_range(5.0, 11.0)
			var cx2: float = x + rng.randf_range(-3.5, 3.5)
			var cy2: float = cy + sgn * (ry * 0.80 + rng.randf_range(1.5, 7.0))
			var col: Color = c_base.lerp(c_light, rng.randf())
			_fill_ellipse(img, cx2, cy2, rx, ry, rng.randf_range(-0.7, 0.7), col)

	_leaf_round_cache = ImageTexture.create_from_image(img)
	return _leaf_round_cache


func _mat_leaf_round() -> Material:
	if _leaf_round_mat_cache != null:
		return _leaf_round_mat_cache

	var tex := _leaf_tex_round()
	var sh := _load_shader(LEAF_SHADER_PATH)

	if sh != null:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("tint", Color(1.0, 1.0, 0.92))
		_leaf_round_mat_cache = m
		return m

	var sm := StandardMaterial3D.new()
	sm.albedo_texture = tex
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sm.alpha_scissor_threshold = 0.40
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.roughness = 0.95
	_leaf_round_mat_cache = sm
	return sm

func _leaf_tex() -> ImageTexture:
	if _leaf_tex_cache != null:
		return _leaf_tex_cache

	var w := 192
	var h := 192
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208

	var c_dark := Color(0.046, 0.078, 0.040, 1.0)
	var c_base := Color(0.096, 0.162, 0.076, 1.0)
	var c_light := Color(0.158, 0.248, 0.116, 1.0)
	var c_tip := Color(0.205, 0.305, 0.148, 1.0)

	var cy: float = float(h) * 0.5
	_draw_line(img, 6.0, cy, float(w) - 4.0, cy, c_dark, 2)

	var n := 76
	for i in n:
		var t: float = float(i) / float(n - 1)
		var x0: float = lerpf(0.04, 0.98, t) * float(w)
		var ln: float = (0.10 + 0.33 * pow(t, 0.55)) * float(h) * rng.randf_range(0.88, 1.12)
		var back: float = ln * 0.46

		for k in 2:
			var sgn: float = -1.0 if k == 0 else 1.0
			var col: Color = c_base.lerp(c_light, rng.randf())
			_draw_line(img, x0, cy + sgn * 2.0, x0 - back, cy + sgn * (2.0 + ln), col, 2)

			var col2: Color = c_dark.lerp(c_base, rng.randf())
			_draw_line(img, x0, cy + sgn * 3.0, x0 - back * 0.66, cy + sgn * (3.0 + ln * 0.74), col2, 1)

	_draw_line(img, float(w) - 16.0, cy, float(w) - 2.0, cy, c_tip, 2)

	_leaf_tex_cache = ImageTexture.create_from_image(img)
	return _leaf_tex_cache

const BARK_SHADER_PATH := "res://shaders/bark.gdshader"

var _bark_mat_cache: Material = null


func _mat_bark_shader() -> Material:
	if _bark_mat_cache != null:
		return _bark_mat_cache

	var tex := _pixel_tex(Color("3a2a1c"), Color("4c3924"), Color("221708"), 71)
	var sh := _load_shader(BARK_SHADER_PATH)

	if sh != null:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_tex", tex)
		_bark_mat_cache = m
		return m

	_bark_mat_cache = _mat_bark()
	return _bark_mat_cache

func _mat_leaf_plane() -> Material:
	if _leaf_mat_cache != null:
		return _leaf_mat_cache

	var tex := _leaf_tex()
	var sh := _load_shader(LEAF_SHADER_PATH)

	if sh != null:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("tint", Color(0.94, 1.0, 0.90))
		_leaf_mat_cache = m
		return m

	var sm := StandardMaterial3D.new()
	sm.albedo_texture = tex
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sm.alpha_scissor_threshold = 0.45
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.roughness = 0.95
	_leaf_mat_cache = sm
	return sm


func _whorl(st: SurfaceTool, y: float, r: float, planes: int, twist: float, sv: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	for p in planes:
		var a: float = twist + TAU * float(p) / float(planes) + rng.randf_range(-0.12, 0.12)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-sin(a), 0.0, cos(a))

		var rr: float = r * rng.randf_range(0.78, 1.20)
		var rr_in: float = rr * 0.10
		var w_in: float = rr * 0.13
		var w_out: float = rr * rng.randf_range(0.34, 0.52)
		var y_in: float = y + rng.randf_range(-0.14, 0.14)
		var droop: float = rr * rng.randf_range(0.38, 0.56)
		var y_out: float = y_in - droop

		var a_in_l: Vector3 = dir * rr_in - side * w_in + Vector3(0.0, y_in, 0.0)
		var a_in_r: Vector3 = dir * rr_in + side * w_in + Vector3(0.0, y_in, 0.0)
		var a_out_l: Vector3 = dir * rr - side * w_out + Vector3(0.0, y_out, 0.0)
		var a_out_r: Vector3 = dir * rr + side * w_out + Vector3(0.0, y_out, 0.0)

		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a_in_l)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(a_in_r)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(a_out_l)

		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(a_in_r)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(a_out_r)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(a_out_l)

func _bough(st: SurfaceTool, base: Vector3, dir: Vector3, length: float, r0: float, r1: float) -> void:
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.94:
		up = Vector3.RIGHT
	var side: Vector3 = dir.cross(up).normalized()
	var up2: Vector3 = side.cross(dir).normalized()

	var mid_c: Vector3 = base + dir * (length * 0.50)
	var tip_c: Vector3 = base + dir * length

	for k in 3:
		var a0: float = TAU * float(k) / 3.0
		var a1: float = a0 + 0.75
		var p0: Vector3 = base + (side * cos(a0) + up2 * sin(a0)) * r0
		var p0n: Vector3 = base + (side * cos(a1) + up2 * sin(a1)) * r0
		var p1: Vector3 = mid_c + (side * cos(a0) + up2 * sin(a0)) * r1
		var p1n: Vector3 = mid_c + (side * cos(a1) + up2 * sin(a1)) * r1

		st.set_uv(Vector2(0.04, float(k) / 3.0))
		st.add_vertex(p0)
		st.set_uv(Vector2(0.04, float(k + 1) / 3.0))
		st.add_vertex(p0n)
		st.set_uv(Vector2(0.56, float(k + 1) / 3.0))
		st.add_vertex(p1n)

		st.set_uv(Vector2(0.04, float(k) / 3.0))
		st.add_vertex(p0)
		st.set_uv(Vector2(0.56, float(k + 1) / 3.0))
		st.add_vertex(p1n)
		st.set_uv(Vector2(0.56, float(k) / 3.0))
		st.add_vertex(p1)

		st.set_uv(Vector2(0.56, float(k) / 3.0))
		st.add_vertex(p1)
		st.set_uv(Vector2(0.56, float(k + 1) / 3.0))
		st.add_vertex(p1n)
		st.set_uv(Vector2(0.97, float(k) / 3.0))
		st.add_vertex(tip_c)


func _crown_whorl(st: SurfaceTool, y: float, r: float, count: int, twist: float, sv: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	for i in count:
		var a: float = twist + TAU * float(i) / float(count) + rng.randf_range(-0.24, 0.24)
		var rr: float = r * rng.randf_range(0.82, 1.32)
		var yy: float = y + rng.randf_range(-0.34, 0.34)
		var droop: float = rng.randf_range(0.24, 0.70)
		var dir := Vector3(cos(a), -droop, sin(a)).normalized()
		var base := Vector3(cos(a), 0.0, sin(a)) * 0.16 + Vector3(0.0, yy, 0.0)
		_bough(st, base, dir, rr, rr * 0.155, rr * 0.245)

func _build_pine_tall(sv: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	var total_h := rng.randf_range(16.0, 24.0)
	var r_bot := rng.randf_range(0.16, 0.28)
	var crown_start := total_h * rng.randf_range(0.48, 0.60)
	var crown_h: float = total_h - crown_start

	var out := ArrayMesh.new()
	var st := SurfaceTool.new()

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lower := _cyl(r_bot * 0.62, r_bot, crown_start, 8)
	st.append_from(lower, 0, Transform3D(Basis(), Vector3(0.0, crown_start * 0.5, 0.0)))

	var upper := _cyl(r_bot * 0.04, r_bot * 0.62, crown_h, 8)
	st.append_from(upper, 0, Transform3D(Basis(), Vector3(0.0, crown_start + crown_h * 0.5, 0.0)))

	for d in 5:
		var a: float = rng.randf() * TAU
		var yy: float = crown_start * rng.randf_range(0.45, 0.92)
		var ln: float = rng.randf_range(0.18, 0.60)
		var ddir := Vector3(cos(a), rng.randf_range(-0.50, -0.05), sin(a)).normalized()
		var base := Vector3(cos(a) * r_bot * 0.65, yy, sin(a) * r_bot * 0.65)
		_add_branch(st, base, ddir, ln, 0.010, 0.030)

	st.deindex()
	st.generate_normals()
	st.commit(out)

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var whorls := 14
	var twist := rng.randf() * TAU
	var r_base := rng.randf_range(3.0, 4.6)

	for w in whorls:
		var f: float = float(w) / float(whorls - 1)
		var y: float = crown_start + crown_h * f * 0.95
		var taper: float = 1.0 - pow(f, 1.65) * 0.88
		var r: float = r_base * taper * rng.randf_range(0.90, 1.10)
		var n: int = 11
		if f > 0.55:
			n = 9
		if f > 0.86:
			n = 7
		var tw: float = twist + float(w) * 0.57

		_crown_whorl(st, y, r, n, tw, sv + w * 37)
		if f < 0.90:
			_crown_whorl(st, y + crown_h * 0.026, r * 0.88, maxi(5, n - 2), tw + 0.44, sv + w * 37 + 11)

	for c in 4:
		var ca: float = rng.randf() * TAU
		var cr: float = crown_h * rng.randf_range(0.35, 0.85)
		_crown_whorl(st, crown_start + cr, r_base * 0.24, 6, rng.randf() * TAU, sv + 900 + c * 5)

	st.deindex()
	st.generate_normals()
	st.commit(out)

	out.surface_set_material(0, _mat_bark_shader())
	out.surface_set_material(1, _mat_leaf_plane())
	return out

func _build_broad(sv: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	var total_h := rng.randf_range(9.0, 13.5)
	var r_bot := rng.randf_range(0.20, 0.32)
	var trunk_h := total_h * rng.randf_range(0.30, 0.40)
	var crown_r := rng.randf_range(2.7, 3.9)

	var out := ArrayMesh.new()
	var st := SurfaceTool.new()

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_len: float = trunk_h + crown_r * 0.40
	var trunk := _cyl(r_bot * 0.46, r_bot, trunk_len, 9)
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0.0, trunk_len * 0.5, 0.0)))

	var crown_c := Vector3(0.0, trunk_h + crown_r * 0.60, 0.0)

	var tips: Array[Vector3] = []
	var along: Array[Vector3] = []
	var inner: Array[Vector3] = []

	var limbs_n := rng.randi_range(13, 17)

	for i in limbs_n:
		var a: float = TAU * float(i) / float(limbs_n) + rng.randf_range(-0.30, 0.30)
		var el: float = rng.randf_range(-0.50, 0.92)
		var rad: float = sqrt(maxf(0.02, 1.0 - el * el))
		var d := Vector3(cos(a) * rad, el, sin(a) * rad).normalized()

		var dist: float = crown_r * rng.randf_range(0.70, 1.00)
		var tip: Vector3 = crown_c + d * dist
		var anchor := Vector3(0.0, trunk_h * rng.randf_range(0.80, 1.00), 0.0)
		var mid: Vector3 = anchor.lerp(tip, 0.46) + Vector3(0.0, crown_r * 0.13, 0.0)

		var d1: Vector3 = mid - anchor
		_add_branch(st, anchor, d1.normalized(), d1.length(), r_bot * 0.36, r_bot * 0.64)

		var d2: Vector3 = tip - mid
		_add_branch(st, mid, d2.normalized(), d2.length(), r_bot * 0.16, r_bot * 0.36)

		inner.append(mid)
		tips.append(tip)

		along.append(anchor.lerp(mid, 0.55))
		along.append(mid.lerp(tip, 0.45))
		along.append(mid.lerp(tip, 0.78))

		var sub := rng.randi_range(3, 4)
		for s in sub:
			var sa: float = a + rng.randf_range(-1.15, 1.15)
			var sel: float = clampf(el + rng.randf_range(-0.55, 0.50), -0.85, 1.00)
			var srad: float = sqrt(maxf(0.02, 1.0 - sel * sel))
			var sd := Vector3(cos(sa) * srad, sel, sin(sa) * srad).normalized()
			var slen: float = crown_r * rng.randf_range(0.22, 0.38)

			_add_branch(st, tip, sd, slen, r_bot * 0.08, r_bot * 0.16)

			var stip: Vector3 = tip + sd * slen * 0.94
			tips.append(stip)
			along.append(tip.lerp(stip, 0.60))

	st.deindex()
	st.generate_normals()
	st.commit(out)

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for p in tips:
		var size: float = crown_r * rng.randf_range(0.50, 0.72)
		for k in 4:
			_leaf_at(st, p, size, rng, 0.30)

	for p in along:
		var size2: float = crown_r * rng.randf_range(0.42, 0.62)
		for k in 3:
			_leaf_at(st, p, size2, rng, 0.55)

	for p in inner:
		var size3: float = crown_r * rng.randf_range(0.46, 0.66)
		for k in 3:
			_leaf_at(st, p, size3, rng, 0.60)

	st.deindex()
	st.generate_normals()
	st.commit(out)

	out.surface_set_material(0, _mat_bark_shader())
	out.surface_set_material(1, _mat_leaf_blob())
	return out


func _leaf_at(st: SurfaceTool, p: Vector3, size: float, rng: RandomNumberGenerator, spread: float) -> void:
	var jitter := Vector3(
		rng.randf_range(-spread, spread),
		rng.randf_range(-spread, spread),
		rng.randf_range(-spread, spread)
	) * size
	var bb := Basis(Vector3.UP, rng.randf() * TAU) \
		* Basis(Vector3.RIGHT, rng.randf_range(-1.0, 1.0)) \
		* Basis(Vector3.BACK, rng.randf() * TAU)
	_leaf_card(st, p + jitter, size * rng.randf_range(0.82, 1.18), bb)


func _add_branch(st: SurfaceTool, from: Vector3, dir: Vector3, length: float, r_top: float, r_bot: float) -> Vector3:
	var d := dir.normalized()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = length
	c.radial_segments = 6
	c.rings = 1
	var b := _basis_y_to(d)
	st.append_from(c, 0, Transform3D(b, from + d * (length * 0.5)))
	return from + d * length


func _basis_y_to(d: Vector3) -> Basis:
	var y := d.normalized()
	var ref := Vector3.UP
	if absf(y.dot(ref)) > 0.95:
		ref = Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


func _blob(sx: float, sy: float, sz: float, sv: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 6
	sphere.rings = 4
	sphere.radius = 0.5
	sphere.height = 1.0

	var arr := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]

	for i in verts.size():
		var v := verts[i]
		var dir := Vector3.UP
		if v.length() > 0.001:
			dir = v.normalized()
		var d: float = (_hash3(v, sv) - 0.5) * 0.24
		var nv := v + dir * d
		verts[i] = Vector3(nv.x * sx * 2.0, nv.y * sy * 2.0, nv.z * sz * 2.0)

	arr[Mesh.ARRAY_VERTEX] = verts

	var src := ArrayMesh.new()
	src.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(src, 0, Transform3D.IDENTITY)
	st.deindex()
	st.generate_normals()
	var out: ArrayMesh = st.commit()
	return out


func _cyl(top: float, bot: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


func _pixel_tex(base: Color, light: Color, dark: Color, sv: int) -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = sv
	for y in range(size):
		for x in range(size):
			var r := rng.randf()
			var c := base
			if r > 0.76:
				c = light
			elif r < 0.24:
				c = dark
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _pixel_mat(tex: ImageTexture) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / (pixel_size * 32.0)
	m.roughness = 1.0
	m.metallic = 0.0
	return m


func _mat_stone() -> StandardMaterial3D:
	return _pixel_mat(_pixel_tex(Color("6b6559"), Color("847c6d"), Color("4e4a42"), 11))


func _mat_bark() -> StandardMaterial3D:
	return _pixel_mat(_pixel_tex(Color("4a3624"), Color("5c4530"), Color("372719"), 23))


func _mat_leaf_pine() -> StandardMaterial3D:
	return _leaf_mat(_pixel_tex(Color("2c4526"), Color("3a5a30"), Color("1f321b"), 37))


func _mat_leaf_broad() -> StandardMaterial3D:
	return _leaf_mat(_pixel_tex(Color("3d5a28"), Color("4d7033"), Color("2b3f1c"), 53))


func _leaf_mat(tex: ImageTexture) -> StandardMaterial3D:
	var m := _pixel_mat(tex)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
