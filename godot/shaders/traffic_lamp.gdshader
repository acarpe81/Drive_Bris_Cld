// The lamps of everyday cars. Each car sets its own colour, brighter than white when lit.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

#include "crumple.gdshaderinc"

varying float whole;

void vertex() {
	whole = 1.0;
	if (INSTANCE_CUSTOM.x > 0.5) {
		vec4 by = crumple_at(VERTEX, INSTANCE_CUSTOM.x);
		VERTEX += by.xyz;
		whole = 1.0 - smoothstep(0.08, 0.14, length(by.xyz));
	}
}

void fragment() {
	ALBEDO = vec3(0.02);
	EMISSION = COLOR.rgb * whole;
	ROUGHNESS = 0.2;
}
