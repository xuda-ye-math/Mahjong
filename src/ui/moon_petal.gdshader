shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float depth_fade;
uniform float opacity;
uniform bool pixel;
void fragment(){
 vec2 q=UV*2.-1.;
 if(pixel){q=(floor(q*5.)+.5)/5.;}
 q.x*=1.32-.31*q.y;
 q.y+=.105*exp(-44.*q.x*q.x)*smoothstep(.35,.85,q.y);
 float radius=length(q);
 float a=1.-smoothstep(.83,.98,radius);
 vec3 tint=mix(vec3(.87,.64,.70),vec3(.98,.95,1.),smoothstep(-.9,.45,q.y));
 tint+=.045*exp(-abs(q.x)*13.);
 ALBEDO=mix(tint,vec3(.21,.42,.55),depth_fade);
 ALPHA=a*opacity;
}
