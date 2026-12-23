// NVRM.cpp — CMP 40HX 自研 NVIDIA 内核驱动（L3 / L3b 等价层） v0.4.0
//
// 阶段 1「pmc-admission」：只做驱动入口的认领与体检，不发 GPU 命令。
// v0.2.0 新增 3b 受控实验开关 -cmpprobedisp（默认关闭）：复现 NullMoth
// measureBootRaster/headWatch 对 BAR0+0x616330 的显示寄存器读，判定
// 「显示寄存器读杀卡 → RM 门禁读到全 F → 0xF GPU_IS_LOST」假设。
// 设计原则（沿用项目规矩）：
//   - 只读寄存器；不改 BAR、不发命令、不碰 RM/GSP
//   - 结果全部落 IORegistry（NVRM,*）+ 内核日志（NVRM: 前缀），可取证
//   - 不伪造任何 RM 日志（不会打印 rm_is_supported_device 字样，
//     那是 AV 的 RM 专属；本驱动只如实汇报自己的 NVRM,stage / NVRM,verdict）
//
// 构建：见同目录 build.sh（macOS + Xcode CLT），产物 build/NVRM.kext
// 部署：CMP40HX-deploy-nvrm.command（放入 ESP 并登记进 config.plist）

#include "NVRM.hpp"
#include <IOKit/pci/IOPCIDevice.h>
#include <IOKit/IOMemoryDescriptor.h>
#include <mach/kmod.h>

#define super IOService
OSDefineMetaClassAndStructors(CMP40HXNVRM, IOService)

// ---------------------------------------------------------------------------
// __kmod_info 段 —— XNU/OpenCore 判定可加载 kext 的硬前提
//  1) 符号名必须是 _kmod_info（OpenCore 的 KextFindKmodAddress 按符号名查找）
//  2) start/stop 必须是非空、返回 KERN_SUCCESS 的真实函数（macOS 26 拒绝 0）
//  3) 这里用真实的函数指针初始化 → 编译器会生成 local relocation，
//     OpenCore 注入时会把指针重定位成「加载基址+偏移」，XNU 校验才通过
//     （0.3.x 探针踩过的坑：手写 0 或裸值都不行）
// ---------------------------------------------------------------------------
extern "C" {
    static kern_return_t nvrmKmodStart(kmod_info_t *ki, void *data)
    {
        (void)ki;
        (void)data;
        return KERN_SUCCESS;
    }

    static kern_return_t nvrmKmodStop(kmod_info_t *ki, void *data)
    {
        (void)ki;
        (void)data;
        return KERN_SUCCESS;
    }

    __attribute__((used, section("__DATA,__kmod_info")))
    kmod_info_t kmod_info = {
        /* next            */ 0,
        /* info_version    */ 1,
        /* id              */ 0,
        /* name            */ "com.cmp40hx.nvrm",
        /* version         */ "0.4.0",
        /* reference_count */ 0,
        /* reference_list  */ 0,
        /* address         */ 0,
        /* size            */ 0,
        /* hdr_size        */ 0,
        /* start           */ nvrmKmodStart,
        /* stop            */ nvrmKmodStop,
    };
}

static const char  *kTag            = "NVRM";
static const char  *kVersion        = "0.4.0";
static const UInt32 kPollIntervalMs = 500;
static const UInt32 kPollCount      = 24;   // 24 x 500ms = 12s（Turing 上电稳定期）

bool CMP40HXNVRM::init(OSDictionary *dictionary)
{
    return super::init(dictionary);
}

void CMP40HXNVRM::free()
{
    unmapAll();
    super::free();
}

