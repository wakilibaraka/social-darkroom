import CoreGraphics
import Foundation

public enum PlatformPreset: String, CaseIterable, Codable, Identifiable, Sendable {
  case igFeed = "ig-feed"
  case igGrid = "ig-grid"
  case igCrop = "ig-crop"
  case igStory = "ig-story"
  case fbFeed = "fb-feed"
  case fbAlbum = "fb-album"
  case fbStory = "fb-story"
  case fbCover = "fb-cover"
  case whatsappHD = "whatsapp-hd"
  case xPost = "x-post"
  case threads = "threads"

  public var id: String { rawValue }

  public var label: String {
    switch self {
    case .igFeed: return "Instagram Feed 4:5"
    case .igGrid: return "Instagram Grid 3:4"
    case .igCrop: return "Instagram 4:5 Full Crop"
    case .igStory: return "Instagram Story 9:16"
    case .fbFeed: return "Facebook Feed"
    case .fbAlbum: return "Facebook HD Album"
    case .fbStory: return "Facebook Story 9:16"
    case .fbCover: return "Facebook Cover"
    case .whatsappHD: return "WhatsApp / Telegram HD"
    case .xPost: return "X / Twitter Post"
    case .threads: return "Threads 3:4"
    }
  }

  public var shortLabel: String {
    switch self {
    case .igFeed: return "IG 4:5"
    case .igGrid: return "IG 3:4"
    case .igCrop: return "IG Crop"
    case .igStory: return "IG Story"
    case .fbFeed: return "FB Feed"
    case .fbAlbum: return "FB Album"
    case .fbStory: return "FB Story"
    case .fbCover: return "FB Cover"
    case .whatsappHD: return "WA HD"
    case .xPost: return "X Post"
    case .threads: return "Threads"
    }
  }

  public var fixedSize: (w: Int, h: Int)? {
    switch self {
    case .igFeed, .igCrop: return (1080, 1350)
    case .igGrid, .threads: return (1080, 1440)
    case .igStory, .fbStory: return (1080, 1920)
    case .fbCover: return (1640, 624)
    case .fbFeed, .fbAlbum, .whatsappHD, .xPost: return nil
    }
  }

  public var longEdge: Int { 2048 }

  public var defaultBorder: BorderMode {
    switch self {
    case .igFeed, .igGrid, .igStory, .fbStory, .threads: return .auto
    case .igCrop, .fbFeed, .fbAlbum, .fbCover, .whatsappHD, .xPost: return .none
    }
  }

  public var borderMargin: CGFloat {
    switch self {
    case .igStory, .fbStory: return 36
    default: return 40
    }
  }

  public var maxBytes: Int? {
    self == .whatsappHD ? 1_450_000 : nil
  }

  public var defaultQuality: Double {
    self == .whatsappHD ? 0.88 : 0.92
  }
}

public enum BorderMode: String, CaseIterable, Codable, Identifiable, Sendable {
  case auto
  case white
  case none

  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .auto: return "Auto"
    case .white: return "White"
    case .none: return "Crop"
    }
  }
}

public enum LookPreset: String, CaseIterable, Codable, Identifiable, Sendable {
  case editorial
  case portra400
  case fuji400h
  case classicChrome = "classic_chrome"
  case kodachrome64
  case slayPortrait = "slay_portrait"
  case moodyAmber = "moody_amber"
  case moodyChrome = "moody_chrome"

  public var id: String { rawValue }

  public var label: String {
    switch self {
    case .editorial: return "Clean Editorial"
    case .portra400: return "Portra 400"
    case .fuji400h: return "Fuji 400H"
    case .classicChrome: return "Classic Chrome"
    case .kodachrome64: return "Kodachrome 64"
    case .slayPortrait: return "Slay Portrait"
    case .moodyAmber: return "Moody Amber"
    case .moodyChrome: return "Moody Chrome"
    }
  }

  public var lutFilename: String? {
    switch self {
    case .editorial: return nil
    case .portra400: return "kodak_portra_400.cube"
    case .fuji400h: return "fuji_400h.cube"
    case .classicChrome, .moodyChrome: return "fuji_xtrans_iii_classic_chrome.cube"
    case .kodachrome64: return "kodak_kodachrome_64.cube"
    case .slayPortrait: return "slay-05-portrait.cube"
    case .moodyAmber: return "slay-01-amber.cube"
    }
  }

