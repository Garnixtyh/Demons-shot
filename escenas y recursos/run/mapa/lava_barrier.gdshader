shader_type canvas_item;
// Barrera de lava: mismo líquido pixelado de los corazones (heart_liquid.gdshader), pero en un
// rectángulo grande y llenando DESDE ARRIBA hasta `level_px` (píxeles desde el borde superior del rect).

uniform float level_px = 0.0;
uniform vec2 rect_size = vec2(1000.0, 1000.0);
uniform float pixel = 8.0;

uniform vec4 liquid_color : source_color = vec4(1.0, 0.25, 0.0, 0.92);
uniform vec4 surface_color : source_color = vec4(1.0, 0.75, 0.3, 1.0);

uniform float wave_amp = 14.0;
uniform float wave_freq = 0.012;
uniform float wave_speed = 3.0;

void fragment() {
	vec2 p = UV * rect_size;
	float px = floor(p.x / pixel) * pixel;
	float wave = sin(px * wave_freq + TIME * wave_speed) * wave_amp
			+ sin(px * wave_freq * 2.3 - TIME * wave_speed * 1.4) * wave_amp * 0.5;
	float level = floor((level_px + wave) / pixel) * pixel;
	float inside = step(p.y, level);
	// Última fila (el borde inferior de la lava) más clara
	float surface_row = inside - step(p.y, level - pixel);
	COLOR = vec4(mix(liquid_color.rgb, surface_color.rgb, surface_row), liquid_color.a * inside);
}
