// Estimated current-to-previous pixel motion. Each 8x8 tile searches a
// coarse-to-fine patch in the last scene, with a zero-displacement bias.
// A second pass rejects unreliable matches per pixel, including scene cuts.
static NSString *const macFlowSource =
@"#include <metal_stdlib>\n"
@"using namespace metal;\n"
@"constexpr sampler s(coord::pixel, address::clamp_to_edge, filter::nearest);\n"
@"float luma(float4 v){return dot(v.rgb,float3(.2126,.7152,.0722));}\n"
@"float4 patch(texture2d<float> t,float2 p){\n"
@" return float4(luma(t.sample(s,p+float2(-2,-2))),luma(t.sample(s,p+float2(2,-2))),\n"
@"               luma(t.sample(s,p+float2(-2,2))),luma(t.sample(s,p+float2(2,2))));}\n"
@"kernel void macEstimate(texture2d<float> cur [[texture(0)]], texture2d<float> prev [[texture(1)]],\n"
@" texture2d<float,access::write> tiles [[texture(2)]], constant int &reset [[buffer(0)]],uint2 b [[thread_position_in_grid]]){\n"
@" if (reset) {tiles.write(float4(0),b);return;}\n"
@" float2 p=float2(b)*8+4.5, best=0;float4 v=patch(cur,p);float err=dot(abs(v-patch(prev,p)),float4(.25));\n"
@" for(int step=8;step>=1 && err>.008;step/=2){float2 center=best;\n"
@"   for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){if(!x && !y) continue;\n"
@"    float2 d=center+float2(x,y)*float(step);float e=dot(abs(v-patch(prev,p+d)),float4(.25))+.0008*length(d);\n"
@"    if(e<err){err=e;best=d;}}}\n"
@" tiles.write(float4(best,err,0),b);}\n"
@"kernel void macValidate(texture2d<float> cur [[texture(0)]],texture2d<float> prev [[texture(1)]],\n"
@" texture2d<float,access::read> tiles [[texture(2)]], texture2d<float,access::write> motion [[texture(3)]],\n"
@" texture2d<float,access::write> mask [[texture(4)]], constant int &reset [[buffer(0)]],uint2 p [[thread_position_in_grid]]){\n"
@" float3 match=tiles.read(p/8).xyz;float2 d=match.xy;\n"
@" float3 a=cur.read(p).rgb;float e=reset ? 1.f : max(match.z,length(a-prev.sample(s,float2(p)+.5+d).rgb));\n"
@" float react=smoothstep(.06,.24,e);motion.write(float4(d*(1-react),0,0),p);mask.write(float4(react),p);}\n";
