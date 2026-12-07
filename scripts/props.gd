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

		if rng.randf() < thicket_pine_ratio:
			var tpl: Array = pine_sets[ti]
			tpl.append(tpos)
		else:
			var tbl: Array = broad_sets[ti]
			tbl.append(tpos)

		thicket_total += 1

	for k in 3:
		_make_multimesh("Pines%d" % k, _build_pine(random_seed + 500 + k * 37), pine_sets[k], rng, true)
		_make_multimesh("Broads%d" % k, _build_broad(random_seed + 900 + k * 41), broad_sets[k], rng, false)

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
	var tilt := Basis(axis, deg_to_rad(rng.randf_range(-2.5, 2.5)))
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
	var R := rng.randf_range(3.0, 4.2)
	var layers := 12
	var seg := 11
	var twist := rng.randf() * TAU

	for L in layers:
		var f := float(L) / float(layers - 1)
		var y := lerpf(y_start, y_top, pow(f, 0.94))
		var r := maxf(0.34, R * pow(1.0 - f, 0.85))
		var h := (y_top - y_start) / float(layers) * 2.4
		var tw := twist + f * 0.55

		_fir_tier(st, y, r, h, seg, tw, sv + L * 17)
		_fir_tier(st, y + h * 0.16, r * 0.82, h * 0.92, seg, tw + PI / float(seg), sv + L * 17 + 3)

	st.deindex()
	st.generate_normals()
	st.commit(out)

	out.surface_set_material(0, _mat_bark())
	out.surface_set_material(1, _mat_leaf_pine())
	return out


# --- широколистное -------------------------------------------------------

func _build_broad(sv: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = sv

	var trunk_h := rng.randf_range(6.5, 8.5)
	var r_bot := rng.randf_range(0.42, 0.85)
	var trunk := _cyl(r_bot * 0.45, r_bot, trunk_h, 7)

	var br_bot := r_bot * 0.55
	var br_top := r_bot * 0.20

	var out := ArrayMesh.new()
	var st := SurfaceTool.new()

	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0.0, trunk_h * 0.5, 0.0)))

	var tips: Array[Vector3] = []
	var nb := 4

	for i in nb:
		var a := (TAU / float(nb)) * float(i) + rng.randf_range(-0.30, 0.30)
		var hgt := trunk_h * rng.randf_range(0.55, 0.88)
		var elev := deg_to_rad(rng.randf_range(18.0, 50.0))
		var dir := Vector3(cos(a) * cos(elev), sin(elev), sin(a) * cos(elev))
		var blen := rng.randf_range(2.8, 4.4)
		var base := Vector3(cos(a) * r_bot * 0.55, hgt, sin(a) * r_bot * 0.55)

		var tip := _add_branch(st, base, dir, blen, br_top, br_bot)
		tips.append(tip)

		for j in 2:
			var a2 := a + rng.randf_range(-0.85, 0.85)
			var e2 := elev + deg_to_rad(rng.randf_range(-16.0, 24.0))
			var d2 := Vector3(cos(a2) * cos(e2), sin(e2), sin(a2) * cos(e2))
			var l2 := blen * rng.randf_range(0.45, 0.68)
			var p2 := base + dir * (blen * rng.randf_range(0.55, 0.85))
			tips.append(_add_branch(st, p2, d2, l2, br_top * 0.45, br_bot * 0.42))

	st.deindex()
	st.generate_normals()
	st.commit(out)

	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var crown_y := trunk_h + 1.9
	var spread := rng.randf_range(2.4, 3.4)
	var k := 0

	for i in 7:
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * spread
		var pos := Vector3(cos(a) * rr, crown_y - rr * 0.20 + rng.randf_range(-0.4, 0.7), sin(a) * rr)
		var bx := rng.randf_range(1.8, 2.6)
		var by := rng.randf_range(1.3, 2.0)
		var bz := rng.randf_range(1.8, 2.6)
		st.append_from(_blob(bx, by, bz, sv + k * 19), 0, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos))
		k += 1

	st.append_from(_blob(2.4, 1.8, 2.4, sv + 991), 0, Transform3D(Basis(), Vector3(0.0, crown_y + 1.9, 0.0)))

	for t in tips:
		var s := rng.randf_range(1.2, 1.8)
		var bpos := t + Vector3(0.0, 0.45, 0.0)
		st.append_from(_blob(s, s * 0.80, s, sv + k * 13 + 4000), 0, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), bpos))
		k += 1

	st.deindex()
	st.generate_normals()
	st.commit(out)

	out.surface_set_material(0, _mat_bark())
	out.surface_set_material(1, _mat_leaf_broad())
	return out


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
