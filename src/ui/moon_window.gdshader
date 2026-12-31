shader_type canvas_item;
#include "res://src/ui/moon_wind.gdshaderinc"
uniform float clock;
uniform bool pixel;
varying vec4 tint;
void vertex(){tint=COLOR;}
void fragment(){
 vec2 grid=vec2(320.,180.);
 vec2 p=wind_uv(pixel?(floor(UV*grid)+.5)/grid:UV,clock);
 if(pixel){p=(floor(p*grid)+.5)/grid;}
 vec3 col=moonlight(texture(TEXTURE,p).rgb,p,clock);
 col=plum_fall(col,pixel?(floor(UV*grid)+.5)/grid:UV,clock);
 if(pixel){col=floor(col*31.+.5)/31.;}
 COLOR=vec4(col,1.)*tint;
}
