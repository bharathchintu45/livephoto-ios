import UIKit

enum TestImage {
    /// A 3000x2000 JPEG of random tiles: realistic size, and no two are the same to the server.
    static func make(index: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000), format: format).image { context in
            for x in stride(from: 0, to: 3000, by: 20) {
                for y in stride(from: 0, to: 2000, by: 20) {
                    UIColor(hue: .random(in: 0...1), saturation: 0.6, brightness: 0.9, alpha: 1).setFill()
                    context.fill(CGRect(x: x, y: y, width: 20, height: 20))
                }
            }
            let text = "LivePhoto iPhone test #\(index)\n\(Date().formatted())" as NSString
            text.draw(at: CGPoint(x: 100, y: 100), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 140),
                .foregroundColor: UIColor.black,
                .backgroundColor: UIColor.white,
            ])
        }
        return image.jpegData(compressionQuality: 0.9)!
    }
}
