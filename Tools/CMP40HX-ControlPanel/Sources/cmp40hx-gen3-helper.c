// CMP40HX-gen3-pcie-tool.c — PCIe link info / speed request for CMP 40HX under macOS
// (NullMoth NVRM / NVAccel user client, GSP-RM escape interface).
//
// Mirrors Cyridd/cmpunlocker linux/preboot/cmp40_pcie_speed.c (NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED,
// 0x20801805, speed 2 then 3) and uses NV2080_CTRL_CMD_BUS_GET_INFO_V2 (0x20801823) to report
// the link caps/status/gen info before and after, like windows/tools/40hxcore.
//
// Self-contained: no NVIDIA SDK headers needed (RM ABI structs are pinned by _Static_assert).
// Build (x86_64):  xcrun clang -arch x86_64 -O2 -Wall -Wextra -o CMP40HX-gen3-pcie-tool CMP40HX-gen3-pcie-tool.c -framework IOKit -framework CoreFoundation
//
// Usage:  CMP40HX-gen3-pcie-tool status            read-only link report
//         CMP40HX-gen3-pcie-tool gen3              request Gen2 then Gen3 (speed 2, 3)
//         CMP40HX-gen3-pcie-tool gen2 | gen1       request a single speed
//         CMP40HX-gen3-pcie-tool speed <1|2|3>...  explicit sequence
//         CMP40HX-gen3-pcie-tool auto [--log PATH] [--timeout SEC] [--interval SEC]
//                                                  boot-time auto mode (LaunchDaemon, root):
//                                                  wait for NVRM/GSP, verify RM admits Gen3,
//                                                  skip if EFI fuse-shadow unlock is absent,
//                                                  otherwise SET_PCIE_SPEED(2) then (3).
//   RM transient statuses (0x56/0x53/0x0c/0x5e) are retried up to 15 times, 1 s apart.
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { SEL_ESC = 1, SEL_BINDFD = 3 };
#define NV_ESC_RM_FREE              0x29u
#define NV_ESC_RM_CONTROL           0x2Au
#define NV_ESC_RM_ALLOC             0x2Bu

#define NV01_ROOT_CLIENT            0x00000041u
#define NV01_DEVICE_0               0x00000080u
#define NV20_SUBDEVICE_0            0x00002080u

#define CMD_GPU_GET_ATTACHED_IDS    0x00000201u
#define CMD_GPU_GET_ID_INFO         0x00000202u
#define CMD_GPU_ATTACH_IDS          0x00000215u
#define CMD_GPU_GET_PCI_INFO        0x0000021bu
#define CMD_BUS_GET_INFO_V2         0x20801823u
#define CMD_BUS_SET_PCIE_SPEED      0x20801805u

#define MAX_ATTACHED_GPUS           32u
#define ATTACH_ALL_PROBED_IDS       0x0000ffffu
#define INVALID_GPU_ID              0xffffffffu

struct rm_alloc  { uint32_t hRoot, hParent, hNew, hClass; uint64_t pParams; uint32_t paramsSize, status; };
struct rm_ctrl   { uint32_t hClient, hObject, cmd, flags;  uint64_t params;  uint32_t paramsSize, status; };
struct rm_free   { uint32_t hRoot, hParent, hOld, status; };
struct attach_ids { uint32_t gpuIds[32]; uint32_t failedId; };
struct attached_ids { uint32_t gpuIds[32]; };
struct id_info { uint32_t gpuId, gpuFlags, deviceInstance, subDeviceInstance; uint64_t szName;
                 uint32_t sliStatus, boardId, gpuInstance; int32_t numaId; };
struct pci_info { uint32_t gpuId, domain; uint16_t bus, slot; };
struct dev_alloc { uint32_t deviceId, hClientShare, hTargetClient, hTargetDevice, flags, reserved0;
                   uint64_t vaSpaceSize, vaStartInternal, vaLimitInternal; uint32_t vaMode, reserved1; };
struct subdev_alloc { uint32_t subDeviceId; };
struct bus_info_v2 { uint32_t count; struct { uint32_t idx, val; } e[0x34]; };

