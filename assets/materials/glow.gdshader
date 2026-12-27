shader_type spatial;
// Self-lit parts (bulbs, embers, lamp panes): the vertex colour is the light colour.
render_mode unshaded, shadows_disabled;
uniform float energy = 1.5;

void fragment() {
	ALBEDO = COLOR.rgb * energy;
}
