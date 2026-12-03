import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

/// Renders the group invite link as a QR code, the same link the Android build shows.
enum QR {
    static func image(_ text: String, scale: CGFloat = 12) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let base = filter.outputImage else { return nil }
        let scaled = base.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// White tile so the code stays scannable on the dark background.
struct QRView: View {
    let text: String
    var size: CGFloat = 180
    var body: some View {
        Group {
            if let img = QR.image(text) {
                Image(uiImage: img)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                Text(text).font(.cairo(11)).foregroundColor(Theme.muted)
            }
        }
        .frame(width: size, height: size)
    }
}
