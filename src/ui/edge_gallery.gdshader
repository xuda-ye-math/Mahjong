shader_type spatial;
render_mode unshaded,cull_disabled;
uniform int theme=0;
uniform bool pixels=false;
varying vec3 loc;
void vertex(){
 loc=VERTEX;
 
 
}
float band(float x,float w){return 1.-smoothstep(.0,w,abs(x));}
float h(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){
 vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1)),f.x),f.y);
}
void fragment(){
 vec3 p=loc;
 if(pixels){p=floor(p*32.+.5)/32.;}
 vec2 a=abs(p.xz);
 float r=max(a.x,a.y);
 float s=a.x+a.y;
 float crest=smoothstep(.225,.34,p.y);
 float ridge=band(p.y-.331,.014);
 float seam=band(p.y-.284,.008)*step(5.55,r);
 float illum=.82+.15*cos(p.x*.67+p.z*.23);
 vec3 gold=vec3(.78,.58,.32)*illum;
 vec3 border=vec3(.11,.084,.085);
 if(theme==4){
  vec2 u=p.xz*vec2(.51,.89)+(pixels?vec2(0.):vec2(COLOR.r*3.1,COLOR.g*2.));
  float mist=n(u);
  float flow=n(u*2.16+mist*1.9);
  float fine=pixels?0.:n(6.6*u+flow*1.6)-.5;
  float vein=abs(mist*.74+flow*.26+.044*fine-.48);
  vec3 stone=mix(vec3(.34,.52,.52),vec3(.82,.87,.81),.26+.52*mist+.18*flow+fine*.088);
  stone-=vec3(.115,.113,.10)*(1.-smoothstep(.0,.039,vein));
  stone+=vec3(.12)*band(vein-.023,.008);
  border=stone*(.59+.4*crest)*illum+ridge*.083;
  if(!pixels){
   float top=smoothstep(.26,.308,p.y);
   border=stone*(.47+.46*top)*(.78+.22*COLOR.r)*illum;
   border*=.7+.30*COLOR.b;
   border+=.082*band(p.y-.291,.013);
   border*=.75+.25*smoothstep(.0,.06,abs(p.y-.13));
   if(COLOR.g<.1){border*=.44;}
  }else{
   float joint=band(fract(max(0.,5.-min(a.x,a.y))*.68)-.5,.02);
   border*=1.-.19*joint;
  }
 }else if(theme==6){
  border=mix(vec3(.077,.19,.147),vec3(.20,.095,.07),smoothstep(5.53,5.94,r));
  border+=vec3(.25,.23,.18)*band(r-5.89,.024);
 }else if(theme==0){
  border=mix(vec3(.094,.079,.091),vec3(.24,.172,.157),crest);
  border+=.032*cos(157.*p.y)+ridge*.12;
  border=mix(border,gold,seam);
 }else if(theme==1){
  border=vec3(.21,.145,.11)*(.73+.45*crest+.12*sin(49.*r+sin(4.*s)));
  border+=vec3(.13,.18,.18)*ridge*illum;
  border=mix(border,gold,step(4.9,min(a.x,a.y))*.72);
 }else if(theme==2){
  border=vec3(.22,.089,.062)*(.65+.6*crest)+ridge*.11;
  border=mix(border,gold,max(seam,band(p.y-.272,.004)*step(5.6,r)));
 }else if(theme==3){
  border=vec3(.135,.167,.24)*(.6+.49*crest)+.038*ridge;
 }else if(theme==5){
  border=vec3(.28,.17,.20)*(.8+.35*crest)+vec3(.14,.08,.07)*ridge;
  border=mix(border,vec3(.81,.59,.57),seam*.8);
 }else{
  border=vec3(.41,.088,.063)*(.76+.48*crest)+.086*ridge;
  border=mix(border,gold,max(seam,band(min(a.x,a.y)-4.58,.055)*step(.2,p.y)));
 }
 if(!pixels){
  float pores=n(p.xz*137.)-.5;
  float patina=n(p.xz*3.);
  float rays=n(vec2(1.4*s,39.*p.y+patina));
  border*=.84+.21*patina+.089*pores+.105*rays;
  border+=vec3(.068,.034,.012)*exp(-length((p.xz-vec2(-5.3,-3.7))*.54));
  border+=vec3(.015,.029,.036)*exp(-abs(p.z+5.47)*1.7);
 }
 if(pixels){border=floor(border*18.+.5)/18.;}
 if(pixels && theme==4){
  vec2 stone=floor(UV*32.)/32.;
  float vein=n(stone*vec2(2.,4.)+COLOR.r*19.);
  vec3 face=mix(vec3(.54,.66,.67),vec3(.72,.78,.74),floor(COLOR.r*4.)/3.);
  if(abs(vein-.49)<.035) face*=.86;
  if(vein>.73) face+=.045;
  border=COLOR.g<.25?vec3(.095,.17,.2):(COLOR.g<.75?vec3(.20,.32,.35):vec3(.31,.44,.46));
  if(COLOR.g>.75 && abs(UV.y)<.374) border=face;
  else if(abs(UV.y)<.399 && COLOR.g>.75) border=UV.y<0.?vec3(.84,.87,.79):face*.72;
  if(COLOR.b<.38) border*=.55;
  else if(COLOR.b<.8) border*=UV.x<.1?1.08:.85;
 }
 ALBEDO=border;
}
