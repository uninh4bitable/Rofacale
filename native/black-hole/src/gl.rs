//! The picture of a hole, with OpenGL ES 3 inside the render pass wlroots has open.
//!
//! Everything is printed: one letter and one shade in a place, on the grid of the eye (native/real-wall),
//! with its letters and its inks. The physics is weighed once for each letter, into a texture with a texel
//! for each, and printed from there. A window that falls is read first, and then its own letters fall.
//!
//! The windows first, then the hole over them: it takes what has been drawn so far, whatever that is,
//! and prints it again as its light arrives here. So everything on the desktop is bent, and what goes
//! behind the hole goes behind it. Everything here is made for one hole and deleted with it.

use std::ffi::{CStr, c_char, c_float, c_int, c_uint, c_void};
use std::ptr;

use crate::geodesic::{self, AROUND, CAUGHT, WIDEST};
use crate::hole::{Hole, Sheet};
use crate::kerr;
use crate::tide::{HIGH, MOMENTS, WIDE};
use real_wall::glyphs::{HEIGHT, RAMP, WIDTH};
use real_wall::ink::Ink;

#[link(name = "GLESv2")]
unsafe extern "C" {
    fn glActiveTexture(unit: c_uint);
    fn glAttachShader(program: c_uint, shader: c_uint);
    fn glBindFramebuffer(target: c_uint, id: c_uint);
    fn glBindTexture(target: c_uint, texture: c_uint);
    fn glBlitFramebuffer(
        x0: c_int,
        y0: c_int,
        x1: c_int,
        y1: c_int,
        a0: c_int,
        b0: c_int,
        a1: c_int,
        b1: c_int,
        mask: c_uint,
        filter: c_uint,
    );
    fn glClear(what: c_uint);
    fn glClearColor(r: c_float, g: c_float, b: c_float, a: c_float);
    fn glCompileShader(shader: c_uint);
    fn glCreateProgram() -> c_uint;
    fn glCreateShader(kind: c_uint) -> c_uint;
    fn glDeleteFramebuffers(n: c_int, ids: *const c_uint);
    fn glDeleteProgram(program: c_uint);
    fn glDeleteShader(shader: c_uint);
    fn glDeleteTextures(n: c_int, textures: *const c_uint);
    fn glDisable(what: c_uint);
    fn glDrawArrays(mode: c_uint, first: c_int, count: c_int);
    fn glEnable(what: c_uint);
    fn glFramebufferTexture2D(
        target: c_uint,
        attachment: c_uint,
        kind: c_uint,
        texture: c_uint,
        level: c_int,
    );
    fn glGenFramebuffers(n: c_int, ids: *mut c_uint);
    fn glGenTextures(n: c_int, textures: *mut c_uint);
    fn glGenerateMipmap(target: c_uint);
    fn glGetIntegerv(what: c_uint, value: *mut c_int);
    fn glGetProgramiv(program: c_uint, what: c_uint, value: *mut c_int);
    fn glGetShaderInfoLog(shader: c_uint, most: c_int, length: *mut c_int, text: *mut c_char);
    fn glGetUniformLocation(program: c_uint, name: *const c_char) -> c_int;
    fn glLinkProgram(program: c_uint);
    fn glPixelStorei(what: c_uint, value: c_int);
    fn glScissor(x: c_int, y: c_int, width: c_int, height: c_int);
    fn glShaderSource(
        shader: c_uint,
        count: c_int,
        text: *const *const c_char,
        length: *const c_int,
    );
    fn glTexImage2D(
        target: c_uint,
        level: c_int,
        internal: c_int,
        width: c_int,
        height: c_int,
        border: c_int,
        format: c_uint,
        kind: c_uint,
        px: *const c_void,
    );
    fn glTexImage3D(
        target: c_uint,
        level: c_int,
        internal: c_int,
        width: c_int,
        height: c_int,
        depth: c_int,
        border: c_int,
        format: c_uint,
        kind: c_uint,
        px: *const c_void,
    );
    fn glTexParameteri(target: c_uint, what: c_uint, value: c_int);
    fn glUniform1fv(at: c_int, n: c_int, v: *const c_float);
    fn glUniform1f(at: c_int, x: c_float);
    fn glUniform1i(at: c_int, x: c_int);
    fn glUniform2f(at: c_int, x: c_float, y: c_float);
    fn glUniform3f(at: c_int, x: c_float, y: c_float, z: c_float);
    fn glUniform3fv(at: c_int, n: c_int, v: *const c_float);
    fn glUniform4f(at: c_int, x: c_float, y: c_float, z: c_float, w: c_float);
    fn glUseProgram(program: c_uint);
    fn glViewport(x: c_int, y: c_int, width: c_int, height: c_int);
}

const POINTS: c_uint = 0x0000;
const TRIANGLE_STRIP: c_uint = 0x0005;
const VIEWPORT: c_uint = 0x0BA2;
const BLEND: c_uint = 0x0BE2;
const SCISSOR_TEST: c_uint = 0x0C11;
const UNPACK_ALIGNMENT: c_uint = 0x0CF5;
const TEXTURE_2D: c_uint = 0x0DE1;
const BYTE: c_uint = 0x1401;
const FLOAT: c_uint = 0x1406;
const RED: c_uint = 0x1903;
const RGBA: c_uint = 0x1908;
const NEAREST: c_int = 0x2600;
const LINEAR: c_int = 0x2601;
const MIPMAPS: c_int = 0x2703;
const MAG_FILTER: c_uint = 0x2800;
const MIN_FILTER: c_uint = 0x2801;
const WRAP_S: c_uint = 0x2802;
const WRAP_T: c_uint = 0x2803;
const REPEAT: c_int = 0x2901;
const COLOR_BUFFER: c_uint = 0x4000;
const RGBA8: c_int = 0x8058;
const TEXTURE_3D: c_uint = 0x806F;
const WRAP_R: c_uint = 0x8072;
const CLAMP: c_int = 0x812F;
const RG: c_uint = 0x8227;
const R8: c_int = 0x8229;
const RG16F: c_int = 0x822F;
const RGBA32F: c_int = 0x8814;
const TEXTURE0: c_uint = 0x84C0;
const FRAGMENT_SHADER: c_uint = 0x8B30;
const VERTEX_SHADER: c_uint = 0x8B31;
const LINK_STATUS: c_uint = 0x8B82;
const DRAW_BINDING: c_uint = 0x8CA6;
const READ_BINDING: c_uint = 0x8CAA;
const READ_FRAMEBUFFER: c_uint = 0x8CA8;
const DRAW_FRAMEBUFFER: c_uint = 0x8CA9;
const COLOR_ATTACHMENT: c_uint = 0x8CE0;

/// Where the output is in the buffer, in whole pixels: the image of its corner and of a step to the
/// right and down. Anything but the identity is a turned or mirrored output.
#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct Place {
    pub width: i32,
    pub height: i32,
    pub origin: [i32; 2],
    pub right: [i32; 2],
    pub down: [i32; 2],
}

/// What everything here is printed with: the letters of the terminal, as `letters` pictures of `width` x
/// `height` one below the other from `!` on.
#[derive(Clone, Copy)]
pub struct Font<'a> {
    pub width: i32,
    pub height: i32,
    pub letters: &'a [u8],
    /// What a window is made of where it shows nothing.
    pub code: &'a [u8],
}

pub const LETTERS: usize = 94;
/// Samples across and down by which a letter is recognised, as in window_ascii.h.
const SAMPLES: [usize; 2] = [4, 8];
/// The side of the picture of the dust.
const DUST: usize = 256;

/// Where a knot of the sheet has gone: a smooth curve through the net of `tide`.
macro_rules! moved {
    () => {
        "uniform highp sampler3D flow;uniform float time;
vec2 moved(vec2 q){
 vec3 n=vec3(textureSize(flow,0));vec2 f=clamp(q,0.,1.)*(n.xy-3.),i=min(floor(f),n.xy-4.),x=f-i,y=1.-x;
 vec2 w0=y*y*y/6.,w1=(4.-6.*x*x+3.*x*x*x)/6.,w3=x*x*x/6.,g0=w0+w1,g1=1.-g0;
 vec2 lo=i+.5+w1/g0,hi=i+2.5+w3/g1;float z=(clamp(time,0.,1.)*(n.z-1.)+.5)/n.z;
#define KNOT(X,Y) textureLod(flow,vec3((X)/n.x,(Y)/n.y,z),0.).xy
 return (KNOT(lo.x,lo.y)*g0.x+KNOT(hi.x,lo.y)*g1.x)*g0.y+(KNOT(lo.x,hi.y)*g0.x+KNOT(hi.x,hi.y)*g1.x)*g1.y;}
"
    };
}

