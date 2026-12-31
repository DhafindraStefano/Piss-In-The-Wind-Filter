//
//  UIImage+RawRGB.swift
//  Piss In The Wind Filter
//
//  Converts between UIImage and the raw, interleaved 8-bit RGB byte buffers
//  that ios_filters.py expects (PIL.Image.frombytes('RGB', (w, h), bytes)).
//

import UIKit

extension UIImage {
    /// Redraws the image (respecting its orientation) into a top-left-origin,
    /// alpha-free RGB8 buffer.
    nonisolated func normalizedRGBBytes() -> (data: Data, width: Int, height: Int)? {
        let targetSize = CGSize(width: max(1, floor(size.width)), height: max(1, floor(size.height)))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let normalized = renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let cgImage = normalized.cgImage else { return nil }

        let width = Int(targetSize.width)
        let height = Int(targetSize.height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        // CGContext doesn't support alpha-none with an RGB colorspace, so draw
        // into a 4-byte-per-pixel (RGBA) buffer first, then pack down to RGB8.
        var rgbaData = Data(count: width * height * 4)
        let ok: Bool = rgbaData.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let base = rawBuffer.baseAddress else { return false }
            guard let context = CGContext(
                data: base,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { return nil }

        var rgbData = Data(count: width * height * 3)
        rgbaData.withUnsafeBytes { srcRaw in
            rgbData.withUnsafeMutableBytes { dstRaw in
                let src = srcRaw.bindMemory(to: UInt8.self)
                let dst = dstRaw.bindMemory(to: UInt8.self)
                for pixel in 0..<(width * height) {
                    dst[pixel * 3] = src[pixel * 4]
                    dst[pixel * 3 + 1] = src[pixel * 4 + 1]
                    dst[pixel * 3 + 2] = src[pixel * 4 + 2]
                }
            }
        }
        return (rgbData, width, height)
    }

    /// Rebuilds a UIImage from a raw RGB8 buffer of the given dimensions.
    nonisolated static func fromRGBBytes(_ data: Data, width: Int, height: Int) -> UIImage? {
        guard data.count == width * height * 3 else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        guard let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 24,
            bytesPerRow: width * 3,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
