shader_type canvas_item;
render_mode unshaded;

uniform float speed = 1.0;
void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float t = TIME * speed;
	vec2 p = (UV - vec2(.771, .401)) * vec2(1.7778, 1.);
	float r = length(p);
	float blue = smoothstep(.07,.36, art.g - art.r) * smoothstep(.26,.65,art.b);
	float violet = smoothstep(.09,.4, art.b - art.g);
	float current = pow(.5+.5*cos(r*39.0 - t*3.1), 5.);
	float flare = 1. - smoothstep(.0,.034,abs(fract(UV.x + .28*UV.y - t*.21)-.5));
	float flicker = .5+.25*sin(t*4.8)+.25*sin(t*3.7);
	art.rgb += blue * vec3(.24,.56,.45) * (current*.58 + flare*.74 + flicker*.19);
	art.rgb += violet * vec3(.24,.085,.34) * current * (.4+flicker*.6);
	COLOR = art;
}