const WHOLE_VERTEX: &str = "#version 300 es
void main(){gl_Position=vec4(vec2(gl_VertexID&1,gl_VertexID>>1)*4.-1.,0.,1.);}
";

/// Reads a window once: the letter at each place of its text, and the colour of that, by comparing samples
/// with those of every letter, as the windows that open and close do. What is like no letter is
/// shaded with them, and where there is nothing it is made of code (128 more than its letter).
const READ_FRAGMENT: &str = "#version 300 es
precision highp float;precision highp int;
uniform highp sampler2D shot,shapes,code;uniform vec2 size,cell,from;out vec4 mark;
void main(){
 vec2 home=floor(gl_FragCoord.xy)*cell+from,part=cell/vec2(4.,8.);ivec2 at=ivec2(gl_FragCoord.xy);
 vec4 s[8];vec3 c[32],ink=vec3(0.),all=vec3(0.);float lo=1.,hi=0.,mid=0.,norm=0.,sum=1e-3;
 for(int i=0;i<32;i++){c[i]=vec3(0.);
  for(int k=0;k<4;k++)c[i]+=.25*textureLod(shot,(home+(vec2(i%4,i/4)+vec2(k%2,k/2)*.5+.25)*part)/size,0.).rgb;
  float v=dot(c[i],vec3(.4,.48,.12));s[i/4][i%4]=v;lo=min(lo,v);hi=max(hi,v);mid+=v/32.;all+=c[i]/32.;}
 if(hi-lo<.05){
  int letter=int(texelFetch(code,ivec2((at.y*47+at.x)%textureSize(code,0).x,0),0).r*255.+.5);
  mark=vec4(all,letter>32?float(letter-32+128)/255.:128./255.);return;}
 float sign_=mid>.5*(lo+hi)?-1.:1.;
 for(int i=0;i<32;i++){float v=clamp((s[i/4][i%4]-mid)*sign_/(hi-lo),0.,1.);ink+=c[i]*v*v;sum+=v*v;}
 for(int k=0;k<8;k++){s[k]=(s[k]-mid)*sign_;norm+=dot(s[k],s[k]);}
 float near=-1.;int best=0;
 for(int l=0;l<94;l++){float d=0.;for(int k=0;k<8;k++)d+=dot(s[k],texelFetch(shapes,ivec2(k,l),0));
  if(d>near){near=d;best=l;}}
 if(near<.55*sqrt(norm))best=int[6](13,25,28,9,4,2)[clamp(int(mid*8.),0,5)];
 mark=vec4(ink/sum,float(best+1)/255.);}
";

/// Every letter of a window on its way, into a grid with one texel for each place on the output that a
/// letter can be in. There is one letter in a place, upright and whole: the tide moves them, it does not draw
/// them out. 255 is a piece of the window that still stands.
const FALL_VERTEX: &str = concat!(
    "#version 300 es
precision highp float;precision highp int;
uniform highp sampler2D mark;uniform vec4 box,grid;uniform vec2 hole,cell,from;
uniform vec3 night,ash,blood;uniform float size,seconds;uniform int layer;flat out vec4 what;
",
    moved!(),
    "float chance(uint a,uint b){uint h=a*0x9E3779B1u^b*0x85EBCA77u;h=(h^(h>>15))*0x2C1B3C6Du;h=(h^(h>>12))*0x297A2D39u;return float(h^(h>>15))/4294967295.;}
void main(){
 gl_PointSize=1.;gl_Position=vec4(2.,2.,0.,1.);what=vec4(0.);
 ivec2 n=textureSize(mark,0);int id=gl_VertexID/9,part=gl_VertexID%9;ivec2 c=ivec2(id%n.x,id/n.x);uint seed=uint(id);
 vec4 seen=texelFetch(mark,c,0);int letter=int(seen.a*255.+.5);bool bare=letter>=128;if(bare)letter-=128;
 if(bare!=(layer==0))return;
 vec2 middle=(vec2(c)+.5)*cell+from,uv=middle/box.zw,d=moved(uv);float went=length(d),ch=chance(seed,3u);
/* It stands until it feels the pull; then it is read, and then it goes. */
 bool whole=time<=0.||went<1.+2.5*ch;
 vec2 e=.5*cell/box.zw,s=vec2(uv.x>.5?-e.x:e.x,uv.y>.5?-e.y:e.y)*2.;
 vec2 a=(moved(uv+vec2(s.x,0.))-d)/(s.x*box.z),b=(moved(uv+vec2(0.,s.y))-d)/(s.y*box.w);a.x+=1.;b.y+=1.;
 vec2 far_=vec2(length(a),length(b));float drawn=max(far_.x,far_.y);
/* Drawn out, the same letters have more room to fill. */
 vec2 many=whole?vec2(1.):clamp(ceil(far_-.35),1.,3.),o=vec2(part%3,part/3);if(o.x>=many.x||o.y>=many.y)return;
 if(many!=vec2(1.)){o=((o+.5)/many-.5)*cell;d=moved((middle+o)/box.zw)+o;}
 vec2 q=box.xy+middle+d,at=floor((q-grid.xy)/cell)+.5;
 float far=distance(q,hole)/size;if(!whole&&far<2.3)return;
 gl_Position=vec4(at/grid.zw*2.-1.,0.,1.);
 if(whole){what=vec4(0.,0.,0.,1.);return;}
/* Light that climbs out from there is redder and weaker: sqrt(1 - r_s/r). What is wrung out is hot. */
 float g=sqrt(clamp(1.-1./max(far,1.0001),0.,1.)),near=smoothstep(.985,.80,g);
 float hot=clamp(.55*smoothstep(1.5,6.,drawn)+.65*smoothstep(9.,2.8,far),0.,1.);
 float lit=dot(seen.rgb,vec3(.4,.48,.12));
 vec3 own=bare?mix(night,blood,.30+.30*ch):seen.rgb/max(lit,.05)*max(lit,.42);
 vec3 raw=mix(night,mix(blood,ash,.55*hot*hot*ch),clamp(.34+.30*lit+.62*hot,0.,1.));
 vec3 hue=mix(own,raw,clamp(max(near,hot)+.35*smoothstep(0.,.10,time),0.,1.))*mix(.45,1.,smoothstep(.72,.93,g));
/* Now and then one is misread, and near the hole they are what flesh is made of. */
 uint tick=uint(seconds*18.);
 if(chance(seed+tick*911u,1u)<.03)letter=1+int(chance(seed+tick*577u,4u)*94.);
 else if(hot>.35+.6*ch||letter==0){if(letter==0&&hot<.2)return;letter=int[8](37-32,35-32,38-32,64-32,111-32,120-32,79-32,36-32)[int(chance(seed+uint(seconds*7.+ch),5u)*7.99)];}
 what=vec4(clamp(hue,0.,1.),float(letter)/255.);}
"
);
const FALL_FRAGMENT: &str = "#version 300 es
precision highp float;flat in vec4 what;out vec4 result;void main(){result=what;}
";

/// The pixels of the output as it is seen, for whatever prints a grid.
const PRINT_VERTEX: &str = "#version 300 es
precision highp float;uniform vec4 axes,box;uniform vec2 origin;out vec2 q;
void main(){q=mix(box.xy,box.zw,vec2(gl_VertexID&1,gl_VertexID>>1));gl_Position=vec4(origin+axes.xy*q.x+axes.zw*q.y,0.,1.);}
";
const TEXT_FRAGMENT: &str = "#version 300 es
precision highp float;precision highp int;
uniform highp sampler2D cells,letters,shot;uniform vec4 place;uniform vec2 first,cell;uniform vec3 night;in vec2 q;out vec4 result;
void main(){
 vec2 c=floor((q-first)/cell);vec4 what=texelFetch(cells,ivec2(c),0);int letter=int(what.a*255.+.5);if(letter==0)discard;
 if(letter==255){vec2 p=(q-place.xy)/place.zw;if(any(lessThan(p,vec2(0.)))||any(greaterThanEqual(p,vec2(1.))))discard;result=textureLod(shot,p,0.);return;}
 ivec2 in_=ivec2(q-first-c*cell);float on=texelFetch(letters,ivec2(in_.x,(letter-1)*int(cell.y)+in_.y),0).r;
 result=vec4(mix(mix(night,what.rgb,.10),what.rgb,on),1.);}
";

