@tool
extends Node3D

@export_group("Основной свет")
@export var light_color: Color = Color(1.0, 0.76, 0.48)
@export var light_energy: float = 2.1
@export var light_range: float = 26.0
@export var attenuation: float = 0.55
@export var light_height: float = 0.75

@export_group("Заполняющий свет")
@export var fill_enabled: bool = true
@export var fill_color: Color = Color(1.0, 0.70, 0.42)
@export var fill_energy: float = 0.95
@export var fill_range: float = 52.0
@export var fill_height: float = 3.2

@export_group("Мерцание")
@export var flicker_speed: float = 6.0
@export var flicker_amount: float = 0.13

@export_group("Тени")
@export var shadows: bool = true

@export_group("Внешний вид")
@export var show_logs: bool = true
@export var show_flame: bool = true
@export var flame_scale: float = 1.0

var _light: OmniLight3D = null
var _fill: OmniLight3D = null
var _flames: Array[MeshInstance3D] = []
var _base_core: float = 1.0
var _base_fill: float = 1.0
var _t: float = 0.0


func _ready() -> void:
	_build()


func _build() -> void:
	for c in get_children():
		if c.name.begins_with("_gen_"):
			c.queue_free()
	_flames.clear()

	_light = OmniLight3D.new()
	_light.name = "_gen_Light"
	_light.position = Vector3(0.0, light_height, 0.0)
	_light.light_color = light_color
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.omni_attenuation = attenuation
	_light.light_specular = 0.35
	_light.shadow_enabled = shadows
	_light.shadow_bias = 0.10
	_light.shadow_normal_bias = 1.6
	add_child(_light)
	_base_core = light_energy

	if fill_enabled:
		_fill = OmniLight3D.new()
		_fill.name = "_gen_Fill"
		_fill.position = Vector3(0.0, fill_height, 0.0)
		_fill.light_color = fill_color
		_fill.light_energy = fill_energy
		_fill.omni_range = fill_range
		_fill.omni_attenuation = 0.45
		_fill.light_specular = 0.0
		_fill.shadow_enabled = false
		add_child(_fill)
		_base_fill = fill_energy

	if show_logs:
		_make_logs()

	if show_flame:
		_make_flame()


func _make_logs() -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.17, 0.11, 0.07)
	bark.roughness = 1.0

	var holder := Node3D.new()
	holder.name = "_gen_Logs"
	add_child(holder)

	for i in 7:
		var a: float = TAU * float(i) / 7.0 + 0.2
		var log_mesh := CylinderMesh.new()
		log_mesh.top_radius = 0.07
		log_mesh.bottom_radius = 0.09
		log_mesh.height = 0.95
		log_mesh.radial_segments = 6
		log_mesh.rings = 1

		var mi := MeshInstance3D.new()
		mi.mesh = log_mesh
		mi.material_override = bark

		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -1.15)
		mi.transform = Transform3D(b, Vector3(cos(a) * 0.34, 0.22, sin(a) * 0.34))
		holder.add_child(mi)


func _make_flame() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.27
	cone.height = 1.10
	cone.radial_segments = 7
	cone.rings = 2

	var outer := StandardMaterial3D.new()
	outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	outer.cull_mode = BaseMaterial3D.CULL_DISABLED
	outer.albedo_color = Color(1.0, 0.46, 0.12, 0.50)
	outer.emission_enabled = true
	outer.emission = Color(1.0, 0.44, 0.10)
	outer.emission_energy_multiplier = 4.5

	var offsets := [Vector3(0.0, 0.0, 0.0), Vector3(0.09, -0.10, 0.05), Vector3(-0.07, -0.06, -0.08)]
	var tilts := [Vector2(0.0, 0.0), Vector2(0.10, -0.06), Vector2(-0.08, 0.09)]

	for i in 3:
		var mi := MeshInstance3D.new()
		mi.name = "_gen_Flame%d" % i
		mi.mesh = cone
		mi.material_override = outer
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, 0.62, 0.0) + offsets[i]
		mi.rotation = Vector3(tilts[i].x, TAU * float(i) / 3.0, tilts[i].y)
		mi.scale = Vector3.ONE * flame_scale * (1.0 - float(i) * 0.12)
		add_child(mi)
		_flames.append(mi)

	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.0
	core_mesh.bottom_radius = 0.13
	core_mesh.height = 0.55
	core_mesh.radial_segments = 6
	core_mesh.rings = 1

	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core.cull_mode = BaseMaterial3D.CULL_DISABLED
	core.albedo_color = Color(1.0, 0.92, 0.62, 0.85)
	core.emission_enabled = true
	core.emission = Color(1.0, 0.88, 0.55)
	core.emission_energy_multiplier = 9.0

	var core_mi := MeshInstance3D.new()
	core_mi.name = "_gen_FlameCore"
	core_mi.mesh = core_mesh
	core_mi.material_override = core
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.position = Vector3(0.0, 0.48, 0.0)
	core_mi.scale = Vector3.ONE * flame_scale
	add_child(core_mi)
	_flames.append(core_mi)


func _process(delta: float) -> void:
	if _light == null:
		return

	_t += delta * flicker_speed
	var n: float = sin(_t) * 0.5 + sin(_t * 2.37 + 1.3) * 0.3 + sin(_t * 5.11 + 2.7) * 0.2

	_light.light_energy = _base_core * (1.0 + n * flicker_amount)
	if _fill != null:
		_fill.light_energy = _base_fill * (1.0 + n * flicker_amount * 0.6)

	if Engine.is_editor_hint():
		return

	for i in _flames.size():
		var mi: MeshInstance3D = _flames[i]
		var ph: float = _t * 0.9 + float(i) * 1.7
		var s: float = flame_scale * (1.0 + sin(ph) * 0.10)
		mi.scale = Vector3(s, s * (1.0 + sin(ph * 1.3 + 0.5) * 0.16), s)
		mi.rotation.y += delta * (0.8 + float(i) * 0.5)
		mi.position.y = 0.62 + sin(ph * 0.7) * 0.035