bool CMP40HXNVRM::start(IOService *provider)
{
    if (!super::start(provider)) {
        return false;
    }

    fPCIDevice = OSDynamicCast(IOPCIDevice, provider);
    if (!fPCIDevice) {
        IOLog("%s: provider is not IOPCIDevice, abort\n", kTag);
        return false;
    }

    IOLog("%s: v%s stage1(pmc-admission) starting\n", kTag, kVersion);

    // ① 身份
    if (!readIdentity()) {
        IOLog("%s: vendor 0x%04X is not NVIDIA, abort\n", kTag, (unsigned)fVendorID);
        return false;
    }

    // ② PCI 命令：开内存解码 + 总线主控（后续 GSP 上传固件要 DMA；本版只读寄存器）
    fPCIDevice->setMemoryEnable(true);
    fPCIDevice->setBusMasterEnable(true);
    fPCICmd = fPCIDevice->configRead16(kIOPCIConfigCommand);
    IOLog("%s: PCI command=0x%04X (memory decode %s, bus master %s)\n", kTag,
          (unsigned)fPCICmd,
          (fPCICmd & 0x0002) ? "on" : "off",
          (fPCICmd & 0x0004) ? "on" : "off");

    // ③ 电源态（D3hot 下任何 BAR 读都是 0xFFFFFFFF，必须先回 D0）
    bringToD0();

    // ④ BAR 映射
    mapBARs();

    // ⑤ PMC 体检
    fAlive = pollPMC();

    // ⑤b 3b 受控实验：仅当显式传入对应开关时执行（默认全关）
    displayReadTest();
    decodeOffTest();

    // ⑥ 硅片身份解码（按 RM 同源 BOOT_42 位域，TU106 HAL 判定）
    if (fAlive) {
        decodeHAL();
    }

    // ⑥b RM 等价门禁（620.70.06 rm_is_supported_device 五步判定）
    rmGateCheck();

    // ⑦ 发布
    publishProps();
    registerService();

    IOLog("%s: stage1 done verdict=%s arch=0x%02X impl=0x%X is-tu106=%s alive=%u/%u\n",
          kTag, fAlive ? "PMC_ALIVE" : "PMC_NOT_RESPONDING",
          (unsigned)fArch, (unsigned)fImpl,
          fTU106 ? "yes" : "no", fAliveSamples, fSamples);
    return true;
}

void CMP40HXNVRM::stop(IOService *provider)
{
    unmapAll();
    fPCIDevice = nullptr;
    super::stop(provider);
}

// ---------------------------------------------------------------------------
// ① 身份读取
// ---------------------------------------------------------------------------
bool CMP40HXNVRM::readIdentity()
{
    fVendorID     = fPCIDevice->configRead16(kIOPCIConfigVendorID);
    fDeviceID     = fPCIDevice->configRead16(kIOPCIConfigDeviceID);
    fRevisionID   = fPCIDevice->configRead8(kIOPCIConfigRevisionID);
    fSubSysVendor = fPCIDevice->configRead16(kIOPCIConfigSubSystemVendorID);
    fSubSysDevice = fPCIDevice->configRead16(kIOPCIConfigSubSystemID);
    fProgIF       = fPCIDevice->configRead8(NVRM_PCI_PROGIF);
    fSubClass     = fPCIDevice->configRead8(NVRM_PCI_SUBCLASS);
    fBaseClass    = fPCIDevice->configRead8(NVRM_PCI_BASECLASS);

    IOLog("%s: %04X:%04X rev %02X subsys %04X:%04X class %02X%02X%02X\n", kTag,
          (unsigned)fVendorID, (unsigned)fDeviceID, (unsigned)fRevisionID,
          (unsigned)fSubSysVendor, (unsigned)fSubSysDevice,
          (unsigned)fBaseClass, (unsigned)fSubClass, (unsigned)fProgIF);

    // class 0x03 已由 personality 的 IOPCIClassMatch 限定，这里只认 NVIDIA vendor。
    return (fVendorID == 0x10DE);
}