/// What there is to print in each place of the eye's letters: a colour, and the letter in the ramp of the
/// eye, 32 more on the dark of the hole, 255 to leave what is there.
///
/// `p` is where a ray would pass the middle of the hole, in its radii, up being up. One look into the
/// table for each ring says where that ray meets it, up to three times, and from where it comes.
const WEIGH_FRAGMENT: &str = "#version 300 es
precision highp float;precision highp int;
uniform sampler2D behind,paths,dust;uniform vec4 step_,part,shape;uniform vec2 middle,at,first,cell;uniform vec3 axis[3],arm[3];
uniform vec3 ground,night,ash,blood;uniform float inked[15];
uniform float size,wide,depth,disc,glow,seconds,flash,jet,beat;
out vec4 result;
/* Whether the hole is darker than the wall; and the share of a letter of which no light comes at all. */
bool day;float held=0.;
const float PI=3.14159265;
const vec2 RING[3]=vec2[3](vec2(2.35,4.35),vec2(5.0,7.3),vec2(8.1,11.0));
float row(float b){float s=b<CAUGHT?-sqrt((CAUGHT-b)/CAUGHT):sqrt((b-CAUGHT)/(WIDEST-CAUGHT));
 return ((.5+.5*s)*(ROWS-1.)+.5)/ROWS;}
float cloud(vec2 q,float far){return textureLod(dust,q,far).r;}
/* A ring of sinew: how much light comes from a place of it, how hot that is, and how much of what is behind
 * it covers. */
vec3 sinew(int k,float r,float phi,vec2 e,vec2 q,float lap){
 vec3 n=axis[k],to=r*vec3(sin(phi)*e,cos(phi));float row_=.13+.31*float(k);
/* Nothing finer than a letter. */
 float far=max(log2(130.*cell.x/(size*r)),0.)+lap;
 float turn=atan(dot(to,cross(n,arm[k])),dot(to,arm[k]))/(2.*PI),omega=.70711*pow(r,-1.5);
 float mid=.5*(RING[k].x+RING[k].y),drift=turn-.70711*pow(mid,-1.5)*seconds*1.15;
/* Torn at both edges. From the inner one shreds hang down into the ring below, wound up by it. */
 float rag=cloud(vec2(drift*2.,row_),far)-.5,shred=cloud(vec2(drift*4.+.75*log2(r),row_+.17),far);
 float hang=smoothstep(.50,.78,shred);if(lap>3.)rag=hang=0.;
 float lo=RING[k].x+(k>0?1.5*rag-2.7*hang:0.),hi=min(RING[k].y+2.2*rag+.5*hang,2.4+disc*9.8);
 if(r<lo||r>hi)return vec3(0.);
/* Kepler shears whatever is drawn on it without end: two layers, each new when it is not seen. */
 float v=log2(r),t=seconds/3.4,meat=0.,cord=0.;
 for(int i=0;i<2;i++){float f=fract(t+.5*float(i)),w=1.-abs(2.*f-1.),s=floor(t+.5*float(i));
  vec2 o=vec2(.37*s,.61*s+.5*float(i));float u=turn-omega*f*3.4*7.;
  float m=cloud(vec2(u*2.,v*1.3)+o,far);vec2 c=vec2(u*2.+.12*m,v*1.9+.42*m)+o.yx;
  meat+=w*m;cord+=w*(1.-abs(2.*cloud(c,far+.4)-1.));}
/* The third time around all of it is within a letter. */
 if(lap>3.){cord=.80;meat=.6;}
/* The energy of light from there, to that of the same light where it was sent: gravity takes some,
 * and what comes towards us at half the speed of light gives some. Exact, for circles. */
 float g=sqrt(1.-1.5/max(r,1.8))/(1.-omega*(n.x*q.y-n.y*q.x));
 float edge=smoothstep(lo,lo+.35+.5*float(k),r)*smoothstep(hi,hi-.6-.25*float(k),r);
 float strand=smoothstep(.58,.93,cord+.40*(meat-.5)),gap=1.-smoothstep(.45,.75,cord+.5*(meat-.5));
/* The heartbeat runs down to the hole. */
 float wave=r-mix(13.,1.5,beat);wave=exp(-wave*wave*.45);
/* What is near is hot, as in any disc; what is thick is lit from there. */
 float flux=pow(3./r,3.)*max(1.-sqrt(2.2/r),0.)*9.5,warm=pow(flux,.30)*pow(g,1.5)*pow(glow,.10)*(k==0?1.28:1.);
 float lit=k==0?(.62+.60*strand)*pow(g,1.5)*1.45:(.03+.92*strand)*.86*pow(6./r,.55)*pow(g,1.4);
 lit=lit*pow(glow,.3)*(1.+.45*wave)+.26*gap*wave;
/* The blade before the shadow is what is nearest of it, and all of its light gets here. */
 if(k==0&&lap==0.&&length(q)<CAUGHT){lit*=1.5;edge=min(1.,edge*2.);warm+=.22;}
 return vec3(lit*edge,warm+.30*wave*strand,clamp(edge*2.5,0.,1.));}
vec3 under(vec2 q,float lod){vec2 o=vec2(q.x,-q.y)*size;vec2 b=middle+step_.xy*o.x+step_.zw*o.y;
 return textureLod(behind,(b-part.xy)/part.zw,lod).rgb;}
/* Adds what one ray brings: light, light times its heat; and of the desktop its colour, its share, and how
 * far from here it was. */
void seen(vec2 q,inout vec2 light,inout vec4 back,inout float bent){
 float far=max(length(q),1e-3);vec2 e=q/far;
/* The shadow of a hole that spins is flat where it comes towards us. Its outline is Kerr's, and so is
 * how that fades far out: a ray there passes it as one farther out, or nearer, would if it stood. */
 vec2 up=normalize(axis[0].xy);float s=dot(e,vec2(-up.y,up.x));
 float cut=mix(CAUGHT,shape.x+s*(shape.y+s*(shape.z+s*shape.w)),depth);
 float b=far<cut?far*CAUGHT/cut:far+CAUGHT-cut,y=row(min(b,WIDEST));
 float open=1.;
 if(disc>0.&&far<WIDEST){
  vec3 f;for(int k=0;k<3;k++){f[k]=atan(axis[k].z,-dot(e,axis[k].xy));if(f[k]<0.)f[k]+=PI;}
  ivec3 o=ivec3(0,1,2);if(f[o.x]>f[o.y])o.xy=o.yx;if(f[o.y]>f[o.z])o.yz=o.zy;if(f[o.x]>f[o.y])o.xy=o.yx;
/* From us along the ray. The third time around is the ring of light that went all the way round. */
  for(int i=0;i<9;i++){
   int k=o[i%3],lap=i/3;float phi=f[k]+PI*float(lap);
   float u=texture(paths,vec2((phi/AROUND*(STEPS-1.)+.5)/STEPS,y)).r;
   if(u<=.075||u>=.45||open<.02)continue;
   vec3 c=sinew(k,1./u,phi,e,q,1.6*float(lap));light+=open*c.x*(1.+.8*float(lap))*vec2(1.,c.y);
/* By day what glows too little for a letter would be a hole in the picture. There one sees through it. */
   open*=1.-c.z*(day?smoothstep(.03,.14,c.x):1.);}}
/* What it throws out along its axis while it gives something back, wound up by the spin. */
 if(jet>0.){
  float along=dot(q,up),off=dot(q,vec2(up.y,-up.x)),to=abs(along);
  float w=.34+.10*to,x=off/w,on=exp(-x*x*1.2)*smoothstep(1.6,3.2,to)*exp(-to*.08)*smoothstep(WIDEST,.7*WIDEST,to);
  float coil=.5+.5*sin(to*2.1-seconds*17.+3.*x*sign(along));
  float c=on*jet*(.40+1.25*coil*coil)*(along>0.?1.:.7);light+=open*c*vec2(1.,.62+.5*coil*on);}
 if(b<CAUGHT){held+=1.;return;}
/* The desktop is a wall behind the hole. What comes from beside the hole or from our side is dark. */
 float turned=texture(paths,vec2(.5/STEPS,y)).g*depth*(1.-smoothstep(.62*WIDEST,WIDEST,far));
 float from=far-8.*tan(min(turned,1.45));
/* And space itself goes around with it. */
 float drag=2.1*depth/(b*b)*(1.-smoothstep(.5*WIDEST,WIDEST,far)),sd=sin(drag),cd=cos(drag);
 vec2 to=vec2(e.x*cd-e.y*sd,e.x*sd+e.y*cd)*clamp(from,-WIDEST,WIDEST);
 float dark=smoothstep(1.05,1.42,turned),there=open*(1.-dark);held+=dark;
 back+=there*vec4(under(to,1.5),1.);bent=max(bent,distance(to,q)*size);}
