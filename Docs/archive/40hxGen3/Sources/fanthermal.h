// fanthermal.h — CMP 40HX 实时温度读取与风扇转速/手动 PWM 控制（RM 接口）
// 依赖 cmp40hx-gen3-helper.c 中已定义的 rm_ctrl / open_conn 等。
//
// 接口与偏移来源（均经本机实测 + NVML 620.70.06 反汇编交叉验证）：
//  - 温度：NV2080_CTRL_CMD_THERMAL_SYSTEM_EXECUTE_V2 (0x20800513)，th_instr 步长 44 字节（sizeOf=44）。
//    指令序列：0x520(sensor->target) 0x510(sensor->provider) 0x540(range) 0x1500(reading °C)。
//  - 风扇静态信息：FAN_COOLER_GET_INFO (0x2080852e)，paramsSize=0x598(1432)，coolerMask 在偏移 0。
//  - 风扇动态状态：FAN_COOLER_GET_STATUS (0x2080852f)，paramsSize=0x34c(844)，输入 objMask 在偏移 4（1<<idx）。
//    coolers[i] 起始 0x0c，步长 52：
//      +8 rpmCurr, +12 levelMin, +16 levelMax, +20 levelCurrent, +24 levelTarget,
//      +28 pwmCurr, +32 pwmRequested, +36 bMaxFanActive, +40 rpmLast, +44 rpmTarget。
//    level/pwm 均为 UFXP16_16（0x10000=100%，百分比换算按 NVML：round(v*100/65536)）。
//  - 风扇控制读取：FAN_COOLER_GET_CONTROL (0x20808530)，paramsSize=0x3d4(980)，coolerMask 在 +0x0c，bDefault 字节在 +0x10。
//    coolers[i] 起始 0x14，步长 60：
//      +8 rpmMin, +12 rpmMax, +16 bLevelSimActive(字节), +20 levelSim(UFXP16_16),
//      +24 pwmMin, +28 pwmMax, +32 bPwmSimActive(字节), +36 pwmSim, +40 maxFanPwm, +52 bRpmSimActive(字节)。
//  - 风扇控制写入（须 root，非 root 返回 0x1b）：0x2080c531（特权 0xc5 接口），paramsSize=0x3d4(980)。
//    手动转速：先 GET_CONTROL 填当前参数，再对目标 cooler 置 bLevelSimActive=1、写 levelSim，然后 SET_CONTROL。
//    恢复默认：coolerMask 写掩码、bDefault=1(+0x10)，先 GET_CONTROL 再 SET_CONTROL（NVML 同款恢复路径）。

#include <limits.h>
#include <signal.h>
#include <sys/stat.h>

#define CMD_THERMAL_SYSTEM_EXECUTE_V2 0x20800513u
#define CMD_FAN_COOLER_GET_INFO       0x2080852eu
#define CMD_FAN_COOLER_GET_STATUS     0x2080852fu
#define CMD_FAN_COOLER_GET_CONTROL    0x20808530u
#define CMD_FAN_COOLER_SET_CONTROL    0x2080c531u

struct th_instr_s { uint32_t result, executed, opcode; uint32_t op[8]; };
struct th_params_s { uint32_t ver, rev, sizeOf, flags, success, count; struct th_instr_s list[32]; };
_Static_assert(sizeof(struct th_instr_s) == 44, "th_instr 44");
_Static_assert(sizeof(struct th_params_s) == 1432, "th_params 1432");

static uint32_t ft_rd32(const uint8_t *b, uint32_t o) { uint32_t v; memcpy(&v, b + o, 4); return v; }
static void ft_wr32(uint8_t *b, uint32_t o, uint32_t v) { memcpy(b + o, &v, 4); }
static int ft_ufxp_pct(uint32_t v) { uint32_t x = v * 100u; return (int)((x >> 16) + ((x >> 15) & 1u)); }

static uint32_t ft_th_exec(io_connect_t ctl, uint32_t client, uint32_t sub, struct th_params_s *p) {
    p->ver = 1; p->rev = 0; p->sizeOf = (uint32_t)sizeof(struct th_instr_s); p->flags = 0;
    return rm_ctrl(ctl, client, sub, CMD_THERMAL_SYSTEM_EXECUTE_V2, p, (uint32_t)sizeof *p);
}

