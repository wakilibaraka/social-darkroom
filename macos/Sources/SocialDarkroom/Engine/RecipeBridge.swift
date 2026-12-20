import Foundation

/// 2-way recipe.json bridge compatible with `scripts/grade.py --recipe` and `social-darkroom://` URLs.
public enum RecipeBridge {
  public struct RecipeFile: Codable, Sendable {
    public var defaults: Defaults?
    public var items: [RecipeItem]
  }

  public struct Defaults: Codable, Sendable {
    public var platform: String?
    public var border: String?
    public var look: String?
  }

  public struct RecipeItem: Codable, Sendable {
    public var input: String
    public var folder: String?
    public var output_name: String?
    public var platform: String?
    public var border: String?
    public var look: String?
    public var lut: String?
    public var crop_x: Double?
    public var crop_y: Double?
    public var rotation: Int?
    public var straighten: Double?
    public var flag: String?
    public var carousel: Int?
    public var overrides: Overrides?
  }

  public struct Overrides: Codable, Sendable {
    public var lut_strength: Double?
    public var exposure_ev: Double?
    public var contrast: Double?
    public var highlights: Double?
    public var shadows: Double?
    public var temperature: Double?
    public var tint: Double?
    public var saturation: Double?
    public var vibrance: Double?
    public var clarity: Double?
    public var fade: Double?
    public var grain: Double?
    public var vignette: Double?
    public var gamma: Double?
  }

  public static func loadRecipe(from url: URL) throws -> [PhotoItem] {
    let data = try Data(contentsOf: url)
    let recipe = try JSONDecoder().decode(RecipeFile.self, from: data)
    let defPlatform = PlatformPreset(rawValue: recipe.defaults?.platform ?? "") ?? .igFeed
    let defBorder = BorderMode(rawValue: recipe.defaults?.border ?? "") ?? .auto
    let defLook = LookPreset(rawValue: recipe.defaults?.look ?? "") ?? .portra400

    return recipe.items.compactMap { item in
      let photoURL = URL(fileURLWithPath: item.input)
      guard FileManager.default.fileExists(atPath: photoURL.path) else { return nil }
      let look = LookPreset(rawValue: item.look ?? "") ?? defLook
      var params = look.defaultParameters()
      params.platform = PlatformPreset(rawValue: item.platform ?? "") ?? defPlatform
      params.border = BorderMode(rawValue: item.border ?? "") ?? defBorder
      params.cropX = item.crop_x ?? 0.5
      params.cropY = item.crop_y ?? 0.3
      params.rotationQuarterTurns = ((item.rotation ?? 0) % 4 + 4) % 4
      params.straightenDegrees = item.straighten ?? 0.0
      params.customLUTPath = item.lut

      if let ov = item.overrides {
        if let v = ov.lut_strength { params.lutIntensity = v }
        if let v = ov.exposure_ev { params.exposureEV = v }
        else if let g = ov.gamma, g > 0.1 { params.exposureEV = log2(g) * 1.1 }
        if let v = ov.contrast { params.contrast = v > 0.6 ? (v - 1.0) : v }
        if let v = ov.highlights { params.highlights = v }
        if let v = ov.shadows { params.shadows = v }
        if let v = ov.temperature { params.temperature = v }
        if let v = ov.tint { params.tint = v }
        if let v = ov.saturation { params.saturation = v > 0.5 ? (v - 1.0) : v }
        if let v = ov.vibrance { params.vibrance = v }
        if let v = ov.clarity { params.clarity = v }
        if let v = ov.fade { params.fade = v }
        if let v = ov.grain { params.grain = v }
        if let v = ov.vignette { params.vignette = v }
      }

      let flag = CullFlag(rawValue: item.flag ?? "") ?? .none
      return PhotoItem(
        url: photoURL,
        params: params,
        flag: flag,
        carousel: item.carousel,
        outputFolder: item.folder,
        outputName: item.output_name
      )
    }
  }

  public static func saveRecipe(items: [PhotoItem], to url: URL) throws {
    let recipeItems = items.map { item in
      RecipeItem(
        input: item.url.path,
        folder: item.outputFolder ?? item.carousel.map { "Carousel_\(String(format: "%02d", $0))" },
        output_name: item.outputName,
        platform: item.params.platform.rawValue,
        border: item.params.border.rawValue,
        look: item.params.look.rawValue,
        lut: item.params.customLUTPath,
        crop_x: item.params.cropX,
        crop_y: item.params.cropY,
        rotation: item.params.rotationQuarterTurns == 0 ? nil : item.params.rotationQuarterTurns,
        straighten: abs(item.params.straightenDegrees) < 0.05 ? nil : item.params.straightenDegrees,
        flag: item.flag == .none ? nil : item.flag.rawValue,
        carousel: item.carousel,
        overrides: Overrides(
          lut_strength: item.params.lutIntensity,
          exposure_ev: item.params.exposureEV,
          contrast: item.params.contrast,
          highlights: item.params.highlights,
          shadows: item.params.shadows,
          temperature: item.params.temperature,
          tint: item.params.tint,
          saturation: item.params.saturation,
          vibrance: item.params.vibrance,
          clarity: item.params.clarity,
          fade: item.params.fade,
          grain: item.params.grain,
          vignette: item.params.vignette,
          gamma: nil
        )
      )
    }
    let payload = RecipeFile(
      defaults: Defaults(platform: "ig-feed", border: "auto", look: "editorial"),
      items: recipeItems
    )
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try enc.encode(payload)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url, options: .atomic)
  }

  public struct LaunchTarget: Sendable {
    public var folder: URL?
    public var recipe: URL?
  }

  public static func parseURL(_ url: URL) -> LaunchTarget? {
    guard url.scheme?.lowercased() == "social-darkroom",
          let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return nil
    }
    var target = LaunchTarget()
    for item in comps.queryItems ?? [] {
      if item.name == "folder", let val = item.value, !val.isEmpty {
        target.folder = URL(fileURLWithPath: val)
      }
      if item.name == "recipe", let val = item.value, !val.isEmpty {
        target.recipe = URL(fileURLWithPath: val)
      }
    }
    return (target.folder != nil || target.recipe != nil) ? target : nil
  }

  public static func parseCLIArgs(_ args: [String]) -> LaunchTarget {
    var target = LaunchTarget()
    var i = 1
    while i < args.count {
      if args[i] == "--folder", i + 1 < args.count {
        target.folder = URL(fileURLWithPath: args[i + 1])
        i += 2
      } else if args[i] == "--recipe", i + 1 < args.count {
        target.recipe = URL(fileURLWithPath: args[i + 1])
        i += 2
      } else {
        i += 1
      }
    }
    return target
  }
}