/* The five inks of the eye, from ash through flesh to blood that dries. */
vec3 tint(float hot){return hot>.92?ash:hot>.80?mix(ash,blood,.333):hot>.68?mix(ash,blood,.667):hot>.30?blood:mix(night,blood,.6);}
void main(){
 vec2 p=(first+(floor(gl_FragCoord.xy)+.5)*cell-at)/size;p.y=-p.y;float b=length(p),bent=0.;
 result=vec4(0.,0.,0.,1.);if(b>=wide)return;day=distance(ground,night)>.05;
 vec2 light=vec2(0.),w=cell/size;vec4 back=vec4(0.);
 for(int i=0;i<6;i++)seen(p+w*vec2(float(i%2)*.5-.25,float(i/2)*.333-.333),light,back,bent);
 light/=6.;back/=6.;
/* The last of its mass goes at once, as light. */
 if(flash>0.){float d=b/wide,ring=(d-.62*(1.-flash)-.18)*8.,ch=cloud(p*.11+.3,0.);
  float c=flash*(1.5*exp(-d*d*34.)+(.35+.9*ch)*exp(-ring*ring)*(1.-d));light+=c*vec2(1.,exp(-d*d*16.)*1.2+.25);back*=1.-min(1.,c);}
 if(light.x<.012&&bent<.5*cell.x&&back.a>.99)return;
 float hot=light.y/max(light.x,1e-4),lit=min(light.x,1.);
 vec3 d=back.rgb-ground*back.a;float is=max(max(abs(d.r),abs(d.g)),abs(d.b));
 vec3 most=abs(ash-night);float full=max(max(most.r,most.g),most.b);
/* A letter of the hole, or of what is behind it: never two in a place. */
 if(lit>(day?.06:0.)&&lit*.45*full>is){
  int level=int(ceil(lit*15.));vec3 c=tint(hot);
  result=vec4(mix(mix(night,c,.6),c,float(level-1)/14.),float(level+32)/255.);return;}
 if(is<.012){result=vec4(0.,0.,0.,(held>3.?32.:0.)/255.);return;}
 int level=0;while(level<14&&inked[level]*full*(.6+.4*float(level)/14.)<is)level++;
 result=vec4(clamp(ground+d/inked[level],0.,1.),float(level+1)/255.);}
";
const HOLE_FRAGMENT: &str = "#version 300 es
precision highp float;precision highp int;
uniform highp sampler2D cells,ramp;uniform vec2 first,cell;uniform vec3 ground,night;in vec2 q;out vec4 result;
void main(){
 vec2 c=floor((q-first)/cell);vec4 what=texelFetch(cells,ivec2(c),0);int level=int(what.a*255.+.5);if(level==255)discard;
 vec3 below=level>=32?night:ground;level&=31;if(level==0){result=vec4(below,1.);return;}
 ivec2 in_=ivec2((q-first-c*cell)/cell*vec2(GLYPH));
 result=vec4(mix(below,what.rgb,texelFetch(ramp,ivec2((level-1)*GLYPH.x+in_.x,in_.y),0).r),1.);}
";

const CARD_VERTEX: &str = "#version 300 es
precision highp float;
uniform vec4 axes,box;uniform vec2 origin;uniform float rim;out vec2 q;
void main(){q=mix(vec2(-rim),box.zw+rim,vec2(gl_VertexID&1,gl_VertexID>>1));vec2 a=box.xy+q;
 gl_Position=vec4(origin+axes.xy*a.x+axes.zw*a.y,0.,1.);}
";
const CARD_FRAGMENT: &str = "#version 300 es
precision highp float;
uniform sampler2D shot;uniform vec4 box;uniform float rim,there,dim,text;uniform vec3 edge,ground;in vec2 q;out vec4 result;
void main(){
 vec2 uv=q/box.zw;bool in_=all(greaterThanEqual(q,vec2(0.)))&&all(lessThan(q,box.zw));
 if(text>.5){float on=in_?texture(shot,uv).r:0.;result=mix(vec4(ground*.82,.82),vec4(edge,1.),on)*there;return;}
 vec4 c=in_?texture(shot,uv):vec4(edge,1.);
 if(in_){c.rgb=mix(ground*c.a,c.rgb,dim)+ground*(1.-c.a);c.a=1.;}
 result=c*there;}
";

struct Program {
    id: c_uint,
}

impl Program {
    /// SAFETY: a context is current.
    unsafe fn new(vertex: &str, fragment: &str) -> Option<Program> {
        // The numbers of `geodesic` have one home.
        let known = format!(
            "\n#define WIDEST {WIDEST:.6}\n#define CAUGHT {CAUGHT:.9}\n#define AROUND {AROUND:.9}\n#define ROWS {:.1}\n#define STEPS {:.1}\n#define GLYPH ivec2({WIDTH},{HEIGHT})\n",
            geodesic::ROWS as f64,
            geodesic::STEPS as f64
        );
        // SAFETY: plain GL calls; the strings live through them.
        unsafe {
            let id = glCreateProgram();
            for (kind, text) in [(VERTEX_SHADER, vertex), (FRAGMENT_SHADER, fragment)] {
                let (version, rest) = text.split_once('\n')?;
                let text = format!("{version}{known}{rest}\0");
                let shader = glCreateShader(kind);
                glShaderSource(shader, 1, &text.as_ptr().cast(), ptr::null());
                glCompileShader(shader);
                if cfg!(debug_assertions) || std::env::var_os("BLACK_HOLE_DEBUG").is_some() {
                    let mut log = [0u8; 2048];
                    glGetShaderInfoLog(
                        shader,
                        log.len() as c_int,
                        ptr::null_mut(),
                        log.as_mut_ptr().cast(),
                    );
                    if log[0] != 0 {
                        eprintln!("{}", String::from_utf8_lossy(&log));
                    }
                }
                glAttachShader(id, shader);
                glDeleteShader(shader);
            }
            glLinkProgram(id);
            let mut linked = 0;
            glGetProgramiv(id, LINK_STATUS, &mut linked);
            if linked == 0 {
                glDeleteProgram(id);
                return None;
            }
            Some(Program { id })
        }
    }

    fn at(&self, name: &CStr) -> c_int {
        // SAFETY: a plain GL call; a program only exists while a context does.
        unsafe { glGetUniformLocation(self.id, name.as_ptr()) }
    }

    /// SAFETY: a context is current.
    unsafe fn start(&self, view: &Place) {
        let (w, h) = (2.0 / view.width as f32, 2.0 / view.height as f32);
        let [x, y] = view.origin.map(|v| v as f32);
        let ([a, b], [c, d]) = (view.right.map(|v| v as f32), view.down.map(|v| v as f32));
        // SAFETY: plain GL calls.
        unsafe {
            glUseProgram(self.id);
            glUniform4f(self.at(c"axes"), a * w, b * h, c * w, d * h);
            glUniform2f(self.at(c"origin"), x * w - 1.0, y * h - 1.0);
        }
    }

    /// SAFETY: a context is current, and this program is in use.
    unsafe fn set(&self, all: &[(&CStr, &[f64])]) {
        for (name, v) in all {
            let at = self.at(name);
            // SAFETY: plain GL calls.
            unsafe {
                match v.iter().map(|v| *v as f32).collect::<Vec<_>>()[..] {
                    [x] => glUniform1f(at, x),
                    [x, y] => glUniform2f(at, x, y),
                    [x, y, z] => glUniform3f(at, x, y, z),
                    [x, y, z, w] => glUniform4f(at, x, y, z, w),
                    _ => unreachable!("a uniform has one to four numbers"),
                }
            }
        }
    }
}

/// What the hole is printed in. On a wall that is brighter than its letters the dark is that of the letters,
/// and the light that of the wall.
#[derive(Clone, Copy)]
struct Inks {
    ground: [f64; 3],
    night: [f64; 3],
    ash: [f64; 3],
    blood: [f64; 3],
}

impl Inks {
    fn of(ink: Ink) -> Inks {
        let part = |c: u32| [16, 8, 0].map(|by| f64::from(c >> by & 0xff) / 255.0);
        let [ground, pale, blood] = [ink.ground, ink.pale, ink.blood].map(part);
        let shines = |c: [f64; 3]| 0.3 * c[0] + 0.6 * c[1] + 0.1 * c[2];
        let (night, ash) = if !ink.negative() {
            (ground, pale)
        } else if shines(ground) > shines(blood) {
            (pale, ground)
        } else {
            // The blood is what shines most there, and what is hot has to shine more.
            (pale, blood.map(|v| v + 0.4 * (1.0 - v)))
        };
        Inks {
            ground,
            night,
            ash,
            blood,
        }
    }
}

