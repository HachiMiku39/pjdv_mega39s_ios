"""Build small harnesses from the generated iPhoneOS renderer, not the SDK fallback."""
from pathlib import Path
import re
import sys

out = Path(sys.argv[1])
src = (out / 'PJDVMobileNVN.inc').read_text()


def line(part):
    return next(row for row in src.splitlines() if part in row).split('//')[0].strip()


def declaration(name):
    return next(row for row in src.splitlines()
                if re.match('static .*? ' + name + '[,;]', row)).split('//')[0]


def span(start, end):
    pos = src.index(start)
    return src[pos:src.index(end, pos)]


def function(start):
    return span(start, '\n}') + '\n}\n'


# Keep both accesses as compiled by the app, including the lock around the
# callback. A mutex only on the writer side cannot synchronize a plain read.
parts = [
    declaration('g_done'), declaration('g_link_tick_ns'), declaration('g_present_n'),
    line('g_sub_thread; static '), line('static int on_sub_thread(void)'),
    line('uint64_t mtl_present_count(void)'), line('static int rt_range_on(void) {'),
    'static void publish(uint64_t fence) {',
    line('if (fence > g_done) g_done = fence;'),
    line('g_link_tick_ns = now_ns();'), line('g_sub_thread = pthread_self();'),
    line('g_present_n++;'), 'observed += rt_range_on();', '}',
    'static void consume(void) {',
    line('uint64_t done = g_done;'),
    next(l for l in src.splitlines() if 'last = ' in l and 'g_link_tick_ns' in l),
    'observed += done + alloc_i + 1 + now + last + mtl_present_count() + on_sub_thread() + rt_range_on();',
    '}',
    function('double mtl_gpu_ms(uint64_t f) {'),
    function('int mtl_gpu_span(uint64_t f,'),
    declaration('g_pq_in'), declaration('g_pq_done'),
    line('#define PQ '), line('static _Atomic int g_present_discard;'),
    line('static _Atomic uint64_t mobileSuspendEpoch;'),
    line('static int mobileLinkEncoding;'), line('static int g_pq_inflight;'),
    declaration('g_pq_read'), declaration('g_link_dropped'),
    function('static void present_drop_for_suspend(void) {'),
    function('void mtl_present_discard(int on) {'),
    function('static bool mobileAwaitSpace(uint64_t epoch) {'),
]
(out / 'Concurrency.inc').write_text('\n'.join(parts))