/* 返回 °C；不可用时返回 INT_MIN */
static int ft_read_temp(io_connect_t ctl, uint32_t client, uint32_t sub) {
    struct th_params_s *tp = (struct th_params_s *)calloc(1, sizeof(*tp));
    if (!tp) return INT_MIN;
    tp->count = 1; tp->list[0].opcode = 0x500; /* sensors available */
    if (ft_th_exec(ctl, client, sub, tp) != 0 || !tp->list[0].executed) { free(tp); return INT_MIN; }
    uint32_t ns = tp->list[0].op[0];
    for (uint32_t i = 0; i < ns && i < 16; i++) {
        memset(tp->list, 0, sizeof tp->list); tp->success = 0; tp->count = 4;
        tp->list[0].opcode = 0x520; tp->list[0].op[0] = i;
        tp->list[1].opcode = 0x510; tp->list[1].op[0] = i;
        tp->list[2].opcode = 0x540; tp->list[2].op[0] = i;
        tp->list[3].opcode = 0x1500; tp->list[3].op[0] = i;
        if (ft_th_exec(ctl, client, sub, tp) == 0 && tp->list[3].executed && tp->list[3].result == 0) {
            int v = (int)tp->list[3].op[1];
            int lo = (int)tp->list[2].op[1], hi = (int)tp->list[2].op[2];
            if (v >= lo && v <= hi) { free(tp); return v; }
        }
    }
    free(tp);
    return INT_MIN;
}

static uint32_t ft_fan_info_mask(io_connect_t ctl, uint32_t client, uint32_t sub, uint32_t *maskOut) {
    uint8_t inf[1432]; memset(inf, 0, sizeof inf);
    uint32_t st = rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_GET_INFO, inf, sizeof inf);
    if (st == 0) *maskOut = ft_rd32(inf, 0);
    return st;
}

/* 读取首个风扇的关键动态/控制指标，供 daemon 与单次输出共用 */
struct ft_fan_summary {
    uint32_t infoStatus, stStatus, ctrlStatus;
    uint32_t mask;
    uint32_t rpm, rpmLast, rpmTarget;
    int levelCur, levelMin, levelMax, levelTgt, pwmCur, pwmReq, pwmMin, pwmMax;
    uint32_t bMax, bLevelSim, levelSimPct, bPwmSim;
    uint32_t rpmMin, rpmMax;
};

static void ft_fan_summary_read(io_connect_t ctl, uint32_t client, uint32_t sub, struct ft_fan_summary *o) {
    memset(o, 0, sizeof *o);
    o->infoStatus = ft_fan_info_mask(ctl, client, sub, &o->mask);
    uint32_t m = o->mask ? o->mask : 1u;

    uint8_t st[844]; memset(st, 0, sizeof st);
    ft_wr32(st, 4, m);
    o->stStatus = rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_GET_STATUS, st, sizeof st);
    if (o->stStatus == 0) {
        o->rpm = ft_rd32(st, 0x14);
        o->levelMin = ft_ufxp_pct(ft_rd32(st, 0x18));
        o->levelMax = ft_ufxp_pct(ft_rd32(st, 0x1c));
        o->levelCur = ft_ufxp_pct(ft_rd32(st, 0x20));
        o->levelTgt = ft_ufxp_pct(ft_rd32(st, 0x24));
        o->pwmCur = ft_ufxp_pct(ft_rd32(st, 0x28));
        o->pwmReq = ft_ufxp_pct(ft_rd32(st, 0x2c));
        o->bMax = ft_rd32(st, 0x30);
        o->rpmLast = ft_rd32(st, 0x34);
        o->rpmTarget = ft_rd32(st, 0x38);
    }

    uint8_t ct[980]; memset(ct, 0, sizeof ct);
    ft_wr32(ct, 0x0c, m);
    ct[0x10] = 0; /* bDefault = false -> 当前生效值 */
    o->ctrlStatus = rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_GET_CONTROL, ct, sizeof ct);
    if (o->ctrlStatus == 0) {
        o->rpmMin = ft_rd32(ct, 0x1c);
        o->rpmMax = ft_rd32(ct, 0x20);
        o->bLevelSim = ct[0x24];
        o->levelSimPct = ft_ufxp_pct(ft_rd32(ct, 0x28));
        o->pwmMin = ft_ufxp_pct(ft_rd32(ct, 0x2c));
        o->pwmMax = ft_ufxp_pct(ft_rd32(ct, 0x30));
        o->bPwmSim = ct[0x34];
    }
    return;
}

