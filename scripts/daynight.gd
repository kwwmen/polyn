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
@export var moon_energy: float = 0.22

@export_group("Луна")
@export var moon_azimuth: float = 118.0
@export var moon_elevation: float = 38.0

@export_group("Яркость")
@export var day_exposure: float = 1.00
@export var night_exposure: float = 0.62
@export var ambient_day: float = 0.85
@export var ambient_night: float = 0.62


@export_group("Туман")
@export var fog_day_density: float = 0.005
@export var fog_night_density: float = 0.013
@export var fog_dusk_density: float = 0.019
@export var fog_aerial: float = 0.55
@export var fog_sun_scatter: float = 0.32
@export var fog_sky_affect: float = 0.70

@export_group("Объёмный туман")
@export var volumetric: bool = false
@export var volumetric_day: float = 0.008
@export var volumetric_night: float = 0.018

@export_group("Цветокоррекция")
@export var manage_post: bool = true
@export var day_saturation: float = 1.10
@export var night_saturation: float = 0.95
@export var day_contrast: float = 1.06
@export var night_contrast: float = 0.94
@export var glow_intensity: float = 0.55
@export var glow_threshold: float = 0.85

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
	_setup_post()
	_apply()


func _process(delta: float) -> void:
	if auto_advance and not Engine.is_editor_hint():
		var speed: float = 24.0 / maxf(1.0, day_length_seconds)
		time_of_day = fmod(time_of_day + delta * speed, 24.0)


func _build_sky() -> void:
	if world_env == null or world_env.environment == null:
		return

	var env := world_env.environment

	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		var existing := env.sky.sky_material as ShaderMaterial
		if existing.shader != null and existing.shader.resource_path == SHADER_PATH:
			_sky_mat = existing
			return

	var sh: Shader = _load_shader()
	if sh == null:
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


func _setup_post() -> void:
	if not manage_post:
		return
	if world_env == null or world_env.environment == null:
		return

	var env := world_env.environment

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.0

	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_intensity = glow_intensity
	env.glow_strength = 1.0
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = glow_threshold
	env.glow_hdr_scale = 1.0
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.6)

	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_light_affect = 0.0
	env.ssao_ao_channel_affect = 0.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02


func _apply() -> void:
	if world_env == null or world_env.environment == null:
		return

	var hour_angle: float = (time_of_day - 6.0) / 24.0 * TAU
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

		var col: Color = warm.lerp(white, clampf((elev_deg - 1.0) / 27.0, 0.0, 1.0))
		sun.light_color = col.lerp(moon_col, night)

		var sun_e: float = clampf((elev_deg + 4.0) / 14.0, 0.0, 1.0) * sun_max_energy
		sun.light_energy = lerpf(sun_e, moon_energy, night)
		sun.shadow_enabled = true
		sun.shadow_blur = 1.6

	var env := world_env.environment

	# --- туман ---
	var day_fog := Color(0.64, 0.68, 0.61)
	var dusk_fog := Color(0.86, 0.50, 0.29)
	var night_fog := Color(0.145, 0.190, 0.300)

	var fog_c: Color = day_fog.lerp(dusk_fog, dusk * 0.8)
	env.fog_light_color = fog_c.lerp(night_fog, night)
	env.fog_light_energy = lerpf(1.0, 1.15, night)

	var fd: float = lerpf(fog_day_density, fog_night_density, night)
	env.fog_density = lerpf(fd, fog_dusk_density, dusk * 0.85)
	env.fog_aerial_perspective = fog_aerial
	env.fog_sun_scatter = fog_sun_scatter * (1.0 - night * 0.55)
	env.fog_sky_affect = fog_sky_affect
	env.fog_enabled = true

	# --- объёмный туман ---
	if volumetric:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = lerpf(volumetric_day, volumetric_night, night)
		env.volumetric_fog_albedo = Color(0.74, 0.79, 0.87)
		env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
		env.volumetric_fog_length = 96.0
		env.volumetric_fog_anisotropy = 0.45
		env.volumetric_fog_ambient_inject = 0.30
		env.volumetric_fog_sky_affect = 0.20
		env.volumetric_fog_detail_spread = 1.6
	else:
		env.volumetric_fog_enabled = false

	# --- экспозиция и засветка ---
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = lerpf(1.0, 0.30, night)
	env.ambient_light_color = Color(0.44, 0.56, 0.86)
	env.ambient_light_energy = lerpf(ambient_day, ambient_night, night)
	env.tonemap_exposure = lerpf(day_exposure, night_exposure, night)

	# --- цвет ---
	if manage_post:
		env.adjustment_brightness = lerpf(1.02, 1.06, night)
		env.adjustment_contrast = lerpf(day_contrast, night_contrast, night)
		env.adjustment_saturation = lerpf(day_saturation, night_saturation, night)

	# --- небо ---
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("sun_dir", -sun_dir)
		_sky_mat.set_shader_parameter("moon_dir", moon_sky)
		_sky_mat.set_shader_parameter("sun_disc", clampf((elev_deg + 6.0) / 9.0, 0.0, 1.0))
		_sky_mat.set_shader_parameter("moon_disc", night)
		_sky_mat.set_shader_parameter("night", night)
		_sky_mat.set_shader_parameter("dusk", dusk)
		_sky_mat.set_shader_parameter("nebula_strength", nebula_strength)
		_sky_mat.set_shader_parameter("star_amount", star_amount)
