import BrightroomParametric
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

public enum DarkroomEngineError: LocalizedError {
  case unableToLoadImage(URL)
  case renderFailed(String)
  case exportFailed(String)

  public var errorDescription: String? {
    switch self {
    case .unableToLoadImage(let url): return "Could not decode image: \(url.lastPathComponent)"
    case .renderFailed(let msg): return "Render failed: \(msg)"
    case .exportFailed(let msg): return "Export failed: \(msg)"
    }
  }
}

/// GPU-accelerated rendering engine backed by Metal `CIContext`, `CIRAWFilter`, and `BrightroomParametric`.
public final class DarkroomEngine: @unchecked Sendable {
  public static let rawExtensions: Set<String> = [
    "rw2", "raf", "dng", "arw", "cr2", "cr3", "nef", "orf", "pef", "srw", "x3f",
  ]
  public static let supportedExtensions: Set<String> = rawExtensions.union([
    "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp",
  ])

  private let ciContext: CIContext
  private let srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
  private let renderer = FeatureRenderer(adjustmentRendering: .standard)
  public let lutLibrary: LUTLibrary
  private let imageLock = NSLock()
  private var rawImageCache: [String: CIImage] = [:]

  public init(lutLibrary: LUTLibrary = LUTLibrary()) {
    self.lutLibrary = lutLibrary
    if let device = MTLCreateSystemDefaultDevice() {
      self.ciContext = CIContext(mtlDevice: device, options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
        .workingFormat: CIFormat.RGBAh,
        .cacheIntermediates: true,
      ])
    } else {
      self.ciContext = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
        .workingFormat: CIFormat.RGBAh,
      ])
    }
  }

  public func loadCIImage(from url: URL, useCache: Bool = true) throws -> CIImage {
    let key = url.path
    if useCache {
      imageLock.lock()
      if let cached = rawImageCache[key] {
        imageLock.unlock()
        return cached
      }
      imageLock.unlock()
    }

    let ext = url.pathExtension.lowercased()
    let ciImage: CIImage
    if Self.rawExtensions.contains(ext), let rawFilter = CIRAWFilter(imageURL: url), let out = rawFilter.outputImage {
      ciImage = out
    } else if let img = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
      ciImage = img
    } else {
      throw DarkroomEngineError.unableToLoadImage(url)
    }

    let normalized = ciImage.transformed(by: CGAffineTransform(translationX: -ciImage.extent.origin.x, y: -ciImage.extent.origin.y))
    if useCache {
      imageLock.lock()
      if rawImageCache.count > 10 {
        rawImageCache.removeAll()
      }
      rawImageCache[key] = normalized
      imageLock.unlock()
    }
    return normalized
  }

  public func makeThumbnail(from url: URL, maxDimension: CGFloat = 260) -> CGImage? {
    let ext = url.pathExtension.lowercased()
    if !Self.rawExtensions.contains(ext),
       let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
      let opts: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: maxDimension,
      ]
      if let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
        return thumb
      }
    }
    guard let ci = try? loadCIImage(from: url, useCache: false) else { return nil }
    let scale = min(1.0, maxDimension / max(ci.extent.width, ci.extent.height))
    let scaled = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    return ciContext.createCGImage(scaled, from: scaled.extent, format: .RGBA8, colorSpace: srgbColorSpace)
  }

  // MARK: - Brightroom Effect Graph

  public func buildEffects(params: GradeParameters, includeSpatial: Bool) -> FilterFeature {
    var effects: [AnyImageEffect] = []

    if abs(params.exposureEV) > 0.005 {
      effects.append(AnyImageEffect(ExposureFeature(ev: params.exposureEV)))
    }
    if abs(params.temperature) > 1.0 || abs(params.tint) > 0.5 {
      effects.append(AnyImageEffect(WhiteBalanceFeature(temperature: params.temperature, tint: params.tint)))
    }
    if abs(params.highlights) > 0.5 || abs(params.shadows) > 0.5 {
      effects.append(AnyImageEffect(HighlightsShadowsFeature(highlights: params.highlights, shadows: params.shadows)))
    }
    if abs(params.contrast) > 0.005 {
      effects.append(AnyImageEffect(ContrastFeature(value: params.contrast)))
    }
    if abs(params.saturation) > 0.005 {
      effects.append(AnyImageEffect(SaturationFeature(value: params.saturation)))
    }
    if abs(params.vibrance) > 0.5 {
      effects.append(AnyImageEffect(VibranceFeature(amount: params.vibrance)))
    }
    if params.fade > 0.005 {
      effects.append(AnyImageEffect(FadeFeature(intensity: params.fade)))
    }
    if let cube = lutLibrary.colorCubeFeature(
      filename: params.look.lutFilename,
      customPath: params.customLUTPath,
      intensity: params.lutIntensity
    ) {
      effects.append(AnyImageEffect(cube))
    }
    if includeSpatial {
      if abs(params.clarity) > 0.5 {
        effects.append(AnyImageEffect(ClarityFeature(amount: params.clarity)))
      }
      if params.grain > 0.5 {
        effects.append(AnyImageEffect(GrainFeature(amount: params.grain, radius: .absolute(1.0), roughness: 50, seed: 42)))
      }
      if params.vignette > 0.005 {
        effects.append(AnyImageEffect(VignetteFeature(value: params.vignette)))
      }
    }

    return FilterFeature(name: params.look.label, id: params.look.rawValue, effects: effects)
  }

  // MARK: - Geometry (exact match with Python CLI grade.py)

  public struct Layout {
    public let outSize: CGSize
    public let innerSize: CGSize
    public let useBorder: Bool
    public let cropRect: CGRect
  }

  public func computeLayout(sourceSize: CGSize, platform: PlatformPreset, border: BorderMode, cropX: Double, cropY: Double, maxDimension: CGFloat? = nil) -> Layout {
    let w = sourceSize.width
    let h = sourceSize.height
    let isVert = h > w
    var outW: CGFloat
    var outH: CGFloat
    var useBorder = false
    var margin: CGFloat = 0

    if let fixed = platform.fixedSize {
      outW = CGFloat(fixed.w)
      outH = CGFloat(fixed.h)
      let effectiveBorder = (border == .auto) ? platform.defaultBorder : border
      if effectiveBorder == .white {
        useBorder = true
      } else if effectiveBorder == .auto {
        let srcRatio = w / max(h, 1)
        let dstRatio = outW / max(outH, 1)
        useBorder = (dstRatio < 1.0 && srcRatio > 1.08) || (dstRatio > 1.0 && srcRatio < 0.92)
      }
      margin = useBorder ? platform.borderMargin : 0
    } else if platform == .fbFeed && isVert {
      outW = 1080
      outH = 1350
    } else {
      let scale = min(1.0, CGFloat(platform.longEdge) / max(w, h))
      outW = (w * scale).rounded()
      outH = (h * scale).rounded()
    }

    let innerW: CGFloat
    let innerH: CGFloat
    let cropRect: CGRect

    if useBorder {
      let availW = outW - margin * 2
      let availH = outH - margin * 2
      let fitScale = min(availW / max(w, 1), availH / max(h, 1))
      innerW = (w * fitScale).rounded()
      innerH = (h * fitScale).rounded()
      cropRect = CGRect(x: 0, y: 0, width: w, height: h)
    } else {
      innerW = outW
      innerH = outH
      let shouldCrop = (platform.fixedSize != nil) || (platform == .fbFeed && isVert)
      if shouldCrop {
        let targetRatio = outW / max(outH, 1)
        let curRatio = w / max(h, 1)
        if curRatio > targetRatio {
          let newW = (h * targetRatio).rounded()
          let x0 = (min(max(cropX, 0), 1) * (w - newW)).rounded()
          cropRect = CGRect(x: x0, y: 0, width: newW, height: h)
        } else {
          let newH = (w / targetRatio).rounded()
          // CoreImage origin is bottom-left; invert cropY so 0.0 is top and 1.0 is bottom
          let clampedTop = min(max(cropY, 0), 1)
          let y0 = ((1.0 - clampedTop) * (h - newH)).rounded()
          cropRect = CGRect(x: 0, y: y0, width: w, height: newH)
        }
      } else {
        cropRect = CGRect(x: 0, y: 0, width: w, height: h)
      }
    }

    if let maxDim = maxDimension, max(outW, outH) > maxDim {
      let s = maxDim / max(outW, outH)
      return Layout(
        outSize: CGSize(width: max(1, (outW * s).rounded()), height: max(1, (outH * s).rounded())),
        innerSize: CGSize(width: max(1, (innerW * s).rounded()), height: max(1, (innerH * s).rounded())),
        useBorder: useBorder,
        cropRect: cropRect
      )
    }

    return Layout(
      outSize: CGSize(width: outW, height: outH),
      innerSize: CGSize(width: innerW, height: innerH),
      useBorder: useBorder,
      cropRect: cropRect
    )
  }

  private func composeOutput(ciImage: CIImage, layout: Layout) -> CGImage? {
    let sx = layout.innerSize.width / max(ciImage.extent.width, 1)
    let sy = layout.innerSize.height / max(ciImage.extent.height, 1)
    let scaled = ciImage
      .transformed(by: CGAffineTransform(translationX: -ciImage.extent.origin.x, y: -ciImage.extent.origin.y))
      .transformed(by: CGAffineTransform(scaleX: sx, y: sy))

    if !layout.useBorder {
      return ciContext.createCGImage(
        scaled,
        from: CGRect(origin: .zero, size: layout.innerSize),
        format: .RGBA8,
        colorSpace: srgbColorSpace
      )
    }

    let ox = ((layout.outSize.width - layout.innerSize.width) / 2).rounded()
    let oy = ((layout.outSize.height - layout.innerSize.height) / 2).rounded()
    let placed = scaled.transformed(by: CGAffineTransform(translationX: ox, y: oy))
    let bg = CIImage(color: CIColor.white).cropped(to: CGRect(origin: .zero, size: layout.outSize))
    let composited = placed.composited(over: bg)
    return ciContext.createCGImage(
      composited,
      from: CGRect(origin: .zero, size: layout.outSize),
      format: .RGBA8,
      colorSpace: srgbColorSpace
    )
  }

  // MARK: - Preview + Histogram

  public func renderPreview(url: URL, params: GradeParameters, maxDimension: CGFloat = 1100) throws -> (after: CGImage, before: CGImage, histogram: HistogramData, outputSize: CGSize) {
    let source = try loadCIImage(from: url)
    let layout = computeLayout(
      sourceSize: source.extent.size,
      platform: params.platform,
      border: params.border,
      cropX: params.cropX,
      cropY: params.cropY,
      maxDimension: maxDimension
    )
    let fullLayout = computeLayout(
      sourceSize: source.extent.size,
      platform: params.platform,
      border: params.border,
      cropX: params.cropX,
      cropY: params.cropY,
      maxDimension: nil
    )

    let cropped = source.cropped(to: layout.cropRect)
    let zeroCropped = cropped.transformed(by: CGAffineTransform(translationX: -cropped.extent.origin.x, y: -cropped.extent.origin.y))
    let feature = buildEffects(params: params, includeSpatial: true)
    let gradedCI = try renderer.makeImage(from: zeroCropped, feature: feature)

    guard let afterCG = composeOutput(ciImage: gradedCI, layout: layout),
          let beforeCG = composeOutput(ciImage: zeroCropped, layout: layout) else {
      throw DarkroomEngineError.renderFailed(url.lastPathComponent)
    }

    let hist = computeHistogram(for: gradedCI)
    return (afterCG, beforeCG, hist, fullLayout.outSize)
  }

  public func computeHistogram(for ciImage: CIImage) -> HistogramData {
    let bins = 64
    let extent = ciImage.extent
    guard extent.width > 1, extent.height > 1 else { return .empty }

    // Downscale to max 256px on the long edge and render into 8-bit sRGB for accurate, fast RGB+luma bins.
    let longEdge = max(extent.width, extent.height)
    let scale = min(1.0, 256.0 / longEdge)
    let w = max(1, Int((extent.width * scale).rounded()))
    let h = max(1, Int((extent.height * scale).rounded()))
    let normalized = ciImage
      .transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
      .transformed(by: CGAffineTransform(scaleX: CGFloat(w) / extent.width, y: CGFloat(h) / extent.height))

    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    ciContext.render(
      normalized,
      toBitmap: &bytes,
      rowBytes: w * 4,
      bounds: CGRect(x: 0, y: 0, width: w, height: h),
      format: .RGBA8,
      colorSpace: srgbColorSpace
    )

    var rCounts = [Float](repeating: 0, count: bins)
    var gCounts = [Float](repeating: 0, count: bins)
    var bCounts = [Float](repeating: 0, count: bins)
    var lCounts = [Float](repeating: 0, count: bins)

    let totalPixels = w * h
    for i in 0..<totalPixels {
      let base = i * 4
      let rv = bytes[base]
      let gv = bytes[base + 1]
      let bv = bytes[base + 2]
      let lv = 0.2126 * Float(rv) + 0.7152 * Float(gv) + 0.0722 * Float(bv)
      rCounts[Int(rv) >> 2] += 1
      gCounts[Int(gv) >> 2] += 1
      bCounts[Int(bv) >> 2] += 1
      lCounts[min(bins - 1, max(0, Int(lv) >> 2))] += 1
    }

    // Use the 99th-percentile bin value so clipped pure-black/white edges don't crush midtones.
    var allBins: [Float] = []
    allBins.reserveCapacity(bins * 4)
    allBins.append(contentsOf: rCounts)
    allBins.append(contentsOf: gCounts)
    allBins.append(contentsOf: bCounts)
    allBins.append(contentsOf: lCounts)
    allBins.sort()
    let p99Index = min(allBins.count - 1, Int(Double(allBins.count - 1) * 0.99))
    let scaleMax = max(1.0, allBins[p99Index])

    func normalize(_ arr: [Float]) -> [Float] {
      arr.map { v in
        let clamped = min(max(v / scaleMax, 0), 1)
        return powf(clamped, 0.82)
      }
    }

    return HistogramData(
      red: normalize(rCounts),
      green: normalize(gCounts),
      blue: normalize(bCounts),
      luma: normalize(lCounts)
    )
  }

  // MARK: - Full-Resolution sRGB Social Export

  public func exportPhoto(url: URL, params: GradeParameters, to destinationURL: URL) throws -> (width: Int, height: Int, bytes: Int) {
    let source = try loadCIImage(from: url, useCache: false)
    let layout = computeLayout(
      sourceSize: source.extent.size,
      platform: params.platform,
      border: params.border,
      cropX: params.cropX,
      cropY: params.cropY,
      maxDimension: nil
    )

    let cropped = source.cropped(to: layout.cropRect)
    let zeroCropped = cropped.transformed(by: CGAffineTransform(translationX: -cropped.extent.origin.x, y: -cropped.extent.origin.y))
    let feature = buildEffects(params: params, includeSpatial: true)
    let gradedCI = try renderer.makeImage(from: zeroCropped, feature: feature)
    let sharpened = gradedCI.applyingFilter("CIUnsharpMask", parameters: [
      kCIInputRadiusKey: 0.9,
      kCIInputIntensityKey: 0.35,
    ])

    guard let cgImage = composeOutput(ciImage: sharpened, layout: layout) else {
      throw DarkroomEngineError.exportFailed("Could not materialize CGImage for \(url.lastPathComponent)")
    }
    let outputCI = CIImage(cgImage: cgImage)

    try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)

    var quality = params.platform.defaultQuality
    var encoded: Data
    while true {
      let opts: [CIImageRepresentationOption: Any] = [
        kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality,
      ]
      guard let data = ciContext.jpegRepresentation(of: outputCI, colorSpace: srgbColorSpace, options: opts) else {
        throw DarkroomEngineError.exportFailed("jpegRepresentation failed")
      }
      encoded = data
      if let maxB = params.platform.maxBytes, encoded.count > maxB, quality > 0.72 {
        quality -= 0.04
        continue
      }
      break
    }

    try encoded.write(to: destinationURL, options: .atomic)
    return (cgImage.width, cgImage.height, encoded.count)
  }

  // MARK: - 33-Point .cube LUT Baker (Lumix S5 II Real-Time LUT compatible)

  public func bakeCubeLUT(params: GradeParameters, title: String, to destinationURL: URL, dimension: Int = 33) throws {
    let width = dimension * dimension
    let height = dimension
    let pixelCount = width * height
    var inputFloats = [Float](repeating: 1.0, count: pixelCount * 4)

    let denom = Float(dimension - 1)
    // Adobe .cube order: R varies fastest, then G, then B
    for b in 0..<dimension {
      for g in 0..<dimension {
        for r in 0..<dimension {
          let x = g * dimension + r
          let y = b
          let idx = (y * width + x) * 4
          inputFloats[idx] = Float(r) / denom
          inputFloats[idx + 1] = Float(g) / denom
          inputFloats[idx + 2] = Float(b) / denom
          inputFloats[idx + 3] = 1.0
        }
      }
    }

    let inputData = inputFloats.withUnsafeBytes { Data($0) }
    let latticeCI = CIImage(
      bitmapData: inputData,
      bytesPerRow: width * 4 * MemoryLayout<Float>.size,
      size: CGSize(width: width, height: height),
      format: .RGBAf,
      colorSpace: srgbColorSpace
    )

    // Color/tone/LUT only — exclude spatial effects (clarity, grain, vignette)
    let feature = buildEffects(params: params, includeSpatial: false)
    let outCI = try renderer.makeImage(from: latticeCI, feature: feature)

    var outputFloats = [Float](repeating: 0, count: pixelCount * 4)
    ciContext.render(
      outCI,
      toBitmap: &outputFloats,
      rowBytes: width * 4 * MemoryLayout<Float>.size,
      bounds: CGRect(x: 0, y: 0, width: width, height: height),
      format: .RGBAf,
      colorSpace: srgbColorSpace
    )

    var lines: [String] = []
    lines.reserveCapacity(dimension * dimension * dimension + 8)
    let cleanTitle = title.replacingOccurrences(of: "\"", with: "")
    lines.append("TITLE \"\(cleanTitle)\"")
    lines.append("LUT_3D_SIZE \(dimension)")
    lines.append("DOMAIN_MIN 0.0 0.0 0.0")
    lines.append("DOMAIN_MAX 1.0 1.0 1.0")

    for b in 0..<dimension {
      for g in 0..<dimension {
        for r in 0..<dimension {
          let x = g * dimension + r
          let y = b
          let idx = (y * width + x) * 4
          let rv = min(max(outputFloats[idx], 0), 1)
          let gv = min(max(outputFloats[idx + 1], 0), 1)
          let bv = min(max(outputFloats[idx + 2], 0), 1)
          lines.append(String(format: "%.6f %.6f %.6f", rv, gv, bv))
        }
      }
    }

    let content = lines.joined(separator: "\n") + "\n"
    try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try content.write(to: destinationURL, atomically: true, encoding: .utf8)
  }
}
