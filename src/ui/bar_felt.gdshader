shader_type spatial;
render_mode unshaded;
uniform sampler2D felt : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D foil : source_color,filter_linear_mipmap_anisotropic;
float pool(vec2 p){return exp(-dot(p,p));}
uniform vec3 dye = vec3(1.0);
uniform int theme_id=-1;
uniform float seconds=0.;
uniform float since=100.;
uniform vec2 contact=vec2(.5,.71);
float dash(float d,float w){return 1.-smoothstep(0.,w,abs(d));}
void fragment(){
 vec2 p=UV;
 if(theme_id==6){
  vec2 q=abs((p-.5)*11.16-vec2(0.,-.305))-vec2(4.11,3.805);
  float bed=length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-1.12;
  if(bed>.04){discard;}
 }
 float grain=texture(felt,p).g-texture(felt,p+vec2(.002,.001)).g;
 float lamp=pool((p-vec2(.04,.24))*vec2(4.2,4.8));
 float moon=pool((p-vec2(.81,.05))*vec2(3.8,6.));
 float center=pool((p-vec2(.48,.49))*vec2(2.5,2.1));
 vec2 edge=min(p,1.-p);
 float occlusion=smoothstep(.018,.099,min(edge.x,edge.y));
 vec3 cloth=mix(vec3(.023,.086,.089),vec3(.083,.262,.224),center);
 cloth+=vec3(.247,.11,.023)*lamp+vec3(.013,.057,.099)*moon;
 cloth*=.58+.42*occlusion;
 cloth+=grain*.8;
 vec4 mark=texture(foil,p);
 vec3 gilt=mark.rgb*(.71+.29*lamp);
 vec3 outc=mix(cloth*dye,gilt,mark.a*.69);
 float t=seconds;
 float near_edge=smoothstep(.25,.42,length(p-.5));
 float after=exp(-2.8*since);
 if(theme_id==1 || theme_id==5){
  float wet=sin(p.y*54.+sin(p.x*37.+t*.37)+t*.73);
  float reflected=dash(p.x-.34*p.y-.032-.006*wet,.157);
  outc+=near_edge*reflected*(.048+.018*wet)*vec3(.69,.87,.99);
  float r=length(p-contact);
  outc+=vec3(.084,.132,.128)*dash(r-.024-.175*since,.006)*after;
  if(theme_id==1){
   for(int i=0;i<4;i++){
    float k=float(i);
    float u=fract(.28*t+k*.39);
    vec2 pos=vec2(.167+.67*mod(k,2.),.22+.56*fract(k*.71+floor(.28*t+k*.39)*.347));
    outc+=vec3(.052,.081,.072)*dash(length(p-pos)-u*.065,.0024)*(1.-u);
   }
  }
 }else if(theme_id==2){
  vec2 q=p-vec2(.833,.228);
  q.x+=.006*sin(q.y*273.+t*1.22)+after*.022*sin(180.*q.y-23.*since);
  float cres=dash(length(q),.051)*smoothstep(.033,.042,length(q-vec2(.016,-.009)));
  outc+=vec3(.36,.26,.12)*cres*(.68+.27*sin(p.y*780.));
  outc+=vec3(.054,.031,.012)*pool(q*8.)*(.88+.12*sin(1.6*t));
 }else if(theme_id==3){
  vec2 skypos=(p-vec2(.305,.058))*vec2(4.1,6.);
  float silver=pool(skypos)*(.78+.12*sin(1.19*t));
  float softedge=1.-smoothstep(.02,.162,min(edge.x,edge.y));
  outc+=vec3(.064,.105,.19)*silver+vec3(.015,.028,.058)*softedge;
  outc+=vec3(.084,.034,.016)*pool((p-vec2(.05,.39))*vec2(8.,5.));
  vec2 a=abs(p-contact)-vec2(.018,.025);
  float dent=length(max(a,vec2(0.)))+min(0.,max(a.x,a.y));
  outc+=vec3(.24,.29,.34)*dash(dent-.006+grain*.03,.008)*(1.-smoothstep(1.,6.,since));
 }else if(theme_id==6){
  vec2 edgeq=abs((p-.5)*11.16-vec2(0.,-.305))-vec2(4.11,3.805);
  float boundary=length(max(edgeq,vec2(0.)))+min(max(edgeq.x,edgeq.y),0.)-1.12;
  outc*=1.-.53*smoothstep(-.45,-.19,boundary);
  vec2 local_p=(p-.5)*11.16;
  for(int j=0;j<4;j++){
   vec2 base=vec2(-4.65+.26*float(j),-4.1-.12*float(j));
   outc*=1.-.32*pool((local_p-base-vec2(.07,.02))*vec2(4.8,7.));
  }
  outc+=vec3(.16,.063,.011)*pool((local_p-vec2(5.09,1.87))*vec2(2.75,1.9));
  outc+=vec3(.18,.082,.018)*pool((local_p-vec2(-5.05,-3.3))*vec2(2.6,1.9));
  outc+=vec3(.122,.052,.009)*pool((p-vec2(.1,.4))*vec2(5.,2.))*(.87+.08*sin(4.7*t)+.05*cos(7.1*t));
 }else if(theme_id==7){
  outc+=vec3(.14,.038,.012)*near_edge*(.64+.2*sin(1.15*t+p.x*10.)+.16*cos(t*.79+p.y*16.));
 }
 ALBEDO=outc;
}
