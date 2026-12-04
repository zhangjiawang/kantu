import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import TuYue

final class ImageEditorTests: XCTestCase {
    func testIdentityState() {
        XCTAssertTrue(ImageEditState().isIdentity)
        XCTAssertFalse(ImageEditState(rotationQuarterTurns: 1).isIdentity)
        XCTAssertFalse(ImageEditState(flipHorizontal: true).isIdentity)
        XCTAssertFalse(ImageEditState(cropRect: CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)).isIdentity)
    }

    func testRotateSwapsDimensions() throws {
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 80, height: 40))
        let output = try XCTUnwrap(ImageEditor.transformed(
            image,
            rotationQuarterTurns: 1,
            flipHorizontal: false,
            flipVertical: false
        ))
        XCTAssertEqual(output.width, 40)
        XCTAssertEqual(output.height, 80)
    }

    func testRenderAppliesRotationThenCrop() throws {
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 80, height: 40))
        let output = try XCTUnwrap(ImageEditor.render(
            image,
            state: ImageEditState(
                rotationQuarterTurns: 1,
                flipHorizontal: false,
                flipVertical: false,
                cropRect: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
            )
        ))
        XCTAssertEqual(output.width, 20)
        XCTAssertEqual(output.height, 40)
    }

    func testCropNormalizedRectUsesTopLeftOrigin() throws {
        let image = try XCTUnwrap(TestSupport.makeRGBImage(width: 100, height: 80))
        let output = try XCTUnwrap(ImageEditor.cropped(
            image,
            normalizedRect: CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.4)
        ))
        XCTAssertEqual(output.width, 50)
        XCTAssertEqual(output.height, 32)
    }

    func test16BitRGBIsPreserved() throws {
        let image = try XCTUnwrap(TestSupport.makeRGBImage(bits: 16))
        let output = try XCTUnwrap(ImageEditor.transformed(
            image,
            rotationQuarterTurns: 0,
            flipHorizontal: true,
            flipVertical: false
        ))
        XCTAssertEqual(output.bitsPerComponent, 16)
        XCTAssertEqual(output.colorSpace?.model, .rgb)
    }

    func test16BitGrayIsConvertedToRGBWithoutLosingDepth() throws {
        let image = try XCTUnwrap(TestSupport.makeGrayImage(bits: 16))
        let output = try XCTUnwrap(ImageEditor.transformed(
            image,
            rotationQuarterTurns: 1,
            flipHorizontal: false,
            flipVertical: false
        ))
        XCTAssertEqual(output.bitsPerComponent, 16)
        XCTAssertEqual(output.colorSpace?.model, .rgb)
    }

    func testCMYKIsConvertedToRGB() throws {
        let image = try XCTUnwrap(TestSupport.makeCMYKImage())
        let output = try XCTUnwrap(ImageEditor.transformed(
            image,
            rotationQuarterTurns: 0,
            flipHorizontal: false,
            flipVertical: true
        ))
        XCTAssertEqual(output.colorSpace?.model, .rgb)
    }

    func testDisplayP3IsPreservedInExport() throws {
        let image = try XCTUnwrap(TestSupport.makeRGBImage(colorSpace: TestSupport.p3))
        let source = TestSupport.temporaryURL(extension: "png")
        let output = TestSupport.temporaryURL(extension: "png")
        defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: output) }

        try TestSupport.write(image, to: source, type: .png)
        let rendered = try XCTUnwrap(ImageEditor.transformed(
            image,
            rotationQuarterTurns: 1,
            flipHorizontal: false,
            flipVertical: false
        ))
        try ImageEditor.write(rendered, to: output, type: .png, sourceURL: source)
        let props = TestSupport.properties(at: output)
        XCTAssertEqual(props[kCGImagePropertyProfileName] as? String, "Display P3")
        XCTAssertEqual((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue, 1)
    }

    func testExportKeepsEXIFGPSAndDPI() throws {
        let source = TestSupport.temporaryURL(extension: "jpg")
        let output = TestSupport.temporaryURL(extension: "jpg")
        defer { try? FileManager.default.removeItem(at: source); try? FileManager.default.removeItem(at: output) }
        try TestSupport.metadataJPEG(at: source)

        let image = try XCTUnwrap(TestSupport.image(at: source))
        let rendered = try XCTUnwrap(ImageEditor.transformed(
            image,
            rotationQuarterTurns: 1,
            flipHorizontal: false,
            flipVertical: false
        ))
        try ImageEditor.write(rendered, to: output, type: .jpeg, sourceURL: source)

        let props = TestSupport.properties(at: output)
        XCTAssertEqual((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue, 1)
        XCTAssertEqual((props[kCGImagePropertyDPIWidth] as? NSNumber)?.intValue, 300)
        XCTAssertEqual((props[kCGImagePropertyDPIHeight] as? NSNumber)?.intValue, 300)

        let exif = try XCTUnwrap(props[kCGImagePropertyExifDictionary] as? [String: Any])
        XCTAssertEqual(exif["DateTimeOriginal"] as? String, "2026:12:04 10:00:00")

        let gps = try XCTUnwrap(props[kCGImagePropertyGPSDictionary] as? [String: Any])
        let latitude = try XCTUnwrap((gps["Latitude"] as? NSNumber)?.doubleValue)
        XCTAssertEqual(latitude, 31.23, accuracy: 0.001)

        let tiff = try XCTUnwrap(props[kCGImagePropertyTIFFDictionary] as? [String: Any])
        XCTAssertEqual(tiff["Make"] as? String, "TuYueCam")
        XCTAssertEqual(tiff["Model"] as? String, "Test-1")
    }
}
