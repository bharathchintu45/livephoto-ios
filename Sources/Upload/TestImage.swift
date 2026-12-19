import UIKit

enum TestImage {
    /// A 4000x3000 noise JPEG, the size of a real camera file, so uploads are still running after the lock.
    static func make(index: Int) -> Data {
        let width = 4000, height = 3000
        var pixels = Data(count: width * height * 4)
        pixels.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
        let noise = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: CGDataProvider(data: pixels as CFData)!,
                            decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
            UIImage(cgImage: noise).draw(at: .zero)
            let text = "LivePhoto iPhone test #\(index)\n\(Date().formatted())" as NSString
            text.draw(at: CGPoint(x: 100, y: 100), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 180),
                .foregroundColor: UIColor.black,
                .backgroundColor: UIColor.white,
            ])
        }
        return image.jpegData(compressionQuality: 0.9)!
    }
}
