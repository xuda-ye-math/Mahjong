shader_type spatial;
render_mode unshaded,cull_disabled;
uniform vec3 timber : source_color = vec3(.24,.135,.12);
uniform vec3 metal : source_color = vec3(.75,.54,.30);
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 vec2 p=abs(local.xz);
 float r=max(p.x,p.y);
 float along=p.x+p.y;
 float grain=sin(73.*r+2.*sin(2.3*along)+sin(39.*r+along))*.033+.019*sin(142.*r+along);
 float highlight=exp(-abs(local.y-.332)*88.);
 float edge=1.-smoothstep(.002,.006,abs(local.y-.296));
 vec3 wood=timber*(.65+grain+local.y*1.05+.11*cos(local.x*.83-local.z*.45));
 wood+=vec3(.11,.085,.061)*highlight;
 float glint=.7+.23*cos(local.x*.71+local.z*.25);
 ALBEDO=mix(wood,metal*glint,edge*step(5.56,r));
}
