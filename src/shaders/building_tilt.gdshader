shader_type canvas_item;
// Pitches a town building's flat art toward the viewer about its base line, in real
// perspective (top comes closer: wider, and foreshortened). Same maths as
// TownBuildingView.tilt_point(), run backwards per pixel. All sizes in local px.

uniform vec2 fit_pos;
uniform vec2 fit_size;
uniform vec2 pivot;        // middle of the base line
uniform float angle = 0.0; // radians
uniform float eye = 500.0; // viewer's distance

varying vec2 at;

void vertex() {
	// Room for the parts that lean out past the picture's own rect.
	VERTEX = fit_pos + (UV * 2.0 - 0.5) * fit_size;
	at = VERTEX;
}

void fragment() {
	float up = pivot.y - at.y;
	float height = up * eye / (cos(angle) * eye + up * sin(angle));
	float nearer = eye / (eye - height * sin(angle));
	vec2 uv = (vec2(pivot.x + (at.x - pivot.x) / nearer, pivot.y - height) - fit_pos) / fit_size;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	COLOR = texture(TEXTURE, uv) * vec4(1.0, 1.0, 1.0, inside);
}
