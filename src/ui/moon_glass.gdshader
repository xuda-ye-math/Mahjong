shader_type spatial;
render_mode unshaded,cull_disabled;
#include "res://src/ui/moon_wind.gdshaderinc"
uniform sampler2D sky:source_color,filter_linear,repeat_disable;
uniform sampler2D tiles:filter_linear,repeat_disable;
uniform bool pixel;
uniform float clock;
uniform int ripple_count=0;
uniform vec4 ripples[32];
varying vec2 pos;
void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
 vec2 p=pixel?(floor(pos*12.)+.5)/12.:pos;
 float swell=0.;
 vec2 offset=vec2(0.);
 for(int i=0;i<ripple_count;i++){
  vec4 pulse=ripples[i];
  vec2 d=p-pulse.xy;
  float r=length(d);
  float phase=r-3.75*pulse.z;
  if(abs(phase)>1.65) continue;
  float h=exp(-phase*phase*3.8)*sin(phase*14.)*pulse.w;
  if(pixel){
   // Fewer, wider bands with discrete crests and troughs.
   h=round(exp(-phase*phase*3.8)*sin(phase*10.)*pulse.w*4.)*.25;
  }
  offset+=d/max(r,.01)*h;
  swell+=h;
 }
 offset/=max(1.,length(offset)/1.4);
 swell=clamp(swell,-1.4,1.4);
 vec2 q=p+.095*offset;
 float edge=max(abs(q.x),abs(q.y));
 vec3 ink=mix(vec3(.036,.071,.123),vec3(.064,.176,.209),smoothstep(-4.,4.8,q.y));
 // Reflect the window vertically about the moon, keeping its screen anchor.
 vec4 clip=PROJECTION_MATRIX*VIEW_MATRIX*vec4(q.x,0.,q.y,1.);
 vec2 nd=clip.xy/clip.w;
 // Normalize the projection Y sign for flipped render targets. Sky texture
 // rows increase downwards, so sampling larger rows higher gives a reflection.
 float up=nd.y*sign(PROJECTION_MATRIX[1][1]);
 vec2 uv=vec2(.324,.052)+.5*(vec2(nd.x,up)-vec2(-.339,-.104));
 uv.y+=.00022*sin(clock*.52)*(1.-smoothstep(.50,.59,uv.x));
 vec2 branch=wind_uv(uv,clock);
 if(pixel){branch=(floor(branch*vec2(240.,135.))+.5)/vec2(240.,135.);}
 vec3 light=moonlight(texture(sky,branch).rgb,branch,clock);
 light=plum_fall(light,uv,clock);
 float moon=length((uv-vec2(.324,.052))*vec2(1.78,1.));
 // Continue the sky beyond the source image without stretching its last row.
 vec2 sky_pos=vec2(uv.x*1.778,uv.y);
 if(pixel){sky_pos=(floor(sky_pos*135.)+.5)/135.;}
 float reach=-sky_pos.y;
 vec3 dusk=mix(vec3(.055,.094,.205),vec3(.027,.059,.135),smoothstep(.0,.14,reach));
 vec2 cell=sky_pos*21.;
 vec2 seed=fract(sin(floor(cell)*mat2(vec2(42.7,17.1),vec2(61.3,37.2)))*1247.3);
 float star=1.-smoothstep(.018,pixel?.103:.066,length(fract(cell)-(.17+.66*seed)));
 dusk+=vec3(.28,.37,.55)*star*step(.77,seed.x)*smoothstep(.005,.04,reach);
 float lower=1.-smoothstep(.034,.156,reach);
 float window=lower*(1.-smoothstep(.15,.235,uv.y));
 light=mix(dusk,light,smoothstep(-.002,.013,uv.y));
 ink+=window*light*(.36+.04*plum_area(uv)+.44*exp(-moon*moon*160.));
 ink+=vec3(.047,.084,.115)*exp(-moon*moon*57.);
 ink*=1.-.53*smoothstep(4.35,5.45,edge);
 vec2 st=vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+offset*.008;
 if(pixel){
  vec2 grid=vec2(textureSize(tiles,0));
  st=(floor(st*grid)+.5)/grid;
 }
 vec4 shade=texture(tiles,st);
 ink=mix(ink,shade.rgb*vec3(.46,.61,.69),shade.a*(pixel?.28:.44));
 ink+=vec3(.14,.2,.23)*swell;
 if(pixel){ink=round(ink*64.)/64.;}
 ALBEDO=max(ink,vec3(0.));
}
