import UIKit
import Vision
import CoreImage

/// Cuts the main subject (a product, a person) out of a photo, on the iPhone itself.
enum BackgroundRemover {
    static func cutOut(_ image: UIImage) async throws -> UIImage {
        try await Task.detached(priority: .userInitiated) {
            try cutOutSync(image)
        }.value
    }

    private static func cutOutSync(_ image: UIImage) throws -> UIImage {
        let upright = image.normalized()
        guard let cgImage = upright.cgImage else { throw failure }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw failure
        }
        guard let result = request.results?.first, !result.allInstances.isEmpty else {
            throw MerchantError.invalid("No clear subject was found in this photo. Try a photo with one product or person in front.")
        }
        let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
        let ciImage = CIImage(cvPixelBuffer: buffer)
        let context = CIContext()
        guard let output = context.createCGImage(ciImage, from: ciImage.extent) else { throw failure }
        return UIImage(cgImage: output)
    }

    private static let failure = MerchantError.invalid(
        "The background couldn't be removed on this device. Try another photo, or use a photo that's already cut out.")
}