/// The ramp of the eye side by side, as heavy as `ink` prints it, and the share of its place that each
/// letter fills.
fn ramp(ink: Ink) -> (Vec<u8>, [f32; RAMP.len()]) {
    let press = ink.press();
    let mut px = vec![0; RAMP.len() * WIDTH * HEIGHT];
    let mut inked = [0.0; RAMP.len()];
    for (level, glyph) in RAMP.iter().enumerate() {
        for (y, row) in glyph.iter().enumerate() {
            for (x, coverage) in row.iter().enumerate() {
                let on = press(u32::from(*coverage)).min(255);
                px[(y * RAMP.len() + level) * WIDTH + x] = on as u8;
                inked[level] += on as f32 / (255 * WIDTH * HEIGHT) as f32;
            }
        }
    }
    // More of it for each step, so that the first that is enough can be looked for.
    for level in 1..inked.len() {
        inked[level] = inked[level].max(inked[level - 1] * 1.01);
    }
    (px, inked)
}

/// How much ink a letter has in each of the places where a window is sampled, around none and of length one:
/// its product with a sample says how alike they are, whatever the colours.
fn shapes(font: &Font) -> Vec<f32> {
    let (w, h) = (font.width as usize, font.height as usize);
    let mut all = Vec::with_capacity(LETTERS * SAMPLES[0] * SAMPLES[1]);
    for px in font.letters.chunks_exact(w * h).take(LETTERS) {
        let mut one = [0.0f32; SAMPLES[0] * SAMPLES[1]];
        for y in 0..h * SAMPLES[1] {
            for x in 0..w * SAMPLES[0] {
                one[y / h * SAMPLES[0] + x / w] +=
                    f32::from(px[y / SAMPLES[1] * w + x / SAMPLES[0]]);
            }
        }
        let mean = one.iter().sum::<f32>() / one.len() as f32;
        let long = one.iter().map(|v| (v - mean).powi(2)).sum::<f32>().sqrt();
        all.extend(one.map(|v| (v - mean) / long.max(1e-3)));
    }
    all
}

/// SAFETY: a context is current.
unsafe fn texture(kind: c_uint, small: c_int, large: c_int, wrap: c_int) -> c_uint {
    let mut id = 0;
    // SAFETY: plain GL calls.
    unsafe {
        glGenTextures(1, &mut id);
        glBindTexture(kind, id);
        for (what, value) in [
            (MIN_FILTER, small),
            (MAG_FILTER, large),
            (WRAP_S, wrap),
            (WRAP_T, wrap),
            (WRAP_R, wrap),
        ] {
            glTexParameteri(kind, what, value);
        }
    }
    id
}

struct Picture {
    key: u64,
    shot: c_uint,
    /// The way of a sheet, or the text below a card.
    more: c_uint,
    /// What is written in a window, how many letters that is, and where the first is.
    read: c_uint,
    letters: [i32; 2],
    from: [i32; 2],
}

/// A texture to draw into, and its size.
#[derive(Clone, Copy, Default)]
struct Grid {
    id: c_uint,
    size: [i32; 2],
}

/// What GL holds of one hole.
pub struct Painter {
    read: Program,
    fall: Program,
    text: Program,
    weigh: Program,
    hole: Program,
    card: Program,
    paths: c_uint,
    dust: c_uint,
    /// The letters of the terminal, how they look to the reader, and the code of what is bare.
    letters: c_uint,
    shapes: c_uint,
    code: c_uint,
    letter: [i32; 2],
    /// Those of the eye, in this ink.
    ramp: c_uint,
    inked: [f32; RAMP.len()],
    ink: Option<Ink>,
    /// The outline of its shadow, as `kerr` has it.
    shape: [f64; 4],
    behind: Grid,
    /// One texel for a letter: of the windows, and of the hole.
    fallen: Grid,
    cells: Grid,
    frame: c_uint,
    sheets: Vec<Picture>,
    cards: Vec<Picture>,
}

/// SAFETY: a context is current; `px` is null or holds as much as the size says.
unsafe fn upload(kind: (c_int, c_uint, c_uint), size: [i32; 2], px: *const c_void) {
    // SAFETY: plain GL calls.
    unsafe {
        glPixelStorei(UNPACK_ALIGNMENT, 1);
        let (inside, format, each) = kind;
        glTexImage2D(TEXTURE_2D, 0, inside, size[0], size[1], 0, format, each, px);
        glPixelStorei(UNPACK_ALIGNMENT, 4);
    }
}

const BYTES: (c_int, c_uint, c_uint) = (R8, RED, BYTE);
const COLOURS: (c_int, c_uint, c_uint) = (RGBA8, RGBA, BYTE);

impl Grid {
    /// At least this large, in steps of `by`.
    ///
    /// SAFETY: a context is current.
    unsafe fn fit(&mut self, size: [i32; 2], by: i32) {
        if (0..2).any(|k| size[k] > self.size[k]) {
            self.size = [0, 1].map(|k| ((size[k] + by - 1) / by * by).max(self.size[k]));
            // SAFETY: plain GL calls.
            unsafe {
                glBindTexture(TEXTURE_2D, self.id);
                upload(COLOURS, self.size, ptr::null());
                glBindTexture(TEXTURE_2D, 0);
            }
        }
    }
}

/// Clouds that go on at every edge, as light as they are thick.
pub fn dust() -> Vec<u8> {
    let chance = |x: usize, y: usize, seed: u32| {
        let mut h = (x as u32).wrapping_mul(0x9E37_79B1)
            ^ (y as u32).wrapping_mul(0x85EB_CA77)
            ^ seed.wrapping_mul(0xC2B2_AE3D);
        h = (h ^ (h >> 15)).wrapping_mul(0x2C1B_3C6D);
        h = (h ^ (h >> 12)).wrapping_mul(0x297A_2D39);
        (h ^ (h >> 15)) as f32 / u32::MAX as f32
    };
    let mut all = vec![0.0f32; DUST * DUST];
    let mut part = 0.5;
    for (octave, cells) in [8usize, 16, 32, 64, 128].into_iter().enumerate() {
        for (i, v) in all.iter_mut().enumerate() {
            let at = [i % DUST, i / DUST].map(|v| v as f32 * cells as f32 / DUST as f32);
            let (cell, f) = (at.map(|v| v as usize), at.map(|v| v.fract()));
            let f = f.map(|v| v * v * (3.0 - 2.0 * v));
            let corner = |x: usize, y: usize| {
                chance((cell[0] + x) % cells, (cell[1] + y) % cells, octave as u32)
            };
            let (a, b) = (
                corner(0, 0) * (1.0 - f[0]) + corner(1, 0) * f[0],
                corner(0, 1) * (1.0 - f[0]) + corner(1, 1) * f[0],
            );
            *v += part * (a * (1.0 - f[1]) + b * f[1]);
        }
        part *= 0.55;
    }
    let (least, most) = all
        .iter()
        .fold((f32::MAX, f32::MIN), |(l, m), v| (l.min(*v), m.max(*v)));
    all.iter()
        .map(|v| ((v - least) / (most - least) * 255.0) as u8)
        .collect()
}