// ---------------------------------------------------------------------------
// ③ 电源态：确保 D0
// ---------------------------------------------------------------------------
bool CMP40HXNVRM::bringToD0()
{
    UInt8 pmCap = 0;

    if (!fPCIDevice->findPCICapability(kIOPCIPowerManagementCapability, &pmCap)) {
        IOLog("%s: no PCI PM capability\n", kTag);
        return false;
    }

    fPMCSR = fPCIDevice->configRead16(pmCap + 4);
    IOLog("%s: PMCSR=0x%04X (D%u)\n", kTag, (unsigned)fPMCSR, (unsigned)(fPMCSR & 0x3));

    if ((fPMCSR & 0x0003) == 0) {
        return true;   // 已在 D0
    }

    fPCIDevice->configWrite16(pmCap + 4, (UInt16)(fPMCSR & ~0x0003u));
    IOSleep(50);
    fPMCSR = fPCIDevice->configRead16(pmCap + 4);
    IOLog("%s: forced D0, PMCSR now 0x%04X (D%u)\n", kTag,
          (unsigned)fPMCSR, (unsigned)(fPMCSR & 0x3));
    return true;
}

// ---------------------------------------------------------------------------
// ④ BAR0 / BAR1 映射（只读映射；只用来读寄存器，不往里写）
// ---------------------------------------------------------------------------
bool CMP40HXNVRM::mapBARs()
{
    fBAR0Reg = fPCIDevice->configRead32(kIOPCIConfigBaseAddress0);
    fBAR1Reg = fPCIDevice->configRead32(kIOPCIConfigBaseAddress0 + 4);
    IOLog("%s: BAR0 reg=0x%08X BAR1 reg=0x%08X\n", kTag, fBAR0Reg, fBAR1Reg);

    fMapBAR0 = fPCIDevice->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress0, kIOMapReadOnly);
    if (fMapBAR0) {
        fBAR0Len = (UInt32)fMapBAR0->getLength();
        fBAR0OK  = true;
        IOLog("%s: BAR0 mapped, length=0x%X (%u)\n", kTag, fBAR0Len, fBAR0Len);
    } else {
        IOLog("%s: BAR0 map FAILED\n", kTag);
    }

    fMapBAR1 = fPCIDevice->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress0 + 4, kIOMapReadOnly);
    if (fMapBAR1) {
        fBAR1Len = (UInt32)fMapBAR1->getLength();
        IOLog("%s: BAR1 mapped, length=0x%X (%u)\n", kTag, fBAR1Len, fBAR1Len);
    } else {
        IOLog("%s: BAR1 map FAILED (reg=0x%08X)\n", kTag, fBAR1Reg);
    }

    return fBAR0OK;
}

// ---------------------------------------------------------------------------
// ⑤ PMC 轮询：BOOT_0/1/42，任一 != 0xFFFFFFFF 即判定 GPU 在应答
// ---------------------------------------------------------------------------
bool CMP40HXNVRM::pollPMC()
{
    if (!fMapBAR0) {
        return false;
    }

    volatile UInt32 *bar0 = (volatile UInt32 *)fMapBAR0->getVirtualAddress();
    if (!bar0) {
        return false;
    }

    const UInt32 need = NVRM_PMC_BOOT_42 + (UInt32)sizeof(UInt32);
    if (fBAR0Len < need) {
        IOLog("%s: BAR0 too small for PMC_BOOT_42 (len=0x%X need=0x%X), skip poll\n",
              kTag, fBAR0Len, need);
        return false;
    }

    UInt32 last0 = 0, last1 = 0, last42 = 0;

    for (UInt32 i = 0; i < kPollCount; i++) {
        const UInt32 b0  = bar0[NVRM_PMC_BOOT_0  / 4];
        const UInt32 b1  = bar0[NVRM_PMC_BOOT_1  / 4];
        const UInt32 b42 = bar0[NVRM_PMC_BOOT_42 / 4];

        fSamples++;
        const bool alive = (b0 != 0xFFFFFFFFu) || (b42 != 0xFFFFFFFFu);
        if (alive) {
            fAliveSamples++;
        }
        last0 = b0;
        last1 = b1;
        last42 = b42;

        IOLog("%s: pmc[%u] boot0=0x%08X boot1=0x%08X boot42=0x%08X %s\n",
              kTag, i, b0, b1, b42, alive ? "ALIVE" : "dead");

        if (alive && i >= 2) {
            break;   // 连续 3 次可读即可，不用等满 24 次
        }
        IOSleep(kPollIntervalMs);
    }

    fBoot0  = last0;
    fBoot1  = last1;
    fBoot42 = last42;
    return fAliveSamples > 0;
}

