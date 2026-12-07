@tool
extends MeshInstance3D

@export var terrain_size: float = 600.0
@export var resolution: int = 200
@export var height_scale: float = 22.0
@export var noise_frequency: float = 0.01
@export var noise_seed: int = 2024
@export var octaves: int = 3

@export var tex_size: int = 128
@export var pixel_size: float = 0.0625

var _noise: FastNoiseLite


func _ready() -> void:
	build_terrain()
	build_material()


func _make_noise() -> void:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = noise_frequency
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	_noise = n


func height_at(x: float, z: float) -> float:
	if _noise == null:
		_make_noise()
	return _noise.get_noise_2d(x, z) * height_scale


func build_terrain() -> void:
	_make_noise()

	var step := terrain_size / float(resolution)
	var half := terrain_size * 0.5
	var row := resolution + 1

	var heights := PackedFloat32Array()
	heights.resize(row * row)
	for z in range(row):
		for x in range(row):
			var wx := -half + float(x) * step
			var wz := -half + float(z) * step
			heights[z * row + x] = _noise.get_noise_2d(wx, wz) * height_scale

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for z in range(resolution):
		for x in range(resolution):
			var i0 := z * row + x
			var i1 := i0 + 1
			var i2 := i0 + row
			var i3 := i2 + 1

			var p0 := Vector3(-half + float(x) * step, heights[i0], -half + float(z) * step)
			var p1 := Vector3(-half + float(x + 1) * step, heights[i1], -half + float(z) * step)
			var p2 := Vector3(-half + float(x) * step, heights[i2], -half + float(z + 1) * step)
			var p3 := Vector3(-half + float(x + 1) * step, heights[i3], -half + float(z + 1) * step)

			var n := (p2 - p0).cross(p1 - p0) + (p2 - p1).cross(p3 - p1)
			n = n.normalized()

			_add_tri(st, p0, p1, p2, n)
			_add_tri(st, p1, p3, p2, n)

	mesh = st.commit()


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


func build_material() -> void:
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed

	var palette: Array[Color] = [
		Color("3d4a2a"),
		Color("44522f"),
		Color("374428"),
		Color("4b5a33"),
		Color("333d24"),
		Color("3f4c2c"),
	]

	for y in range(tex_size):
		for x in range(tex_size):
			var c: Color = palette[rng.randi() % palette.size()]
			if rng.randf() > 0.96:
				c = Color("5a6a3c")
			img.set_pixel(x, y, c)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var tile := pixel_size * float(tex_size)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / tile
	mat.roughness = 1.0
	mat.metallic = 0.0
	material_override = mat
