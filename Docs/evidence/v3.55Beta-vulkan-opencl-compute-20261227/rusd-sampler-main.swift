import Foundation
let args = CommandLine.arguments
let dur = args.count > 1 ? Double(args[1]) ?? 15.0 : 15.0
let outPath = args.count > 2 ? args[2] : "/tmp/rusd.csv"
let s = RUSDSession()
guard s.open() else { print("RUSD_OPEN_FAIL"); exit(1) }
let t0 = Date()
var lines = ["t_s,power_w,core_mhz,util_pct,temp_c"]
var powers:[Double]=[], cores:[Double]=[], utils:[Int]=[], temps:[Double]=[]
while Date().timeIntervalSince(t0) < dur {
    let t = Date().timeIntervalSince(t0)
    let v = s.sample()
    lines.append(String(format: "%.3f,%.3f,%.1f,%d,%.2f", t, v.powerW, v.coreMHz, Int(v.gpuUtil), v.tempC))
    powers.append(v.powerW); cores.append(v.coreMHz); utils.append(Int(v.gpuUtil)); temps.append(v.tempC)
    usleep(200_000)
}
s.close()
try? lines.joined(separator: "\n").write(toFile: outPath, atomically: true, encoding: .utf8)
let n = Double(max(powers.count,1))
let avgP = powers.reduce(0,+)/n
let maxP = powers.max() ?? 0, maxC = cores.max() ?? 0, maxU = utils.max() ?? 0, maxT = temps.max() ?? 0
let preP = powers.first ?? 0
print(String(format: "RUSD_SAMPLES=%d PRE_POWER=%.2fW AVG_POWER=%.2fW MAX_POWER=%.2fW MAX_CORE=%.0fMHz MAX_UTIL=%d%% MAX_TEMP=%.2fC", powers.count, preP, avgP, maxP, maxC, maxU, maxT))
