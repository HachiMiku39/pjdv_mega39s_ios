#include <assert.h>
#include <stdio.h>
#include "nvn_obj.h"

// The production pass scanner operates on an ordered command list and a
// return stack. Keep optimizations that reorder commands off, as on iOS.
static struct { struct { void *depth; } rt; int clear_d, clear_s; } R;
static struct { ds_st ds; } S;
static const uint8_t *g_exec_next, *g_ret[16];
static const uint64_t *g_rest;
static int g_ret_n, g_nrest, g_hoist_n;
static int hoist_skipped(const uint8_t *p) { (void)p; return 0; }
#define PD(...) ((void)0)
#include "Depth.inc"

typedef struct {
    op_hdr h;
    union { uint64_t target; p_bind_state state; };
} command;

static command op(unsigned code) {
    return (command){.h = {code, sizeof(command)}};
}
static command bind(ds_st ds) {
    command step = op(OP_BIND_STATE);
    step.state.kind = 5;
    memcpy(step.state.bytes, &ds, sizeof ds);
    return step;
}
int main(void) {
    R.rt.depth = &R;
    assert(pass_ds_need() == 3); // no lookahead
    command next[] = {op(OP_DRAW),op(OP_DRAW_IDX),op(OP_SET_RT)};
    g_exec_next = (const uint8_t *)next;
    assert(pass_ds_need() == 0);
    R.clear_d = 1;
    assert(pass_ds_need() == 1);
    R.clear_d = 0;
    R.clear_s = 1;
    assert(pass_ds_need() == 2);
    R.clear_s = 0;
    next[0] = bind((ds_st){.dt=1});
    assert(pass_ds_need() == 1);
    next[0] = bind((ds_st){.dw=1});
    assert(pass_ds_need() == 1);
    next[0] = bind((ds_st){.st=1});
    assert(pass_ds_need() == 2);
    next[0] = op(OP_CLEAR_DS);
    assert(pass_ds_need() == 3);
    next[0] = op(OP_CLEAR_COLOR);
    assert(pass_ds_need() == 3);
    command sub[] = {bind((ds_st){.dt=1,.st=1}),op(OP_END)};
    next[0] = op(OP_CALL);
    next[0].target = (uint64_t)sub;
    assert(pass_ds_need() == 3); // nested state seen by next draw
    sub[0] = op(OP_DRAW);
    assert(pass_ds_need() == 0);
    next[0].target = (uint64_t)next;
    assert(pass_ds_need() == 3); // recursion cap
    next[0] = op(OP_JUMP);
    next[0].target = (uint64_t)next;
    assert(pass_ds_need() == 3 && g_ds_scanned == 257); // loop cap
    g_exec_next = (const uint8_t *)&sub[1];
    next[0] = bind((ds_st){.dw=1});
    g_ret[0] = (const uint8_t *)next;
    g_ret_n = 1;
    assert(pass_ds_need() == 1);
    g_ret_n = 0;
    uint64_t other = (uint64_t)next;
    g_rest = &other;
    g_nrest = 1;
    assert(pass_ds_need() == 1);
    g_ret_n = 17;
    assert(pass_ds_need() == 3);
    puts("PASS depth/stencil, clears, calls, jumps, recursion, scan cap, return stack, later handles");
}
