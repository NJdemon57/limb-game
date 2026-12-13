class_name SewerMaterials
extends RefCounted
## Procedural materials for the sewer map (no textures): brick, wet concrete, lab tiles, murky
## water, plus plain, glowing and glass helpers. Patterns are in world space, so merged meshes
## need no UVs.

const NOISE := """
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
varying vec3 wp;
varying vec3 wn;
vec2 plane_uv() {
	vec3 n = abs(wn);
	if (n.y > n.x && n.y > n.z) return wp.xz;
	if (n.x > n.z) return vec2(wp.z, wp.y);
	return vec2(wp.x, wp.y);
}
"""

const VERTEX := """
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
"""

const BRICK := """
shader_type spatial;
uniform vec3 brick_a : source_color = vec3(0.34, 0.21, 0.14);
uniform vec3 brick_b : source_color = vec3(0.25, 0.17, 0.12);
uniform vec3 mortar : source_color = vec3(0.2, 0.19, 0.17);
uniform vec2 brick = vec2(0.24, 0.075);
uniform float wet_top = 0.9;
uniform float base_y = 0.0;
%s
%s
void fragment() {
	vec2 uv = plane_uv();
	vec2 b = uv / brick;
	b.x += mod(floor(b.y), 2.0) * 0.5;
	vec2 id = floor(b);
	vec2 f = fract(b);
	float mx = 0.012 / brick.x;
	float my = 0.012 / brick.y;
	float inside = step(mx, f.x) * step(f.x, 1.0 - mx) * step(my, f.y) * step(f.y, 1.0 - my);
	vec3 c = mix(brick_a, brick_b, h21(id)) * (0.75 + 0.4 * vnoise(uv * 7.0));
	c = mix(mortar * (0.8 + 0.3 * vnoise(uv * 20.0)), c, inside);
	float streak = smoothstep(0.45, 0.85, vnoise(vec2(uv.x * 2.5, wp.y * 0.25)));
	c *= 1.0 - 0.45 * streak;
	float h = wp.y - base_y;
	float wet = 1.0 - smoothstep(-0.3, wet_top, h + 0.25 * vnoise(uv * 1.5));
	float slime = 1.0 - smoothstep(-0.5, 0.15, h);
	c = mix(c, vec3(0.09, 0.1, 0.05), slime * 0.7);
	ALBEDO = c * (1.0 - 0.4 * wet);
	ROUGHNESS = mix(0.92, 0.3, wet) + (1.0 - inside) * 0.05;
	SPECULAR = 0.5;
	// mortar grooves catch less light
	AO = mix(0.45, 1.0, inside);
	AO_LIGHT_AFFECT = 0.6;
}
"""

const CONCRETE := """
shader_type spatial;
uniform vec3 tint : source_color = vec3(0.3, 0.3, 0.29);
uniform float puddles = 0.5;
uniform float scale = 1.0;
%s
%s
void fragment() {
	vec2 uv = plane_uv() * scale;
	float n = vnoise(uv * 3.0) * 0.6 + vnoise(uv * 13.0) * 0.4;
	vec3 c = tint * (0.7 + 0.45 * n);
	float stain = smoothstep(0.5, 0.9, vnoise(uv * 0.6));
	c *= 1.0 - 0.35 * stain;
	float up = step(0.7, wn.y);
	float p = up * puddles * smoothstep(0.58, 0.64, vnoise(uv * 0.8) * 0.75 + vnoise(uv * 4.0) * 0.25);
	ALBEDO = c * (1.0 - 0.35 * p);
	ROUGHNESS = mix(0.85, 0.06, p);
	SPECULAR = 0.5;
}
"""

const TILE := """
shader_type spatial;
uniform vec3 tile : source_color = vec3(0.62, 0.64, 0.6);
uniform vec3 grout : source_color = vec3(0.18, 0.18, 0.17);
uniform float size = 0.3;
uniform float broken = 0.06;
%s
%s
void fragment() {
	vec2 uv = plane_uv();
	vec2 b = uv / size;
	vec2 id = floor(b);
	vec2 f = fract(b);
	float g = 0.008 / size;
	float inside = step(g, f.x) * step(f.x, 1.0 - g) * step(g, f.y) * step(f.y, 1.0 - g);
	float r = h21(id + 17.0);
	vec3 c = tile * (0.85 + 0.15 * h21(id));
	float dirt = smoothstep(0.3, 0.9, vnoise(uv * 1.7)) * 0.7 + smoothstep(0.5, 1.0, vnoise(vec2(uv.x * 4.0, wp.y * 0.6))) * 0.45;
	dirt += (1.0 - smoothstep(0.0, 0.6, wp.y)) * 0.35 * step(abs(wn.y), 0.5);  // grime at the foot of walls
	dirt = clamp(dirt, 0.0, 0.9);
	c = mix(c, vec3(0.2, 0.19, 0.15), dirt);
	float gone = step(1.0 - broken, r);
	c = mix(c, vec3(0.2, 0.2, 0.19) * (0.6 + 0.6 * vnoise(uv * 20.0)), gone);
	ALBEDO = mix(grout, c, inside);
	ROUGHNESS = mix(0.95, mix(0.18, 0.9, max(gone, dirt)), inside);
	SPECULAR = 0.5;
}
"""

const WATER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color = vec3(0.035, 0.04, 0.025);
uniform vec3 murk : source_color = vec3(0.13, 0.12, 0.06);
uniform vec2 flow = vec2(1.0, 0.0);
uniform float speed = 0.4;
%s
%s
float hgt(vec2 q) { return vnoise(q * 4.0) * 0.6 + vnoise(q * 9.0 + 3.1) * 0.4; }
void fragment() {
	vec2 q = wp.xz - flow * TIME * speed;
	float n = vnoise(q * 1.6);
	float scum = smoothstep(0.6, 0.85, vnoise(q * 1.1 + 7.0) * 0.7 + vnoise(q * 6.0) * 0.3);
	ALBEDO = mix(deep, murk, n * 0.7) + scum * vec3(0.1, 0.09, 0.05);
	ROUGHNESS = mix(0.04, 0.55, scum);
	SPECULAR = 0.7;
	float e = 0.03;
	float hx = hgt(q + vec2(e, 0.0)) - hgt(q - vec2(e, 0.0));
	float hz = hgt(q + vec2(0.0, e)) - hgt(q - vec2(0.0, e));
	vec3 nw = normalize(vec3(-hx * 2.0, 1.0, -hz * 2.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
"""

static func _shader(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code % [NOISE, VERTEX]
	var m := ShaderMaterial.new()
	m.shader = s
	return m

static func brick(a := Color(0.34, 0.21, 0.14), b := Color(0.25, 0.17, 0.12)) -> ShaderMaterial:
	var m := _shader(BRICK)
	m.set_shader_parameter("brick_a", a)
	m.set_shader_parameter("brick_b", b)
	return m

static func concrete(tint := Color(0.3, 0.3, 0.29), puddles := 0.5) -> ShaderMaterial:
	var m := _shader(CONCRETE)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("puddles", puddles)
	return m

static func tiles(c := Color(0.62, 0.64, 0.6), size := 0.3, broken := 0.06) -> ShaderMaterial:
	var m := _shader(TILE)
	m.set_shader_parameter("tile", c)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("broken", broken)
	return m

static func water(flow: Vector2) -> ShaderMaterial:
	var m := _shader(WATER)
	m.set_shader_parameter("flow", flow)
	return m

static func plain(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func glow(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

static func glass(c := Color(0.5, 0.7, 0.6, 0.18)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.roughness = 0.05
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
