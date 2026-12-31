//
//  StoryBackground.swift
//  Piss In The Wind Filter
//
//  Places a photo of any shape on a 9:16 Instagram story and fills the space
//  it leaves with its own colours: the photo carries on past its edges as a
//  mirror image that blurs more the further out it gets, and the edges of the
//  photo melt into it.
//
//  Core Image only, no UIKit, so it can run off the main thread.
//

import CoreImage
import CoreImage.CIFilterBuiltins

nonisolated enum StoryBackground {
    /// Instagram's own story size, so it isn't resampled again on upload.
    static let canvasSize = CGSize(width: 1080, height: 1920)

    /// How far the blur reaches into the photo. 0 keeps the photo sharp right
    /// up to its edge.
    static let edgeBlur = FilterParam(key: "edge_blur", label: "Edge Blur", range: 0...1, defaultValue: 0.35, displayScale: 100)

    /// At 100%, the share of the photo that melts away at each edge.
    private static let maxInset: CGFloat = 0.25

    /// The share of the photo along each edge that the background is made of.
    static let strip: CGFloat = 0.2

    /// Blur steps from the photo outwards: the radius in pixels, and the
    /// stretch it fades in over. `inset` counts back into the photo in units of
    /// the chosen inset, `gap` outwards in units of the empty space.
    private static let steps: [(radius: Float, from: Stop, to: Stop)] = [
        (6, .inset(1), .inset(0.45)),
        (18, .inset(0.6), .inset(0)),
        (50, .inset(0.1), .gap(0.3)),
        (120, .gap(0.1), .gap(0.8)),
    ]

    private enum Stop {
        case inset(CGFloat), gap(CGFloat)
    }

    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Where the photo sits on the story: as large as fits, centred, on whole
    /// pixels.
    static func photoRect(for size: CGSize) -> CGRect {
        let scale = min(canvasSize.width / size.width, canvasSize.height / size.height)
        let width = min(canvasSize.width, max(1, (size.width * scale).rounded()))
        let height = min(canvasSize.height, max(1, (size.height * scale).rounded()))
        return CGRect(
            x: ((canvasSize.width - width) / 2).rounded(.down),
            y: ((canvasSize.height - height) / 2).rounded(.down),
            width: width,
            height: height
        )
    }

    /// The photo on a filled 1080 x 1920 story. `edgeBlur` runs from 0 to 1.
    static func compose(_ photo: CGImage, edgeBlur: Double) -> CGImage? {
        guard photo.width > 0, photo.height > 0 else { return nil }
        let canvas = CGRect(origin: .zero, size: canvasSize)
        let rect = photoRect(for: CGSize(width: photo.width, height: photo.height))

        // Clamped before scaling, so the outermost pixels aren't mixed with
        // transparency.
        let placed = CIImage(cgImage: photo)
            .clampedToExtent()
            .transformed(
                by: CGAffineTransform(
                    a: rect.width / CGFloat(photo.width), b: 0,
                    c: 0, d: rect.height / CGFloat(photo.height),
                    tx: rect.minX, ty: rect.minY
                ),
                highQualityDownsample: true
            )
            .cropped(to: rect)

        let edges = Edge.allCases.filter { $0.gap(around: rect) > 0 }
        let extended = edges.reduce(placed) { $1.mirror(of: placed, rect: rect).composited(over: $0) }

        var result = extended
        for step in steps {
            let blurred = extended
                .clampedToExtent()
                .applyingGaussianBlur(sigma: Double(step.radius))
                .cropped(to: canvas)
            for edge in edges {
                let blend = CIFilter.blendWithMask()
                blend.inputImage = blurred
                blend.backgroundImage = result
                blend.maskImage = edge.mask(
                    from: distance(step.from, edge: edge, rect: rect, edgeBlur: edgeBlur),
                    to: distance(step.to, edge: edge, rect: rect, edgeBlur: edgeBlur),
                    rect: rect
                ).cropped(to: canvas)
                result = blend.outputImage ?? result
            }
        }

        return context.createCGImage(
            (edges.isEmpty ? result : dithered(result)).cropped(to: canvas),
            from: canvas,
            format: .RGBA8,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
    }

    /// A trace of noise, about one step out of 255, keeps the smooth parts from
    /// showing bands once Instagram compresses them. Core Image works in linear
    /// light, where the same noise would be far stronger in the shadows, so it
    /// is added in display values.
    private static func dithered(_ image: CIImage) -> CIImage {
        let dither = CIFilter.dither()
        dither.inputImage = image.applyingFilter("CILinearToSRGBToneCurve")
        dither.intensity = 0.008
        return dither.outputImage?.applyingFilter("CISRGBToneCurveToLinear") ?? image
    }

    /// Pixels outwards from the photo's edge; negative is inside the photo.
    private static func distance(_ stop: Stop, edge: Edge, rect: CGRect, edgeBlur: Double) -> CGFloat {
        switch stop {
        case .inset(let share):
            return -share * maxInset * min(max(edgeBlur, 0), 1) * edge.length(of: rect)
        case .gap(let share):
            return share * edge.gap(around: rect)
        }
    }
}

/// One side of the photo with empty space beyond it. Core Image counts y
/// upwards, so `top` is the high side.
private nonisolated enum Edge: CaseIterable {
    case top, bottom, left, right

    /// The empty space on this side.
    func gap(around rect: CGRect) -> CGFloat {
        switch self {
        case .top: return StoryBackground.canvasSize.height - rect.maxY
        case .bottom: return rect.minY
        case .left: return rect.minX
        case .right: return StoryBackground.canvasSize.width - rect.maxX
        }
    }

    /// The photo's size in the direction this side faces.
    func length(of rect: CGRect) -> CGFloat {
        switch self {
        case .top, .bottom: return rect.height
        case .left, .right: return rect.width
        }
    }

    /// The strip of the photo along this edge, flipped over it and stretched as
    /// far as it takes to cover the gap. Flipping it makes the colours carry on
    /// across the edge, and a narrow strip keeps the sky out of the ground.
    func mirror(of photo: CIImage, rect: CGRect) -> CIImage {
        let gap = gap(around: rect)
        let stretch = max(1, gap / (length(of: rect) * StoryBackground.strip))
        let transform: CGAffineTransform
        let area: CGRect
        switch self {
        case .top:
            transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -stretch, tx: 0, ty: rect.maxY * (1 + stretch))
            area = CGRect(x: rect.minX, y: rect.maxY, width: rect.width, height: gap)
        case .bottom:
            transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -stretch, tx: 0, ty: rect.minY * (1 + stretch))
            area = CGRect(x: rect.minX, y: 0, width: rect.width, height: gap)
        case .left:
            transform = CGAffineTransform(a: -stretch, b: 0, c: 0, d: 1, tx: rect.minX * (1 + stretch), ty: 0)
            area = CGRect(x: 0, y: rect.minY, width: gap, height: rect.height)
        case .right:
            transform = CGAffineTransform(a: -stretch, b: 0, c: 0, d: 1, tx: rect.maxX * (1 + stretch), ty: 0)
            area = CGRect(x: rect.maxX, y: rect.minY, width: gap, height: rect.height)
        }
        return photo.clampedToExtent().transformed(by: transform).cropped(to: area)
    }

    /// Black up to `from`, white beyond `to`, both in pixels outwards from this
    /// edge, with a soft ramp between.
    func mask(from: CGFloat, to: CGFloat, rect: CGRect) -> CIImage {
        let gradient = CIFilter.smoothLinearGradient()
        gradient.point0 = point(at: from, rect: rect)
        // A gradient needs some length even where the edge is meant to be hard.
        gradient.point1 = point(at: max(to, from + 1), rect: rect)
        gradient.color0 = .black
        gradient.color1 = .white
        return gradient.outputImage ?? CIImage.empty()
    }

    private func point(at distance: CGFloat, rect: CGRect) -> CGPoint {
        switch self {
        case .top: return CGPoint(x: 0, y: rect.maxY + distance)
        case .bottom: return CGPoint(x: 0, y: rect.minY - distance)
        case .left: return CGPoint(x: rect.minX - distance, y: 0)
        case .right: return CGPoint(x: rect.maxX + distance, y: 0)
        }
    }
}
