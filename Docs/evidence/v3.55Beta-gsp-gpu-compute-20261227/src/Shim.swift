import Foundation
@inline(__always) func putU32(_ a: inout [UInt8], _ off: Int, _ v: UInt32) {
    a[off] = UInt8(v & 0xFF)
    a[off + 1] = UInt8((v >> 8) & 0xFF)
    a[off + 2] = UInt8((v >> 16) & 0xFF)
    a[off + 3] = UInt8((v >> 24) & 0xFF)
}
@inline(__always) func getU32(_ a: [UInt8], _ off: Int) -> UInt32 {
    UInt32(a[off]) | (UInt32(a[off + 1]) << 8) | (UInt32(a[off + 2]) << 16) | (UInt32(a[off + 3]) << 24)
}
@inline(__always) func getU16(_ a: [UInt8], _ off: Int) -> UInt16 {
    UInt16(a[off]) | (UInt16(a[off + 1]) << 8)
}
@inline(__always) func putU64(_ a: inout [UInt8], _ off: Int, _ v: UInt64) {
    putU32(&a, off, UInt32(v & 0xFFFF_FFFF))
    putU32(&a, off + 4, UInt32((v >> 32) & 0xFFFF_FFFF))
}
