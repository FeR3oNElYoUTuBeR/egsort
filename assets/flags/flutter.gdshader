shader_type spatial;
render_mode cull_disabled, unshaded;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float t = 0.0;

void vertex() {
	// a cloth pinned at both edges and free in the middle: the wave is zero at the
	// pole and at the seam, so the flag never detaches from its pole
	float k = sin(3.14159 * UV.x);
	float w = sin(UV.x * 5.2 - t * 3.2) * 0.17 * k;
	VERTEX.z += w;
	VERTEX.y += sin(UV.x * 4.1 - t * 2.4) * 0.045 * k;
	// a slight billow toward the camera so the cloth is not a flat card
	VERTEX.z += 0.09 * k;
}

void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb;
}