static int ft_print_sensors(io_connect_t ctl, uint32_t client, uint32_t sub) {
    int temp = ft_read_temp(ctl, client, sub);
    struct ft_fan_summary f;
    ft_fan_summary_read(ctl, client, sub, &f);
    printf("tempOk=%d\ntempC=%d\n", temp != INT_MIN ? 1 : 0, temp == INT_MIN ? 0 : temp);
    printf("fanInfoStatus=0x%x\nfanStStatus=0x%x\nfanCtrlStatus=0x%x\ncoolerMask=0x%x\nfanOk=%d\n",
           f.infoStatus, f.stStatus, f.ctrlStatus, f.mask,
           (f.infoStatus == 0 && f.stStatus == 0) ? 1 : 0);
    printf("rpm=%u\nlevelCur=%d\nlevelMin=%d\nlevelMax=%d\nlevelTgt=%d\npwmCur=%d\npwmReq=%d\nbMax=%u\nrpmLast=%u\nrpmTarget=%u\n",
           f.rpm, f.levelCur, f.levelMin, f.levelMax, f.levelTgt, f.pwmCur, f.pwmReq, f.bMax, f.rpmLast, f.rpmTarget);
    printf("pwmMin=%d\npwmMax=%d\nrpmMin=%u\nrpmMax=%u\nbLevelSim=%u\nlevelSimPct=%u\nbPwmSim=%u\n",
           f.pwmMin, f.pwmMax, f.rpmMin, f.rpmMax, f.bLevelSim, f.levelSimPct, f.bPwmSim);
    fflush(stdout);
    return 0;
}

static uint32_t ft_fan_set_manual(io_connect_t ctl, uint32_t client, uint32_t sub, uint32_t mask, int pct) {
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    uint8_t ct[980]; memset(ct, 0, sizeof ct);
    ft_wr32(ct, 0x0c, mask);
    uint32_t st = rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_GET_CONTROL, ct, sizeof ct);
    if (st) return st;
    for (int i = 0; i < 16; i++) if (mask & (1u << i)) {
        uint32_t e = 0x14 + 60u * (uint32_t)i;
        ct[e + 16] = 1; /* bLevelSimActive */
        ft_wr32(ct, e + 20, (uint32_t)((pct * 65536 + 50) / 100)); /* levelSim */
        ct[e + 32] = 0; /* bPwmSimActive = 0 */
        ct[e + 52] = 0; /* bRpmSimActive = 0 */
    }
    return rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_SET_CONTROL, ct, sizeof ct);
}

static uint32_t ft_fan_restore_default(io_connect_t ctl, uint32_t client, uint32_t sub, uint32_t mask) {
    uint8_t ct[980]; memset(ct, 0, sizeof ct);
    ft_wr32(ct, 0x0c, mask);
    ct[0x10] = 1; /* bDefault = true（VBIOS 默认） */
    uint32_t st = rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_GET_CONTROL, ct, sizeof ct);
    if (st) return st;
    return rm_ctrl(ctl, client, sub, CMD_FAN_COOLER_SET_CONTROL, ct, sizeof ct);
}

/* ---------------- fanmon：root 常驻风扇守护（自动 / 手动 / 自定义风扇曲线 + 三重安全保护） ---------------- */

#include <sys/time.h>

static volatile sig_atomic_t g_fanmon_stop = 0;
static void fanmon_on_sig(int sig) { (void)sig; g_fanmon_stop = 1; }

static long long fanmon_now_ms(void) {
    struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long long)ts.tv_sec * 1000LL + ts.tv_nsec / 1000000LL;
}

struct fanmon_cmd {
    long long seq, lease;
    int mode; /* 0=auto, 1=manual, 2=curve */
    int pct, tempMax, stop, interp; /* interp: 0=linear, 1=step */
    float ptT[16];
    int ptP[16];
    int nPts;
};

