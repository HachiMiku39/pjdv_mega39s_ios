#include <TargetConditionals.h>
#if TARGET_OS_MACCATALYST && defined(DM_NVN_M3) && DM_NVN_M3
#include "PJDVMacNVN.inc"
#elif TARGET_OS_IOS && !TARGET_OS_SIMULATOR && defined(DM_NVN_M3) && DM_NVN_M3
#include "MacGPUTiming.h"
#include "PJDVMobileNVN.inc"
#else
#include "../../Runtime/dm/gfx/nvn/nvn_mtl.m"
#endif
