shader_type canvas_item;
render_mode unshaded;
uniform float water_row;
uniform float origin_x;
uniform float phase;
uniform float pixel;
void fragment(){
 vec2 p = UV*256.0;
 float x = (p.x-origin_x)*pixel;
 float z = phase*1.04;
 float wave=1.45*sin(.043*x-z)+.71*sin(.094*x+z*1.24)+.44*sin(.156*x-z);
 float y=(p.y-water_row)*pixel;
 float depth=y-wave;
 vec2 uv=UV;
 if(y > -8.0){
   float d=max(depth,0.0);
   uv.y-=(smoothstep(-8.,0.,y)*wave)/(256.*pixel);
   uv.x+=(.55+d*.17)*(sin(.42*d+1.2*z)+.47*sin(.78*d-z))*smoothstep(1.,7.,d)/(256.*pixel);
 }
 vec4 ink=texture(TEXTURE,uv);
 float tint=smoothstep(-1.,9.,depth);
 ink.rgb=mix(ink.rgb,vec3(.34,.54,.60),.33*tint);
 ink.a*=(1.-.58*smoothstep(-1.7,2.,depth))*exp(-max(0.,depth-2.)*.097)*(1.-smoothstep(21.,34.,depth));
 COLOR=ink;
}
