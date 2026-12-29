shader_type spatial;
render_mode unshaded;
uniform sampler2D felt : source_color, filter_nearest;
uniform sampler2D stitch : source_color, filter_nearest;
uniform vec3 dye = vec3(1.0);
void fragment(){
	vec2 p = floor(UV*384.0)/384.0;
	vec3 base = texture(felt,UV).rgb;
	float warm = max(0.0,1.0-length((p-vec2(0.0,0.22))*vec2(2.1,2.6)));
	float cool = max(0.0,1.0-length((p-vec2(0.77,0.0))*vec2(1.8,3.8)));
	float grain = texture(felt,UV).g - texture(felt,UV+vec2(0.003,0.0)).g;
	float weave = mod(floor(UV.y*512.0),2.0)*0.009;
	vec3 cloth = base*vec3(.44,.38,.43)+vec3(.032,.148,.127)+grain*.39+weave;
	cloth += vec3(.174,.072,.01)*warm + vec3(.011,.048,.088)*cool;
	vec4 thread = texture(stitch,UV);
	ALBEDO = mix(cloth*dye,thread.rgb,thread.a*(.48+weave*9.0));
}
