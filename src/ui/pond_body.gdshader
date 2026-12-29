shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float phase;
uniform float effort;
uniform float bend;
uniform vec3 pigment : source_color;
uniform float variety;
varying vec3 p;
void vertex(){
 p=VERTEX;
 float w=smoothstep(-.18,.83,VERTEX.x);
 VERTEX.z+=w*(sin(phase-5.9*VERTEX.x)*effort+bend*w*.21);
}
void fragment(){
 vec3 n=normalize(vec3((p.x+.12)*2.4,p.y*8.6,p.z*7.9));
 float t=UV.x;
 float v=UV.y;
 vec2 a=vec2(t*11.,v*16.);
 a.x+=.5*mod(floor(a.y),2.);
 float scale_edge=smoothstep(.34,.49,length(fract(a)-.5))*smoothstep(.17,.35,t)*(1.-smoothstep(.69,.93,t));
 float d=sin(p.x*16.+variety*3.+.6*sin(p.z*31.))+.66*cos(15.*p.z-7.*p.x+variety);
 float ivory=0.;
 if(variety>.5 && variety<1.5){ivory=smoothstep(.4,.74,d);}
 if(variety>1.5 && variety<2.5){ivory=smoothstep(-.64,-.37,d);}
 if(variety>2.5){ivory=.36*smoothstep(.0,.9,d);}
 vec3 c=mix(pigment,vec3(.99,.921,.80),ivory);
 c*=.66+.30*max(0.,dot(n,normalize(vec3(-.45,.88,.21))));
 c+=vec3(.105,.072,.025)*scale_edge;
 float sheen=pow(max(0.,dot(n,normalize(vec3(-.28,.94,-.25)))),13.);
 c+=sheen*vec3(.22,.175,.127);
 c*=1.-.15*exp(-abs(t-.24+.033*cos(6.283*v))*115.);
 vec3 world_n=normalize(mat3(MODEL_MATRIX)*n);
 float glint=pow(max(0.,dot(world_n,normalize(vec3(-.38,.86,.34)))),21.);
 c+=vec3(.32,.27,.16)*glint*(.48+.52*scale_edge);
 ALBEDO=mix(c,vec3(.025,.29,.31),.065);
}
