"""Exercise the selector's ARM64 formatting adapter without a game or save.

Run with the rewriter toolchain Python (Unicorn installed). Optional argument
is an Android selector helper dump for cross-platform comparison.
"""
from pathlib import Path
import sys
from unicorn import Uc,UC_ARCH_ARM64,UC_MODE_ARM
from unicorn.arm64_const import UC_ARM64_REG_X0,UC_ARM64_REG_X1,UC_ARM64_REG_LR,UC_ARM64_REG_PC
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"Tools/rewriter"))
from m39_song_records import branch,selector_digits

SITE,ORIGINAL,BASE=0x886dcc,0x21bba0,0x1000000
def check(name,image,slot,stub):
    cpu=Uc(UC_ARCH_ARM64,UC_MODE_ARM)
    cpu.mem_map(BASE+SITE//4096*4096,4096)
    cpu.mem_map(BASE+slot//4096*4096,4096)
    buf=0x60000
    cpu.mem_map(buf,4096)
    cpu.mem_write(BASE+SITE,bytes(image[SITE:SITE+4]))
    cpu.mem_write(BASE+slot,bytes(stub))
    # For larger values and the zero sentinel stop at the native formatter.
    cpu.mem_map(BASE+ORIGINAL//4096*4096,4096)
    for rate in [*range(101),101,999,1234,9999,10000,10126,11999,0xffffffff]:
        initial=b'\xa5'*8
        cpu.mem_write(buf,initial)
        cpu.reg_write(UC_ARM64_REG_X0,rate)
        cpu.reg_write(UC_ARM64_REG_X1,buf+1)
        short=0<rate<100
        stop=BASE+(SITE+4 if short else ORIGINAL)
        cpu.emu_start(BASE+SITE,stop,count=24)
        assert cpu.reg_read(UC_ARM64_REG_PC)==stop
        assert cpu.reg_read(UC_ARM64_REG_LR)==BASE+SITE+4
        assert cpu.reg_read(UC_ARM64_REG_X1)==buf+1
        assert cpu.reg_read(UC_ARM64_REG_X0)==(3 if short else rate)
        expected=initial if not short else initial[:1]+bytes([0,rate//10,rate%10])+initial[4:]
        assert bytes(cpu.mem_read(buf,len(initial)))==expected
    print(name,"PASS all 99 sub-percent values, zero sentinel, native fallback and buffer bounds")

image=bytearray(SITE+0x100)
image[SITE:SITE+4]=branch(SITE,ORIGINAL,True)
image[0x886dfc:0x886e00]=(0x0b1a0108).to_bytes(4,'little')
patch=bytearray()
selector_digits(image,patch,0x400000)
check("Apple",image,-0x400000,patch)
try:selector_digits(image,patch,0x400000)
except ValueError:pass
else:raise AssertionError("Unexpected layout accepted")
if len(sys.argv)==2:
    other=Path(sys.argv[1]).read_bytes()
    image[SITE:SITE+4]=other[:4]
    check("Android",image,0x9faf40,other[4:])
