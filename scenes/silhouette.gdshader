shader_type spatial;
// One flat color, only where something is in front of it. What can be seen anyway stays as it is.
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
// Closer than this is the player's own pistol, which nobody should shine through.
const float OWN_HANDS = 1.0;
// Someone's arm in front of their own body doesn't count as cover.
const float OWN_BODY = 0.35;

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float seen_at = -seen.z / seen.w;
	if (seen_at < OWN_HANDS || seen_at > -VERTEX.z - OWN_BODY) {
		discard;
	}
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
