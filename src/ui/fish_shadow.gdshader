shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform vec3 swim;
void fragment(){
 vec2 p=(UV-.5)*vec2(1.65,.73);
 float w=smoothstep(-.18,.83,p.x);
 p.y-=w*(sin(swim.x-5.9*p.x)*.085+clamp(swim.z*.6,-1.,1.)*w*.21);
 float blur=.045+.24*swim.y;
 vec2 body=(p+vec2(.055,0.))/vec2(.31+blur,.123+blur);
 vec2 tail=(p-vec2(.435,0.))/vec2(.19+blur,.088+blur);
 ALBEDO=vec3(.003,.024,.043);
 ALPHA=(.51-.65*swim.y)*max(exp(-1.55*dot(body,body)),.53*exp(-1.85*dot(tail,tail)));
}
