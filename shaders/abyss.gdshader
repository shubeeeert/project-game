shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent;
uniform vec4 lamp: source_color;
uniform bool wall;
uniform float phase;
uniform bool boss;

float rand(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void fragment(){
	vec2 p = floor(UV * extent / 2.) * 2.;
	if(wall){
		vec2 seg = min(extent, vec2(64.));
		vec2 h = mod(p,seg);
		vec2 d = min(h,seg-h-2.);
		float rim = min(d.x,d.y);
		float noise = rand(floor(p/seg)+phase);
		vec3 rock = mix(vec3(.115,.095,.19),lamp.rgb*.32, .36);
		rock += .04*noise;
		if (h.y>=seg.y-12.) rock*=.48;
		if (rim<2.) rock=vec3(.038,.027,.077);
		else if(h.y==2. || h.x==2.) rock*=1.6;
		else if(rim<5.) rock*=.65;
		if (min(seg.x,seg.y)>20.) {
			if(d.x==6.||d.y==6.)rock*=.56;
			if(d.x<=10.&&d.y<=10.&&rim>=8.)rock+=vec3(.17);
			if(d.x>=16. && d.y>13. && mod(h.x,8.) <4.)rock*=.61;
			if(noise>.47 && h.y>=seg.y-10. && h.y<seg.y-6. && d.x>=20.)rock=lamp.rgb*(.62+.23*sin(TIME*2.+7.*noise));
		}else if(rim>=6. && noise>.4 && max(d.x,d.y)>19.)rock=lamp.rgb*.78;
		COLOR=vec4(rock,1.);
	}else{
		vec2 t = (p+1.) / vec2(964.,576.);
		t = 1.-abs(mod(t+vec2(phase,0.),2.)-1.);
		vec3 floor_col=texture(TEXTURE,t).rgb;
		vec2 delta=min(p,extent-p);
		float edge=min(delta.x,delta.y);
		float vignette = smoothstep(0.,132.,edge);
		vec2 u=abs(UV-.5);
		float aura=exp(-6.*length(u));
		floor_col*=mix(.48,1.,vignette);
		floor_col+=aura*(boss ? vec3(.22,.0,.036) : lamp.rgb*.069);
		floor_col+=.03*lamp.rgb*exp(-edge*.028);
		COLOR=vec4(floor_col,1.);
	}
}
