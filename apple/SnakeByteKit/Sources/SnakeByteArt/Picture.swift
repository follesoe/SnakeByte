import CoreGraphics
import Foundation
import SnakeByteKit
import simd

/// Rows of dots with red, green, blue and alpha.
public struct Picture: Sendable {
    public let width: Int, height: Int
    public var dots: [SIMD4<UInt8>]

    public init(width: Int, height: Int, _ at: @Sendable (Int, Int) -> SIMD4<Float>) {
        self.width = width
        self.height = height
        dots = rows(width, height) { x, y in
            let dot = simd_clamp(at(x, y), .zero, .one) * 255 + 0.5
            return SIMD4<UInt8>(UInt8(dot.x), UInt8(dot.y), UInt8(dot.z), UInt8(dot.w))
        }
    }

    public func image() -> CGImage {
        let data = dots.withUnsafeBytes { Data($0) }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: CGDataProvider(data: data as CFData)!,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}

/// Works out all rows at the same time on all cores.
func rows<Dot: Sendable>(_ width: Int, _ height: Int, _ at: @Sendable (Int, Int) -> Dot) -> [Dot] {
    [Dot](unsafeUninitializedCapacity: width * height) { buffer, count in
        nonisolated(unsafe) let base = buffer.baseAddress!
        DispatchQueue.concurrentPerform(iterations: height) { y in
            for x in 0..<width { (base + y * width + x).initialize(to: at(x, y)) }
        }
        count = width * height
    }
}
