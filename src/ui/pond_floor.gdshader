shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D bed : source_color,filter_linear_mipmap_anisotropic;
uniform float clock;
uniform vec4 wave=vec4(0.,0.,3.,0.);
float hash2(vec2 p){return fract(sin(dot(mod(p,93.),vec2(127.1,311.7)))*43758.54);}
float soft(vec2 p){
 vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),mix(hash2(i+vec2(0,1)),hash2(i+vec2(1)),f.x),f.y);
}
void fragment(){
 float t=clock*.084;
 vec2 q=UV*5.;
 vec2 w=vec2(soft(q+vec2(t,-t)),soft(q.yx-vec2(.73*t,.27*t)+6.));
 float lens=soft(q*1.46+1.68*w+vec2(0,t))*.74+.26*soft(q*3.2-w);
 float pools=smoothstep(.36,.85,soft(UV*3.4+w*.41-t*.25));
 float rim=1.-smoothstep(.005,.102,abs(lens-.56));
 vec2 delta=UV-wave.xy;
 float front=length(delta)-.054*sqrt(wave.z+.01);
 float caustic=wave.w*exp(-2100.*front*front)*sin(front*424.-.85)*smoothstep(.0,.2,wave.z)*(1.-smoothstep(.3,2.18,wave.z));
 vec3 base=texture(bed,UV+.00065*(w-.5)+delta*.036*caustic).rgb*(1.+.14*caustic);
 // Soft refracted bands below the bright side of the window.
 vec2 lens_uv=UV+.045*(w-.5)+.009*vec2(sin(UV.y*41.+clock*.62),cos(UV.x*32.-clock*.44));
 float ray=lens_uv.x-.39*lens_uv.y;
 float sun=exp(-37.*(ray-.075)*(ray-.075));
 float fill=exp(-65.*(ray-.59)*(ray-.59));
 float safe=smoothstep(.14,.32,length(UV-.5));
 float beams=.64+.23*cos(ray*56.+.6*sin(clock*.51))+.13*sin(ray*104.+clock*.31);
 float lace=1.-smoothstep(.008,.085,abs(lens-.52+.065*sin(46.*lens_uv.y+clock*.45)));
 float focus=safe*(sun+.64*fill)*beams;
 base*=1.+focus*(.24+.36*lace)-.09*safe*(1.-pools);
 base+=mix(vec3(.026,.11,.13),vec3(.13,.105,.054),fill)*focus*(.55+1.2*lace);
 ALBEDO=base*vec3(1.04,1.077,1.095)+vec3(.003,.033,.044)+vec3(.012,.044,.048)*pools*(.18+.82*rim);
}
