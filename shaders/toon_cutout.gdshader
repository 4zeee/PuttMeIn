// The toon look for leaves and anything else with holes cut in its texture.
shader_type spatial;
render_mode cull_disabled;

#define CUTOUT
#include "res://shaders/toon.gdshaderinc"