_Static_assert(sizeof(struct rm_alloc) == 32, "NVOS21");
_Static_assert(sizeof(struct rm_ctrl) == 32, "NVOS54");
_Static_assert(sizeof(struct id_info) == 40, "GET_ID_INFO");
_Static_assert(sizeof(struct pci_info) == 12, "GET_PCI_INFO");
_Static_assert(sizeof(struct dev_alloc) == 56, "NV0080_ALLOC");

static io_connect_t open_conn(uint32_t type, int *fdOut)
{
    io_connect_t conn = 0;
    kern_return_t kr = KERN_FAILURE;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("NVAccel"));
    if (svc) {
        kr = IOServiceOpen(svc, mach_task_self(), 0x4E560000u | type, &conn);
        IOObjectRelease(svc);
    }
    if (kr != KERN_SUCCESS) {
        svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("NVRM"));
        if (!svc) return 0;
        kr = IOServiceOpen(svc, mach_task_self(), type, &conn);
        IOObjectRelease(svc);
        if (kr != KERN_SUCCESS) return 0;
    }
    int fd = open("/dev/null", O_RDONLY | O_CLOEXEC);
    uint64_t in = (uint64_t)fd;
    (void)IOConnectCallScalarMethod(conn, SEL_BINDFD, &in, 1, NULL, NULL);
    if (fdOut) *fdOut = fd;
    return conn;
}

static int esc(io_connect_t conn, uint32_t cmd, void *data, size_t size)
{
    uint64_t in = cmd;
    size_t out = size;
    kern_return_t kr = IOConnectCallMethod(conn, SEL_ESC, &in, 1, data, size, NULL, NULL, data, &out);
    if (kr != KERN_SUCCESS) {
        fprintf(stderr, "gen3tool: rm esc 0x%x -> 0x%x\n", cmd, kr);
        return -1;
    }
    return 0;
}

static uint32_t rm_ctrl(io_connect_t ctl, uint32_t client, uint32_t obj, uint32_t cmd, void *params, uint32_t size)
{
    struct rm_ctrl p;
    memset(&p, 0, sizeof p);
    p.hClient = client; p.hObject = obj; p.cmd = cmd;
    p.params = (uint64_t)(uintptr_t)params; p.paramsSize = size;
    if (esc(ctl, NV_ESC_RM_CONTROL, &p, sizeof p)) return 0xffffffffu;
    return p.status;
}

static uint32_t rm_alloc(io_connect_t ctl, uint32_t root, uint32_t parent, uint32_t obj,
                         uint32_t cls, void *params, uint32_t psize)
{
    struct rm_alloc p;
    memset(&p, 0, sizeof p);
    p.hRoot = root; p.hParent = parent; p.hNew = obj; p.hClass = cls;
    p.pParams = (uint64_t)(uintptr_t)params; p.paramsSize = psize;
    if (esc(ctl, NV_ESC_RM_ALLOC, &p, sizeof p)) return 0xffffffffu;
    return p.status;
}

static void rm_free_obj(io_connect_t ctl, uint32_t root, uint32_t parent, uint32_t obj)
{
    struct rm_free p = { root, parent, obj, 0 };
    (void)esc(ctl, NV_ESC_RM_FREE, &p, sizeof p);
}

static int read_link(io_connect_t ctl, uint32_t client, uint32_t sub, const char *tag)
{
    struct bus_info_v2 b;
    memset(&b, 0, sizeof b);
    b.count = 3;
    b.e[0].idx = 0x03; /* NV2080_CTRL_BUS_INFO_INDEX_PCIE_GPU_LINK_CAPS */
    b.e[1].idx = 0x07; /* NV2080_CTRL_BUS_INFO_INDEX_PCIE_GPU_LINK_CTRL_STATUS */
    b.e[2].idx = 0x2D; /* NV2080_CTRL_BUS_INFO_INDEX_PCIE_GEN_INFO */
    uint32_t st = rm_ctrl(ctl, client, sub, CMD_BUS_GET_INFO_V2, &b, (uint32_t)sizeof b);
    if (st) { printf("%s: BUS_GET_INFO_V2 status=0x%x\n", tag, st); return -1; }
    uint32_t caps = b.e[0].val, sta = b.e[1].val, gen = b.e[2].val;
    if (gen == 0) {
        printf("%s: LCAP=0x%08x (max Gen%u x%u)  LNKSTA=0x%08x (Gen%u x%u)  genInfo=0x00000000 (unavailable)\n",
               tag, caps, caps & 0xF, (caps >> 4) & 0x3F,
               sta, (sta >> 16) & 0xF, (sta >> 20) & 0x3F);
    } else {
        printf("%s: LCAP=0x%08x (max Gen%u x%u)  LNKSTA=0x%08x (Gen%u x%u)  genInfo=0x%08x "
               "(cap=Gen%u cur=Gen%u gpu=Gen%u speedChangesDisabled=%d)\n",
               tag, caps, caps & 0xF, (caps >> 4) & 0x3F,
               sta, (sta >> 16) & 0xF, (sta >> 20) & 0x3F, gen,
               ((gen >> 12) & 0xF) + 1, ((gen >> 16) & 0xF) + 1, ((gen >> 20) & 0xF) + 1,
               (gen >> 24) & 1);
    }
    fflush(stdout);
    return 0;
}


