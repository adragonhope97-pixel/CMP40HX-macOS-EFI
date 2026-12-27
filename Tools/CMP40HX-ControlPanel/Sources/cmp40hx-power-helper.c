// cmp40hx-power-helper — CMP 40HX RM PERF_BOOST (电源管理模式「最高性能优先」升频保持) 辅助程序
// 原理与 NullMoth tools/nvmtl-boost 一致：保持一个 RM 客户端打开，
// 在子设备对象上发送 NV2080_CTRL_CMD_PERF_BOOST (0x2080200a)：
//   flags = BOOST_TO_MAX(2), duration = INFINITE(0xffffffff) -> 保持升频
//   flags = CLEAR(0), duration = 0 -> 清除升频请求
// 关闭 RM 客户端即自动释放升频请求。

#include <signal.h>
#include <stdbool.h>
#include <errno.h>
#include <sys/stat.h>

#define main gen3_helper_main_unused
#include "cmp40hx-gen3-helper.c"
#undef main

#define CMD_PERF_BOOST 0x2080200au
struct perf_boost { uint32_t flags, duration; };

static volatile sig_atomic_t g_stop = 0;
static void on_sig(int s) { (void)s; g_stop = 1; }

static int open_subdev(io_connect_t *ctlOut, uint32_t *clientOut, uint32_t *subOut)
{
    int fd = -1;
    io_connect_t ctl = open_conn(0, &fd);
    if (!ctl) { fprintf(stderr, "power-helper: no NVAccel/NVRM user client\n"); return -1; }
    struct rm_alloc p; memset(&p, 0, sizeof p); p.hClass = NV01_ROOT_CLIENT;
    if (esc(ctl, NV_ESC_RM_ALLOC, &p, sizeof p) || p.status) { fprintf(stderr, "root alloc failed 0x%x\n", p.status); return -1; }
    uint32_t client = p.hNew;
    struct attach_ids at; memset(&at, 0, sizeof at);
    at.gpuIds[0] = ATTACH_ALL_PROBED_IDS; at.gpuIds[1] = INVALID_GPU_ID;
    uint32_t st = rm_ctrl(ctl, client, client, CMD_GPU_ATTACH_IDS, &at, (uint32_t)sizeof at);
    if (st) { fprintf(stderr, "attach failed 0x%x\n", st); return -1; }
    struct attached_ids att; memset(&att, 0, sizeof att);
    st = rm_ctrl(ctl, client, client, CMD_GPU_GET_ATTACHED_IDS, &att, (uint32_t)sizeof att);
    if (st) { fprintf(stderr, "get attached failed 0x%x\n", st); return -1; }
    uint32_t gpuId = INVALID_GPU_ID;
    for (unsigned i = 0; i < MAX_ATTACHED_GPUS && att.gpuIds[i] != INVALID_GPU_ID; i++) {
        struct pci_info pi; memset(&pi, 0, sizeof pi); pi.gpuId = att.gpuIds[i];
        if (rm_ctrl(ctl, client, client, CMD_GPU_GET_PCI_INFO, &pi, (uint32_t)sizeof pi) == 0) { gpuId = att.gpuIds[i]; break; }
    }
    if (gpuId == INVALID_GPU_ID) { fprintf(stderr, "no attached NVIDIA GPU\n"); return -1; }
    struct id_info id; memset(&id, 0, sizeof id); id.gpuId = gpuId;
    st = rm_ctrl(ctl, client, client, CMD_GPU_GET_ID_INFO, &id, (uint32_t)sizeof id);
    if (st) { fprintf(stderr, "id info failed 0x%x\n", st); return -1; }
    uint32_t hdev = 0x4e570001u, hsub = 0x4e570002u;
    struct dev_alloc da; memset(&da, 0, sizeof da);
    da.deviceId = id.deviceInstance; da.hClientShare = client;
    st = rm_alloc(ctl, client, client, hdev, NV01_DEVICE_0, &da, (uint32_t)sizeof da);
    if (st) { fprintf(stderr, "device alloc failed 0x%x\n", st); return -1; }
    struct subdev_alloc sa; memset(&sa, 0, sizeof sa); sa.subDeviceId = id.subDeviceInstance;
    st = rm_alloc(ctl, client, hdev, hsub, NV20_SUBDEVICE_0, &sa, (uint32_t)sizeof sa);
    if (st) { fprintf(stderr, "subdevice alloc failed 0x%x\n", st); return -1; }
    *ctlOut = ctl; *clientOut = client; *subOut = hsub;
    return 0;
}

static uint32_t send_boost(io_connect_t ctl, uint32_t client, uint32_t sub, int hold)
{
    struct perf_boost pb; memset(&pb, 0, sizeof pb);
    pb.flags = hold ? 2u : 0u;
    pb.duration = hold ? 0xffffffffu : 0u;
    return rm_ctrl(ctl, client, sub, CMD_PERF_BOOST, &pb, (uint32_t)sizeof pb);
}

int main(int argc, char **argv)
{
    const char *mode = argc > 1 ? argv[1] : "test";
    const char *path = argc > 2 ? argv[2] : "/Library/NullMoth/cp-power-mode";
    io_connect_t ctl; uint32_t client, sub;
    if (open_subdev(&ctl, &client, &sub)) return 2;

    if (!strcmp(mode, "test")) {
        uint32_t s1 = send_boost(ctl, client, sub, 1);
        uint32_t s2 = send_boost(ctl, client, sub, 0);
        printf("PERF_BOOST BOOST_TO_MAX status=0x%x, CLEAR status=0x%x (%s)\n", s1, s2, (s1 == 0 && s2 == 0) ? "SUPPORTED" : "UNSUPPORTED_OR_PARTIAL");
        fflush(stdout);
        return (s1 == 0) ? 0 : 1;
    }

    signal(SIGTERM, on_sig); signal(SIGINT, on_sig);
    int held = 0;
    while (!g_stop) {
        bool want = false;
        FILE *f = fopen(path, "r");
        if (f) {
            char buf[256] = {0};
            if (fgets(buf, sizeof buf, f)) want = strstr(buf, "powerboost=1") != NULL;
            fclose(f);
        }
        if (want && !held) {
            uint32_t st = send_boost(ctl, client, sub, 1);
            if (st == 0) { held = 1; printf("powerd: hold boost ON\n"); fflush(stdout); }
            else { printf("powerd: hold boost failed status=0x%x\n", st); fflush(stdout); }
        } else if (!want && held) {
            uint32_t st = send_boost(ctl, client, sub, 0);
            if (st == 0) { held = 0; printf("powerd: boost OFF (cleared)\n"); fflush(stdout); }
        }
        for (int i = 0; i < 20 && !g_stop; i++) usleep(100000); // 2s
    }
    if (held) send_boost(ctl, client, sub, 0);
    return 0;
}