impl Painter {
    /// # Safety
    /// wlroots' context is current, here and in every other call.
    pub unsafe fn new(font: &Font) -> Option<Painter> {
        let letter = [font.width, font.height];
        if letter.iter().any(|side| *side < 2)
            || font.letters.len() < LETTERS * (letter[0] * letter[1]) as usize
            || font.code.is_empty()
        {
            return None;
        }
        // SAFETY: plain GL calls; the pixels outlive the uploads.
        unsafe {
            let read = Program::new(WHOLE_VERTEX, READ_FRAGMENT)?;
            let fall = Program::new(FALL_VERTEX, FALL_FRAGMENT)?;
            let text = Program::new(PRINT_VERTEX, TEXT_FRAGMENT)?;
            let weigh = Program::new(WHOLE_VERTEX, WEIGH_FRAGMENT)?;
            let hole = Program::new(PRINT_VERTEX, HOLE_FRAGMENT)?;
            let card = Program::new(CARD_VERTEX, CARD_FRAGMENT)?;
            let made = |filter: c_int, wrap: c_int, kind, size, px| {
                let id = texture(
                    TEXTURE_2D,
                    filter,
                    if filter == MIPMAPS { LINEAR } else { filter },
                    wrap,
                );
                upload(kind, size, px);
                id
            };
            let table = geodesic::table();
            let paths = made(
                LINEAR,
                CLAMP,
                (RG16F, RG, FLOAT),
                [geodesic::STEPS as i32, geodesic::ROWS as i32],
                table.as_ptr().cast(),
            );
            let px = dust();
            let clouds = made(MIPMAPS, REPEAT, BYTES, [DUST as i32; 2], px.as_ptr().cast());
            glGenerateMipmap(TEXTURE_2D);
            let letters = made(
                NEAREST,
                CLAMP,
                BYTES,
                [letter[0], letter[1] * LETTERS as i32],
                font.letters.as_ptr().cast(),
            );
            let shape = shapes(font);
            let shapes = made(
                NEAREST,
                CLAMP,
                (RGBA32F, RGBA, FLOAT),
                [SAMPLES[1] as i32, LETTERS as i32],
                shape.as_ptr().cast(),
            );
            let code = made(
                NEAREST,
                CLAMP,
                BYTES,
                [font.code.len().min(2048) as i32, 1],
                font.code.as_ptr().cast(),
            );
            let grid = |filter| Grid {
                id: texture(
                    TEXTURE_2D,
                    filter,
                    if filter == MIPMAPS { LINEAR } else { filter },
                    CLAMP,
                ),
                size: [0; 2],
            };
            let (behind, fallen, cells) = (grid(MIPMAPS), grid(NEAREST), grid(NEAREST));
            let ramp = texture(TEXTURE_2D, NEAREST, NEAREST, CLAMP);
            glBindTexture(TEXTURE_2D, 0);
            let mut frame = 0;
            glGenFramebuffers(1, &mut frame);
            for (program, units) in [
                (&read, [c"shot", c"shapes", c"code"]),
                (&fall, [c"mark", c"flow", c"flow"]),
                (&text, [c"cells", c"letters", c"shot"]),
                (&weigh, [c"behind", c"paths", c"dust"]),
                (&hole, [c"cells", c"ramp", c"ramp"]),
                (&card, [c"shot"; 3]),
            ] {
                glUseProgram(program.id);
                for (unit, name) in units.iter().enumerate().rev() {
                    glUniform1i(program.at(name), unit as c_int);
                }
            }
            glUseProgram(0);
            Some(Painter {
                read,
                fall,
                text,
                weigh,
                hole,
                card,
                paths,
                dust: clouds,
                letters,
                shapes,
                code,
                letter,
                ramp,
                inked: [0.0; RAMP.len()],
                ink: None,
                shape: kerr::outline(kerr::SPIN, kerr::TILT),
                behind,
                fallen,
                cells,
                frame,
                sheets: Vec::new(),
                cards: Vec::new(),
            })
        }
    }

    /// # Safety
    /// As for `new`.
    pub unsafe fn free(self) {
        // SAFETY: plain GL calls.
        unsafe {
            for picture in self.sheets.iter().chain(&self.cards) {
                glDeleteTextures(3, [picture.shot, picture.more, picture.read].as_ptr());
            }
            let all = [
                self.paths,
                self.dust,
                self.letters,
                self.shapes,
                self.code,
                self.ramp,
                self.behind.id,
                self.fallen.id,
                self.cells.id,
            ];
            glDeleteTextures(all.len() as c_int, all.as_ptr());
            glDeleteFramebuffers(1, &self.frame);
            for program in [
                &self.read,
                &self.fall,
                &self.text,
                &self.weigh,
                &self.hole,
                &self.card,
            ] {
                glDeleteProgram(program.id);
            }
        }
    }

    /// Runs `draw` with a texture of at least this size to draw into, and leaves what was bound before.
    ///
    /// SAFETY: as for `new`.
    unsafe fn onto(&self, grid: &mut Grid, size: [i32; 2], draw: impl FnOnce(&Painter)) {
        let (mut was, mut view) = (0, [0; 4]);
        // SAFETY: plain GL calls.
        unsafe {
            glGetIntegerv(DRAW_BINDING, &mut was);
            glGetIntegerv(VIEWPORT, view.as_mut_ptr());
            grid.fit(size, 1);
            glBindFramebuffer(DRAW_FRAMEBUFFER, self.frame);
            glFramebufferTexture2D(DRAW_FRAMEBUFFER, COLOR_ATTACHMENT, TEXTURE_2D, grid.id, 0);
            glViewport(0, 0, size[0], size[1]);
            glDisable(SCISSOR_TEST);
            glDisable(BLEND);
            draw(self);
            glFramebufferTexture2D(DRAW_FRAMEBUFFER, COLOR_ATTACHMENT, TEXTURE_2D, 0, 0);
            glBindFramebuffer(DRAW_FRAMEBUFFER, was as c_uint);
            glViewport(view[0], view[1], view[2], view[3]);
        }
    }

    /// Copies `size` pixels of a framebuffer into a new texture that can be drawn at any size.
    ///
    /// SAFETY: as for `new`; `from` is a framebuffer.
    unsafe fn copy(&self, from: c_uint, size: [i32; 2]) -> c_uint {
        let mut was = [0; 2];
        // SAFETY: plain GL calls.
        unsafe {
            glGetIntegerv(DRAW_BINDING, &mut was[0]);
            glGetIntegerv(READ_BINDING, &mut was[1]);
            let shot = texture(TEXTURE_2D, MIPMAPS, LINEAR, CLAMP);
            glTexImage2D(
                TEXTURE_2D,
                0,
                RGBA8,
                size[0],
                size[1],
                0,
                RGBA,
                BYTE,
                ptr::null(),
            );
            glDisable(SCISSOR_TEST);
            glBindFramebuffer(READ_FRAMEBUFFER, from);
            glBindFramebuffer(DRAW_FRAMEBUFFER, self.frame);
            glFramebufferTexture2D(DRAW_FRAMEBUFFER, COLOR_ATTACHMENT, TEXTURE_2D, shot, 0);
            glBlitFramebuffer(
                0,
                0,
                size[0],
                size[1],
                0,
                0,
                size[0],
                size[1],
                COLOR_BUFFER,
                NEAREST as c_uint,
            );
            glGenerateMipmap(TEXTURE_2D);
            glFramebufferTexture2D(DRAW_FRAMEBUFFER, COLOR_ATTACHMENT, TEXTURE_2D, 0, 0);
            glBindTexture(TEXTURE_2D, 0);
            glBindFramebuffer(DRAW_FRAMEBUFFER, was[0] as c_uint);
            glBindFramebuffer(READ_FRAMEBUFFER, was[1] as c_uint);
            shot
        }
    }

    /// The picture of a window, new or again; `text` is a corner of a letter in it.
    ///
    /// # Safety
    /// As for `new`; `from` is a framebuffer of at least that size.
    pub unsafe fn sheet_picture(
        &mut self,
        sheet: &Sheet,
        from: c_uint,
        size: [i32; 2],
        text: [i32; 2],
    ) {
        // The first letter begins at the edge or before it, the last ends there or behind.
        let first = [0, 1].map(|k| -(-text[k]).rem_euclid(self.letter[k]));
        let letters = [0, 1].map(|k| (size[k] - first[k] + self.letter[k] - 1) / self.letter[k]);
        // SAFETY: plain GL calls; the way outlives its upload.
        unsafe {
            let shot = self.copy(from, size);
            let mut read = Grid {
                id: texture(TEXTURE_2D, NEAREST, NEAREST, CLAMP),
                size: [0; 2],
            };
            self.onto(&mut read, letters, |it| {
                glUseProgram(it.read.id);
                it.bind([shot, it.shapes, it.code].map(|id| (TEXTURE_2D, id)));
                it.read.set(&[
                    (c"size", &size.map(f64::from)),
                    (c"cell", &it.letter.map(f64::from)),
                    (c"from", &first.map(f64::from)),
                ]);
                glDrawArrays(TRIANGLE_STRIP, 0, 3);
                it.bind([(TEXTURE_2D, 0); 3]);
                glUseProgram(0);
            });
            if let Some(picture) = self
                .sheets
                .iter_mut()
                .find(|picture| picture.key == sheet.key)
            {
                glDeleteTextures(2, [picture.shot, picture.read].as_ptr());
                (picture.shot, picture.read) = (shot, read.id);
                (picture.letters, picture.from) = (letters, first);
                return;
            }
            let more = texture(TEXTURE_3D, LINEAR, LINEAR, CLAMP);
            glTexImage3D(
                TEXTURE_3D,
                0,
                RG16F,
                WIDE as c_int,
                HIGH as c_int,
                MOMENTS as c_int,
                0,
                RG,
                FLOAT,
                sheet.fall.flow.as_ptr().cast(),
            );
            glBindTexture(TEXTURE_3D, 0);
            self.sheets.push(Picture {
                key: sheet.key,
                shot,
                more,
                read: read.id,
                letters,
                from: first,
            });
        }
    }

