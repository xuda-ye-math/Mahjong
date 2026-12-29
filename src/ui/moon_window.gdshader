shader_type canvas_item;
#include "res://src/ui/moon_wind.gdshaderinc"
uniform float clock;
uniform bool pixel;
varying vec4 tint;
void vertex(){tint=COLOR;}
void fragment(){
 vec2 p=wind_uv(UV,clock);
 vec2 grid=vec2(640.,360.);
 if(pixel){p=(floor(p*grid)+.5)/grid;}
 vec3 col=moonlight(texture(TEXTURE,p).rgb,p,clock);
 col=plum_fall(col,pixel?(floor(UV*grid)+.5)/grid:UV,clock);
 if(pixel){col=floor(col*47.+.5)/47.;}
 COLOR=vec4(col,1.)*tint;
}
