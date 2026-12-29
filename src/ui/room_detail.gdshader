shader_type canvas_item;
uniform float amount = 0.26;
varying vec4 tint;
void vertex(){tint=COLOR;}
void fragment(){
 vec2 d=TEXTURE_PIXEL_SIZE;
 vec4 original=texture(TEXTURE,UV);
 vec3 n=texture(TEXTURE,UV+vec2(d.x,0.)).rgb+texture(TEXTURE,UV-vec2(d.x,0.)).rgb+texture(TEXTURE,UV+vec2(0.,d.y)).rgb+texture(TEXTURE,UV-vec2(0.,d.y)).rgb;
 vec3 detail=clamp(original.rgb*4.-n,vec3(-.18),vec3(.18));
 COLOR=vec4(clamp(original.rgb+amount*detail,0.,1.),original.a)*tint;
}