static int fanmon_read_cmd(const char *path, struct fanmon_cmd *c) {
    FILE *f = fopen(path, "r");
    if (!f) return 0;
    memset(c, 0, sizeof *c);
    c->pct = 50; c->tempMax = 85; c->seq = -1;
    char line[768];
    while (fgets(line, sizeof line, f)) {
        char *eq = strchr(line, '='); if (!eq) continue;
        *eq = 0;
        char *v = eq + 1;
        v[strcspn(v, "\r\n")] = 0;
        if (!strcmp(line, "seq")) c->seq = atoll(v);
        else if (!strcmp(line, "lease")) c->lease = atoll(v);
        else if (!strcmp(line, "mode")) {
            if (!strcmp(v, "manual")) c->mode = 1;
            else if (!strcmp(v, "curve")) c->mode = 2;
            else c->mode = 0;
        }
        else if (!strcmp(line, "pct")) c->pct = atoi(v);
        else if (!strcmp(line, "tempMax")) c->tempMax = atoi(v);
        else if (!strcmp(line, "stop")) c->stop = atoi(v);
        else if (!strcmp(line, "interp")) c->interp = atoi(v);
        else if (!strcmp(line, "pts")) {
            const char *p = v;
            while (*p && c->nPts < 16) {
                while (*p == ';' || *p == ' ' || *p == '\t') p++;
                if (!*p) break;
                char *e1 = NULL;
                double t = strtod(p, &e1);
                if (e1 == p) break;
                const char *comma = e1;
                while (*comma == ' ') comma++;
                if (*comma != ',') break;
                char *e2 = NULL;
                long pv = strtol(comma + 1, &e2, 10);
                if (e2 == comma + 1) break;
                if (t >= -10.0 && t <= 150.0) {
                    c->ptT[c->nPts] = (float)t;
                    c->ptP[c->nPts] = pv < 0 ? 0 : (pv > 100 ? 100 : (int)pv);
                    c->nPts++;
                }
                p = e2;
            }
            /* 按温度升序插入排序 */
            for (int i = 1; i < c->nPts; i++) {
                float tt = c->ptT[i]; int pp = c->ptP[i]; int j = i - 1;
                while (j >= 0 && c->ptT[j] > tt) { c->ptT[j+1] = c->ptT[j]; c->ptP[j+1] = c->ptP[j]; j--; }
                c->ptT[j+1] = tt; c->ptP[j+1] = pp;
            }
        }
    }
    fclose(f);
    return 1;
}

static int eval_fan_curve(const struct fanmon_cmd *c, int tempC) {
    int n = c->nPts;
    if (n <= 0) return 36;
    if (c->interp == 1) {
        /* 阶梯模式：温度达到某点温度即采用该点值，否则保持上一档 */
        int pv = c->ptP[0];
        for (int i = 0; i < n; i++) {
            if ((float)tempC >= c->ptT[i]) pv = c->ptP[i]; else break;
        }
        return pv;
    }
    if (tempC <= (int)c->ptT[0]) return c->ptP[0];
    if (tempC >= (int)c->ptT[n - 1]) return c->ptP[n - 1];
    for (int i = 0; i < n - 1; i++) {
        float t0 = c->ptT[i], t1 = c->ptT[i + 1];
        if (tempC >= t0 && tempC <= t1) {
            if (t1 <= t0) return c->ptP[i];
            float f = ((float)tempC - t0) / (t1 - t0);
            return (int)(c->ptP[i] + (c->ptP[i + 1] - c->ptP[i]) * f + 0.5f);
        }
    }
    return c->ptP[n - 1];
}

static int fanmon_write_status(const char *path, int pid, const char *state, int curMode, const char *modeStr, int appliedPct,
                               long long lastSeq, uint32_t setSt, uint32_t rstSt, const char *tripReason,
                               int tempC, uint32_t rpm) {
    char tmp[1024];
    if (snprintf(tmp, sizeof tmp, "%s.tmp", path) >= (int)sizeof tmp) return -1;
    FILE *f = fopen(tmp, "w");
    if (!f) return -1;
    fprintf(f, "daemonPid=%d\nstate=%s\nappliedMode=%s\nmodeNum=%d\nappliedPct=%d\nlastSeq=%lld\nfansetStatus=0x%x\nfanresetStatus=0x%x\ntripReason=%s\ntempC=%d\nrpm=%u\nupdatedEpoch=%ld\n",
            pid, state, modeStr, curMode, appliedPct, lastSeq, setSt, rstSt, tripReason,
            tempC == INT_MIN ? -999 : tempC, rpm, (long)time(NULL));
    fclose(f);
    return rename(tmp, path);
}

