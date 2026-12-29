shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float age=0.;
uniform int kind=0;
uniform bool pixel=false;
float boxdist(vec2 p){
 vec2 q=abs(p)-vec2(.17,.25);
 return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-.04;
}
float crest(vec2 p){
 float rough=.011*sin(68.*p.x+sin(p.y*31.))+.012*sin(55.*p.y+sin(p.x*29.));
 float d=boxdist(p)+rough;
 return exp(-pow(abs(d-.031)*24.,2.))*(.82+.18*cos(44.*(p.x+p.y)));
}
void vertex(){
 if(kind==3){
  VERTEX.y+=.067*crest(VERTEX.xz)*smoothstep(0.,.07,age)*(1.-smoothstep(.35,1.15,age));
 }
}
float ring(float d,float w){return 1.-smoothstep(w*.25,w,abs(d));}
void fragment(){
 vec2 p=(UV-.5)*2.4;
 if(pixel){p=(floor(p*56.)+.5)/56.;}
 float r=length(p);
 float a=atan(p.y,p.x+.00001);
 float t=age;
 float fade=1.-smoothstep(.06,.53,t);
 float alpha=0.;
 vec3 c=vec3(1.,.77,.46);
 if(kind==3){
  float h=crest(p);
  float d=boxdist(p);
  float f=1.-smoothstep(.42,1.18,t);
  c=mix(vec3(.31,.48,.69),vec3(.95,.98,1.),smoothstep(.0,.048,d)+.1*sin(80.*p.x));
  alpha=(.91*h+.29*ring(d-.05,.126))*f*smoothstep(0.,.042,t);
 }else if(kind==4){
  float radius=.26+.82*(1.-exp(-3.25*t));
  float wave=r-radius+.008*sin(8.*a+9.*t);
  c=vec3(.62,.94,.96);
  alpha=(.66*ring(wave,.022)+.32*ring(wave+.16,.017)+.13*ring(wave+.052,.041))*(1.-smoothstep(.04,.76,t))*(.77+.23*sin(3.*a));
 }else if(kind==5){
  c=vec3(1.,.63,.74);
  alpha=.44*fade*ring(r-.35-.34*t-.044*cos(5.*a),.034);
 }else if(kind==6){
  c=vec3(.98,.91,.7);
  alpha=.69*fade*ring(r-.37-.37*t,.065)*pow(abs(cos(6.*a)),14.);
 }else if(kind==7){
  c=vec3(1.,.55,.1);
  alpha=.76*fade*ring(r-.27-.91*t,.089)*pow(abs(sin(11.*a)),6.);
 }else if(kind==0){
  float groove=r-.37-.18*t;
  alpha=.52*fade*(ring(groove,.016)+ring(groove-.06,.012)+ring(groove-.12,.014))*smoothstep(.05,.75,sin(a*3.+t*6.));
 }else if(kind==1){
  c=vec3(.78,.87,.71);
  alpha=.42*fade*ring(boxdist(p)-.045-t*.35,.034)*smoothstep(-.35,.5,sin(9.*a+2.*t));
 }else{
  alpha=.67*fade*ring(r-.4-.24*t,.027)*smoothstep(.42,.98,cos(a-1.8-t));
 }
 ALBEDO=c;
 ALPHA=clamp(alpha,0.,1.);
}
