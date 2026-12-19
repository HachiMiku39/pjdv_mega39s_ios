#pragma once
#import "chart120/replay_geometry.h"
#include "chart120/pjdv_note_snapshot.h"
#include <string.h>
#include <math.h>

// Update only TARGET_HAND geometry. Judgment and song time stay on the game thread.
// The 32 x 92 sprite rotates about pixel (16,78) in top-down texture coordinates.
static inline bool macTargetHand(const PJDVNoteQuad *q,const PJDVNoteSnapshot *s,
                                  double dt,float delta[4][2]) {
    if(!q || !s || !delta || !q->frame || q->frame!=s->sourceFrame ||
       s->paused || !s->count || s->count>64 || !(dt>0 && dt<=1./60.) ||
       !q->hasTransform || !isfinite(s->songSeconds) ||
       strncmp(q->vertexShader,"f3329b2c54a47eef_b",19) ||
       strncmp(q->fragmentShader,"7a29c24fba838b2a_b",19)) return false;
    const float *m=q->transform;
    for(unsigned i=0;i<16;i++)if(!isfinite(m[i]))return false;
    if(m[15]<=0 || fabs(m[0]*640/m[15]-1)>.0001 || fabs(m[5]*360/m[15]+1)>.0001 ||
       fabs(m[3]/m[15]+1)>.0001 || fabs(m[7]/m[15]-1)>.0001 || m[1]||m[4]||m[12]||m[13])return false;
    int ix[4]={-1,-1,-1,-1};
    for(int j=0;j<4;j++){
        double u=q->uv[j][0],v=q->uv[j][1];
        if((u!=0 && u!=1)||(v!=1 && v!=.28125)||q->vertices[j][2] ||
           !isfinite(q->vertices[j][0])||!isfinite(q->vertices[j][1]))return false;
        int k=(u==1?2:0)+(v==1?0:1);if(ix[k]!=-1)return false;
        ix[k]=j;
    }
    char hash[65]={0};
    if(!pjdv_note_atlas_sha256(q->atlasSerial,hash)||
       strcmp(hash,"b8d3c4beaf5ba67688a51bd4563b5f03e140531d348c6537470a915316db3637"))return false;
    const float *a=q->vertices[ix[0]], *b=q->vertices[ix[1]], *c=q->vertices[ix[2]], *d=q->vertices[ix[3]];
    double ux=(c[0]-a[0])/32.,uy=(c[1]-a[1])/32.,scale=hypot(ux,uy);
    if(scale<.25 || scale>2.0 || hypot(d[0]-b[0]-32*ux,d[1]-b[1]-32*uy)>.002 ||
       hypot(b[0]-a[0]+92*uy,b[1]-a[1]-92*ux)>.002)return false;
    double x=a[0]+16*ux-78*uy,y=a[1]+16*uy+78*ux;
    double angle=atan2(uy,ux),rate=0;
    for(unsigned j=0;j<s->count;j++){
        const PJDVNote *n=s->notes+j;
        if(!(n->duration>.05 && n->duration<=10 && n->remaining>0 && n->remaining<=n->duration))continue;
        double ex=(double)n->anchor[0]*s->chartToUI[0]-x,ey=(double)n->anchor[1]*s->chartToUI[1]-y;
        double w=2*M_PI/n->duration;
        if(!(hypot(ex,ey)<.01 && fabs(remainder(angle+n->remaining*w,2*M_PI))<.0001))continue;
        if(rate || n->remaining<=dt)return false;
        rate=w;
    }
    if(!rate)return false;
    double cs=cos(rate*dt)-1,sn=sin(rate*dt);
    for(unsigned j=0;j<4;j++){
        double vx=q->vertices[j][0]-x, vy=q->vertices[j][1]-y;
        delta[j][0]=(float)(vx*cs-vy*sn);
        delta[j][1]=(float)(vx*sn+vy*cs);
    }
    return true;
}