// ---------------------------------------------------------------------------
// ⑤b 3b 受控实验：显示寄存器读是否把卡打掉（默认关闭）
//
// 二进制级取证（NullMoth 2.6.5 NVRM.kext, 51621ea4...）证实：
//   NVRM::measureBootRaster() 与 NVRM::headWatch() 共 4 处直接读
//   BAR0 + 0x616330（NV_PDISP vline, head 0），而 CMP 40HX 是 class 0302
//   的 headless 3D 控制器、无显示引擎。若该读把卡打掉，随后 RM 门禁
//   rm_is_supported_device() 读 PMC_BOOT_0/42 得全 F → 0xF GPU_IS_LOST。
//
// 实验：PMC → 读 0x616330 → 等 100ms → 再读 PMC_BOOT_0/42。
// 判据：读前 PMC 活、读后 BOOT_0 与 BOOT_42 均 0xFFFFFFFF → 假设成立。
// 风险：读不存在的寄存器理论上可能触发总线错误/panic；因此默认关闭，
//       仅在显式传入 -cmpprobedisp 时执行，实验后务必移除该启动参数。
// ---------------------------------------------------------------------------
void CMP40HXNVRM::displayReadTest()
{
    char flag[8] = { 0 };
    if (!PE_parse_boot_argn("-cmpprobedisp", flag, sizeof flag)) {
        return;
    }

    if (!fMapBAR0) {
        fDispTestStatus = "skipped (no BAR0 map)";
    } else {
        volatile UInt32 *bar0 = (volatile UInt32 *)fMapBAR0->getVirtualAddress();
        const UInt32 need = NVRM_PDISP_VLINE + (UInt32)sizeof(UInt32);
        if (!bar0) {
            fDispTestStatus = "skipped (no BAR0 address)";
        } else if (fBAR0Len < need) {
            fDispTestStatus = "skipped (BAR0 too small)";
        } else {
            fPmcBeforeDisp  = bar0[NVRM_PMC_BOOT_0  / 4];
            fDispValue      = bar0[NVRM_PDISP_VLINE / 4];
            IOSleep(100);
            fPmcAfterDisp   = bar0[NVRM_PMC_BOOT_0  / 4];
            fPmc42AfterDisp = bar0[NVRM_PMC_BOOT_42 / 4];
            fDispTested     = true;
            fDispTestStatus = "ran (-cmpprobedisp)";
            fDispKillsCard  = (fPmcBeforeDisp != 0xFFFFFFFFu) &&
                              (fPmcAfterDisp  == 0xFFFFFFFFu) &&
                              (fPmc42AfterDisp == 0xFFFFFFFFu);
            IOLog("%s: disp-test pmc_before=0x%08X disp=0x%08X pmc_after=0x%08X pmc42_after=0x%08X -> %s\n",
                  kTag, fPmcBeforeDisp, fDispValue, fPmcAfterDisp, fPmc42AfterDisp,
                  fDispKillsCard ? "CARD KILLED BY DISPLAY READ" : "survived");
        }
    }

    if (!fDispTested) {
        IOLog("%s: disp-test %s\n", kTag, fDispTestStatus);
    }
}

