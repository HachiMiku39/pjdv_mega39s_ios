#import "replay_geometry.h"
#include "pjdv_note_snapshot.h"
#include "note_sprite_roles.h"
#include <float.h>
#include <math.h>
#include <string.h>
#include <stdio.h>
#include <stdatomic.h>
#include <stdlib.h>

// All UI geometry matches the original 1280x720 projection. The Metal
// attachment may have a higher resolution; deltas remain in vertex units.
static bool verified_projection(const PJDVNoteQuad *q) {
    const float *m=q->transform;
    if (!q->hasTransform || q->vertices[0][2] != 0 || m[15]<=0) return false;
    for (unsigned i=0;i<16;i++) if (!isfinite(m[i])) return false;
    return fabsf(m[0]*640/m[15]-1)<.0001f && fabsf(m[5]*360/m[15]+1)<.0001f &&
        fabsf(m[3]/m[15]+1)<.0001f && fabsf(m[7]/m[15]-1)<.0001f &&
        m[1]==0 && m[4]==0 && m[12]==0 && m[13]==0;
}
static bool flight(const PJDVNoteSnapshot *s, const PJDVNote *n, double t,float p[2]) {
    if (!pjdv_note_position_at(n,t,p)) return false;
    p[0]*=s->chartToUI[0]; p[1]*=s->chartToUI[1];
    return isfinite(p[0]) && isfinite(p[1]);
}
// The judgment gate records the incoming logic state. The game draws after
// that update. Recover its elapsed time from the actual sprite center instead
// of assuming that the last source tick took exactly 1/60 s.
static bool locate(const PJDVNoteSnapshot *s,const PJDVNote *n,const float pos[2],
                   double half,float delta[2],float *error) {
    const double hi=fmin(1./30.-half,(double)n->remaining-half);
    float first[2],last[2];
    if (hi<.001 || !flight(s,n,0,first) || !flight(s,n,hi,last)) return false;
    double t=0;
    float vx=last[0]-first[0],vy=last[1]-first[1],vv=vx*vx+vy*vy;
    if (!(vv>.04f)) return false;
    t=hi*fmin(1.,fmax(0.,((pos[0]-first[0])*vx+(pos[1]-first[1])*vy)/vv));
    for (int i=0;i<3;i++) {
        float p[2],nearby[2]; double t2=t+.0002<=hi?t+.0002:t-.0002;
        if (t2<0 || !flight(s,n,t,p)||!flight(s,n,t2,nearby)) return false;
        vx=nearby[0]-p[0];vy=nearby[1]-p[1];vv=vx*vx+vy*vy;
        if (!(vv>1e-7f)) return false;
        t=fmax(0.,fmin(hi,t+(t2-t)*((pos[0]-p[0])*vx+(pos[1]-p[1])*vy)/vv));
    }
    float p[2],mid[2];
    if (!flight(s,n,t,p)||!flight(s,n,t+half,mid)) return false;
    *error=hypotf(pos[0]-p[0],pos[1]-p[1]);delta[0]=mid[0]-p[0];delta[1]=mid[1]-p[1];
    return isfinite(*error) && hypotf(delta[0],delta[1])>.1f;
}
bool pjdv_note_resolve_quad(const PJDVNoteQuad *q,double half,float delta[2]) {
    if (!q || !delta || half<=0 || half>1./95 || !verified_projection(q)) return false;
    // The two programmed passes draw the original face and its soft shadow.
    bool face=!strcmp(q->vertexShader,"f3329b2c54a47eef_b") && !strcmp(q->fragmentShader,"7a29c24fba838b2a_b");
    bool shadow=!strcmp(q->vertexShader,"3c402d53c862f9a0_b") && !strcmp(q->fragmentShader,"d2f0ef775847d134_b");
    if (!face && !shadow) return false;
    float lo[4]={FLT_MAX,FLT_MAX,FLT_MAX,FLT_MAX},hi[4]={-FLT_MAX,-FLT_MAX,-FLT_MAX,-FLT_MAX};
    for (unsigned i=0;i<4;i++) {
        if (q->vertices[i][2]!=0) return false;
        for (unsigned j=0;j<4;j++) {
            float v=j<2?q->vertices[i][j]:q->uv[i][j-2];if(!isfinite(v)) return false;
            lo[j]=fminf(lo[j],v);hi[j]=fmaxf(hi[j],v);
        }
    }
    if (hi[0]<=0 || lo[0]>=1280 || hi[1]<=0 || lo[1]>=720) return false;
    float uv[4]={lo[2],lo[3],hi[2],hi[3]};
    float width=hi[0]-lo[0], height=hi[1]-lo[1], found[2]={0};
    float best=FLT_MAX,second=FLT_MAX;char hash[65]={0}; bool ready=false;
    PJDVNoteSnapshot snap;
    for (size_t i=0;i<sizeof kMovingRoles/sizeof *kMovingRoles;i++){
        const PJDVSpriteRole *role=&kMovingRoles[i]; bool matches=true;
        for (int j=0;j<4;j++) matches=matches && fabsf(uv[j]-role->uv[j])<.000004f;
        if (!matches || fabsf(width-role->width*(2.f/3.f))>.09f ||
                fabsf(height-role->height*(2.f/3.f))>.09f) continue;
        if (!ready) {
            if (!pjdv_note_atlas_sha256(q->atlasSerial,hash) ||
                !pjdv_note_snapshot_copy_for_frame(q->frame,&snap)) return false;
            ready=true;
        }
        if (strcmp(hash,role->atlas)) continue;
        const float pos[2]={(lo[0]+hi[0])*.5f-role->anchorX*2.f/3.f,
                            (lo[1]+hi[1])*.5f-role->anchorY*2.f/3.f};
        for (uint32_t j=0;j<snap.count;j++){
            const PJDVNote *n=&snap.notes[j];
            if (!n->buttonAET || (n->kind!=role->kind && !(role->kind<4 && n->kind==(uint32_t)role->kind+4))) continue;
            float v[2],e;if(!locate(&snap,n,pos,half,v,&e)) continue;
            if (e<best){second=best;best=e;found[0]=v[0];found[1]=v[1];}
            else if(e<second)second=e;
        }
    }
    if (!(best<.18f && second>2.f)) return false;
    // Diagnostic A/B builds may retain the first 120 visible source frames as
    // the unchanged reference. Regular operation starts with the first match.
#if PJDV_NOTE_GEOMETRY_QA
    const char *reference=getenv("PJDV_QA_NOTE_REFERENCE");
    if (reference && !strcmp(reference,"1")) {
        static _Atomic uint64_t first;
        uint64_t expected=0;
        atomic_compare_exchange_strong(&first,&expected,q->frame);
        uint64_t start=atomic_load(&first);
        if (q->frame>=start && q->frame-start<120) return false;
    }
#endif
    delta[0]=found[0];delta[1]=found[1];return true;
}
__attribute__((constructor)) static void pjdv_note_register_resolver(void) {
    pjdv_note_set_quad_resolver(pjdv_note_resolve_quad);
}
