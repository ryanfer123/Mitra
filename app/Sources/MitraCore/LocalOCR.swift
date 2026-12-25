import ImageIO
import Foundation
import Vision

public enum LocalOCR {
    /// Decode one image only, respecting orientation and bounding the pixel count sent to Vision.
    @concurrent
    public static func readImage(_ data: Data) async throws -> CaptureOutcome {
        try Task.checkCancellation()
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: 4096,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard !data.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return .unavailable }
        do { return try recognize(image) }
        catch is CancellationError { return .cancelled }
        catch { return .unavailable }
    }

    public static func recognize(_ image: CGImage) throws -> CaptureOutcome {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = false // Preserve filenames, codes and identifiers.
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()
        return .recognized(request.results?.compactMap { $0.topCandidates(1).first?.string } ?? [])
    }
}