// ---------------------------------------------------------------------------
// ⑤c 3b 受控实验 H7（默认关闭，-cmpprobedecode）
//
// 12-23 21:55 已证伪「单次读 0x616330 杀卡」(disp-read-kills-card=No)。
// 0001-headless-3d-skip-raster.patch 的 nvrmLogPmcRegisters 注释指出另一条
// 更可能的机制：osapi.c 映射 BAR0 窗口时不开内存解码，go(2) 要到 pass 1
// 之后才开解码；解码关闭时 BAR 读返回全 F，被 rm_is_supported_device 误判
// 为 GPU_IS_LOST (0xF)。
//
// 实验：临时清 PCI command bit1（内存解码），读 PMC_BOOT_0/42，立刻恢复
// 原 command，再读一次。恢复后 PMC 复活且关解码时全 F → H7 实机坐实。
// ---------------------------------------------------------------------------
void CMP40HXNVRM::decodeOffTest()
{
    char flag[8] = { 0 };
    if (!PE_parse_boot_argn("-cmpprobedecode", flag, sizeof flag)) {
        return;
    }

    if (!fPCIDevice || !fMapBAR0) {
        fDecodeTestStatus = "skipped (no PCI/BAR0)";
        IOLog("%s: decode-test %s\n", kTag, fDecodeTestStatus);
        return;
    }

    volatile UInt32 *bar0 = (volatile UInt32 *)fMapBAR0->getVirtualAddress();
    if (!bar0) {
        fDecodeTestStatus = "skipped (no BAR0 address)";
        IOLog("%s: decode-test %s\n", kTag, fDecodeTestStatus);
        return;
    }

    fDecodeCmdBefore = fPCIDevice->configRead16(kIOPCIConfigCommand);
    fDecodeCmdOff    = (UInt16)(fDecodeCmdBefore & ~0x0002u);
    fPCIDevice->configWrite16(kIOPCIConfigCommand, fDecodeCmdOff);
    IOSleep(5);
    fDecodeOffPmc0  = bar0[NVRM_PMC_BOOT_0  / 4];
    fDecodeOffPmc42 = bar0[NVRM_PMC_BOOT_42 / 4];

    // 无论读数如何，必须恢复原命令寄存器（至少恢复内存解码）
    fPCIDevice->configWrite16(kIOPCIConfigCommand,
                              (UInt16)(fDecodeCmdBefore | 0x0002u));
    IOSleep(5);
    fDecodeCmdRestored = fPCIDevice->configRead16(kIOPCIConfigCommand);
    fDecodeRestoredPmc0  = bar0[NVRM_PMC_BOOT_0  / 4];
    fDecodeRestoredPmc42 = bar0[NVRM_PMC_BOOT_42 / 4];

    fDecodeTested = true;
    fDecodeTestStatus = "ran (-cmpprobedecode)";
    fDecodeOffExplainsAllF =
        (fDecodeOffPmc0 == 0xFFFFFFFFu) && (fDecodeOffPmc42 == 0xFFFFFFFFu) &&
        (fDecodeRestoredPmc0 != 0xFFFFFFFFu) && (fDecodeRestoredPmc42 != 0xFFFFFFFFu);

    IOLog("%s: decode-test cmd=0x%04X off=0x%04X pmc_off=0x%08X/0x%08X "
          "restored=0x%04X pmc_on=0x%08X/0x%08X -> %s\n",
          kTag, (unsigned)fDecodeCmdBefore, (unsigned)fDecodeCmdOff,
          (unsigned)fDecodeOffPmc0, (unsigned)fDecodeOffPmc42,
          (unsigned)fDecodeCmdRestored,
          (unsigned)fDecodeRestoredPmc0, (unsigned)fDecodeRestoredPmc42,
          fDecodeOffExplainsAllF ? "H7 CONFIRMED (decode-off = all-F)" : "H7 not confirmed");
}

