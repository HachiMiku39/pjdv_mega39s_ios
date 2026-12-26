"""Additional signed ARM64 bindings for the JP 1.0.9 save manager.

Build after verifying the base guest. No modifications to input segments, no
runtime instruction writes. The previous build's certificate covers only the
base. Reject all unrecognized layouts. The two enumerators and serializer are
forwarded by pjdv_scores.inc even for non-modded sessions.
"""
import hashlib
import struct
from pathlib import Path

SITES = {0xc5c10: (0x4be740, 0xaa1303e4),   # mov x4, x19 (first native row)
         0xc637c: (0x4be740, 0xf9402fe4),   # ldr x4, [sp, #0x58]
         0xc986c: (0x1f48f0, 0xd503201f)}   # serialize sys.dat

def branch(pc, target, link=False):
    delta = target - pc
    if delta % 4 or not -(1<<27) <= delta < (1<<27):
        raise ValueError("bad score binding displacement")
    return struct.pack("<I", (0x94000000 if link else 0x14000000) | ((delta//4) & 0x3ffffff))

def bind(image, patch, prefix, module, gates):
    if (prefix != 0x400000 or
        hashlib.sha256(image).hexdigest() != "753d19b5d4d0d10bbbb40fac0834a07983e756baacd24398f83886fef2023788" or
        hashlib.sha256(patch).hexdigest() != "91ca5816ee85dc295178e71fb00dad72e983ddad77dc5d2f9d065f72527dd89a"):
        raise ValueError("unsupported M39 score binding layout")
    # Reuse the verified gate ABI in the same 4K ADRP page, with a new
    # register argument and a dedicated, strictly enumerated service.
    template = bytes(patch[-40:-4])
    source = len(patch)-40
    for site,(callee,extra) in SITES.items():
        start = len(patch)
        if ((start+12)>>12 != ((source+8)>>12) or
            image[site:site+4] != branch(site,callee,True)):
            raise ValueError("mismatched M39 score binding")
        image[site:site+4] = branch(site,start-prefix)
        patch.extend(struct.pack("<I",extra) + template)
        gates.append('{%d,%d,"svc",146,%d}'%(module,start+36-prefix,site))
        patch.extend(branch(len(patch)-prefix,site+4))
    # The reader has two enumeration exits. 0x6000 is also the first
    # unsupported ID in our save validator. No widening of the signed halfword
    # in the selection state is required for this range.
    for pc in (0x4c1274,0x4c1344):
        if struct.unpack_from("<I",image,pc)[0]!=0xf10fa2bf:
            raise ValueError("unexpected PV iteration bound")
        struct.pack_into("<I",image,pc,0xf1401abf) # cmp x21,#6,lsl #12
    # Fixed thumbnail flag tables are indexed by the original 0..999 only.
    # Retain the original branches for native IDs, and resolve high IDs
    # directly via the dynamic list and sprite dictionaries.
    for pc,target in [(0x5d1bc8,0x5d1cb8),(0x5d29cc,0x5d2a3c)]:
        stub=len(patch)-prefix
        patch.extend(image[pc:pc+4])
        patch.extend(struct.pack("<I",0x710fa11f)) # cmp w8,#1000
        delta=target-(stub+8)
        if not -(1<<20)<=delta<(1<<20):
            patch.extend(struct.pack("<I",0x54000043)) # b.lo +8
            patch.extend(branch(stub+12,target))
        else:
            patch.extend(struct.pack("<I",0x54000002|((delta//4&0x7ffff)<<5)))
        patch.extend(branch(len(patch)-prefix,pc+4))
        image[pc:pc+4]=branch(pc,stub)

    # Switch arcade selector consumes numeric bytes right-to-left. When
    # the hundredths have <3 digits it adds the pad to the *end* index
    # (0x886dfc), then skips the units first. Supply 3 real bytes there.
    # The zero sentinel, other UI, records and grading retain their code.
    selector_digits(image,patch,prefix)

def selector_digits(image,patch,prefix):
    pc=0x886dcc
    digits=0x21bba0
    if (image[pc:pc+4]!=branch(pc,digits,True) or
        struct.unpack_from('<I',image,0x886dfc)[0]!=0x0b1a0108):
        raise ValueError('Unexpected arcade achievement format')
    stub=len(patch)-prefix
    words=(
        0x51000408,0x71018d1f,0x54000043,  # unsigned(value - 1) < 99
        # Tail-call native unsigned formatting for zero and 100+.
    )
    patch.extend(struct.pack('<3I',*words)+branch(stub+12,digits))
    patch.extend(struct.pack('<8I',
        0x52800148,0x1ac80809,0x1b088128,  # /10 and %10
        0x3900003f,0x39000429,0x39000828,  # numeric [0,tens,ones]
        0x52800060,0xd65f03c0))            # return 3
    image[pc:pc+4]=branch(pc,stub,True)