  public func defaultParameters(keeping layoutFrom: GradeParameters? = nil) -> GradeParameters {
    var p = GradeParameters(
      platform: layoutFrom?.platform ?? .igFeed,
      border: layoutFrom?.border ?? .auto,
      cropX: layoutFrom?.cropX ?? 0.5,
      cropY: layoutFrom?.cropY ?? 0.3,
      look: self,
      customLUTPath: nil
    )
    if let layoutFrom {
      p.rotationQuarterTurns = layoutFrom.rotationQuarterTurns
      p.straightenDegrees = layoutFrom.straightenDegrees
    }
    switch self {
    case .editorial:
      p.lutIntensity = 0.0
      p.exposureEV = 0.08
      p.contrast = 0.08
      p.saturation = 0.04
      p.highlights = 12
      p.shadows = 8
      p.temperature = 140
      p.clarity = 8
    case .portra400:
      p.lutIntensity = 0.48
      p.exposureEV = 0.10
      p.contrast = 0.04
      p.saturation = 0.03
      p.highlights = 16
      p.shadows = 18
      p.temperature = 200
      p.grain = 12
    case .fuji400h:
      p.lutIntensity = 0.48
      p.exposureEV = 0.08
      p.contrast = 0.05
      p.saturation = 0.02
      p.highlights = 16
      p.shadows = 16
      p.temperature = -60
      p.grain = 12
    case .classicChrome:
      p.lutIntensity = 0.52
      p.contrast = 0.10
      p.saturation = -0.05
      p.highlights = 14
      p.grain = 14
      p.vignette = 0.18
    case .kodachrome64:
      p.lutIntensity = 0.46
      p.contrast = 0.12
      p.saturation = 0.05
      p.highlights = 12
      p.temperature = 160
      p.grain = 12
      p.vignette = 0.14
    case .slayPortrait:
      p.lutIntensity = 0.45
      p.exposureEV = 0.08
      p.contrast = 0.05
      p.highlights = 14
      p.shadows = 16
      p.temperature = 140
      p.grain = 8
      p.vignette = 0.14
    case .moodyAmber:
      p.lutIntensity = 0.50
      p.exposureEV = -0.10
      p.contrast = 0.16
      p.saturation = 0.0
      p.highlights = 18
      p.shadows = -4
      p.temperature = 220
      p.fade = 0.05
      p.grain = 18
      p.vignette = 0.34
    case .moodyChrome:
      p.lutIntensity = 0.58
      p.exposureEV = -0.10
      p.contrast = 0.16
      p.saturation = -0.10
      p.highlights = 18
      p.temperature = -100
      p.fade = 0.05
      p.grain = 18
      p.vignette = 0.34
    }
    return p
  }
}

public enum CullFlag: String, Codable, Sendable {
  case none
  case pick
  case reject
}

public struct GradeParameters: Codable, Equatable, Sendable {
  public var platform: PlatformPreset = .igFeed
  public var border: BorderMode = .auto
  public var cropX: Double = 0.5
  public var cropY: Double = 0.3
  public var look: LookPreset = .editorial
  public var customLUTPath: String? = nil
  public var lutIntensity: Double = 0.0

  // Framing & Geometry
  public var rotationQuarterTurns: Int = 0    // 0, 1, 2, 3 clockwise 90° steps
  public var straightenDegrees: Double = 0.0  // -15.0 ... +15.0

  // Tone & Color (Brightroom native ranges)
  public var exposureEV: Double = 0.0         // -2.5 ... +2.5
  public var contrast: Double = 0.0           // -0.4 ... +0.5
  public var highlights: Double = 0.0         // -100 ... +100 (positive recovers highlights)
  public var shadows: Double = 0.0            // -100 ... +100 (positive lifts shadows)
  public var temperature: Double = 0.0        // -1500 ... +1500 K offset
  public var tint: Double = 0.0               // -100 ... +100
  public var saturation: Double = 0.0         // -1.0 ... +0.5
  public var vibrance: Double = 0.0           // -100 ... +100
  public var clarity: Double = 0.0            // -100 ... +100
  public var fade: Double = 0.0               // 0 ... 0.5
  public var grain: Double = 0.0              // 0 ... 60
  public var vignette: Double = 0.0           // 0 ... 1.0

