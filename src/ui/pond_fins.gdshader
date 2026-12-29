shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float phase;
uniform float effort;
uniform float bend;
uniform vec3 pigment : source_color;
uniform float variety;
void vertex(){
 float t=UV.x;
 float s=sign(VERTEX.z);
 if(UV2.x>.5){
  VERTEX.y+=t*.041*sin(phase*.83-2.7*t+s*.45);
  VERTEX.x+=t*.041*cos(phase*.83-2.*t);
 }else{
  VERTEX.z+=s*pow(t,2.)*.044*sin(phase*.62-2.1*t+UV.y*1.4);
  VERTEX.y+=pow(t,1.6)*.066*sin(phase*.68-3.9*t+s*.7);
 }
 float w=smoothstep(-.18,.83,VERTEX.x);
 VERTEX.z+=w*(sin(phase-5.9*VERTEX.x)*effort+bend*w*.21);
}
void fragment(){
 float t=UV.x;
 float ray=pow(.5+.5*cos((UV.y*8.+.15*sin(4.*t+UV.y*6.))*6.283185),6.);
 float hem=smoothstep(.88,1.,t);
 vec3 pearl=vec3(1.,.92,.79);
 vec3 tint=mix(pigment,pearl,clamp(.14+.59*t+.18*ray+.25*hem,0.,1.));
 ALBEDO=mix(tint,vec3(.06,.42,.4),.105);
 ALPHA=clamp(.85-.61*t+.15*ray+.16*hem,.1,.95);
}
