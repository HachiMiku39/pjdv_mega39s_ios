#pragma once
#import <Foundation/Foundation.h>

// Only the verified scene-history program. Do not touch the current-only
// path, other blends, alpha, or geometry rendered after composition.
static inline NSString *macSceneHistorySource(NSString *source,NSString *path) {
    if (![path.lastPathComponent isEqualToString:@"bea1640c5b0d28ba_b.metallib"] ||
        ![source containsString:@"float3 _49 = spvDescriptorSet0.fp_t_tcb_A.sample("] ||
        ![source containsString:@"float4 _52 = spvDescriptorSet0.fp_t_tcb_8.sample("]) return source;
    NSString *end =
        @"    out.m_34.x = fma(_52.x, (*spvDescriptorSet0.fp_c1)._m0[0].x, spvFMul(_49.x, 0.300000011920928955078125));\n"
         "    out.m_34.y = fma(_52.y, (*spvDescriptorSet0.fp_c1)._m0[0].x, spvFMul(_49.y, 0.300000011920928955078125));\n"
         "    out.m_34.z = fma(_52.z, (*spvDescriptorSet0.fp_c1)._m0[0].x, spvFMul(_49.z, 0.300000011920928955078125));\n"
         "    out.m_34.w = _52.w;";
    NSRange found = [source rangeOfString:end];
    if (found.location == NSNotFound || [source containsString:@"pjHistoryDelta"]) return source;
    // Use one weight for all channels so edges don't acquire a color cast.
    NSString *reject =
        @"\n    if (abs((*spvDescriptorSet0.fp_c1)._m0[0].x - 0.7f) < 0.0001f) {\n"
         "        float3 pjHistoryDelta = abs(_52.xyz - _49);\n"
         "        float difference = max(pjHistoryDelta.x, max(pjHistoryDelta.y, pjHistoryDelta.z));\n"
         "        out.m_34.xyz = mix(out.m_34.xyz, _52.xyz, 0.85f * smoothstep(0.04f, 0.35f, difference));\n"
         "    }";
    return [source stringByReplacingCharactersInRange:NSMakeRange(NSMaxRange(found),0) withString:reject];
}
