import Foundation

public struct TemplatePreset: Codable, Identifiable, Equatable, Sendable {
  public let id: String
  public var name: String
  public var subtitle: String
  public var symbol: String
  public var isBuiltIn: Bool
  public var params: GradeParameters

  public init(
    id: String,
    name: String,
    subtitle: String,
    symbol: String,
    isBuiltIn: Bool = false,
    params: GradeParameters
  ) {
    self.id = id
    self.name = name
    self.subtitle = subtitle
    self.symbol = symbol
    self.isBuiltIn = isBuiltIn
    self.params = params
  }

  public static let builtIn: [TemplatePreset] = {
    var editorial = LookPreset.editorial.defaultParameters()
    editorial.platform = .igFeed
    editorial.border = .auto

    var filmCarousel = LookPreset.portra400.defaultParameters()
    filmCarousel.platform = .igFeed
    filmCarousel.border = .auto

    var gridMoody = LookPreset.moodyAmber.defaultParameters()
    gridMoody.platform = .igGrid
    gridMoody.border = .none

    var storyPolaroid = LookPreset.fuji400h.defaultParameters()
    storyPolaroid.platform = .igStory
    storyPolaroid.border = .white

    var bwStreet = LookPreset.classicChrome.defaultParameters()
    bwStreet.platform = .igFeed
    bwStreet.border = .auto
    bwStreet.saturation = -1.0
    bwStreet.contrast = 0.22
    bwStreet.clarity = 18
    bwStreet.grain = 20
    bwStreet.vignette = 0.24

    var portraitGlow = LookPreset.slayPortrait.defaultParameters()
    portraitGlow.platform = .igFeed
    portraitGlow.border = .none
    portraitGlow.highlights = 22
    portraitGlow.shadows = 20
    portraitGlow.temperature = 160

    var whatsappHD = LookPreset.editorial.defaultParameters()
    whatsappHD.platform = .whatsappHD
    whatsappHD.border = .none

    var threadsCrisp = LookPreset.kodachrome64.defaultParameters()
    threadsCrisp.platform = .threads
    threadsCrisp.border = .auto

    return [
      TemplatePreset(id: "builtin-ig-editorial", name: "IG Editorial", subtitle: "Clean • 4:5 Auto", symbol: "rectangle.portrait", isBuiltIn: true, params: editorial),
      TemplatePreset(id: "builtin-ig-film-carousel", name: "IG Film 4:5", subtitle: "Portra 400 • Auto", symbol: "rectangle.stack", isBuiltIn: true, params: filmCarousel),
      TemplatePreset(id: "builtin-ig-grid-moody", name: "IG 3:4 Moody", subtitle: "Amber • Full crop", symbol: "square.grid.3x3", isBuiltIn: true, params: gridMoody),
      TemplatePreset(id: "builtin-story-polaroid", name: "Story 9:16", subtitle: "Fuji 400H • White", symbol: "photo.artframe", isBuiltIn: true, params: storyPolaroid),
      TemplatePreset(id: "builtin-bw-street", name: "B&W Street", subtitle: "Contrast • Grain", symbol: "circle.lefthalf.filled", isBuiltIn: true, params: bwStreet),
      TemplatePreset(id: "builtin-portrait-glow", name: "Portrait Glow", subtitle: "Warm skin • 4:5", symbol: "person.crop.square", isBuiltIn: true, params: portraitGlow),
      TemplatePreset(id: "builtin-whatsapp-hd", name: "WhatsApp HD", subtitle: "Clean • <1.45 MB", symbol: "bubble.left.and.bubble.right", isBuiltIn: true, params: whatsappHD),
      TemplatePreset(id: "builtin-threads-crisp", name: "X / Threads", subtitle: "Kodachrome • 3:4", symbol: "sparkles", isBuiltIn: true, params: threadsCrisp),
    ]
  }()
}

public enum TemplateLibrary {
  public static var defaultFileURL: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    return base
      .appendingPathComponent("SocialDarkroom", isDirectory: true)
      .appendingPathComponent("templates.json")
  }

  public static func loadCustom(from url: URL = defaultFileURL) -> [TemplatePreset] {
    guard let data = try? Data(contentsOf: url),
          let decoded = try? JSONDecoder().decode([TemplatePreset].self, from: data) else {
      return []
    }
    return decoded
  }

  public static func saveCustom(_ templates: [TemplatePreset], to url: URL = defaultFileURL) throws {
    let dir = url.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try enc.encode(templates)
    try data.write(to: url, options: .atomic)
  }
}
