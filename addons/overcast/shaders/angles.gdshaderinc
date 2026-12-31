#ifndef OVERCAST_ANGLES_GDSHADERINC
#define OVERCAST_ANGLES_GDSHADERINC
// Angles for looking up a panorama, where a shader's own would cost a headset a millisecond: for
// OVERCAST_AHEAD, within 0.0002 radians, a fifteenth of a panorama's texel. Elsewhere exact.

// atan(y, x), the angle all the way round.
float overcast_atan(float y, float x) {
#ifdef OVERCAST_AHEAD
	float a = min(abs(x), abs(y)) / max(max(abs(x), abs(y)), 1e-9);
	float s = a * a;
	float r = ((-0.0464964749 * s + 0.15931422) * s - 0.327622764) * s * a + a;
	r = abs(y) > abs(x) ? PI * 0.5 - r : r;
	r = x < 0.0 ? PI - r : r;
	return y < 0.0 ? -r : r;
#else
	return atan(y, x);
#endif
}

// asin(x), x held to -1 to 1.
float overcast_asin(float x) {
#ifdef OVERCAST_AHEAD
	float a = min(abs(x), 1.0);
	float r = PI * 0.5 - sqrt(1.0 - a) * (1.5707288 + a * (-0.2121144 + a * (0.0742610 - 0.0187293 * a)));
	return x < 0.0 ? -r : r;
#else
	return asin(clamp(x, -1.0, 1.0));
#endif
}
#endif