static int fanmon_mode(io_connect_t ctl, uint32_t client, uint32_t sub,
                       const char *ctlPath, const char *statusPath, const char *logPath) {
    if (!ctlPath || !statusPath) { fprintf(stderr, "fanmon: --ctl and --status required\n"); return 2; }
    signal(SIGINT, fanmon_on_sig);
    signal(SIGTERM, fanmon_on_sig);
    signal(SIGHUP, fanmon_on_sig);

    uint32_t mask = 1;
    ft_fan_info_mask(ctl, client, sub, &mask);
    if (!mask) mask = 1;

    /* 持有 RUSD 高频轮询请求（100ms）：守护存活期间 GSP 以更高频率刷新共享内存，退出释放即自动还原 */
    uint32_t hRusdFast = 0x4e56f001u;
    uint8_t rparams[8]; uint64_t m7f = 0x7f; memcpy(rparams, &m7f, 8);
    uint32_t rusdSt = rm_alloc(ctl, client, sub, hRusdFast, 0xdeu, rparams, 8);
    uint32_t ivSt = 0xffffffffu;
    if (rusdSt == 0) { uint32_t iv = 100; ivSt = rm_ctrl(ctl, client, hRusdFast, 0xde0002u, &iv, 4); }

    struct fanmon_cmd c, lastCurve;
    memset(&lastCurve, 0, sizeof lastCurve);
    int curMode = 0, appliedPct = 0;
    const char *state = "auto", *tripReason = "none";
    long long lastSeq = -1, leaseDeadline = 0, lastCurveWriteMs = 0;
    uint32_t setSt = 0, rstSt = 0;
    int tempMax = 85;
    time_t lastStatusW = 0, lastFanR = 0;
    uint32_t curRpm = 0;

    auto_log(logPath, "fanmon: start pid=%d mask=0x%x rusd100 alloc=0x%x interval=0x%x", getpid(), mask, rusdSt, ivSt);
    while (!g_fanmon_stop) {
        if (!fanmon_read_cmd(ctlPath, &c) || c.stop) {
            auto_log(logPath, "fanmon: stop requested, restoring default fan");
            rstSt = ft_fan_restore_default(ctl, client, sub, mask);
            curMode = 0;
            fanmon_write_status(statusPath, getpid(), "stopped", 0, "auto", 0, lastSeq, setSt, rstSt, "none",
                                ft_read_temp(ctl, client, sub), curRpm);
            break;
        }
        long long now = (long long)time(NULL);
        long long nowMs = fanmon_now_ms();

        if (c.seq != lastSeq && c.seq >= 0) {
            lastSeq = c.seq;
            leaseDeadline = c.lease > 0 ? ((c.lease > now + 3) ? c.lease : now + 22) : 0;
            if (c.tempMax > 0) tempMax = c.tempMax < 60 ? 60 : (c.tempMax > 95 ? 95 : c.tempMax);
            if (c.mode == 0) {
                rstSt = ft_fan_restore_default(ctl, client, sub, mask);
                curMode = 0; appliedPct = 0; state = "auto"; tripReason = "none";
                auto_log(logPath, "fanmon: restored default fan (resetStatus=0x%x)", rstSt);
            } else if (c.mode == 1) {
                if (c.pct < 0) c.pct = 0; if (c.pct > 100) c.pct = 100;
                setSt = ft_fan_set_manual(ctl, client, sub, mask, c.pct);
                if (setSt == 0) { curMode = 1; appliedPct = c.pct; state = "manual"; tripReason = "none"; lastCurveWriteMs = nowMs; }
                else { rstSt = ft_fan_restore_default(ctl, client, sub, mask); curMode = 0; state = "error"; tripReason = "fanset_failed"; }
                auto_log(logPath, "fanmon: manual level=%d%% st=0x%x", c.pct, setSt);
            } else {
                lastCurve = c;
                int tempNow = ft_read_temp(ctl, client, sub);
                int target = eval_fan_curve(&c, tempNow == INT_MIN ? 50 : tempNow);
                setSt = ft_fan_set_manual(ctl, client, sub, mask, target);
                if (setSt == 0) { curMode = 2; appliedPct = target; state = "curve"; tripReason = "none"; lastCurveWriteMs = nowMs; }
                else { rstSt = ft_fan_restore_default(ctl, client, sub, mask); curMode = 0; state = "error"; tripReason = "fanset_failed"; }
                auto_log(logPath, "fanmon: curve applied (nPts=%d interp=%d tempMax=%dC) firstTarget=%d%% st=0x%x", c.nPts, c.interp, tempMax, target, setSt);
            }
            struct ft_fan_summary fs; ft_fan_summary_read(ctl, client, sub, &fs); curRpm = fs.rpm;
            const char *ms = curMode == 1 ? "manual" : (curMode == 2 ? "curve" : "auto");
            fanmon_write_status(statusPath, getpid(), state, curMode, ms, appliedPct, lastSeq, setSt, rstSt, tripReason,
                                ft_read_temp(ctl, client, sub), curRpm);
            lastStatusW = time(NULL);
        } else if (c.lease > 0) {
            leaseDeadline = c.lease;
        }

        /* 曲线模式实时按温度追踪（带 2% 死区 + 400ms 最小间隔 + 3s 保活同步） */
        int tempC = ft_read_temp(ctl, client, sub);
        if (curMode == 2 && c.seq == lastSeq) {
            int target = eval_fan_curve(&lastCurve, tempC == INT_MIN ? 50 : tempC);
            long long dtMs = nowMs - lastCurveWriteMs;
            if ((abs(target - appliedPct) >= 2 && dtMs >= 400) || dtMs >= 3000) {
                uint32_t s = ft_fan_set_manual(ctl, client, sub, mask, target);
                if (s == 0) { appliedPct = target; setSt = 0; } else setSt = s;
                lastCurveWriteMs = nowMs;
            }
        }

        if (curMode != 0) {
            if (tempC != INT_MIN && tempC >= tempMax) {
                rstSt = ft_fan_restore_default(ctl, client, sub, mask);
                curMode = 0; appliedPct = 0; state = "tripped_temp"; tripReason = "temp_limit";
                auto_log(logPath, "fanmon: TEMP GUARD tripped (%dC >= %dC), restored default fan", tempC, tempMax);
                fanmon_write_status(statusPath, getpid(), state, 0, "auto", 0, lastSeq, setSt, rstSt, tripReason, tempC, curRpm);
                lastStatusW = now;
            } else if (leaseDeadline > 0 && now > leaseDeadline) {
                rstSt = ft_fan_restore_default(ctl, client, sub, mask);
                curMode = 0; appliedPct = 0; state = "tripped_lease"; tripReason = "lease_timeout";
                auto_log(logPath, "fanmon: LEASE watchdog expired, restored default fan");
                fanmon_write_status(statusPath, getpid(), state, 0, "auto", 0, lastSeq, setSt, rstSt, tripReason, tempC, curRpm);
                lastStatusW = now;
            }
        }

        if (now - lastFanR >= 1) {
            struct ft_fan_summary fs; ft_fan_summary_read(ctl, client, sub, &fs); curRpm = fs.rpm; lastFanR = now;
        }
        if (time(NULL) - lastStatusW >= 1) {
            const char *ms = curMode == 1 ? "manual" : (curMode == 2 ? "curve" : "auto");
            fanmon_write_status(statusPath, getpid(), state, curMode, ms, appliedPct, lastSeq, setSt, rstSt, tripReason, tempC, curRpm);
            lastStatusW = time(NULL);
        }
        usleep(150000);
    }
    if (g_fanmon_stop) {
        rstSt = ft_fan_restore_default(ctl, client, sub, mask);
        auto_log(logPath, "fanmon: signal exit, restored default fan (resetStatus=0x%x)", rstSt);
        fanmon_write_status(statusPath, getpid(), "stopped", 0, "auto", 0, lastSeq, setSt, rstSt, "none", ft_read_temp(ctl, client, sub), curRpm);
    }
    if (rusdSt == 0) rm_free_obj(ctl, client, sub, hRusdFast);
    return 0;
}
