shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// Many stones in one mesh (RockFactory.merge): a field wall is one draw, not one per stone.
#define ROCK_MERGED
#include "res://shaders/rock_common.gdshaderinc"
