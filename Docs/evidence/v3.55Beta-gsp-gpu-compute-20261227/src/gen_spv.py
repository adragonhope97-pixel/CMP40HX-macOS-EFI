import json, struct
g = json.load(open('/tmp/vktest/spirv.core.grammar.json'))
op = {i['opname']: i['opcode'] for i in g['instructions']}
em = {e['kind']: {x['enumerant']: x['value'] for x in e.get('enumerants', [])} for e in g['operand_kinds']}
W = []
def inst(opname, body):
    W.append(((len(body)+1) << 16) | op[opname])
    W.extend(body)
def s32(s):
    b = s.encode() + b'\0'
    b += b'\0' * ((-len(b)) % 4)
    return list(struct.unpack('<' + 'I'*(len(b)//4), b))
(void_t, uint_t, v3u_t, arr_t, struct_t, sb_ptr_t, sb_u_ptr_t, in_ptr_t, fn_ty,
 c1024, c3, c7, c0, buf_var, gid_var, main_fn, lbl, gid_val, idx, elem_p, mul_r, add_r) = range(1, 23)
bound = 23
inst('OpCapability', [em['Capability']['Shader']])
inst('OpMemoryModel', [em['AddressingModel']['Logical'], em['MemoryModel']['GLSL450']])
inst('OpEntryPoint', [em['ExecutionModel']['GLCompute'], main_fn] + s32('main') + [gid_var])
inst('OpExecutionMode', [main_fn, em['ExecutionMode']['LocalSize'], 64, 1, 1])
inst('OpDecorate', [struct_t, em['Decoration']['Block']])
inst('OpMemberDecorate', [struct_t, 0, em['Decoration']['Offset'], 0])
inst('OpDecorate', [buf_var, em['Decoration']['DescriptorSet'], 0])
inst('OpDecorate', [buf_var, em['Decoration']['Binding'], 0])
inst('OpDecorate', [gid_var, em['Decoration']['BuiltIn'], em['BuiltIn']['GlobalInvocationId']])
inst('OpTypeVoid', [void_t])
inst('OpTypeInt', [uint_t, 32, 0])
inst('OpTypeVector', [v3u_t, uint_t, 3])
inst('OpConstant', [uint_t, c1024, 1024])
inst('OpConstant', [uint_t, c3, 3])
inst('OpConstant', [uint_t, c7, 7])
inst('OpConstant', [uint_t, c0, 0])
inst('OpTypeArray', [arr_t, uint_t, c1024])
inst('OpTypeStruct', [struct_t, arr_t])
inst('OpTypePointer', [sb_ptr_t, em['StorageClass']['StorageBuffer'], struct_t])
inst('OpTypePointer', [sb_u_ptr_t, em['StorageClass']['StorageBuffer'], uint_t])
inst('OpTypePointer', [in_ptr_t, em['StorageClass']['Input'], v3u_t])
inst('OpTypeFunction', [fn_ty, void_t])
inst('OpVariable', [sb_ptr_t, buf_var, em['StorageClass']['StorageBuffer']])
inst('OpVariable', [in_ptr_t, gid_var, em['StorageClass']['Input']])
inst('OpFunction', [void_t, main_fn, 0, fn_ty])
inst('OpLabel', [lbl])
inst('OpLoad', [v3u_t, gid_val, gid_var])
inst('OpCompositeExtract', [uint_t, idx, gid_val, 0])
inst('OpAccessChain', [sb_u_ptr_t, elem_p, buf_var, c0, idx])
inst('OpIMul', [uint_t, mul_r, idx, c3])
inst('OpIAdd', [uint_t, add_r, mul_r, c7])
inst('OpStore', [elem_p, add_r])
inst('OpReturn', [])
inst('OpFunctionEnd', [])
header = [0x07230203, 0x00010300, 0x000C0000, bound, 0]
b = struct.pack('<' + 'I'*(len(header)+len(W)), *(header + W))
open('/tmp/vktest/kernel.spv', 'wb').write(b)
print("SPIR-V written:", len(b), "bytes")
