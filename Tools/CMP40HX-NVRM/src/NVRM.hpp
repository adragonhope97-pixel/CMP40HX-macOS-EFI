// NVRM.hpp — CMP 40HX 自研 NVIDIA 内核驱动（七层表 L3 / L3b 等价层） v0.4.0
//
// 阶段 1「pmc-admission」：
//   PCI 认领 → 开内存解码/总线主控 → 必要时拉回 D0 → 映射 BAR0/BAR1
//   → 轮询 PMC 寄存器（BOOT_0/1/42，Turing 上电稳定期 ~12s）
//   → 解码硅片架构/实现（期望 TU106 = ARCH 0x16 / IMPL 0x06）
//   → 结果写入 IORegistry（NVRM,* 属性）+ 内核日志（NVRM: 前缀）
//
// 明确不做（留给后续版本）：
//   - 不发 GPU 命令、不跑 RM 初始化、不加载/上传 GSP 固件
//   - 不建 IOAccelerator、不提供 Metal
//
// 与 CMP40HXAccelerator（探针）的关系：
//   探针只回答「卡活不活」；NVRM 是驱动的壳，v0.1 做驱动入口最前面的
//   体检段，后续版本在这里逐步补 RM 门禁 / GSP / 初始化。
//
// 命名注意：bundle id / 可执行文件名都用 NVRM 字样，这样审计脚本
//   CMP40HX-7layer-audit.command 的 L3 层（kmutil 里 grep NVRM 等）
//   能直接认出来。

#ifndef CMP40HX_NVRM_HPP
#define CMP40HX_NVRM_HPP

#include <IOKit/IOService.h>
#include <IOKit/IOLib.h>

class IOPCIDevice;
class IOMemoryMap;

// PMC 寄存器偏移（NVIDIA open-gpu-kernel-modules 的 nv_ref.h）
#define NVRM_PMC_BOOT_0    0x00000000u
#define NVRM_PMC_BOOT_1    0x00000004u
#define NVRM_PMC_BOOT_42   0x00000A00u

// PDISP 显示寄存器（NullMoth 2.6.5 NVRM::measureBootRaster / headWatch
// 在 headless 3D 卡上读取的地址，二进制级取证已确认；默认不读）
#define NVRM_PDISP_VLINE   0x00616330u

// 期望的硅片身份：TU100 架构 = 0x16，TU106 实现（impl）= 0x06
#define NVRM_TU100_ARCH    0x16u
#define NVRM_TU106_IMPL    0x06u

// PCI 配置空间 class code 三个字节偏移（configRead8）
#define NVRM_PCI_PROGIF    0x09
#define NVRM_PCI_SUBCLASS  0x0A
#define NVRM_PCI_BASECLASS 0x0B

class CMP40HXNVRM : public IOService
{
    OSDeclareDefaultStructors(CMP40HXNVRM)

public:
    virtual bool init(OSDictionary *dictionary = nullptr) APPLE_KEXT_OVERRIDE;
    virtual void free() APPLE_KEXT_OVERRIDE;
    virtual bool start(IOService *provider) APPLE_KEXT_OVERRIDE;
    virtual void stop(IOService *provider) APPLE_KEXT_OVERRIDE;

private:
    bool readIdentity();
    bool bringToD0();
    bool mapBARs();
    bool pollPMC();
    void displayReadTest();
    void decodeOffTest();
    void decodeHAL();
    UInt32 rmGateEquivalent(volatile UInt32 *bar0, UInt32 boot0, UInt32 boot42);
    void rmGateCheck();
    void publishProps();
    void unmapAll();

    IOPCIDevice *fPCIDevice = nullptr;
    IOMemoryMap *fMapBAR0   = nullptr;
    IOMemoryMap *fMapBAR1   = nullptr;

    UInt16 fVendorID = 0, fDeviceID = 0, fSubSysVendor = 0, fSubSysDevice = 0;
    UInt8  fRevisionID = 0, fProgIF = 0, fSubClass = 0, fBaseClass = 0;
    UInt16 fPCICmd = 0, fPMCSR = 0;
    UInt32 fBAR0Reg = 0, fBAR1Reg = 0;
    UInt32 fBAR0Len = 0, fBAR1Len = 0;

    UInt32 fBoot0 = 0, fBoot1 = 0, fBoot42 = 0;
    UInt32 fSamples = 0, fAliveSamples = 0;
    UInt8  fArch = 0, fImpl = 0;
    bool   fAlive = false;
    bool   fTU106 = false;
    bool   fBAR0OK = false;

    // 3b 受控实验：-cmpprobedisp 显示寄存器读前后对照
    bool   fDispTested = false;
    bool   fDispKillsCard = false;
    UInt32 fDispValue = 0;
    UInt32 fPmcBeforeDisp = 0;
    UInt32 fPmcAfterDisp = 0;
    UInt32 fPmc42AfterDisp = 0;
    const char *fDispTestStatus = "not-run";

    // 3b 受控实验 H7：-cmpprobedecode 内存解码关闭时 BAR0 读全 F 复验
    bool   fDecodeTested = false;
    bool   fDecodeOffExplainsAllF = false;
    UInt16 fDecodeCmdBefore = 0, fDecodeCmdOff = 0, fDecodeCmdRestored = 0;
    UInt32 fDecodeOffPmc0 = 0, fDecodeOffPmc42 = 0;
    UInt32 fDecodeRestoredPmc0 = 0, fDecodeRestoredPmc42 = 0;
    const char *fDecodeTestStatus = "not-run";

    // 3b RM 等价门禁（620.70.06 osapi.c:3221 / hal_mgr.c:141 / nv_ref.h）
    // NV_STATUS 等价码：0x0 NV_OK / 0xF GPU_IS_LOST / 0x56 NOT_SUPPORTED / 0x59 OS_ERROR
    UInt32      fRmGateStatus = 0x59;
    UInt32      fRmGateOffStatus = 0, fRmGateOnStatus = 0;
    UInt32      fRmGateOffPmc0 = 0, fRmGateOffPmc42 = 0;
    UInt32      fRmGateOnPmc0 = 0, fRmGateOnPmc42 = 0;
    bool        fRmGateDecodeTested = false;
    bool        fRmGateH7Reproduced = false;
    const char *fRmGateDecodeStatus = "not-run";
};

#endif // CMP40HX_NVRM_HPP
