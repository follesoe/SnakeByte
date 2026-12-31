import CoreGraphics
import Foundation
import SnakeByteKit
import simd

public enum Sky {
    /// The light from all around, as a picture of the whole sky: straight ahead is in the middle.
    public static func light(width: Int = 256, _ at: @Sendable (Vector) -> Vector) -> CGImage {
        let height = width / 2
        let dots = rows(width, height) { x, y -> SIMD4<Float16> in
            let around = (Float(x) + 0.5) / Float(width) * 2 * .pi, down = (Float(y) + 0.5) / Float(height) * .pi
            let to = Vector(-sin(around) * sin(down), cos(down), cos(around) * sin(down))
            return SIMD4<Float16>(SIMD4(at(to), 1))
        }
        let data = dots.withUnsafeBytes { Data($0) }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
        return CGImage(
            width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: width * 8,
            space: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, bitmapInfo: info, provider: CGDataProvider(data: data as CFData)!,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}