    /// # Safety
    /// As for `new`.
    pub unsafe fn sheet_drop(&mut self, key: u64) {
        self.sheets.retain(|picture| {
            if picture.key == key {
                // SAFETY: a plain GL call.
                unsafe { glDeleteTextures(3, [picture.shot, picture.more, picture.read].as_ptr()) };
            }
            picture.key != key
        });
    }

    /// The picture of a card, made smaller than the window by halves until it is near what is shown;
    /// and its text, one byte a pixel.
    ///
    /// # Safety
    /// As for `sheet_picture`; `label` holds as many pixels as it says.
    pub unsafe fn card_picture(
        &mut self,
        key: u64,
        from: c_uint,
        size: [i32; 2],
        shown: f64,
        label: &[u8],
        label_size: [i32; 2],
    ) {
        // SAFETY: plain GL calls; the label outlives its upload.
        unsafe {
            let mut shot = self.copy(from, size);
            let level = (f64::from(size[0]) / shown).log2().floor().clamp(0.0, 6.0) as i32;
            if level > 0 {
                let small = size.map(|side| (side >> level).max(1));
                let mut read = 0;
                glGenFramebuffers(1, &mut read);
                let mut was = 0;
                glGetIntegerv(READ_BINDING, &mut was);
                glBindFramebuffer(READ_FRAMEBUFFER, read);
                glFramebufferTexture2D(READ_FRAMEBUFFER, COLOR_ATTACHMENT, TEXTURE_2D, shot, level);
                let less = self.copy(read, small);
                glDeleteFramebuffers(1, &read);
                glBindFramebuffer(READ_FRAMEBUFFER, was as c_uint);
                glDeleteTextures(1, &shot);
                shot = less;
            }
            let more = texture(TEXTURE_2D, LINEAR, LINEAR, CLAMP);
            glPixelStorei(UNPACK_ALIGNMENT, 1);
            glTexImage2D(
                TEXTURE_2D,
                0,
                R8,
                label_size[0],
                label_size[1],
                0,
                RED,
                BYTE,
                label.as_ptr().cast(),
            );
            glPixelStorei(UNPACK_ALIGNMENT, 4);
            glBindTexture(TEXTURE_2D, 0);
            self.cards.push(Picture {
                key,
                shot,
                more,
                read: 0,
                letters: [0; 2],
                from: [0; 2],
            });
        }
    }

    /// SAFETY: as for `new`.
    unsafe fn bind(&self, textures: [(c_uint, c_uint); 3]) {
        for (unit, (kind, id)) in textures.into_iter().enumerate().rev() {
            // SAFETY: plain GL calls.
            unsafe {
                glActiveTexture(TEXTURE0 + unit as c_uint);
                glBindTexture(kind, id);
            }
        }
    }

    /// Draws a hole and all its windows into the framebuffer that is bound; `clip` is the part of it
    /// that may change, as x, y, width and height.
    ///
    /// # Safety
    /// As for `new`, with the buffer `view` describes bound to draw into.
    pub unsafe fn paint(&mut self, hole: &Hole, ink: Ink, view: &Place, clip: [i32; 4]) {
        let inks = Inks::of(ink);
        // SAFETY: plain GL calls.
        unsafe {
            if self.ink != Some(ink) {
                let (px, inked) = ramp(ink);
                glBindTexture(TEXTURE_2D, self.ramp);
                let size = [RAMP.len() * WIDTH, HEIGHT].map(|side| side as i32);
                upload(BYTES, size, px.as_ptr().cast());
                (self.inked, self.ink) = (inked, Some(ink));
            }
            glScissor(clip[0], clip[1], clip[2], clip[3]);
            for i in 0..self.sheets.len() {
                if let Some(sheet) = hole
                    .sheet(self.sheets[i].key)
                    .filter(|sheet| sheet.time < sheet.fall.over)
                {
                    self.sheet(hole, sheet, i, &inks, view);
                }
            }
            let order = if hole.cards.busy() {
                hole.cards.order()
            } else {
                Vec::new()
            };
            let cards: Vec<_> = order.iter().map(|i| &hole.cards.all[*i]).collect();
            for card in cards
                .iter()
                .filter(|card| hole.cards.shown(card, hole.size, [0.0; 2], [0.0; 2]).depth < 0.0)
            {
                self.card(hole, card.key, &inks, view);
            }
            self.hole(hole, &inks, view);
            for card in cards
                .iter()
                .filter(|card| hole.cards.shown(card, hole.size, [0.0; 2], [0.0; 2]).depth >= 0.0)
            {
                self.card(hole, card.key, &inks, view);
            }
            self.bind([(TEXTURE_2D, 0); 3]);
            glUseProgram(0);
            glEnable(BLEND);
            glDisable(SCISSOR_TEST);
        }
    }

    /// SAFETY: as for `paint`.
    unsafe fn sheet(
        &mut self,
        hole: &Hole,
        sheet: &Sheet,
        which: usize,
        inks: &Inks,
        view: &Place,
    ) {
        let look = hole.look();
        let place = sheet.place();
        let picture = &self.sheets[which];
        let (shot, more, read) = (picture.shot, picture.more, picture.read);
        let letters = picture.letters[0] * picture.letters[1];
        let from = picture.from.map(f64::from);
        let cell = self.letter.map(f64::from);
        // A letter that stands is where it was in the window, and the grid goes on from there.
        let first = [0, 1].map(|k| {
            let at = (place[k] + from[k]).round();
            at - (at / cell[k]).ceil() * cell[k]
        });
        let size = [0, 1].map(|k| ((hole.size[k] - first[k]) / cell[k]).ceil() as i32);
        let mut fallen = self.fallen;
        // SAFETY: plain GL calls.
        unsafe {
            self.onto(&mut fallen, size, |it| {
                glClearColor(0.0, 0.0, 0.0, 0.0);
                glClear(COLOR_BUFFER);
                glUseProgram(it.fall.id);
                it.bind([(TEXTURE_2D, read), (TEXTURE_3D, more), (TEXTURE_2D, 0)]);
                let grid = [first[0], first[1], f64::from(size[0]), f64::from(size[1])];
                it.fall.set(&[
                    (c"box", &place),
                    (c"grid", &grid),
                    (c"hole", &look.at),
                    (c"cell", &cell),
                    (c"from", &from),
                    (c"night", &inks.night),
                    (c"ash", &inks.ash),
                    (c"blood", &inks.blood),
                    (c"size", &[look.size]),
                    (c"seconds", &[hole.clock]),
                    (c"time", &[sheet.time]),
                ]);
                // What is written goes over what is not.
                for layer in 0..2 {
                    glUniform1i(it.fall.at(c"layer"), layer);
                    glDrawArrays(POINTS, 0, 9 * letters);
                }
                glActiveTexture(TEXTURE0 + 1);
                glBindTexture(TEXTURE_3D, 0);
                glActiveTexture(TEXTURE0);
            });
            self.fallen = fallen;
            glEnable(SCISSOR_TEST);
            glEnable(BLEND);
            self.bind([fallen.id, self.letters, shot].map(|id| (TEXTURE_2D, id)));
            self.text.start(view);
            self.text.set(&[
                (c"box", &[0.0, 0.0, hole.size[0], hole.size[1]]),
                (c"place", &place),
                (c"first", &first),
                (c"cell", &cell),
                (c"night", &inks.night),
            ]);
            glDrawArrays(TRIANGLE_STRIP, 0, 4);
        }
    }

