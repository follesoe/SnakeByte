/// A number from 0 to 1 for each pair of whole numbers, always the same one.
@inline(__always)
public func dice(_ x: Int, _ y: Int, _ which: Int = 0) -> Float {
    var h = UInt32(truncatingIfNeeded: x) &* 374_761_393 &+ UInt32(truncatingIfNeeded: y) &* 668_265_263 &+ UInt32(truncatingIfNeeded: which) &* 2_246_822_519
    h = (h ^ (h >> 13)) &* 1_274_126_177
    return Float((h ^ (h >> 16)) & 0xffff) / 65535
}
