float plum_area(vec2 p){
 return smoothstep(.57,.66,p.x)*(1.-smoothstep(.84,.88,p.x))*(1.-smoothstep(.105,.16,p.y));
}
vec2 wind_uv(vec2 p,float t){
 // One rotation for the entire bough in aspect-correct coordinates.
 vec2 aspect=vec2(1.777778,1.);
 vec2 pivot=vec2(.875,.004);
 float gust=.68*sin(.91*t)+.23*sin(1.41*t+.8)+.09*sin(2.14*t);
 float angle=.011*gust;
 float cs=cos(angle),sn=sin(angle);
 vec2 v=(p-pivot)*aspect;
 vec2 rotated=pivot+(mat2(vec2(cs,sn),vec2(-sn,cs))*v)/aspect;
 float mask=smoothstep(.55,.604,p.x)*(1.-smoothstep(.864,.879,p.x))*(1.-smoothstep(.155,.197,p.y));
 return mix(p,rotated,mask);
}
vec3 moonlight(vec3 c,vec2 p,float t){
 vec2 d=(p-vec2(.324,.052))*vec2(1.778,1.);
 float r=dot(d,d);
 float veil=.78+.16*sin(.41*t+20.*d.x)+.06*sin(.76*t+18.*d.y);
 float petals=plum_area(p)*smoothstep(.34,.74,c.r);
 return c*(1.+.115*veil*exp(-r*490.)+petals*(.125+.034*sin(t*.87+p.x*7.)))+vec3(.035,.049,.065)*exp(-r*112.)*veil;
}

// Shared sky coordinates keep petals attached to their reflections.
vec3 plum_fall(vec3 c,vec2 p,float t){
 if(p.x<.43 || p.x>.89 || p.y<.0 || p.y>.20) return c;
 for(int i=0;i<6;i++){
  float id=float(i);
  float cycle=t/(6.4+id*.49)+id*.381;
  float u=fract(cycle)*1.72;
  if(u>=1.) continue;
  float seed=fract(.618*floor(cycle)+id*.437);
  float phase=id*4.1+u*8.+seed;
  vec2 origin=vec2(.652+.182*seed,.017+.048*seed);
  vec2 center=origin+vec2(-.124*u+.018*sin(phase),.123*u+.012*u*u);
  vec2 d=(p-center)*vec2(1.778,1.);
  if(dot(d,d)>.00011) continue;
  float angle=phase*.76+.54*sin(phase);
  float cs=cos(angle),sn=sin(angle);
  vec2 q=mat2(vec2(cs,sn),vec2(-sn,cs))*d;
  float flip=abs(cos(phase*1.26));
  q/=vec2(.0057+.0016*seed,.0014+.0023*flip);
  q.y+=.28*q.x*q.x;
  float mask=(1.-smoothstep(.68,1.12,length(q)))*smoothstep(.0,.08,u)*(1.-smoothstep(.73,1.,u));
  c=mix(c,mix(vec3(.83,.68,.81),vec3(1.,.96,.99),flip),mask*.94);
 }
 return c;
}
