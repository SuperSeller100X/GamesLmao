shader_type sky;
render_mode use_debanding;

uniform float day_factor : hint_range(0.0, 1.0) = 0.75;
uniform vec3 sun_direction = vec3(-0.35, 0.72, -0.45);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float clouds(vec2 p) {
	float n = value_noise(p) * 0.52;
	n += value_noise(p * 2.03 + vec2(7.1, 3.4)) * 0.28;
	n += value_noise(p * 4.11 - vec2(2.8, 8.2)) * 0.14;
	n += value_noise(p * 8.3 + vec2(11.0, 4.0)) * 0.06;
	return n;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float elevation = clamp(direction.y * 0.5 + 0.5, 0.0, 1.0);
	float day = clamp(day_factor, 0.0, 1.0);
	vec3 day_horizon = vec3(0.72, 0.79, 0.79);
	vec3 day_zenith = vec3(0.19, 0.37, 0.52);
	vec3 night_horizon = vec3(0.035, 0.060, 0.085);
	vec3 night_zenith = vec3(0.008, 0.018, 0.043);
	float sky_curve = smoothstep(0.04, 0.86, elevation);
	vec3 sky_color = mix(mix(night_horizon, night_zenith, sky_curve), mix(day_horizon, day_zenith, sky_curve), day);

	float horizon_fade = smoothstep(-0.12, 0.11, direction.y);
	vec2 cloud_uv = direction.xz / max(direction.y + 0.34, 0.09);
	cloud_uv = cloud_uv * 0.72 + vec2(TIME * 0.0034, TIME * 0.0012);
	float cloud_field = clouds(cloud_uv);
	float cloud_cover = smoothstep(0.53, 0.72, cloud_field) * horizon_fade;
	float cloud_light = 0.42 + day * 0.58;
	vec3 cloud_color = mix(vec3(0.16, 0.20, 0.28), vec3(0.92, 0.91, 0.84), cloud_light);
	float warm_horizon = (1.0 - smoothstep(0.0, 0.36, abs(direction.y))) * (1.0 - abs(day - 0.48) * 1.6);
	cloud_color = mix(cloud_color, vec3(0.96, 0.52, 0.29), clamp(warm_horizon, 0.0, 0.42));
	sky_color = mix(sky_color, cloud_color, cloud_cover * 0.84);

	float sun_alignment = max(dot(direction, normalize(sun_direction)), 0.0);
	float sun_disc = smoothstep(0.99945, 0.99982, sun_alignment) * day;
	float sun_halo = pow(sun_alignment, 32.0) * 0.25 * day;
	sky_color += vec3(1.0, 0.72, 0.43) * (sun_disc * 2.2 + sun_halo);

	float star_noise = hash21(floor(direction.xz * 820.0 + vec2(direction.y * 37.0)));
	float stars = step(0.9978, star_noise) * (1.0 - smoothstep(0.02, 0.20, day)) * smoothstep(-0.02, 0.18, direction.y);
	sky_color += vec3(0.55, 0.68, 0.88) * stars * 0.75;
	COLOR = sky_color;
}