/* Raw BUS_GET_INFO_V2: caps (LCAP), sta (LNKSTA), gen (GEN_INFO). 0 on success. */
static uint32_t read_raw(io_connect_t ctl, uint32_t client, uint32_t sub,
                         uint32_t *capsOut, uint32_t *staOut, uint32_t *genOut)
{
    struct bus_info_v2 b;
    memset(&b, 0, sizeof b);
    b.count = 3;
    b.e[0].idx = 0x03;
    b.e[1].idx = 0x07;
    b.e[2].idx = 0x2D;
    uint32_t st = rm_ctrl(ctl, client, sub, CMD_BUS_GET_INFO_V2, &b, (uint32_t)sizeof b);
    if (st) return st;
    *capsOut = b.e[0].val; *staOut = b.e[1].val; *genOut = b.e[2].val;
    return 0;
}

/* Timestamped line to stdout and (optionally) an append-only log file. */
static void auto_log(const char *path, const char *fmt, ...)
{
    char msg[1024];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(msg, sizeof msg, fmt, ap);
    va_end(ap);
    time_t now = time(NULL);
    struct tm tmv;
    localtime_r(&now, &tmv);
    char ts[32];
    strftime(ts, sizeof ts, "%Y-%m-%d %H:%M:%S", &tmv);
    printf("[%s] %s\n", ts, msg);
    fflush(stdout);
    if (path && *path) {
        FILE *f = fopen(path, "a");
        if (f) { fprintf(f, "[%s] %s\n", ts, msg); fclose(f); }
    }
}

#include "fanthermal.h"

/* Boot-time auto mode: exit 0 on success / already Gen3 / skipped (no EFI unlock),
   1 if timeout or request failure. Never requests speed when RM does not admit Gen3. */