// ---------------------------------------------------------------------------
// ⑥ 硅片身份解码（严格对齐 NVIDIA 620.70.06）
//   nv_ref.h:152/163/184: NV_PMC_BOOT_42 ARCHITECTURE=29:24 (TU100=0x16),
//                         IMPLEMENTATION=23:20 (TU106=0x06)
//   hal_mgr.c:141-142: _halmgrIsChipSupported 用 BOOT_42 解 arch/impl
//   （旧版从 BOOT_0 解 impl 会得到 0x5，与 RM 门禁口径不一致）
// ---------------------------------------------------------------------------
void CMP40HXNVRM::decodeHAL()
{
    fArch  = (UInt8)((fBoot42 >> 24) & 0x3Fu);
    fImpl  = (UInt8)((fBoot42 >> 20) & 0x0Fu);
    fTU106 = (fArch == NVRM_TU100_ARCH) && (fImpl == NVRM_TU106_IMPL);

    IOLog("%s: decode boot42=0x%08X: arch=0x%02X impl=0x%X -> %s\n", kTag,
          (unsigned)fBoot42, (unsigned)fArch, (unsigned)fImpl,
          fTU106 ? "TU106 HAL match" : "not TU100/TU106");
}

// ---------------------------------------------------------------------------
// ⑥b RM 等价门禁（不伪造 RM 日志，仅按源码逐行等价计算 NV_STATUS）
//   620.70.06 osapi.c:3221 rm_is_supported_device():
//     ① osMapKernelSpace(BAR0 首页, uncached) 失败 -> 0x59 NV_ERR_OPERATING_SYSTEM
//     ② 读 BOOT_1 / BOOT_0 / BOOT_42
//     ③ BOOT_0==0xFFFFFFFF && BOOT_42==0xFFFFFFFF -> 0x0F NV_ERR_GPU_IS_LOST
//     ④ rm_is_legacy_arch() 在 620.70.06 恒返回 NV_FALSE
//     ⑤ halmgrGetHalForGpu() -> _halmgrIsChipSupported(): BOOT_42==0 或
//        (arch,impl) 不在 g_hal_archimpl.h -> 0x56 NV_ERR_NOT_SUPPORTED
//     ⑥ 匹配 TU106 {0x16, 0x06} -> 0x00 NV_OK
// ---------------------------------------------------------------------------
UInt32 CMP40HXNVRM::rmGateEquivalent(volatile UInt32 *bar0, UInt32 boot0, UInt32 boot42)
{
    (void)bar0;   // 调用方已映射 BAR0 并完成读；此处只按读值做等价判定
    if (boot0 == 0xFFFFFFFFu && boot42 == 0xFFFFFFFFu) {
        return 0x0Fu;   // NV_ERR_GPU_IS_LOST
    }
    if (boot42 == 0u) {
        return 0x56u;   // _halmgrIsChipSupported: fail safely on BOOT_42==0
    }
    const UInt32 arch = (boot42 >> 24) & 0x3Fu;
    const UInt32 impl = (boot42 >> 20) & 0x0Fu;
    if (arch == NVRM_TU100_ARCH && impl == NVRM_TU106_IMPL) {
        return 0x00u;   // NV_OK: TU106 HAL + GSP present
    }
    return 0x56u;       // NV_ERR_NOT_SUPPORTED: no HAL
}

static const char *rmStatusName(UInt32 s)
{
    switch (s) {
        case 0x00u: return "NV_OK";
        case 0x0Fu: return "NV_ERR_GPU_IS_LOST";
        case 0x56u: return "NV_ERR_NOT_SUPPORTED";
        case 0x59u: return "NV_ERR_OPERATING_SYSTEM";
        default:    return "UNKNOWN";
    }
}

