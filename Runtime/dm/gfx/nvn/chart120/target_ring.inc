#import "replay_geometry.h"
#include <math.h>
#include <string.h>

// spr_gam_cmn.farc, EFF_TARGET_APR03, under the target_eff composition of
// aet_gam_cmn.bin (60 Hz). Values below are its original 10–39 linear span.
// Only accept the game's already present effect. Its birth, disappearance,
// parent clock changes, and final hold remain the original game's responsibility.
bool pjdv_ring_half(const PJDVNoteQuad *q, double seconds, float delta[4][2]) {
    static const char atlas[]="5430402baedd9a2535f2dd738d34c2888b8b24f320520e1645e6f99a0456dc17";
    static const char localizedAtlas[]="d3bcbb3d4adead55a35687e5420272e3be65cd71e5ead56b33b310e75d076ec7";
    static const float U[2]={0.5400390625f,0.623046875f}, V[2]={0.412109375f,0.25f};
    const double unit=2./3., rad=M_PI/180., rate=60.;
    if(!q || !delta || !isfinite(seconds) || seconds<=0 || seconds>1./60. || !q->hasTransform ||
       strncmp(q->vertexShader,"3c402d53c862f9a0_b",19) || strncmp(q->fragmentShader,"d2f0ef775847d134_b",19))return false;
    const float *m=q->transform;
    for(int i=0;i<16;i++)if(!isfinite(m[i]))return false;
    if(m[15]<=0 || fabs(m[0]*640/m[15]-1)>.0001 || fabs(m[5]*360/m[15]+1)>.0001 ||
       fabs(m[3]/m[15]+1)>.0001 || fabs(m[7]/m[15]-1)>.0001 || m[1]||m[4]||m[12]||m[13])return false;
    int ix[4]={-1,-1,-1,-1};double cx=0.,cy=0.;
    for(int i=0;i<4;i++){
        float x=q->vertices[i][0],y=q->vertices[i][1],u=q->uv[i][0],v=q->uv[i][1];
        if(!isfinite(x)||!isfinite(y)||!isfinite(u)||!isfinite(v)||q->vertices[i][2]!=0)return false;
        int a=fabsf(u-U[0])<.000001f?0:fabsf(u-U[1])<.000001f?1:-1;
        int b=fabsf(v-V[0])<.000001f?0:fabsf(v-V[1])<.000001f?1:-1;
        if(a<0||b<0||ix[2*a+b]>=0)return false;
        ix[2*a+b]=i;cx+=x*.25;cy+=y*.25;
    }
    char hash[65];if(!pjdv_note_atlas_sha256(q->atlasSerial,hash)||(strcmp(hash,atlas) && strcmp(hash,localizedAtlas)))return false;
    double dx=q->vertices[ix[2]][0]-q->vertices[ix[0]][0],dy=q->vertices[ix[2]][1]-q->vertices[ix[0]][1];
    double phase=10.+(atan2(dy,dx)/rad-30.)*1.5;
    // Round-off at frame 10 can be a few 1e-5 frames. Never extend past 39.
    if(phase<9.9999 || phase+rate*seconds>39.0001)return false;
    phase=fmax(10.,phase);
    float shifts[4][2];
    for(int step=0;step<2;step++){
        double t=phase+(step?rate*seconds:0.), angle=(30.+(t-10.)*(2./3.))*rad;
        double s=(.7+(t-10.)*(.11/3.))*unit,co=cos(angle),si=sin(angle);
        for(int j=0;j<4;j++){
            int i=ix[j];double x=(j>=2?85.:-85.)*s,y=(j&1?83.:-83.)*s;
            double ox=cx+co*x-si*y-q->vertices[i][0],oy=cy+si*x+co*y-q->vertices[i][1];
            if(!step && hypot(ox,oy)>.005)return false;
            if(step){shifts[i][0]=ox;shifts[i][1]=oy;}
        }
    }
    memcpy(delta,shifts,sizeof(shifts));return true;
}