static int auto_mode(io_connect_t ctl, uint32_t client, uint32_t sub,
                     const char *logPath, int timeoutSec, int intervalSec)
{
    if (intervalSec < 1) intervalSec = 1;
    if (timeoutSec < 5) timeoutSec = 5;
    time_t start = time(NULL);
    int rc = 0;
    auto_log(logPath, "auto: start (timeout=%ds interval=%ds)", timeoutSec, intervalSec);
    for (;;) {
        uint32_t caps = 0, sta = 0, gen = 0;
        uint32_t st = read_raw(ctl, client, sub, &caps, &sta, &gen);
        if (st) {
            auto_log(logPath, "auto: RM not ready yet (BUS_GET_INFO_V2 status=0x%x); waiting", st);
        } else if (gen == 0) {
            auto_log(logPath, "auto: NVRM loaded but genInfo unavailable (GSP-RM starting); waiting");
        } else {
            uint32_t maxgen = caps & 0xF, capgen = ((gen >> 12) & 0xF) + 1;
            uint32_t curgen = (sta >> 16) & 0xF, curw = (sta >> 20) & 0x3F;
            int disabled = (gen >> 24) & 1;
            if (capgen < 3 && maxgen < 3) {
                auto_log(logPath, "auto: RM reports cap=Gen%u max=Gen%u -> EFI fuse-shadow unlock not active this boot; skip",
                         capgen, maxgen);
                rc = 0; break;
            }
            if (disabled) {
                auto_log(logPath, "auto: speedChangesDisabled=1; cannot request speed; skip");
                rc = 1; break;
            }
            if (curgen >= 3 && curw == 16) {
                auto_log(logPath, "auto: already Gen3 x16 (LNKSTA=0x%08x genInfo=0x%08x); nothing to do", sta, gen);
                rc = 0; break;
            }
            auto_log(logPath, "auto: cap=Gen%u current=Gen%u x%u (LNKSTA=0x%08x) -> SET_PCIE_SPEED(2) then (3)",
                     capgen, curgen, curw, sta);
            const uint32_t speeds[2] = { 2, 3 };
            int ok = 1; uint32_t lastSt = 0;
            for (int i = 0; i < 2; i++) {
                uint32_t speed = speeds[i]; int attempt = 0; uint32_t sst;
                for (;;) {
                    sst = rm_ctrl(ctl, client, sub, CMD_BUS_SET_PCIE_SPEED, &speed, 4);
                    if (sst == 0) break;
                    if (!(sst == 0x56 || sst == 0x53 || sst == 0x0c || sst == 0x5e) || attempt >= 15) break;
                    attempt++;
                    auto_log(logPath, "auto: SET_PCIE_SPEED(%u) transient status=0x%x; retry %d/15 in 1s", speed, sst, attempt);
                    sleep(1);
                }
                auto_log(logPath, "auto: SET_PCIE_SPEED(%u) -> status=0x%x", speed, sst);
                if (sst) { ok = 0; lastSt = sst; break; }
                if (i == 0) usleep(200000);
            }
            if (ok) {
                usleep(200000);
                uint32_t c2 = 0, s2 = 0, g2 = 0;
                if (read_raw(ctl, client, sub, &c2, &s2, &g2) == 0) {
                    uint32_t ng = (s2 >> 16) & 0xF, nw = (s2 >> 20) & 0x3F;
                    if (ng >= 3 && nw == 16) {
                        auto_log(logPath, "auto: SUCCESS Gen3 x16 (LNKSTA=0x%08x LCAP=0x%08x genInfo=0x%08x)", s2, c2, g2);
                        rc = 0; break;
                    }
                    auto_log(logPath, "auto: request ok but link is Gen%u x%u (LNKSTA=0x%08x); will retry", ng, nw, s2);
                } else {
                    auto_log(logPath, "auto: readback failed after request; will retry");
                }
            } else {
                auto_log(logPath, "auto: request failed (last status=0x%x); will retry if time remains", lastSt);
            }
        }
        if ((int)(time(NULL) - start) >= timeoutSec) {
            auto_log(logPath, "auto: timeout (%ds); giving up for this boot", timeoutSec);
            rc = 1; break;
        }
        sleep((unsigned)intervalSec);
    }
    auto_log(logPath, "auto: exit rc=%d", rc);
    return rc;
}

