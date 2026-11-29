shader_type canvas_item;
// Phase 8 reaction chamber (ADR 0005): a dark disc with a rim that glows and pulses by intensity. The animation phase is a uniform
// set from script by AnimClock; this shader never reads the engine clock, so a screenshot at a held phase is repeatable.
// intensity 0 draws the cold disc (dim rim, no halo); pulse_k whole pulses per loop; flicker 0..1 stepped noise (misalignment or
// injector fault); spread scales the halo (a lost core whites out the view); tint is the halo colour.

uniform float intensity = 0.0;
uniform float phase = 0.0;
uniform int pulse_k = 2;
uniform float flicker = 0.0;
uniform float spread = 1.0;
uniform vec4 tint : source_color = vec4(0.96, 0.75, 0.29, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform vec4 rim_color : source_color = vec4(0.35, 0.31, 0.42, 1.0);
uniform vec4 dark_color : source_color = vec4(0.05, 0.04, 0.07, 1.0);

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float pulse = 0.5 + 0.5 * sin(6.2831853 * float(pulse_k) * phase);
	float slot = floor(phase * 24.0);                      // stepped noise: 24 steps per loop
	float fl = 1.0 - flicker * hash(slot);
	float glow = intensity * mix(0.78, 1.0, pulse) * fl;
	float disc = 0.26;
	float inside = 1.0 - smoothstep(disc - 0.015, disc, r);
	float rim = smoothstep(disc - 0.045, disc - 0.02, r) * (1.0 - smoothstep(disc, disc + 0.02, r));
	// core disc: dark when cold, bright and hot towards the centre when running
	float centre = pow(1.0 - clamp(r / disc, 0.0, 1.0), 1.6);
	vec3 fill = mix(dark_color.rgb, mix(tint.rgb, core_color.rgb, centre), clamp(glow, 0.0, 1.0));
	// halo outside the disc
	float h = exp(-max(r - disc, 0.0) * 3.6 / max(spread, 0.1)) * (1.0 - smoothstep(0.7, 1.0, r));
	float halo = h * glow * 1.1 * (1.0 - inside);
	// composite the three layers into one non-premultiplied colour
	float a_in = inside;
	float a_rim = clamp(rim, 0.0, 1.0);
	float a_halo = clamp(halo, 0.0, 1.0);
	float a = clamp(a_in + a_rim + a_halo, 0.0, 1.0);
	vec3 sum = fill * a_in + rim_color.rgb * a_rim + tint.rgb * a_halo;
	COLOR = vec4(sum / max(a_in + a_rim + a_halo, 0.001), a);
}
