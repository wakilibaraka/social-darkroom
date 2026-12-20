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
    let rotated = applyGeometryRotation(
      to: source,
      quarterTurns: params.rotationQuarterTurns,
      straightenDegrees: params.straightenDegrees
    )
    let layout = computeLayout(
      sourceSize: rotated.extent.size,
      platform: params.platform,
      border: params.border,
      cropX: params.cropX,
      cropY: params.cropY,
      maxDimension: maxDimension
    )
    let fullLayout = computeLayout(
      sourceSize: rotated.extent.size,
      platform: params.platform,
      border: params.border,
      cropX: params.cropX,
      cropY: params.cropY,
      maxDimension: nil
    )

    let cropped = rotated.cropped(to: layout.cropRect)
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

  // MARK: - Rotation, Straighten, EXIF & Auto Enhance

  public func applyGeometryRotation(to ciImage: CIImage, quarterTurns: Int, straightenDegrees: Double) -> CIImage {
    var img = ciImage.transformed(by: CGAffineTransform(translationX: -ciImage.extent.origin.x, y: -ciImage.extent.origin.y))
    let turns = ((quarterTurns % 4) + 4) % 4
    switch turns {
    case 1:
      // 90° clockwise in CoreImage bottom-up coords == -90° math rotation
      img = img.oriented(.right)
    case 2:
      img = img.oriented(.down)
    case 3:
      img = img.oriented(.left)
    default:
      break
    }
    img = img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))

    let angleDeg = min(max(straightenDegrees, -15.0), 15.0)
    if abs(angleDeg) > 0.05 {
      let w = img.extent.width
      let h = img.extent.height
      let rad = CGFloat(-angleDeg * .pi / 180.0)
      let absRad = abs(rad)
      let cx = w * 0.5
      let cy = h * 0.5

      let rotateTransform = CGAffineTransform(translationX: cx, y: cy)
        .rotated(by: rad)
        .translatedBy(x: -cx, y: -cy)
      let rotated = img.transformed(by: rotateTransform)

      // Largest inscribed rectangle of identical aspect ratio so zero black wedges appear.
      let aspect = max(w / max(h, 1), h / max(w, 1))
      let denom = max(1.0, cos(absRad) + sin(absRad) * aspect)
      let safeScale = 1.0 / denom
      let cropW = max(1, (w * safeScale).rounded(.down))
      let cropH = max(1, (h * safeScale).rounded(.down))
      let cropRect = CGRect(
        x: cx - cropW * 0.5,
        y: cy - cropH * 0.5,
        width: cropW,
        height: cropH
      )
      img = rotated.cropped(to: cropRect)
      img = img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))
    }

    return img
  }

  public func readEXIF(from url: URL) -> PhotoEXIF {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
      return PhotoEXIF()
    }
    let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
    let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]

    let rawModel = (tiff?[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let focal: String? = (exif?[kCGImagePropertyExifFocalLength] as? Double).map {
      $0 == $0.rounded() ? String(format: "%.0fmm", $0) : String(format: "%.1fmm", $0)
    }
    let aperture: String? = (exif?[kCGImagePropertyExifFNumber] as? Double).map {
      String(format: "f/%.1f", $0)
    }
    let shutter: String? = (exif?[kCGImagePropertyExifExposureTime] as? Double).flatMap { t in
      guard t > 0 else { return nil }
      if t >= 0.5 {
        return String(format: "%.1fs", t)
      }
      return "1/\(Int((1.0 / t).rounded()))s"
    }
    let iso: String? = ((exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue).map {
      "ISO \($0)"
    }
    var dims: String? = nil
    if let pw = props[kCGImagePropertyPixelWidth] as? Int,
       let ph = props[kCGImagePropertyPixelHeight] as? Int {
      dims = "\(pw)×\(ph)"
    }
    return PhotoEXIF(camera: rawModel, focalLength: focal, aperture: aperture, shutter: shutter, iso: iso, dimensions: dims)
  }

  public func computeAutoEnhance(url: URL, base: GradeParameters) throws -> GradeParameters {
    let source = try loadCIImage(from: url)
    let rotated = applyGeometryRotation(to: source, quarterTurns: base.rotationQuarterTurns, straightenDegrees: base.straightenDegrees)
    let extent = rotated.extent
    guard extent.width > 1, extent.height > 1 else { return base }

    let scale = min(1.0, 256.0 / max(extent.width, extent.height))
    let w = max(1, Int((extent.width * scale).rounded()))
    let h = max(1, Int((extent.height * scale).rounded()))
    let scaled = rotated
      .transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
      .transformed(by: CGAffineTransform(scaleX: CGFloat(w) / extent.width, y: CGFloat(h) / extent.height))

    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    ciContext.render(
      scaled,
      toBitmap: &bytes,
      rowBytes: w * 4,
      bounds: CGRect(x: 0, y: 0, width: w, height: h),
      format: .RGBA8,
      colorSpace: srgbColorSpace
    )

    var lumaHist = [Int](repeating: 0, count: 256)
    var sumR: Double = 0
    var sumG: Double = 0
    var sumB: Double = 0
    let count = w * h

    for i in 0..<count {
      let baseIdx = i * 4
      let r = Double(bytes[baseIdx]) / 255.0
      let g = Double(bytes[baseIdx + 1]) / 255.0
      let b = Double(bytes[baseIdx + 2]) / 255.0
      sumR += r; sumG += g; sumB += b
      let l = min(255, max(0, Int((0.2126 * r + 0.7152 * g + 0.0722 * b) * 255.0)))
      lumaHist[l] += 1
    }

    func percentile(_ p: Double) -> Double {
      let target = Int(Double(count) * p)
      var running = 0
      for i in 0..<256 {
        running += lumaHist[i]
        if running >= target { return Double(i) / 255.0 }
      }
      return 1.0
    }

    let p02 = percentile(0.02)
    let p50 = percentile(0.50)
    let p98 = percentile(0.98)

    var out = base
    // Exposure nudge toward balanced ~0.48 median (subtle, clamped)
    let evDelta = (0.48 - p50) * 1.6
    out.exposureEV = min(max((evDelta * 20).rounded() / 20, -0.65), 0.75)

    // Highlight recovery & shadow lift
    out.highlights = p98 > 0.92 ? min(45, ((p98 - 0.88) * 320).rounded()) : 10
    out.shadows = (p02 < 0.07 && p50 < 0.50) ? min(40, ((0.50 - p50) * 110).rounded()) : 8

    // Gentle contrast boost if midtone dynamic range is narrow
    let dr = p98 - p02
    out.contrast = dr < 0.78 ? min(0.18, ((0.85 - dr) * 0.45 * 100).rounded() / 100) : 0.06

    // Mild gray-world temperature balancing
    let meanR = sumR / Double(count)
    let meanB = sumB / Double(count)
    if meanR > 0.05 && meanB > 0.05 {
      let ratio = meanB / meanR
      let tempShift = (ratio - 1.0) * 520.0
      out.temperature = min(max((tempShift / 10).rounded() * 10, -280), 280)
    }

    out.vibrance = 14
    out.clarity = 8
    return out
  }

  // MARK: - Full-Resolution sRGB Social Export

  public func exportJPEGData(url: URL, params: GradeParameters) throws -> (data: Data, width: Int, height: Int) {
    let source = try loadCIImage(from: url, useCache: false)
    let rotated = applyGeometryRotation(
      to: source,
      quarterTurns: params.rotationQuarterTurns,
      straightenDegrees: params.straightenDegrees
    )
    let layout = computeLayout(
      sourceSize: rotated.extent.size,
      platform: params.platform,
      border: params.border,
      cropX: params.cropX,
      cropY: params.cropY,
      maxDimension: nil
    )

    let cropped = rotated.cropped(to: layout.cropRect)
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

    return (encoded, cgImage.width, cgImage.height)
  }

  public func exportPhoto(url: URL, params: GradeParameters, to destinationURL: URL) throws -> (width: Int, height: Int, bytes: Int) {
    let result = try exportJPEGData(url: url, params: params)
    try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try result.data.write(to: destinationURL, options: .atomic)
    return (result.width, result.height, result.data.count)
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