  public init(
    platform: PlatformPreset = .igFeed,
    border: BorderMode = .auto,
    cropX: Double = 0.5,
    cropY: Double = 0.3,
    look: LookPreset = .editorial,
    customLUTPath: String? = nil
  ) {
    self.platform = platform
    self.border = border
    self.cropX = cropX
    self.cropY = cropY
    self.look = look
    self.customLUTPath = customLUTPath
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    platform = try c.decodeIfPresent(PlatformPreset.self, forKey: .platform) ?? .igFeed
    border = try c.decodeIfPresent(BorderMode.self, forKey: .border) ?? .auto
    cropX = try c.decodeIfPresent(Double.self, forKey: .cropX) ?? 0.5
    cropY = try c.decodeIfPresent(Double.self, forKey: .cropY) ?? 0.3
    look = try c.decodeIfPresent(LookPreset.self, forKey: .look) ?? .editorial
    customLUTPath = try c.decodeIfPresent(String.self, forKey: .customLUTPath)
    lutIntensity = try c.decodeIfPresent(Double.self, forKey: .lutIntensity) ?? 0.0
    rotationQuarterTurns = (try c.decodeIfPresent(Int.self, forKey: .rotationQuarterTurns) ?? 0) % 4
    straightenDegrees = try c.decodeIfPresent(Double.self, forKey: .straightenDegrees) ?? 0.0
    exposureEV = try c.decodeIfPresent(Double.self, forKey: .exposureEV) ?? 0.0
    contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 0.0
    highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 0.0
    shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0.0
    temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? 0.0
    tint = try c.decodeIfPresent(Double.self, forKey: .tint) ?? 0.0
    saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0.0
    vibrance = try c.decodeIfPresent(Double.self, forKey: .vibrance) ?? 0.0
    clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0.0
    fade = try c.decodeIfPresent(Double.self, forKey: .fade) ?? 0.0
    grain = try c.decodeIfPresent(Double.self, forKey: .grain) ?? 0.0
    vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? 0.0
  }

  /// Copies only the color/tone/LUT grade, keeping the target photo's platform/crop intact.
  public func applyingGrade(from source: GradeParameters) -> GradeParameters {
    var copy = self
    copy.look = source.look
    copy.customLUTPath = source.customLUTPath
    copy.lutIntensity = source.lutIntensity
    copy.exposureEV = source.exposureEV
    copy.contrast = source.contrast
    copy.highlights = source.highlights
    copy.shadows = source.shadows
    copy.temperature = source.temperature
    copy.tint = source.tint
    copy.saturation = source.saturation
    copy.vibrance = source.vibrance
    copy.clarity = source.clarity
    copy.fade = source.fade
    copy.grain = source.grain
    copy.vignette = source.vignette
    return copy
  }
}

public struct PhotoEXIF: Sendable, Equatable {
  public var camera: String?
  public var focalLength: String?
  public var aperture: String?
  public var shutter: String?
  public var iso: String?
  public var dimensions: String?

  public var summaryLine: String {
    let parts = [camera, focalLength, aperture, shutter, iso, dimensions].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.joined(separator: " • ")
  }

  public init(
    camera: String? = nil,
    focalLength: String? = nil,
    aperture: String? = nil,
    shutter: String? = nil,
    iso: String? = nil,
    dimensions: String? = nil
  ) {
    self.camera = camera
    self.focalLength = focalLength
    self.aperture = aperture
    self.shutter = shutter
    self.iso = iso
    self.dimensions = dimensions
  }
}

public struct PhotoItem: Identifiable, Equatable, Sendable {
  public let id: String
  public let url: URL
  public let filename: String
  public var subfolder: String = ""
  public var params: GradeParameters
  public var flag: CullFlag = .none
  public var carousel: Int? = nil   // 1..4
  public var outputFolder: String? = nil
  public var outputName: String? = nil
  public var isExported: Bool = false

  public init(
    url: URL,
    subfolder: String = "",
    params: GradeParameters = LookPreset.portra400.defaultParameters(),
    flag: CullFlag = .none,
    carousel: Int? = nil,
    outputFolder: String? = nil,
    outputName: String? = nil
  ) {
    self.id = url.path
    self.url = url
    self.filename = url.lastPathComponent
    self.subfolder = subfolder
    self.params = params
    self.flag = flag
    self.carousel = carousel
    self.outputFolder = outputFolder
    self.outputName = outputName
  }
}

public struct HistogramData: Sendable, Equatable {
  public let red: [Float]
  public let green: [Float]
  public let blue: [Float]
  public let luma: [Float]

  public static let empty = HistogramData(
    red: Array(repeating: 0, count: 64),
    green: Array(repeating: 0, count: 64),
    blue: Array(repeating: 0, count: 64),
    luma: Array(repeating: 0, count: 64)
  )
}

public enum WorkspaceMode: String, CaseIterable, Identifiable, Sendable {
  case darkroom
  case grid
  case carousel

  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .darkroom: return "Darkroom"
    case .grid: return "IG 3:4 Grid"
    case .carousel: return "Carousel"
    }
  }
  public var symbol: String {
    switch self {
    case .darkroom: return "slider.horizontal.3"
    case .grid: return "square.grid.3x3"
    case .carousel: return "rectangle.stack"
    }
  }
}

public enum SidebarFilter: Hashable, Sendable {
  case all
  case picks
  case rejected
  case carousel(Int)

  public var label: String {
    switch self {
    case .all: return "All"
    case .picks: return "Picks"
    case .rejected: return "Rejected"
    case .carousel(let n): return "C\(n)"
    }
  }
}
