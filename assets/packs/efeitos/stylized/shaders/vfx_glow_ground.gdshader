shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Procedural magic-circle ring set for a PlaneMesh lying on the ground (or standing, rotated):
// up to three thin concentric rings, a ring of tick marks, a dashed ring that turns the other
// way, and a soft inner glow. No textures except the color ramp.
#include "vfx_common.gdshaderinc"

group_uniforms Rings;
// radii of the three thin rings (0..1 of the plane half size); a radius <= 0 hides the ring
uniform vec3 ring_radius = vec3(0.96, 0.78, 0.5);
uniform vec3 ring_width = vec3(0.012, 0.008, 0.01);
uniform vec3 ring_gain = vec3(1.0, 0.7, 0.9);
group_uniforms Ticks;
uniform float tick_count = 48.0;
uniform vec2 tick_band = vec2(0.82, 0.9);
uniform float tick_width : hint_range(0.01, 0.9) = 0.28;
// every n-th tick is longer and brighter
uniform float tick_major = 6.0;
group_uniforms Dashes;
uniform float dash_count = 14.0;
uniform vec2 dash_band = vec2(0.6, 0.66);
uniform float dash_fill : hint_range(0.05, 0.95) = 0.55;
group_uniforms Motion;
uniform float spin_speed = 0.25;
// the ticks turn with spin_speed, the dashes counter to it
uniform float dash_spin_ratio = -1.6;
// a bright arc that chases around the outer ring
uniform float chase_strength : hint_range(0.0, 4.0) = 1.0;
uniform float chase_speed = 0.7;
group_uniforms Motifs;
// n-gon outline (3 = triangle...), optionally doubled and counter-rotated into a star (hexagram, octagram)
uniform float poly_sides = 0.0;
uniform float poly_radius : hint_range(0.05, 1.0) = 0.7;
uniform float poly_width : hint_range(0.005, 0.1) = 0.022;
uniform float poly_rot = 0.0;
uniform float poly_double : hint_range(0.0, 1.0) = 0.0;
uniform float poly_spin = 0.0;
// radial rays between two radii
uniform float ray_count = 0.0;
uniform vec2 ray_band = vec2(0.3, 0.55);
uniform float ray_width : hint_range(0.02, 0.4) = 0.1;
// break the first ring into arcs: gap_count segments, gap_fill = fraction that stays lit
uniform float gap_count = 0.0;
uniform float gap_fill : hint_range(0.1, 0.95) = 0.65;
group_uniforms Glow;
uniform float inner_glow : hint_range(0.0, 2.0) = 0.25;
uniform float inner_radius = 0.5;
group_uniforms Reveal;
// grow from the center to full size at the start of presence; the plane drawn by fade_in
uniform float reveal_radial : hint_range(0.0, 1.0) = 0.0;
group_uniforms Color;
uniform sampler2D ramp_tex : source_color, hint_default_white, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float emission : hint_range(0.0, 32.0) = 1.8;
uniform float alpha_scale : hint_range(0.0, 8.0) = 1.0;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
group_uniforms;

float vfx_line(float r, float c, float w) {
	float d = abs(r - c);
	float aa = fwidth(r) * 1.2 + 0.012;
	return 1.0 - smoothstep(max(w * 0.4 - aa, 0.0), w * 1.8 + aa, d);
}

float vfx_arc_band(float r, vec2 band) {
	float aa = fwidth(r) * 1.2 + 0.02;
	return smoothstep(band.x - aa, band.x + aa, r) * (1.0 - smoothstep(band.y - aa, band.y + aa, r));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x) / TAU + 0.5;
	float grow = mix(2.0, clamp(presence * 1.4, 0.0, 1.0) * 1.05, reveal_radial);
	float inside = 1.0 - smoothstep(grow - 0.04, grow, r);
	float v = 0.0;
	float gapm = 1.0;
	if (gap_count > 0.5) {
		float gg = fract(ang * gap_count + TIME * spin_speed * 0.5);
		gapm = 1.0 - smoothstep(gap_fill - 0.1, gap_fill + 0.1, gg);
	}
	v += ring_radius.x > 0.0 ? vfx_line(r, ring_radius.x, ring_width.x) * ring_gain.x * gapm : 0.0;
	v += ring_radius.y > 0.0 ? vfx_line(r, ring_radius.y, ring_width.y) * ring_gain.y : 0.0;
	v += ring_radius.z > 0.0 ? vfx_line(r, ring_radius.z, ring_width.z) * ring_gain.z : 0.0;
	// ticks
	float ta = fract(ang * tick_count + TIME * spin_speed * tick_count / TAU);
	float tick_id = floor(ang * tick_count + TIME * spin_speed * tick_count / TAU);
	float major = step(mod(tick_id, max(tick_major, 1.0)), 0.5);
	float tick = (1.0 - smoothstep(tick_width * 0.5 - 0.2, tick_width * 0.5 + 0.2, abs(ta - 0.5)));
	vec2 tb = vec2(tick_band.x, mix(tick_band.y - (tick_band.y - tick_band.x) * 0.45, tick_band.y, major));
	v += tick * vfx_arc_band(r, tb) * (0.55 + 0.6 * major);
	// dashes turning the other way
	float da = fract(ang * dash_count + TIME * spin_speed * dash_spin_ratio * dash_count / TAU);
	float dash = 1.0 - smoothstep(dash_fill - 0.14, dash_fill + 0.14, da);
	v += dash * vfx_arc_band(r, dash_band) * 0.8;
	// chasing arc on the outer ring
	float ch = pow(clamp(1.0 - abs(fract(ang - TIME * chase_speed) - 0.5) * 6.0, 0.0, 1.0), 3.0);
	v += ch * chase_strength * (vfx_line(r, ring_radius.x, ring_width.x * 3.2) + vfx_arc_band(r, tick_band) * 0.4);
	// polygon / star outline
	if (poly_sides > 2.5) {
		float sector = TAU / poly_sides;
		float a0 = ang * TAU + poly_rot + TIME * poly_spin;
		float apo = poly_radius * cos(sector * 0.5);
		float l0 = mod(a0, sector) - sector * 0.5;
		v += vfx_line(r * cos(l0), apo, poly_width) * 0.9;
		if (poly_double > 0.5) {
			float l1 = mod(a0 + sector * 0.5, sector) - sector * 0.5;
			v += vfx_line(r * cos(l1), apo, poly_width) * 0.9;
		}
	}
	if (ray_count > 0.5) {
		float rd = abs(fract(ang * ray_count + TIME * spin_speed * 0.3) - 0.5);
		v += (1.0 - smoothstep(0.0, ray_width, rd)) * vfx_arc_band(r, ray_band) * 0.8;
	}
	// soft inner glow
	v += inner_glow * pow(clamp(1.0 - r / max(inner_radius, 0.01), 0.0, 1.0), 2.0);
	v *= inside * (1.0 - smoothstep(0.98, 1.0, r));
	float heat = clamp(v * 0.5, 0.0, 1.0);
	ALBEDO = vfx_ramp(ramp_tex, heat) * tint.rgb * emission * (0.5 + v * 0.6);
	ALPHA = clamp(v * tint.a * alpha_scale * presence, 0.0, 1.0);
}
