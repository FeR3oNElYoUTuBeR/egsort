shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform float sat : hint_range(0.0, 1.0) = 0.0;
uniform float floor_k : hint_range(0.0, 1.0) = 0.12;
uniform float gain : hint_range(0.0, 2.0) = 1.25;
uniform float keep_chroma : hint_range(0.0, 1.0) = 0.85;
uniform float mult : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	// the uniform takes the tint, but warm pixels (skin, gold kit) and dark pixels
	// (boots, rifle, eyes) keep their own colour so the model stays readable
	// only the cloth changes colour: a pixel counts as cloth when green leads
	float cloth = smoothstep(0.02, 0.22, c.g - max(c.r, c.b));
	vec3 uni = tint.rgb * clamp(0.30 + 1.25 * l, 0.0, 1.55);
	ALBEDO = mix(mix(c, uni, cloth * keep_chroma), c * tint.rgb, mult);
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
}
