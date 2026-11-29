// Gold outline around a fish icon (rare fish, see Fishmove.gd `rare`). The picture is made one
// pixel bigger on every side so the outline also shows where the fish touches the icon's edge.
// The fish itself gets the node's colour (the underwater tint); the outline keeps its own bright
// colour and only fades in and out with the fish. It gently pulses so the fish is easy to spot.
shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(1.0, 0.84, 0.22, 1.0);
// Outline width in icon pixels.
uniform float width = 1.0;
// How strongly the outline pulses (0 = steady).
uniform float pulse = 0.25;

varying vec4 tint;

void vertex() {
	tint = COLOR;   // the node's modulate (fade in/out, underwater tint)
	vec2 grow = (UV * 2.0 - 1.0) * width;
	VERTEX += grow;
	UV += grow * TEXTURE_PIXEL_SIZE;
}

// 1 inside the icon, 0 in the added border around it.
float inside(vec2 uv) {
	return step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
}

void fragment() {
	vec4 own = texture(TEXTURE, UV) * inside(UV);
	vec2 px = TEXTURE_PIXEL_SIZE * width;
	vec2 o[8] = vec2[8](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y),
		px, -px, vec2(px.x, -px.y), vec2(-px.x, px.y));
	float near = 0.0;
	for (int i = 0; i < 8; i++) {
		vec2 uv = UV + o[i];
		near = max(near, texture(TEXTURE, uv).a * inside(uv));
	}
	float line_a = outline_color.a * near * (1.0 - pulse * (0.5 + 0.5 * sin(TIME * 4.0)));
	vec3 rgb = mix(outline_color.rgb, own.rgb * tint.rgb, own.a);
	COLOR = vec4(rgb, max(own.a, line_a) * tint.a);
}
