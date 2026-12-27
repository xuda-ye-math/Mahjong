shader_type canvas_item;
// Only applied on Anon's original 256 x 256 fallback. Constrain the colour key
// to gaps between the outer hair strands; avoid clothing, eyes and guitar.
void fragment(){
    if (all(lessThan(abs(TEXTURE_PIXEL_SIZE - vec2(1.0/256.0)), vec2(0.000001)))) {
        vec2 p = UV * 256.0;
        bool left = p.y > 21. && p.y < 215. && p.x < min(79., 93. - 0.255*p.y + max(0.,p.y-155.)*0.45);
        bool right = (p.y < 78. && p.x > 138. && p.x < 163.) ||
                     (p.y >= 78. && p.y < 125. && p.x > 146. + (p.y-78.)*0.35 && p.x < 177.) ||
                     (p.y > 165. && p.y < 211. && p.x > 177. && p.x < 202.);
        if (left || right) {
            float d = distance(COLOR.rgb*255., vec3(12.,17.,38.));
            COLOR.a *= smoothstep(6.,18.,d);
        }
    }
}
