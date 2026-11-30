shader_type canvas_item;
// Phase 8 flow line (ADR 0005). The animation phase is a uniform set from script by AnimClock; this shader never reads the
// engine clock, so tests and screenshots are repeatable. The Line2D must have a texture and texture_mode STRETCH so that
// UV.x runs 0..1 along the line and UV.y 0..1 across it (ENG-GODOT-034).
//
// state: 0 ok, 1 overload, 2 dead, 3 leak (drawn like ok; the drip icon is a FlowMap node), 4 isolated.
// speed_k: signed whole dash periods travelled per loop (phase 0..1); its sign is the direction, 0 means no flow. The script turns
// speed and phase into `offset` so that a change of speed does not make the dashes jump.
// still: reduced motion. A solid line with direction chevrons instead of moving dashes (shape carries the meaning).

uniform float phase = 0.0;                // the clock phase (kept for readers; the dash position is `offset`)
uniform float offset = 0.0;               // dash pattern shift in periods, advanced by script from speed and phase
uniform float speed_k = 0.0;
uniform int state = 0;
uniform bool still = false;
uniform float len_px = 100.0;
uniform float width_px = 6.0;
uniform float period_px = 16.0;
uniform float chevron_px = 24.0;
uniform float base_alpha = 0.28;
uniform vec4 color : source_color = vec4(0.95, 0.65, 0.48, 1.0);
uniform vec4 alert_color : source_color = vec4(0.88, 0.19, 0.23, 1.0);
uniform vec4 hatch_color : source_color = vec4(0.96, 0.75, 0.29, 1.0);
uniform vec4 dim_color : source_color = vec4(0.35, 0.31, 0.42, 1.0);
uniform vec4 isolated_color : source_color = vec4(0.72, 0.60, 0.84, 1.0);

// A ">" mark pointing along the flow, one per chevron_px: 45 degree arms that span the width of the line, about 2 px thick.
float chevron(float along, float across, float dir) {
	float u = fract(along / chevron_px);
	if (dir < 0.0) {
		u = 1.0 - u;
	}
	float half_w = max(width_px * 0.5, 2.0);
	float px = (u - 0.5) * chevron_px;
	float tip = (1.0 - abs(across)) * half_w - half_w * 0.5;
	return 1.0 - smoothstep(1.0, 1.9, abs(px - tip));
}

void fragment() {
	float along = UV.x * len_px;
	float across = (UV.y - 0.5) * 2.0;
	vec3 rgb = color.rgb;
	float a = 1.0;
	if (state == 2) {
		// dead: hollow outline, no flow
		float edge = clamp(4.0 / max(width_px, 4.0), 0.0, 1.0);
		a = step(1.0 - edge, abs(across));
		rgb = dim_color.rgb;
	} else if (state == 4) {
		// isolated: dotted lavender, no flow
		a = step(0.5, fract(along / 8.0)) * step(abs(across), 0.45);
		rgb = isolated_color.rgb;
	} else {
		bool over = (state == 1);
		float flowing = (speed_k != 0.0) ? 1.0 : 0.0;
		if (over) {
			rgb = alert_color.rgb;
		}
		float quiet = over ? 0.55 : base_alpha;
		if (still) {
			a = mix(quiet, 1.0, flowing);
		} else {
			float pos = along / period_px - offset;
			a = mix(quiet, 1.0, step(0.5, fract(pos)) * flowing);
		}
		if (over) {
			// overload: amber hatching across the red line
			float h = step(0.72, fract((along + across * width_px * 0.5) / 6.0));
			rgb = mix(rgb, hatch_color.rgb, h * 0.9);
		}
		if (still && flowing > 0.0) {
			rgb = mix(rgb, vec3(0.0), 0.85 * chevron(along, across, sign(speed_k)));
		}
	}
	COLOR = vec4(rgb, a * color.a);
}
