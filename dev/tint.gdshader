shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform float sat : hint_range(0.0, 1.0) = 0.0;
uniform float floor_k : hint_range(0.0, 1.0) = 0.25;
uniform float gain : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float k = mix(l, c.r, sat);
	ALBEDO = tint.rgb * clamp(floor_k + gain * k, 0.0, 1.6);
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
}
