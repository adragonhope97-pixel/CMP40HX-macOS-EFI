import re, struct, sys
txt=open('/tmp/spv/spirv.hpp').read()
V={m.group(1):int(m.group(2)) for m in re.finditer(r'^\s*([A-Za-z0-9_]+)\s*=\s*(\d+)\s*,',txt,re.M)}
def s32(s):
    b=s.encode()+b'\0'; b+=b'\0'*((-len(b))%4)
    return list(struct.unpack('<'+'I'*(len(b)//4), b))
class Mod:
    def __init__(self): self.next=1; self.W=[]
    def id(self): i=self.next; self.next+=1; return i
    def ins(self, name, body): self.W.append(((len(body)+1)<<16)|V[name]); self.W.extend(body)
    def save(self, path):
        hdr=[0x07230203, 0x00010300, 0, self.next, 0]
        open(path,'wb').write(struct.pack('<'+'I'*(len(hdr)+len(self.W)), *(hdr+self.W)))

for kind in ('pat','lcg'):
    m=Mod()
    T_void=m.id(); T_bool=m.id(); T_u=m.id(); T_ul=m.id(); T_v3u=m.id(); T_inptr=m.id(); T_psb_u=m.id(); T_fn=m.id()
    C_4=m.id(); C_3=m.id(); C_7=m.id(); C_0=m.id(); C_1=m.id(); C_it=m.id()
    C_mul=m.id(); C_add=m.id(); C_sm=m.id(); C_sa=m.id(); C_addr=m.id()
    v_gid=m.id(); f_main=m.id(); L_entry=m.id()
    L_hdr=m.id(); L_body=m.id(); L_cont=m.id(); L_end=m.id()
    v_k=m.id(); v_acc=m.id(); v_kn=m.id(); v_an=m.id(); v_cond=m.id()
    gidv=m.id(); idx=m.id(); b32=m.id(); off64=m.id(); sum64=m.id(); eptr=m.id(); t1=m.id(); t2=m.id(); r1=m.id(); r2=m.id()

    m.ins('OpCapability',[11])
    m.ins('OpCapability',[V['CapabilityPhysicalStorageBufferAddresses']])
    m.ins('OpExtension',s32('SPV_KHR_physical_storage_buffer'))
    m.ins('OpMemoryModel',[V['AddressingModelPhysicalStorageBuffer64'],1])
    m.ins('OpEntryPoint',[5,f_main]+s32('main')+[v_gid])
    m.ins('OpExecutionMode',[f_main,17,256,1,1])
    m.ins('OpDecorate',[v_gid,11,28])
    m.ins('OpTypeVoid',[T_void]); m.ins('OpTypeBool',[T_bool]); m.ins('OpTypeInt',[T_u,32,0]); m.ins('OpTypeInt',[T_ul,64,0])
    m.ins('OpTypeVector',[T_v3u,T_u,3]); m.ins('OpTypePointer',[T_inptr,1,T_v3u])
    m.ins('OpTypePointer',[T_psb_u,5349,T_u]); m.ins('OpTypeFunction',[T_fn,T_void])
    m.ins('OpConstant',[T_ul,C_addr,0x11223344,0x55667788])
    for cid,val in [(C_4,4),(C_3,3),(C_7,7),(C_0,0),(C_1,1),(C_it,2048),(C_mul,1664525),(C_add,1013904223),(C_sm,747796405),(C_sa,2891336453)]:
        m.ins('OpConstant',[T_u,cid,val])
    m.ins('OpVariable',[T_inptr,v_gid,1])
    m.ins('OpFunction',[T_void,f_main,0,T_fn]); m.ins('OpLabel',[L_entry])
    m.ins('OpLoad',[T_v3u,gidv,v_gid]); m.ins('OpCompositeExtract',[T_u,idx,gidv,0])
    m.ins('OpIMul',[T_u,b32,idx,C_4])
    m.ins('OpUConvert',[T_ul,off64,b32])
    m.ins('OpIAdd',[T_ul,sum64,C_addr,off64])
    m.ins('OpConvertUToPtr',[T_psb_u,eptr,sum64])
    if kind=='pat':
        m.ins('OpIMul',[T_u,t1,idx,C_3]); m.ins('OpIAdd',[T_u,t2,t1,C_7])
        m.ins('OpStore',[eptr,t2,2,4])
        m.ins('OpReturn',[]); m.ins('OpFunctionEnd',[])
    else:
        m.ins('OpIMul',[T_u,r1,idx,C_sm]); m.ins('OpIAdd',[T_u,r2,r1,C_sa])
        m.ins('OpBranch',[L_hdr])
        m.ins('OpLabel',[L_hdr])
        m.ins('OpPhi',[T_u,v_k,C_0,L_entry,v_kn,L_cont])
        m.ins('OpPhi',[T_u,v_acc,r2,L_entry,v_an,L_cont])
        m.ins('OpULessThan',[T_bool,v_cond,v_k,C_it])
        m.ins('OpLoopMerge',[L_end,L_cont,0])
        m.ins('OpBranchConditional',[v_cond,L_body,L_end])
        m.ins('OpLabel',[L_body])
        m.ins('OpIMul',[T_u,t1,v_acc,C_mul]); m.ins('OpIAdd',[T_u,v_an,t1,C_add])
        m.ins('OpIAdd',[T_u,v_kn,v_k,C_1])
        m.ins('OpBranch',[L_cont])
        m.ins('OpLabel',[L_cont]); m.ins('OpBranch',[L_hdr])
        m.ins('OpLabel',[L_end]); m.ins('OpStore',[eptr,v_acc,2,4])
        m.ins('OpReturn',[]); m.ins('OpFunctionEnd',[])
    m.save(sys.argv[1]+f'/phys_{kind}.spv')
    print("wrote", kind, len(m.W)*4+20, "bytes")
