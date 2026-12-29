shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float clock;
uniform vec4 wave=vec4(0.,0.,3.,0.);
float pond_hash(vec2 q){
 vec3 h=fract(q.xyx*vec3(.1031,.1030,.0973));
 h+=dot(h,h.yzx+33.33);
 return fract((h.x+h.y)*h.z);
}
float pond_noise(vec2 q){
 vec2 cell=floor(q);
 vec2 u=fract(q);
 u=u*u*(3.-2.*u);
 return mix(mix(pond_hash(cell),pond_hash(cell+vec2(1.,0.)),u.x),
            mix(pond_hash(cell+vec2(0.,1.)),pond_hash(cell+vec2(1.)),u.x),u.y);
}
void fragment(){
 vec2 p=UV;
 vec2 v=p-wave.xy;
 float r=length(v);
 vec2 dir=v/max(.0001,r);
 float f=r-.054*sqrt(wave.z+.01);
 float env=wave.w*smoothstep(.0,.16,wave.z)*(1.-smoothstep(.32,2.18,wave.z));
 float rings=exp(-2300.*f*f)*sin(424.*f)*env*smoothstep(.002,.015,r);
 p+=dir*.006*rings;
 p.x+=.0018*sin(p.y*86.+clock*1.24+sin(p.x*39.))+.0007*sin(p.y*196.-clock*.8);
 vec2 e=min(p,1.-p);
 float d=min(e.x,e.y);
 float line=p.x-.39*p.y+.004*sin(clock*.45+p.y*6.);
 float gleam=.069*exp(-abs(line-.045)*20.)+.026*exp(-abs(line-.136)*120.)+.032*exp(-abs(line-.71)*33.);
 float lip=.38*exp(-abs(d-.029)*520.);
 float still=1.-smoothstep(.19,.36,length(p-.5));
 ALBEDO=mix(vec3(.018,.17,.17),vec3(.70,.94,.95),clamp((gleam+lip)*4.,0.,1.));
 float reflection=.057*exp(-abs(line-.584)*58.)*smoothstep(.56,.95,p.x);
 ALBEDO+=vec3(.54,.66,.68)*reflection*12.;
 float panes=(1.-smoothstep(.006,.013,abs(line-.049)))*exp(-24.*pow(abs(p.y-.36),2.))
          +.68*exp(-abs(line-.605)*180.)*smoothstep(.22,.55,p.y);
 float flicker=.55+.45*sin(59.*p.y+clock*.81+sin(29.*p.x));
 float arc=pow(abs(dot(dir,vec2(.49,-.87))),3.);
 float light=max(0.,rings)*(.085+.245*arc)+panes*(.043+.073*flicker);
 ALBEDO=mix(ALBEDO,vec3(.84,.96,1.),clamp(light*8.+gleam*2.,0.,1.));
 // Broken window reflections follow the slope of several crossing waves.
 float margin=smoothstep(.17,.33,length(p-.5))*smoothstep(.028,.068,d);
 float drift=sin(p.x*24.+clock*.54+sin(p.y*16.));
 float swell=sin(p.y*117.+clock*1.37+drift*2.);
 // Distort both axes before sampling ripples, keeping the broad light paths.
 float wind=pond_noise(p*vec2(13.,19.)+vec2(.12,-.17)*clock);
 vec2 q=p+vec2(.011*swell,.026*(wind-.5)+.003*drift);
 float facets=pond_noise(q*vec2(36.,112.)+vec2(.19,.38)*clock);
 float flecks=pond_noise(q*vec2(79.,183.)+vec2(-.32,.21)*clock);
 float slope=.46*facets+.31*flecks+.23*(.5+.5*sin(168.*q.y+31.*q.x-clock*1.23+drift));
 float path=line+.021*drift+.013*swell;
 float silver=exp(-65.*(path-.065)*(path-.065));
 float amber=exp(-94.*(path-.60)*(path-.60));
 float sparkle=smoothstep(.60,.92,slope+.092*rings);
 float glitter=margin*(silver+.77*amber)*(.085*smoothstep(.36,.81,slope)+(.16+.19*wind)*sparkle);
 vec3 window_light=mix(vec3(.59,.90,.97),vec3(1.,.836,.56),amber);
 float film=.007+gleam+lip+.015*still+reflection+light;
 ALBEDO=mix(ALBEDO,window_light,glitter/(film+glitter));
 ALPHA=clamp(film+glitter,.0,.66);
}
