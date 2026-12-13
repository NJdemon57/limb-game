class_name SewerMaterials
extends RefCounted
## Procedural materials for the voxel sewer map (no textures): brick, wet concrete, lab tiles,
## plain, murky water, glowing and glass. They draw the 10 cm voxels: each cube gets its own tint,
## cube edges are darkened, bricks are 3 x 1 voxels, and wetness or puddles are decided per cube.
## Patterns are in world space, so merged meshes need no UVs.

const NOISE := """
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float h31(vec3 c) { return h21(c.xz * 0.731 + vec2(c.y * 1.917, c.y * 0.373)); }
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
// the 10 cm voxel this fragment belongs to (stepping half a voxel into the surface)
vec3 vcell() { return floor(wp * 10.0 - wn * 0.5); }
vec3 vcentre() { return (vcell() + 0.5) * 0.1; }
// how far into an edge line, for lines on a grid of `cells`-voxel tiles in the face's plane
// (1 = on the line); fades out where the lines would get thinner than a pixel
float grid_line(float cells, float width) {
	vec2 u = plane_uv() * 10.0 / cells;
	vec2 f = fract(u);
	vec2 d = min(f, 1.0 - f);
	float w = fwidth(u.x) + fwidth(u.y);
	return (1.0 - smoothstep(0.0, width / cells + w, min(d.x, d.y))) * (1.0 - smoothstep(0.2, 0.6, w * cells));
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
uniform vec3 mortar : source_color = vec3(0.13, 0.12, 0.11);
uniform float wet_top = 0.9;
uniform float base_y = 0.0;
%s
%s
void fragment() {
	// bricks are 3 x 1 voxels, every other row shifted
	vec3 c = vcell();
	float off = mod(c.y, 2.0) * 2.0;
	vec3 bid = vec3(floor((c.x + off) / 3.0), c.y, floor((c.z + off) / 3.0));
	vec3 col = mix(brick_a, brick_b, h31(bid)) * (0.85 + 0.25 * h31(c));
	// mortar: every voxel row, and the voxel edges where one brick meets the next
	vec2 u = plane_uv() * 10.0;
	vec2 f = fract(u);
	float w = fwidth(u.x) + fwidth(u.y);
	float k = mod(floor(u.x) + off, 3.0);
	float dx = k < 0.5 ? f.x : (k > 1.5 ? 1.0 - f.x : 1.0);
	float dy = min(f.y, 1.0 - f.y);
	if (abs(wn.y) > 0.5) { dx = min(f.x, 1.0 - f.x); }
	float line = (1.0 - smoothstep(0.0, 0.07 + w, min(dx, dy))) * (1.0 - smoothstep(0.2, 0.6, w));
	col = mix(col, mortar, line * 0.8);
	vec3 p = vcentre();
	float streak = smoothstep(0.45, 0.85, vnoise(vec2((p.x + p.z) * 2.5, p.y * 0.25)));
	col *= 1.0 - 0.4 * streak;
	float h = p.y - base_y;
	float wet = 1.0 - smoothstep(-0.3, wet_top, h + 0.25 * vnoise((p.xz + p.y) * 1.5));
	float slime = 1.0 - smoothstep(-0.5, 0.15, h);
	col = mix(col, vec3(0.09, 0.1, 0.05), slime * 0.7);
	ALBEDO = col * (1.0 - 0.4 * wet);
	ROUGHNESS = mix(0.92, 0.3, wet);
	SPECULAR = 0.5;
}
"""

const CONCRETE := """
shader_type spatial;
uniform vec3 tint : source_color = vec3(0.3, 0.3, 0.29);
uniform float puddles = 0.5;
%s
%s
void fragment() {
	vec3 c = vcell();
	vec3 p = vcentre();
	float n = h31(c) * 0.45 + vnoise((p.xz + p.y) * 3.0) * 0.55;
	vec3 col = tint * (0.72 + 0.4 * n);
	col *= 1.0 - 0.3 * smoothstep(0.5, 0.9, vnoise((p.xz + p.y) * 0.6));
	float up = step(0.7, wn.y);
	float pd = up * puddles * step(0.62, vnoise(p.xz * 0.8) * 0.75 + h31(c) * 0.25);
	col *= 1.0 - 0.3 * grid_line(1.0, 0.05);
	ALBEDO = col * (1.0 - 0.35 * pd);
	ROUGHNESS = mix(0.85, 0.06, pd);
	SPECULAR = 0.5;
}
"""

const TILE := """
shader_type spatial;
uniform vec3 tile : source_color = vec3(0.62, 0.64, 0.6);
uniform vec3 grout : source_color = vec3(0.16, 0.16, 0.15);
uniform float tile_cells = 2.0;
uniform float broken = 0.06;
%s
%s
void fragment() {
	vec3 c = vcell();
	vec3 p = vcentre();
	vec3 tid = floor(c / tile_cells);
	float r = h31(tid + 17.0);
	vec3 col = tile * (0.85 + 0.15 * h31(tid)) * (0.95 + 0.08 * h31(c));
	float dirt = smoothstep(0.3, 0.9, vnoise((p.xz + p.y) * 1.7)) * 0.7 + smoothstep(0.5, 1.0, vnoise(vec2((p.x + p.z) * 4.0, p.y * 0.6))) * 0.45;
	dirt += (1.0 - smoothstep(0.0, 0.6, p.y)) * 0.35 * step(abs(wn.y), 0.5);
	dirt = clamp(dirt, 0.0, 0.9);
	col = mix(col, vec3(0.2, 0.19, 0.15), dirt);
	float gone = step(1.0 - broken, r);
	col = mix(col, vec3(0.2, 0.2, 0.19) * (0.6 + 0.6 * h31(c)), gone);
	float g = grid_line(tile_cells, 0.06);
	col = mix(col, grout, g);
	col *= 1.0 - 0.18 * grid_line(1.0, 0.04);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.18, 0.9, max(gone, dirt)), 0.95, g);
	SPECULAR = 0.5;
}
"""

const PLAIN := """
shader_type spatial;
uniform vec3 albedo : source_color = vec3(0.5);
uniform float rough = 0.8;
uniform float metal = 0.0;
%s
%s
void fragment() {
	vec3 c = vcell();
	ALBEDO = albedo * (0.88 + 0.22 * h31(c)) * (1.0 - 0.3 * grid_line(1.0, 0.05));
	ROUGHNESS = rough;
	METALLIC = metal;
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

## Tiles `size` metres across (a whole number of voxels).
static func tiles(c := Color(0.62, 0.64, 0.6), size := 0.2, broken := 0.06) -> ShaderMaterial:
	var m := _shader(TILE)
	m.set_shader_parameter("tile", c)
	m.set_shader_parameter("tile_cells", float(roundi(size * 10.0)))
	m.set_shader_parameter("broken", broken)
	return m

static func water(flow: Vector2) -> ShaderMaterial:
	var m := _shader(WATER)
	m.set_shader_parameter("flow", flow)
	return m

## A plain voxel material: one colour, each cube slightly different, cube edges drawn.
static func plain(c: Color, rough := 0.8, metal := 0.0) -> ShaderMaterial:
	var m := _shader(PLAIN)
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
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
