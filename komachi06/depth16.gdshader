shader_type canvas_item;
uniform vec2 look = vec2(0.0);
void fragment(){
 vec2 p = UV - 0.5;
 float z = smoothstep(0.0,1.0,(p.y+0.22)*1.5);
 vec2 offset = look * (vec2(.010,.009) + z*vec2(.015,.011));
 float perspective = .926/(1.0 - .033*look.y*p.y - .047*look.x*p.x);
 COLOR = texture(TEXTURE, clamp(.5+p*perspective+offset,vec2(.001),vec2(.999)));
}
