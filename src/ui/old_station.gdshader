shader_type spatial;
render_mode unshaded,cull_disabled;
varying vec3 world_p;
uniform int layer=0;
uniform vec3 head;
uniform vec3 engine;
uniform vec3 wagon_a;
uniform vec3 wagon_b;
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
void fragment(){
 vec2 p=world_p.xz;
 float dust=hash(floor(p*92.));
 float chips=hash(floor(p*25.));
 float light_patch=.79+.14*sin(p.x*1.27+p.y*.6)+.065*cos(p.y*4.);
 float lamp=exp(-length(p-head.xz)*3.5);
 float shadow=1.-.43*exp(-4.*length(p-vec2(-5.23,-3.32)))-.43*exp(-4.*length(p-vec2(5.23,1.83)));
 float gap=min(distance(p,engine.xz),min(distance(p,wagon_a.xz),distance(p,wagon_b.xz)));
 shadow*=.42+.58*smoothstep(.04,.41,gap);
 vec3 c=vec3(.15,.132,.13);
 if(layer==0){
  float q=abs(UV.y-.5);
  c+=vec3(.115,.10,.08)*(dust*.56+chips*.74);
  c*=.65+.35*smoothstep(.0,.08,world_p.y+.07);
 }else if(layer==1){
  float wear=sin(47.*UV.y+2.*sin(UV.x*5.))* .042+.061*dust;
  c=mix(vec3(.24,.13,.085),vec3(.57,.364,.19),.34+.34*chips)+wear;
  c*=.63+.37*abs(NORMAL.z);
 }else if(layer==2){
  c=mix(vec3(.26,.167,.118),vec3(.71,.58,.41),smoothstep(.052,.065,world_p.y));
  c+=.08*dust+.06*sin(p.x*5.+p.y*3.);
 }else{c=vec3(.18,.13,.094)+.08*dust;}
 ALBEDO=c*light_patch*shadow+vec3(.48,.238,.057)*lamp;
}
