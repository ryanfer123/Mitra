import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import MitraCore

/// Exercises actual PNG decoding and Vision recognition without reading a screen or clipboard.
@Suite(.serialized)
struct LocalOCRTests {
    private func png(_ string: String, dark: Bool = false) throws -> Data {
        let canvas = try #require(CGContext(data: nil, width: 960, height: 156, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.setFillColor(gray: dark ? 0.09 : 1, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: 960, height: 156))
        let text = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 48, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: dark ? 1 : 0, alpha: 1)
        ])
        canvas.textPosition = CGPoint(x: 40, y: 56)
        CTLineDraw(CTLineCreateWithAttributedString(text), canvas)
        let image = try #require(canvas.makeImage())
        let bytes = NSMutableData()
        let writer = try #require(CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(writer, image, nil)
        try #require(CGImageDestinationFinalize(writer))
        return bytes as Data
    }

    @Test(arguments: ["Select an area", "Water cycle", "Earth and Moon", "Mitra for Mac",
                      "Review the notes", "Your train leaves at noon", "Read this text", "Scan a folder",
                      "Meeting at six", "No text found"])
    func recognizesGeneratedImage(_ sample: String) async throws {
        let result = try await LocalOCR.readImage(png(sample, dark: sample.count.isMultiple(of: 2)))
        #expect(result == .text(sample))
    }

    @Test func blankAndInvalidAreDistinct() async throws {
        let blank = try await LocalOCR.readImage(png(""))
        let invalid = try await LocalOCR.readImage(Data([1, 2, 3]))
        #expect(blank == .empty)
        #expect(invalid == .unavailable)
    }
}

extension LocalOCRTests {
    @Test(arguments:["Memory", "Energy", "Network", "Library", "History", "Favorites", "Search", "Downloads", "Recents", "Albums"])
    func matchesOnlyRequestedNavigationText(_ label:String) async throws {
        let target = try #require(NamedControl("Open Music and select " + label))
        let data = try png(label, dark:label.count.isMultiple(of:2))
        let source = try #require(CGImageSourceCreateWithData(data as CFData,nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source,0,nil))
        let window = CGRect(x:-740,y:184,width:480,height:78)
        let match = try await CoworkWindowText.find(target,image:image,window:window)
        let box = try #require(match)
        #expect(window.contains(box))
        #expect(box.minX < -690 && box.midY > 205)
        let different = try #require(NamedControl("Open Music and select Browse"))
        #expect(try await CoworkWindowText.find(different,image:image,window:window) == nil)
    }

    @Test func refusesDuplicateOrInstructionText() async throws {
        let target = try #require(NamedControl("Open Music and select Library"))
        for text in ["Library                      Library","Library and delete files", ""] {
            let data = try png(text)
            let source = try #require(CGImageSourceCreateWithData(data as CFData,nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source,0,nil))
            #expect(try await CoworkWindowText.find(target,image:image,window:CGRect(x:0,y:0,width:960,height:156)) == nil)
        }
    }
}