void CMP40HXNVRM::rmGateCheck()
{
    volatile UInt32 *bar0 = fMapBAR0 ? (volatile UInt32 *)fMapBAR0->getVirtualAddress() : nullptr;
    if (!bar0) {
        fRmGateStatus = 0x59u;
        IOLog("%s: rm-gate-equivalent status=0x59 (no BAR0 map)\n", kTag);
        return;
    }

    fRmGateStatus = rmGateEquivalent(bar0, fBoot0, fBoot42);
    IOLog("%s: rm-gate-equivalent boot0=0x%08X boot42=0x%08X -> 0x%x (%s)\n",
          kTag, (unsigned)fBoot0, (unsigned)fBoot42,
          (unsigned)fRmGateStatus, rmStatusName(fRmGateStatus));

    // 默认关闭的对照实验：模拟 NullMoth 在内存解码未开时跑门禁 -> 0xF；
    // 恢复解码后复测 -> 0x0。用于自研侧闭环复现 11-01 与 H7 修复。
    char flag[8] = { 0 };
    if (!PE_parse_boot_argn("-cmpprobedecodegate", flag, sizeof flag)) {
        return;
    }
    if (!fPCIDevice) {
        fRmGateDecodeStatus = "skipped (no PCI)";
        return;
    }

    const UInt16 cmdBefore = fPCIDevice->configRead16(kIOPCIConfigCommand);
    fPCIDevice->configWrite16(kIOPCIConfigCommand, (UInt16)(cmdBefore & ~0x0002u));
    IOSleep(5);
    fRmGateOffPmc0  = bar0[NVRM_PMC_BOOT_0  / 4];
    fRmGateOffPmc42 = bar0[NVRM_PMC_BOOT_42 / 4];
    fRmGateOffStatus = rmGateEquivalent(bar0, fRmGateOffPmc0, fRmGateOffPmc42);

    fPCIDevice->configWrite16(kIOPCIConfigCommand, (UInt16)(cmdBefore | 0x0002u));
    IOSleep(5);
    fRmGateOnPmc0  = bar0[NVRM_PMC_BOOT_0  / 4];
    fRmGateOnPmc42 = bar0[NVRM_PMC_BOOT_42 / 4];
    fRmGateOnStatus = rmGateEquivalent(bar0, fRmGateOnPmc0, fRmGateOnPmc42);

    fRmGateDecodeTested = true;
    fRmGateDecodeStatus = "ran (-cmpprobedecodegate)";
    fRmGateH7Reproduced =
        (fRmGateOffStatus == 0x0Fu) && (fRmGateOnStatus == 0x00u);
    IOLog("%s: rm-gate-decode-off -> 0x%x (%s), decode-on -> 0x%x (%s) -> %s\n",
          kTag, (unsigned)fRmGateOffStatus, rmStatusName(fRmGateOffStatus),
          (unsigned)fRmGateOnStatus, rmStatusName(fRmGateOnStatus),
          fRmGateH7Reproduced ? "H7 REPRODUCED (0xF -> NV_OK)" : "H7 not reproduced");
}

