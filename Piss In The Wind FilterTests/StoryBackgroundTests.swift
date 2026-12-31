//
//  StoryBackgroundTests.swift
//  Piss In The Wind FilterTests
//

import CoreGraphics
import XCTest
@testable import Piss_In_The_Wind_Filter

final class StoryBackgroundTests: XCTestCase {

    /// Paints `color` everywhere, with the right half in `rightHalf` if given.
    private func makePhoto(
        width: Int, height: Int,
        color: [CGFloat] = [0.8, 0.2, 0.3, 1],
        rightHalf: [CGFloat]? = nil
    ) throws -> CGImage {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(try XCTUnwrap(CGColor(colorSpace: space, components: color)))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if let rightHalf {
            context.setFillColor(try XCTUnwrap(CGColor(colorSpace: space, components: rightHalf)))
            context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        }
        return try XCTUnwrap(context.makeImage())
    }

    /// The image as RGBA bytes, top row first.
    private func pixels(of image: CGImage) throws -> [UInt8] {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        XCTAssertTrue(drawn)
        return bytes
    }

    func testEveryShapeBecomesAStory() throws {
        for (width, height) in [(1600, 900), (1200, 900), (900, 900), (900, 1200), (2100, 900), (900, 1600), (400, 1600), (1, 1)] {
            let story = try XCTUnwrap(StoryBackground.compose(makePhoto(width: width, height: height), edgeBlur: 0.35))
            XCTAssertEqual(story.width, 1080, "\(width)x\(height)")
            XCTAssertEqual(story.height, 1920, "\(width)x\(height)")
        }
    }

    func testPhotoFitsWholeAndCentred() {
        XCTAssertEqual(StoryBackground.photoRect(for: CGSize(width: 1600, height: 900)), CGRect(x: 0, y: 656, width: 1080, height: 608))
        XCTAssertEqual(StoryBackground.photoRect(for: CGSize(width: 4000, height: 3000)), CGRect(x: 0, y: 555, width: 1080, height: 810))
        XCTAssertEqual(StoryBackground.photoRect(for: CGSize(width: 500, height: 500)), CGRect(x: 0, y: 420, width: 1080, height: 1080))
        XCTAssertEqual(StoryBackground.photoRect(for: CGSize(width: 900, height: 1600)), CGRect(x: 0, y: 0, width: 1080, height: 1920))
        XCTAssertEqual(StoryBackground.photoRect(for: CGSize(width: 900, height: 2000)), CGRect(x: 108, y: 0, width: 864, height: 1920))
    }

    /// No black bars, see-through pixels or dark fringe anywhere: one flat
    /// colour in has to be the same flat colour all over the story.
    func testEmptySpaceTakesThePhotosColour() throws {
        for (width, height) in [(1600, 900), (900, 900), (400, 1600)] {
            for edgeBlur in [0, 0.35, 1] {
                let story = try XCTUnwrap(StoryBackground.compose(makePhoto(width: width, height: height), edgeBlur: edgeBlur))
                let bytes = try pixels(of: story)
                for (channel, expected) in [204, 51, 77, 255].enumerated() {
                    // Every 97th pixel: a prime step, so it lands on every
                    // column and every row.
                    let values = stride(from: channel, to: bytes.count, by: 4 * 97).map { Int(bytes[$0]) }
                    XCTAssertGreaterThanOrEqual(try XCTUnwrap(values.min()), expected - 3, "\(width)x\(height), blur \(edgeBlur)")
                    XCTAssertLessThanOrEqual(try XCTUnwrap(values.max()), expected + 3, "\(width)x\(height), blur \(edgeBlur)")
                }
            }
        }
    }

    /// The background follows the photo: what is on the left stays on the left.
    func testBackgroundKeepsColoursInPlace() throws {
        let photo = try makePhoto(width: 1600, height: 900, color: [1, 0, 0, 1], rightHalf: [0, 0, 1, 1])
        let bytes = try pixels(of: XCTUnwrap(StoryBackground.compose(photo, edgeBlur: 0.35)))
        for y in [20, 960, 1900] {
            let left = (y * 1080 + 60) * 4
            let right = (y * 1080 + 1020) * 4
            XCTAssertGreaterThan(bytes[left], 200, "row \(y)")
            XCTAssertLessThan(bytes[left + 2], 60, "row \(y)")
            XCTAssertLessThan(bytes[right], 60, "row \(y)")
            XCTAssertGreaterThan(bytes[right + 2], 200, "row \(y)")
        }
    }
}
