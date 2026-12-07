@tool
extends Node

const SHADER_PATH := "res://shaders/sky.gdshader"

@export var sun: DirectionalLight3D
@export var world_env: WorldEnvironment

@export_group("Время суток")
@export_range(0.0, 24.0, 0.01) var time_of_day: float = 8.0:
	set(v):
		time_of_day = v
		_apply()

@export var auto_advance: bool = false
@export var day_length_seconds: float = 600.0

@export_group("Солнце")
@export var sun_azimuth: float = 34.0
@export var sun_max_energy: float = 1.40
@export var moon_energy: float = 0.07

@export_group("Луна")
@export var moon_azimuth: float = 118.0
@export var moon_elevation: float = 38.0
@export var moon_size: float = 1.0

@export_group("Яркость")
@export var day_exposure: float = 1.00
@export var night_exposure: float = 0.42
@export var ambient_day: float = 1.00
@export var ambient_night: float = 0.10

@export_group("Ночь")
@export_range(0.0, 2.0, 0.01) var nebula_strength: float = 0.80:
	set(v):
		nebula_strength = v
		_apply()

@export_range(0.0, 1.0, 0.01) var star_amount: float = 1.00:
	set(v):
		star_amount = v
		_apply()

var _sky_mat: ShaderMaterial = null


func _ready() -> void:
	_build_sky()
	_apply()


func _process(delta: float) -> void:
	if auto_advance and not Engine.is_editor_hint():
		var speed := 24.0 / maxf(1.0, day_length_seconds)
		time_of_day = fmod(time_of_day + delta * speed, 24.0)


func _build_sky() -> void:
	if world_env == null or world_env.environment == null:
		return

	var env := world_env.environment

	var sh: Shader = _load_shader()
	if sh == null:
		return

	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		var existing := env.sky.sky_material as ShaderMaterial
		if existing.shader != null and existing.shader.resource_path == SHADER_PATH:
			_sky_mat = existing
			return

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = sh

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

func _load_shader() -> Shader:
	var res: Resource = load(SHADER_PATH)
	if res is Shader:
		return res as Shader

	var f := FileAccess.open(SHADER_PATH, FileAccess.READ)
	if f == null:
		push_error("DayNight: файл не читается " + SHADER_PATH)
		return null

	var src: String = f.get_as_text()
	f.close()

	if not src.strip_edges().begins_with("shader_type"):
		push_error("DayNight: в файле нет shader_type")
		return null

	var sh := Shader.new()
	sh.code = src
	return sh

func _apply() -> void:
	if world_env == null or world_env.environment == null:
		return

	var hour_angle := (time_of_day - 6.0) / 24.0 * TAU
	var elev_deg: float = sin(hour_angle) * 90.0
	var elev: float = deg_to_rad(clampf(elev_deg, -88.0, 88.0))
	var azim: float = deg_to_rad(sun_azimuth)

	var sun_dir := Vector3(
		-sin(azim) * cos(elev),
		-sin(elev),
		-cos(azim) * cos(elev)
	).normalized()

	var ma: float = deg_to_rad(moon_azimuth)
	var me: float = deg_to_rad(moon_elevation)
	var moon_sky := Vector3(sin(ma) * cos(me), sin(me), cos(ma) * cos(me)).normalized()

	var night: float = 1.0 - smoothstep(-14.0, 1.0, elev_deg)
	var dusk: float = pow(1.0 - clampf(absf(elev_deg) / 18.0, 0.0, 1.0), 2.0)

	if sun != null:
		var light_dir: Vector3 = sun_dir.lerp(-moon_sky, night)
		if light_dir.length() < 0.001:
			light_dir = sun_dir
		light_dir = light_dir.normalized()
		sun.look_at(sun.global_position + light_dir, Vector3.UP)

		var warm := Color(1.00, 0.42, 0.16)
		var white := Color(1.00, 0.97, 0.93)
		var moon_col := Color(0.48, 0.62, 1.00)

		var col := warm.lerp(white, clampf((elev_deg - 1.0) / 27.0, 0.0, 1.0))
		sun.light_color = col.lerp(moon_col, night)

		var sun_e: float = clampf((elev_deg + 4.0) / 14.0, 0.0, 1.0) * sun_max_energy
		sun.light_energy = lerpf(sun_e, moon_energy, night)

		sun.shadow_enabled = true

	var env := world_env.environment

	var day_fog := Color(0.62, 0.66, 0.58)
	var dusk_fog := Color(0.85, 0.48, 0.28)
	var night_fog := Color(0.030, 0.042, 0.078)

	var fog_c := day_fog.lerp(dusk_fog, dusk * 0.8)
	env.fog_light_color = fog_c.lerp(night_fog, night)

	env.ambient_light_energy = lerpf(ambient_day, ambient_night, night)
	env.tonemap_exposure = lerpf(day_exposure, night_exposure, night)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("sun_dir", -sun_dir)
		_sky_mat.set_shader_parameter("moon_dir", moon_sky)
		_sky_mat.set_shader_parameter("sun_disc", clampf((elev_deg + 6.0) / 9.0, 0.0, 1.0))
		_sky_mat.set_shader_parameter("moon_disc", night)
		_sky_mat.set_shader_parameter("night", night)
		_sky_mat.set_shader_parameter("dusk", dusk)
		_sky_mat.set_shader_parameter("nebula_strength", nebula_strength)
		_sky_mat.set_shader_parameter("star_amount", star_amount)