    /// SAFETY: as for `paint`.
    unsafe fn hole(&mut self, hole: &Hole, inks: &Inks, view: &Place) {
        let look = hole.look();
        // The letters of the eye that it covers: they go out from the middle of the output.
        let dot = ((hole.size[0].min(hole.size[1]) / 1080.0) as i32).max(1);
        let cell = [WIDTH as i32 * dot, HEIGHT as i32 * dot].map(f64::from);
        let field = hole.field();
        let half = hole.size.map(|side| (side / 2.0).floor());
        let from = [0, 1].map(|k| ((field[k].max(0.0) - half[k]) / cell[k]).floor());
        let to = [0, 1].map(|k| ((field[k + 2].min(hole.size[k]) - half[k]) / cell[k]).ceil());
        let first = [0, 1].map(|k| half[k] + from[k] * cell[k]);
        let count = [0, 1].map(|k| (to[k] - from[k]) as i32);
        if count[0] < 1 || count[1] < 1 {
            return;
        }
        let last = [0, 1].map(|k| first[k] + f64::from(count[k]) * cell[k]);
        // The same box in the buffer.
        let ([a, b], [c, d]) = (view.right.map(f64::from), view.down.map(f64::from));
        let to = |x: f64, y: f64| {
            [
                f64::from(view.origin[0]) + a * x + c * y,
                f64::from(view.origin[1]) + b * x + d * y,
            ]
        };
        let (one, two) = (to(first[0], first[1]), to(last[0], last[1]));
        let low = [0, 1].map(|k| one[k].min(two[k]).floor().max(0.0) as i32);
        let most = [view.width, view.height];
        let high = [0, 1].map(|k| (one[k].max(two[k]).ceil() as i32).min(most[k]));
        let size = [0, 1].map(|k| high[k] - low[k]);
        if size[0] < 1 || size[1] < 1 {
            return;
        }
        let (mut behind, mut cells) = (self.behind, self.cells);
        // SAFETY: plain GL calls.
        unsafe {
            let mut was = [0; 2];
            glGetIntegerv(DRAW_BINDING, &mut was[0]);
            glGetIntegerv(READ_BINDING, &mut was[1]);
            behind.fit(size, 64);
            self.onto(&mut behind, size, |_| {
                glBindFramebuffer(READ_FRAMEBUFFER, was[0] as c_uint);
                glBlitFramebuffer(
                    low[0],
                    low[1],
                    high[0],
                    high[1],
                    0,
                    0,
                    size[0],
                    size[1],
                    COLOR_BUFFER,
                    NEAREST as c_uint,
                );
                glBindFramebuffer(READ_FRAMEBUFFER, was[1] as c_uint);
            });
            glBindTexture(TEXTURE_2D, behind.id);
            glGenerateMipmap(TEXTURE_2D);
            self.onto(&mut cells, count, |it| {
                glUseProgram(it.weigh.id);
                it.bind([behind.id, it.paths, it.dust].map(|id| (TEXTURE_2D, id)));
                let part = [
                    low[0].into(),
                    low[1].into(),
                    behind.size[0].into(),
                    behind.size[1].into(),
                ];
                it.weigh.set(&[
                    (c"at", &look.at),
                    (c"middle", &to(look.at[0], look.at[1])),
                    (c"step_", &[a, b, c, d]),
                    (c"part", &part),
                    (c"first", &first),
                    (c"cell", &cell),
                    (c"ground", &inks.ground),
                    (c"night", &inks.night),
                    (c"ash", &inks.ash),
                    (c"blood", &inks.blood),
                    (c"shape", &it.shape),
                    (c"size", &[look.size]),
                    (c"depth", &[look.depth]),
                    (c"disc", &[look.disc]),
                    (c"glow", &[look.glow]),
                    (c"seconds", &[hole.clock]),
                    (c"wide", &[look.wide]),
                    (c"flash", &[look.flash]),
                    (c"jet", &[look.jet]),
                    (c"beat", &[look.beat]),
                ]);
                glUniform1fv(
                    it.weigh.at(c"inked"),
                    it.inked.len() as c_int,
                    it.inked.as_ptr(),
                );
                // Up in the picture is up.
                let rings = kerr::rings(hole.clock, look.torn);
                for (name, which) in [(c"axis", 0), (c"arm", 1)] {
                    let all = rings.map(|ring| ring[which].map(|v| v as f32));
                    glUniform3fv(it.weigh.at(name), 3, all.as_ptr().cast());
                }
                glDrawArrays(TRIANGLE_STRIP, 0, 3);
            });
            (self.behind, self.cells) = (behind, cells);
            glEnable(SCISSOR_TEST);
            glDisable(BLEND);
            self.bind([cells.id, self.ramp, 0].map(|id| (TEXTURE_2D, id)));
            self.hole.start(view);
            self.hole.set(&[
                (c"box", &[first[0], first[1], last[0], last[1]]),
                (c"first", &first),
                (c"cell", &cell),
                (c"ground", &inks.ground),
                (c"night", &inks.night),
            ]);
            glDrawArrays(TRIANGLE_STRIP, 0, 4);
            glEnable(BLEND);
        }
    }

    /// SAFETY: as for `paint`.
    unsafe fn card(&self, hole: &Hole, key: u64, inks: &Inks, view: &Place) {
        let Some(card) = hole.cards.all.iter().find(|card| card.key == key) else {
            return;
        };
        let Some(picture) = self.cards.iter().find(|picture| picture.key == key) else {
            return;
        };
        let s = hole
            .cards
            .shown(card, hole.size, hole.heart(), hole.look().at);
        let mix = |a: [f64; 3], b: [f64; 3], k: f64| [0, 1, 2].map(|i| a[i] + (b[i] - a[i]) * k);
        let dry = mix(inks.night, inks.blood, 0.6);
        let edge = mix(dry, inks.ash, card.chosen);
        let dim = (0.80 + 0.14 * s.depth) * (1.0 - card.chosen) + card.chosen;
        let from = [0, 1].map(|k| (s.at[k] - s.size[k] / 2.0).round());
        let text = [
            (s.at[0] - card.label[0] / 2.0).round(),
            (from[1] + s.size[1]).round() + 7.0,
        ];
        // SAFETY: plain GL calls.
        unsafe {
            self.card.start(view);
            let at = |name: &CStr| self.card.at(name);
            self.card.set(&[(c"ground", &inks.night)]);
            glUniform1f(at(c"there"), s.there.min(1.0) as f32);
            glUniform1f(at(c"dim"), dim as f32);
            for (texture, corner, size, rim, is_text, edge) in [
                (picture.shot, from, s.size, 1.0 + card.chosen, 0.0, edge),
                (
                    picture.more,
                    text,
                    card.label,
                    4.0,
                    1.0,
                    mix(inks.blood, inks.ash, card.chosen),
                ),
            ] {
                glUniform4f(
                    at(c"box"),
                    corner[0] as f32,
                    corner[1] as f32,
                    size[0] as f32,
                    size[1] as f32,
                );
                glUniform1f(at(c"rim"), (rim as f32).round());
                glUniform1f(at(c"text"), is_text);
                self.card.set(&[(c"edge", &edge)]);
                glBindTexture(TEXTURE_2D, texture);
                glDrawArrays(TRIANGLE_STRIP, 0, 4);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use real_wall::ink::WHITE;

    #[test]
    fn a_brighter_letter_fills_more_of_its_place() {
        let (px, inked) = ramp(WHITE);
        assert_eq!(px.len(), RAMP.len() * WIDTH * HEIGHT);
        assert!(inked.windows(2).all(|two| two[1] > two[0]), "{inked:?}");
        assert!(inked[0] > 0.01 && inked[RAMP.len() - 1] > 0.3);
    }

    #[test]
    fn the_reader_knows_every_letter_from_the_others() {
        // Any font whose letters differ will do: a dot pattern for each.
        let (w, h) = (8, 16);
        let letters: Vec<u8> = (0..LETTERS * w * h)
            .map(|i| {
                let (letter, x, y) = (i / (w * h), i % w / 2, i / w % h / 2);
                let bit = (y * 4 + x) % 7;
                if (letter + 1) >> bit & 1 == 1 { 255 } else { 0 }
            })
            .collect();
        let font = Font {
            width: w as i32,
            height: h as i32,
            letters: &letters,
            code: b"x",
        };
        let all = shapes(&font);
        let shape = |l: usize| &all[l * 32..][..32];
        for one in 0..LETTERS {
            let alike = |other: usize| -> f32 {
                shape(one)
                    .iter()
                    .zip(shape(other))
                    .map(|(a, b)| a * b)
                    .sum()
            };
            assert!((alike(one) - 1.0).abs() < 1e-3);
            assert!((0..LETTERS).all(|other| other == one || alike(other) < 0.999));
        }
    }

    #[test]
    fn what_is_hot_shines_most_on_every_ground() {
        let shines = |c: [f64; 3]| c.iter().sum::<f64>();
        for ink in [
            // A black wall, a red one that is inverted, and paper.
            Ink {
                ground: 0,
                shade: 0xcc0a26,
                light: 0xe80c2c,
                pale: 0xd5b9bd,
                blood: 0xe80c2c,
            },
            Ink {
                ground: 0x520000,
                shade: 0,
                light: 0,
                pale: 0,
                blood: 0xe80c2c,
            },
            Ink {
                ground: 0xf6efe6,
                shade: 0,
                light: 0,
                pale: 0,
                blood: 0xb02020,
            },
        ] {
            let inks = Inks::of(ink);
            assert!(
                shines(inks.ash) > shines(inks.blood) && shines(inks.blood) > shines(inks.night)
            );
        }
    }
}
