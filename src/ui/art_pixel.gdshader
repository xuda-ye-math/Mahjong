shader_type canvas_item;
varying vec4 tint;
void vertex(){tint=COLOR;}
void fragment(){
 vec2 grid=vec2(640.,360.);
 vec4 sample_color=texture(TEXTURE,(floor(UV*grid)+.5)/grid);
 COLOR=vec4(floor(sample_color.rgb*47.+.5)/47.,sample_color.a)*tint;
}
