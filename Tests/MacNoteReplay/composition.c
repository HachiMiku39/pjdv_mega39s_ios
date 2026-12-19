#include "MacNoteComposition.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    const char *vs[]={"88b04564c96e5987_b","f1ef2d1cfe608b1c_b"};
    const char *fs[]={"a6425740fca44220_b","bea1640c5b0d28ba_b"};
    assert(macNoteScenePass(vs[0],fs[0])==PJMacSceneDirect);
    assert(macNoteScenePass(vs[1],fs[1])==PJMacSceneHistory);
    assert(macNoteScenePass(vs[0],fs[1])==PJMacSceneUnknown);
    assert(macNoteScenePass(vs[1],fs[0])==PJMacSceneUnknown);
    assert(macNoteScenePass(NULL,fs[1])==PJMacSceneUnknown);
    assert(macNoteScenePass(vs[1],"bea1640c5b0d28ba_a")==PJMacSceneUnknown);
    assert(macNoteScenePass(vs[1],NULL)==PJMacSceneUnknown);
    assert(macNoteHistoryInputs(1,2,3));
    assert(!macNoteHistoryInputs(0,2,3));
    assert(!macNoteHistoryInputs(1,0,3));
    assert(!macNoteHistoryInputs(1,2,0));
    assert(!macNoteHistoryInputs(1,1,3));
    assert(!macNoteHistoryInputs(1,3,1));
    assert(!macNoteHistoryInputs(1,3,3));
    puts("PASS direct/history classification, cross-pair rejection and disjoint history textures");
}