int main(int argc, char **argv)
{
    /* Pull out auto-mode options first so the rest of the argument handling is unchanged. */
    const char *logPath = NULL;
    const char *fanCtlPath = NULL, *fanStatusPath = NULL;
    int timeoutSec = 300, intervalSec = 2;
    char *rest[64]; int restN = 0;
    if (argc > 0) rest[restN++] = argv[0];
    for (int a = 1; a < argc; a++) {
        if (!strcmp(argv[a], "--log") && a + 1 < argc && restN < 61) {
            logPath = argv[++a]; continue;
        }
        if (!strcmp(argv[a], "--ctl") && a + 1 < argc) {
            fanCtlPath = argv[++a]; continue;
        }
        if (!strcmp(argv[a], "--status") && a + 1 < argc) {
            fanStatusPath = argv[++a]; continue;
        }
        if (!strcmp(argv[a], "--timeout") && a + 1 < argc) {
            timeoutSec = atoi(argv[++a]); continue;
        }
        if (!strcmp(argv[a], "--interval") && a + 1 < argc) {
            intervalSec = atoi(argv[++a]); continue;
        }
        if (restN < 63) rest[restN++] = argv[a];
    }
    argc = restN; argv = rest;

    const char *mode = argc > 1 ? argv[1] : "status";
    uint32_t speeds[8]; int n = 0;
    if (!strcmp(mode, "gen3")) { speeds[0] = 2; speeds[1] = 3; n = 2; }
    else if (!strcmp(mode, "gen2")) { speeds[0] = 2; n = 1; }
    else if (!strcmp(mode, "gen1")) { speeds[0] = 1; n = 1; }
    else if (!strcmp(mode, "speed")) {
        for (int i = 2; i < argc && n < 8; i++) {
            int v = atoi(argv[i]);
            if (v < 1 || v > 3) { fprintf(stderr, "gen3tool: speed must be 1..3\n"); return 2; }
            speeds[n++] = (uint32_t)v;
        }
        if (!n) { fprintf(stderr, "usage: %s speed <1|2|3>...\n", argv[0]); return 2; }
    } else if (!strcmp(mode, "auto") || !strcmp(mode, "sensors") ||
               !strcmp(mode, "fanreset") || !strcmp(mode, "fanmon")) {
        n = 0; /* handled below */
    } else if (!strcmp(mode, "fanset")) {
        int p = argc > 2 ? atoi(argv[2]) : 50;
        if (p < 0 || p > 100) { fprintf(stderr, "fanset: pct must be 0..100\n"); return 2; }
        n = 0;
    } else if (strcmp(mode, "status")) {
        fprintf(stderr, "usage: %s [status|gen3|gen2|gen1|speed N...|auto|sensors|fanset PCT|fanreset|fanmon --ctl P --status P]\n", argv[0]); return 2;
    }

    int ctlFd = -1, devFd = -1;
    io_connect_t ctl = open_conn(0, &ctlFd), dev = open_conn(1, &devFd);
    if (!ctl || !dev) { fprintf(stderr, "gen3tool: no NVAccel/NVRM user client\n"); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: no NVAccel/NVRM user client (rc=1)"); return 1; }

    uint32_t client = 0;
    {
        struct rm_alloc p; memset(&p, 0, sizeof p); p.hClass = NV01_ROOT_CLIENT;
        if (esc(ctl, NV_ESC_RM_ALLOC, &p, sizeof p) || p.status) {
            fprintf(stderr, "gen3tool: root client alloc failed status=0x%x\n", p.status); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: root client alloc status=0x%x (rc=1)", p.status); return 1;
        }
        client = p.hNew;
    }

    struct attach_ids at; memset(&at, 0, sizeof at);
    at.gpuIds[0] = ATTACH_ALL_PROBED_IDS; at.gpuIds[1] = INVALID_GPU_ID;
    uint32_t st = rm_ctrl(ctl, client, client, CMD_GPU_ATTACH_IDS, &at, (uint32_t)sizeof at);
    if (st) { fprintf(stderr, "gen3tool: GPU_ATTACH_IDS status=0x%x\n", st); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: GPU_ATTACH_IDS status=0x%x (rc=1)", st); return 1; }
    struct attached_ids att; memset(&att, 0, sizeof att);
    st = rm_ctrl(ctl, client, client, CMD_GPU_GET_ATTACHED_IDS, &att, (uint32_t)sizeof att);
    if (st) { fprintf(stderr, "gen3tool: GPU_GET_ATTACHED_IDS status=0x%x\n", st); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: GPU_GET_ATTACHED_IDS status=0x%x (rc=1)", st); return 1; }

    uint32_t gpuId = INVALID_GPU_ID, domain = 0, bus = 0, slot = 0;
    for (unsigned i = 0; i < MAX_ATTACHED_GPUS && att.gpuIds[i] != INVALID_GPU_ID; i++) {
        struct pci_info pi; memset(&pi, 0, sizeof pi); pi.gpuId = att.gpuIds[i];
        if (rm_ctrl(ctl, client, client, CMD_GPU_GET_PCI_INFO, &pi, (uint32_t)sizeof pi) == 0) {
            gpuId = att.gpuIds[i]; domain = pi.domain; bus = pi.bus; slot = pi.slot;
            break;
        }
    }
    if (gpuId == INVALID_GPU_ID) { fprintf(stderr, "gen3tool: no attached NVIDIA GPU\n"); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: no attached NVIDIA GPU (rc=1)"); return 1; }
    printf("gpu: id=0x%x pci=%04x:%02x:%02x.0\n", gpuId, domain, bus, slot);

    struct id_info id; memset(&id, 0, sizeof id); id.gpuId = gpuId;
    st = rm_ctrl(ctl, client, client, CMD_GPU_GET_ID_INFO, &id, (uint32_t)sizeof id);
    if (st) { fprintf(stderr, "gen3tool: GPU_GET_ID_INFO status=0x%x\n", st); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: GPU_GET_ID_INFO status=0x%x (rc=1)", st); return 1; }

    uint32_t hdev = 0x4e560001u, hsub = 0x4e560002u;
    struct dev_alloc da; memset(&da, 0, sizeof da);
    da.deviceId = id.deviceInstance; da.hClientShare = client;
    st = rm_alloc(ctl, client, client, hdev, NV01_DEVICE_0, &da, (uint32_t)sizeof da);
    if (st) { fprintf(stderr, "gen3tool: device alloc failed 0x%x\n", st); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: device alloc 0x%x (rc=1)", st); return 1; }
    struct subdev_alloc sa; memset(&sa, 0, sizeof sa);
    sa.subDeviceId = id.subDeviceInstance;
    st = rm_alloc(ctl, client, hdev, hsub, NV20_SUBDEVICE_0, &sa, (uint32_t)sizeof sa);
    if (st) { fprintf(stderr, "gen3tool: subdevice alloc failed 0x%x\n", st); if (!strcmp(mode, "auto")) auto_log(logPath, "auto: early init failed: subdevice alloc 0x%x (rc=1)", st); return 1; }

    int rc = 0;
    if (!strcmp(mode, "sensors")) {
        rc = ft_print_sensors(ctl, client, hsub);
    } else if (!strcmp(mode, "fanset")) {
        int pct = argc > 2 ? atoi(argv[2]) : 50;
        uint32_t mask = 1; ft_fan_info_mask(ctl, client, hsub, &mask); if (!mask) mask = 1;
        uint32_t stSet = ft_fan_set_manual(ctl, client, hsub, mask, pct);
        printf("fansetStatus=0x%x\n", stSet);
        ft_print_sensors(ctl, client, hsub);
        rc = stSet ? 1 : 0;
    } else if (!strcmp(mode, "fanreset")) {
        uint32_t mask = 1; ft_fan_info_mask(ctl, client, hsub, &mask); if (!mask) mask = 1;
        uint32_t stRst = ft_fan_restore_default(ctl, client, hsub, mask);
        printf("fanresetStatus=0x%x\n", stRst);
        ft_print_sensors(ctl, client, hsub);
        rc = stRst ? 1 : 0;
    } else if (!strcmp(mode, "fanmon")) {
        rc = fanmon_mode(ctl, client, hsub, fanCtlPath, fanStatusPath, logPath);
    } else if (!strcmp(mode, "auto")) {
        rc = auto_mode(ctl, client, hsub, logPath, timeoutSec, intervalSec);
    } else {
    read_link(ctl, client, hsub, "before");
    for (int i = 0; i < n; i++) {
        uint32_t speed = speeds[i]; int attempt = 0;
        for (;;) {
            st = rm_ctrl(ctl, client, hsub, CMD_BUS_SET_PCIE_SPEED, &speed, 4);
            if (st == 0) break;
            if (!(st == 0x56 || st == 0x53 || st == 0x0c || st == 0x5e) || attempt >= 15) break;
            attempt++;
            fprintf(stderr, "gen3tool: SET_PCIE_SPEED(%u) transient status=0x%x; retry %d/15 in 1s\n",
                    speed, st, attempt);
            sleep(1);
        }
        printf("SET_PCIE_SPEED(%u) -> status=0x%x\n", speed, st); fflush(stdout);
        if (st) rc = 1;
        if (i + 1 < n) usleep(200000);
    }
    read_link(ctl, client, hsub, "after");
    }

    rm_free_obj(ctl, client, hsub, hsub);
    rm_free_obj(ctl, client, hdev, hdev);
    rm_free_obj(ctl, client, client, client);
    if (ctlFd >= 0) close(ctlFd);
    if (devFd >= 0) close(devFd);
    return rc;
}
