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
 vec2 p=pixel?floor(pos*36.)/36.:pos;
 float swell=0.;
 vec2 offset=vec2(0.);
 for(int i=0;i<ripple_count;i++){
  vec4 pulse=ripples[i];
  vec2 d=p-pulse.xy;
  float r=length(d);
  float phase=r-3.75*pulse.z;
  if(abs(phase)>1.65) continue;
  float h=exp(-phase*phase*3.8)*sin(phase*14.)*pulse.w;
  offset+=d/max(r,.01)*h;
  swell+=h;
 }
 offset/=max(1.,length(offset)/1.4);
 swell=clamp(swell,-1.4,1.4);
 vec2 q=p+.095*offset;
 float edge=max(abs(q.x),abs(q.y));
 vec3 ink=mix(vec3(.036,.071,.123),vec3(.064,.176,.209),smoothstep(-4.,4.8,q.y));
 // Project distant sky as a virtual image, independent of tabletop foreshortening.
 vec4 clip=PROJECTION_MATRIX*VIEW_MATRIX*vec4(q.x,0.,q.y,1.);
 vec2 nd=clip.xy/clip.w;
 vec2 uv=vec2(.324,.052)+.5*(nd-vec2(-.307,-.17));
 uv.y+=.00022*sin(clock*.52)*(1.-smoothstep(.50,.59,uv.x));
 vec2 branch=wind_uv(uv,clock);
 vec3 light=moonlight(texture(sky,branch).rgb,branch,clock);
 light=plum_fall(light,uv,clock);
 float window=smoothstep(.0,.016,uv.y)*(1.-smoothstep(.15,.235,uv.y));
 float moon=length((uv-vec2(.324,.052))*vec2(1.78,1.));
 ink+=window*light*(.36+.04*plum_area(uv)+.44*exp(-moon*moon*160.));
 ink+=vec3(.047,.084,.115)*exp(-moon*moon*57.);
 ink*=1.-.53*smoothstep(4.35,5.45,edge);
 vec2 st=vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+offset*.008;
 if(pixel){st=(floor(st*vec2(384.,216.))+.5)/vec2(384.,216.);}
 vec4 shade=texture(tiles,st);
 ink=mix(ink,shade.rgb*vec3(.46,.61,.69),shade.a*(pixel?.28:.44));
 ink+=vec3(.14,.2,.23)*swell;
 ALBEDO=max(ink,vec3(0.));
}
