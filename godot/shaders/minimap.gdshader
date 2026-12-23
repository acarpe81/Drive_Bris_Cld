// A round piece of the map, turned so that the way the player faces is up.
shader_type canvas_item;

uniform sampler2D plan : filter_linear_mipmap;
uniform vec4 bounds; // x and z of two corners of the map
uniform vec2 middle;
uniform float heading = 0.0;
uniform float reach = 130.0; // metres from the middle to the edge

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float c = cos(heading);
	float s = sin(heading);
	vec2 at = middle + vec2(p.x * c + p.y * s, -p.x * s + p.y * c) * reach;
	vec2 place = (at - bounds.xy) / (bounds.zw - bounds.xy);
	vec3 colour = texture(plan, place).rgb;
	if (any(lessThan(place, vec2(0.0))) || any(greaterThan(place, vec2(1.0)))) colour = vec3(0.1, 0.12, 0.11);
	float edge = length(p);
	float soft = fwidth(edge);
	colour = mix(colour, vec3(0.063, 0.094, 0.118), smoothstep(0.965 - soft, 0.965, edge));
	COLOR = vec4(colour, 0.94 * (1.0 - smoothstep(1.0 - soft, 1.0, edge)));
}
