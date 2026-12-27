shader_type spatial;
// Painted-vector towers (ADR-0045): the tower's own texture, brightened and a
// little more saturated, under the same soft banded sun light as the painted
// scenery, so 3D towers sit in the painted world without losing their detail.
render_mode specular_disabled;

#include "res://src/shaders/painted_surface.gdshaderinc"

// PBR relief (ADR-0046), laid on in the part's own space so it turns with it;
// 0 = flat. `metal` and `roughness` come from the model's own material.
uniform sampler2D surface : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float relief = 0.0;
uniform float surface_px = 46.0; // size of one tile
uniform float metal = 0.0;
uniform float roughness = 1.0;
uniform vec3 sky_color : source_color = vec3(0.72, 0.82, 0.95);

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float brighten = 1.07;
uniform float saturation = 1.08;
// Glowing parts (crystals, fires) keep their emission from the source material.
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, hint_default_white;

varying vec3 part_pos;
varying vec3 part_n;
varying float surface_rough;
varying vec3 surface_f0;

void vertex() {
	part_pos = VERTEX * length(MODEL_MATRIX[0].xyz);
	part_n = NORMAL;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation) * brighten;
	surface_rough = roughness;
	vec3 world_up = vec3(0.0, 1.0, 0.0);
	if (relief > 0.0) {
		vec2 rough_cavity;
		vec3 n = triplanar_surface(surface, part_pos / surface_px, normalize(part_n), relief, rough_cavity);
		NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * n, 0.0)).xyz);
		surface_rough = clamp(roughness * (0.55 + 0.75 * rough_cavity.x), 0.08, 1.0);
		c *= mix(1.0, rough_cavity.y, 0.5);
	}
	surface_f0 = mix(vec3(0.04), c, metal);
	// Metal mirrors the sky: bright where it faces up, dark underneath.
	float up = dot(reflect(-VIEW, NORMAL), (VIEW_MATRIX * vec4(world_up, 0.0)).xyz);
	vec3 sheen = c * sky_color * smoothstep(-0.2, 0.9, up);
	c = mix(c, c * 0.62 + sheen * 0.5, metal);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = emission_color * texture(emission_tex, UV).rgb * emission_energy;
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		float bands = 0.48 + smoothstep(0.05, 0.2, d) * 0.28 + smoothstep(0.5, 0.65, d) * 0.24;
		DIFFUSE_LIGHT += bands * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	}
	SPECULAR_LIGHT += ggx_highlight(NORMAL, VIEW, LIGHT, surface_rough, surface_f0) * ATTENUATION * LIGHT_COLOR;
}
