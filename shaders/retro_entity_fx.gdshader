shader_type canvas_item;

// Retro 32-bit entity shader: crisp white hit-flash, animated pixel burn flicker,
// icy frost rim on chill, and crystalline freeze overlay.
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float burn_amount : hint_range(0.0, 1.0) = 0.0;
uniform float chill_amount : hint_range(0.0, 1.0) = 0.0;
uniform float freeze_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec4 col = tex * COLOR;

	if (tex.a > 0.05) {
		// Burn: crisp stepped pixel fire flicker
		if (burn_amount > 0.01) {
			float flicker = step(0.45, fract(sin(floor(UV.y * 24.0) * 12.9898 + floor(TIME * 12.0) * 78.233) * 43758.5453));
			vec3 fire_tint = mix(vec3(1.0, 0.42, 0.12), vec3(1.0, 0.85, 0.28), flicker);
			col.rgb = mix(col.rgb, fire_tint, burn_amount * (0.28 + 0.18 * flicker));
		}

		// Chill: icy cyan frost glaze
		if (chill_amount > 0.01) {
			vec3 frost = vec3(0.45, 0.88, 1.0);
			col.rgb = mix(col.rgb, frost, chill_amount * 0.34);
		}

		// Freeze: crystalline 32-bit ice block facets
		if (freeze_amount > 0.01) {
			float facet = step(0.5, fract((floor(UV.x * 16.0) + floor(UV.y * 16.0)) * 0.25));
			vec3 ice_col = mix(vec3(0.55, 0.92, 1.0), vec3(0.92, 0.99, 1.0), facet);
			col.rgb = mix(col.rgb, ice_col, freeze_amount * 0.62);
		}

		// Hit flash: crisp full-bright arcade impact flash
		if (flash_amount > 0.01) {
			col.rgb = mix(col.rgb, flash_color.rgb, flash_amount);
		}
	}

	COLOR = col;
}
