shader_type canvas_item;

// Subtle retro 32-bit cyber-arcade scanline sheen & dark corner vignette.
uniform float scanline_strength : hint_range(0.0, 0.25) = 0.055;
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.22;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv * 2.0 - 1.0;
	float dist = dot(centered, centered);
	float vig = clamp(dist * vignette_strength, 0.0, 0.55);

	float line = mod(floor(FRAGCOORD.y), 3.0);
	float scan = (line < 1.0) ? scanline_strength : 0.0;

	float alpha = clamp(vig + scan, 0.0, 0.6);
	COLOR = vec4(0.01, 0.04, 0.07, alpha);
}
