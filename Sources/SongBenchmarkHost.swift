import Foundation

@_silgen_name("pjdv_bench_begin") func pjdvBenchBegin(_ save: UnsafePointer<CChar>, _ root: UnsafePointer<CChar>) -> Int32
@_silgen_name("pjdv_bench_phase") func pjdvBenchPhase() -> Int32
@_silgen_name("pjdv_bench_chart") func pjdvBenchChart() -> Int32
@_silgen_name("pjdv_bench_error") func pjdvBenchError() -> Int32
@_silgen_name("pjdv_bench_cancel") func pjdvBenchCancel()
@_silgen_name("pjdv_bench_reset") func pjdvBenchReset()
@_silgen_name("pjdv_bench_request_exit") func pjdvBenchExit() -> Int32

func benchFailureText(_ code: Int32) -> String {
    switch code {
    case 1: return L("当前游戏版本尚未验证自动选曲")
    case 2, 3: return L("无法为性能测试准备独立存档")
    case 4, 5: return L("当前曲库中未找到可验证的《ゴーストルール》谱面")
    case 6: return L("打开的谱面与预期不符，测试已停止")
    case 7: return L("自动选曲超时")
    case 8: return L("未能确认游戏结算")
    default: return L("本次测试未完成")
    }
}

extension SongBenchmarkResult {
    var tierAdvice: String {
        if rating == .stable { return L("本次配置可以保持，建议保留") }
        if resolution >= 900 { return L("建议降到 720p 复测") }
        if resolution == 720 { return L("建议使用原分辨率复测") }
        return L("建议使用标准画质复测")
    }
}

extension SongBenchmarkAttempt {
    var summary: String {
        var lines: [String] = []
        switch outcome {
        case .completed: lines.append(L("已确认游戏结算 · 临时成绩"))
        case .cancelled: lines.append(L("测试已取消"))
        case .insufficient: lines.append(L("有效采样不足，请保持前台重测"))
        case .failed: lines.append(errorCode.map(benchFailureText) ?? detail ?? L("本次测试未完成"))
        }
        if let c = config {
            let internalSize = c.resolution == 0 ? L("原分辨率") : "\(c.resolution)p"
            lines.append(LF("内部 %@ · 输出 %d×%d · 原生 60 FPS", internalSize, c.width, c.height))
            var features = [c.enhanced ? L("增强舞台") : L("标准舞台"), c.pcMaterials ? L("PC 人物材质") : L("原版人物材质"), c.hdr ? "HDR" : "SDR"]
            #if targetEnvironment(macCatalyst)
            if c.macStageHD == true { features.append("PV266 HD") }
            #endif
            if c.metalFX { features.append("MetalFX") }
            if c.rayTracing { features.append("RT") }
            if c.lowPower { features.append(L("低电量模式")) }
            lines.append(features.joined(separator: " · "))
        }
        guard let r = result, (0...4).contains(r.difficulty) else { return lines.joined(separator: "\n") }
        if config == nil { lines.append(r.resolution == 0 ? L("原分辨率") : "\(r.resolution)p") }
        let rank = ["EASY","NORMAL","HARD","EXTREME","EX EXTREME"][r.difficulty]
        lines.append(LF("ゴーストルール · %@ · %.0f 秒", rank, r.duration))
        lines.append(LF("舞台 %.2f FPS · 屏幕 %.2f FPS", r.sourceFPS, r.displayFPS))
        lines.append(LF("帧间隔 P95 %.2f ms · P99 %.2f ms", r.p95MS, r.p99MS))
        lines.append(LF("最慢 5 秒 %.1f FPS · 超过 50 ms 的间隔 %d 次", r.worstFiveSecondFPS, r.over50MS))
        guard r.gradingVersion == SongBenchmarkResult.currentGradingVersion else {
            lines.append(L("旧版采样，请重新测试以评估画质"))
            return lines.joined(separator: "\n")
        }
        let judgment: String
        switch r.hottest >= 2 ? SongBenchmarkResult.Rating.inconclusive : r.rating {
        case .stable, .reduce: judgment = r.tierAdvice
        case .inconclusive:
            switch r.limitation ?? (r.hottest >= 2 ? .heat : nil) {
            case .heat: judgment = L("设备温度过高，待冷却后按原配置重测")
            case .interrupted: judgment = L("测试曾被中断，请保持前台重测")
            case .changed: judgment = L("显示或电源配置发生变化，请按同一配置重测")
            case .simulator: judgment = L("模拟器数据仅供功能检查，请在真机评估性能")
            default: judgment = L("有效采样不足，请保持前台重测")
            }
        }
        lines.append(judgment)
        return lines.joined(separator: "\n")
    }
}

extension SongBenchmarkSave.Problem {
    var playerMessage: String {
        switch self {
        case .firstSaveNeeded: return L("首次性能测试前，请先关闭 AutoPlay，从「开始游戏」进入主菜单，等游戏完成首次存档后返回再测。")
        case .unreadable: return L("性能测试无法读取当前游戏存档。请关闭 AutoPlay，正常进入游戏并保存后再试。")
        }
    }
}
