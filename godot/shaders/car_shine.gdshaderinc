// Lamps mirrored in lacquer and glass as small bright spots. Left to itself, a street lamp overhead or a blue
// light on the roof burns out half the bonnet.
void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += facing * ATTENUATION * LIGHT_COLOR / PI;
	float mirror = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
	vec3 power = LIGHT_COLOR * ATTENUATION * SPECULAR_AMOUNT * step(0.001, facing);
	float spot = pow(mirror, 2500.0) + 0.05 * pow(mirror, 160.0);
	SPECULAR_LIGHT += spot * 2.2 * power / (1.0 + max(power.r, max(power.g, power.b)));
}
