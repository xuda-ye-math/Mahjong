shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D wood : source_color, filter_nearest, repeat_enable;
varying vec3 local_pos;
void vertex(){local_pos=VERTEX;}
void fragment(){
 vec2 q=abs(local_pos.xz);
 float bevel=min(q.x,q.y);
 vec3 grain=texture(wood,UV).rgb*COLOR.rgb;
 vec3 walnut=grain*vec3(.64,.73,.87);
 float cap=step(4.78,bevel)*step(.22,local_pos.y);
 float trim=step(4.69,bevel)*step(bevel,4.73)*step(.24,local_pos.y);
 vec3 brass=vec3(.44,.30,.16)+grain*.33+step(.323,local_pos.y)*vec3(.20,.18,.11);
 ALBEDO=mix(walnut,brass,max(cap,trim));
}
