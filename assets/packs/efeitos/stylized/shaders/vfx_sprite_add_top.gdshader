shader_type spatial;
// Additive sprite drawn on top of everything (impact flashes that must never be cut by the ground).
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

#include "vfx_sprite.gdshaderinc"