// ---------------------------------------------------------------------------
// ⑦ 发布属性（iorg -l 可取）
// ---------------------------------------------------------------------------
void CMP40HXNVRM::publishProps()
{
    setProperty("NVRM,version", kVersion);
    setProperty("NVRM,stage", "stage1-pmc");
    setProperty("NVRM,device-id", (UInt32)fDeviceID, 32);
    setProperty("NVRM,subsystem", ((UInt32)fSubSysVendor << 16) | (UInt32)fSubSysDevice, 32);
    setProperty("NVRM,pci-command", (UInt32)fPCICmd, 32);
    setProperty("NVRM,pmcsr", (UInt32)fPMCSR, 32);
    setProperty("NVRM,bar0-reg", fBAR0Reg, 32);
    setProperty("NVRM,bar1-reg", fBAR1Reg, 32);
    setProperty("NVRM,bar0-length", fBAR0Len, 32);
    setProperty("NVRM,bar1-length", fBAR1Len, 32);
    setProperty("NVRM,pmc-boot0", fBoot0, 32);
    setProperty("NVRM,pmc-boot1", fBoot1, 32);
    setProperty("NVRM,pmc-boot42", fBoot42, 32);
    setProperty("NVRM,poll-samples", fSamples, 32);
    setProperty("NVRM,alive-samples", fAliveSamples, 32);
    setProperty("NVRM,arch", (UInt32)fArch, 32);
    setProperty("NVRM,impl", (UInt32)fImpl, 32);
    setProperty("NVRM,is-tu106", fTU106);
    setProperty("NVRM,alive", fAlive);
    setProperty("NVRM,bar0-mapped", fBAR0OK);
    setProperty("NVRM,verdict", fAlive ? "PMC_ALIVE" : "PMC_NOT_RESPONDING");
    // 与探针 0.4.3 同口径的 PMC 判定（由实际 BOOT_0/42 采样得出，不伪造 RM 日志）。
    // NVRM 的 IOProbeScore(60000) 高于探针(40000)，同一 PCI 设备由 NVRM 接管，
    // 因此由 NVRM 一并发布探针的 verdict 字段，供七层审计取证。
    setProperty("CMP40HX,verdict", fAlive ? "GPU_ALIVE" : "GPU_NOT_RESPONDING");

    // 3b 受控实验证据（仅 -cmpprobedisp 时 ran；其余为 not-run / skipped）
    setProperty("NVRM,disp-test", fDispTestStatus);
    setProperty("CMP40HX,disp-test", fDispTestStatus);
    if (fDispTested) {
        setProperty("NVRM,disp-reg-value", fDispValue, 32);
        setProperty("NVRM,pmc-before-disp", fPmcBeforeDisp, 32);
        setProperty("NVRM,pmc-after-disp", fPmcAfterDisp, 32);
        setProperty("NVRM,pmc42-after-disp", fPmc42AfterDisp, 32);
        setProperty("NVRM,disp-read-kills-card", fDispKillsCard);
        setProperty("CMP40HX,disp-read-kills-card", fDispKillsCard);
    }

    // 3b 受控实验 H7 证据（仅 -cmpprobedecode 时 ran）
    setProperty("NVRM,decode-test", fDecodeTestStatus);
    if (fDecodeTested) {
        setProperty("NVRM,decode-off-cmd", (UInt32)fDecodeCmdOff, 32);
        setProperty("NVRM,decode-restored-cmd", (UInt32)fDecodeCmdRestored, 32);
        setProperty("NVRM,decode-off-pmc0", fDecodeOffPmc0, 32);
        setProperty("NVRM,decode-off-pmc42", fDecodeOffPmc42, 32);
        setProperty("NVRM,decode-restored-pmc0", fDecodeRestoredPmc0, 32);
        setProperty("NVRM,decode-restored-pmc42", fDecodeRestoredPmc42, 32);
        setProperty("NVRM,decode-off-explains-allF", fDecodeOffExplainsAllF);
    }

    // 3b RM 等价门禁（按 620.70.06 osapi.c/hal_mgr.c/nv_ref.h 逐行等价计算）
    setProperty("NVRM,rm-gate-status", (UInt32)fRmGateStatus, 32);
    setProperty("NVRM,rm-gate", rmStatusName(fRmGateStatus));
    setProperty("NVRM,rm-gate-decode-test", fRmGateDecodeStatus);
    if (fRmGateDecodeTested) {
        setProperty("NVRM,rm-gate-off-status", (UInt32)fRmGateOffStatus, 32);
        setProperty("NVRM,rm-gate-on-status", (UInt32)fRmGateOnStatus, 32);
        setProperty("NVRM,rm-gate-off-pmc0", fRmGateOffPmc0, 32);
        setProperty("NVRM,rm-gate-off-pmc42", fRmGateOffPmc42, 32);
        setProperty("NVRM,rm-gate-on-pmc0", fRmGateOnPmc0, 32);
        setProperty("NVRM,rm-gate-on-pmc42", fRmGateOnPmc42, 32);
        setProperty("NVRM,rm-gate-h7-reproduced", fRmGateH7Reproduced);
    }
}

void CMP40HXNVRM::unmapAll()
{
    if (fMapBAR1) {
        fMapBAR1->release();
        fMapBAR1 = nullptr;
    }
    if (fMapBAR0) {
        fMapBAR0->release();
        fMapBAR0 = nullptr;
    }
    fBAR0OK = false;
}
