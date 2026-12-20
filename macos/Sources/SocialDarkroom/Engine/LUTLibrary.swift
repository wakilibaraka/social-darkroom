import BrightroomParametric
import Foundation

/// Discovers bundled + user `.cube` 3D LUT files and caches parsed Brightroom `ColorCubeFeature` data.
public final class LUTLibrary: @unchecked Sendable {
  public struct Entry: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let isBundled: Bool
  }

  private let lock = NSLock()
  private var cache: [String: ColorCubeFeature] = [:]
  public private(set) var entries: [Entry] = []

  public init() {
    reloadBundledLUTs()
  }

  public func reloadBundledLUTs() {
    var found: [Entry] = []
    var seen = Set<String>()
    let fm = FileManager.default

    var searchDirs: [URL] = []
    if let resURL = Bundle.main.resourceURL?.appendingPathComponent("luts") {
      searchDirs.append(resURL)
    }
    // Fallback for `swift run` during development
    let devPath = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent() // Engine
      .deletingLastPathComponent() // SocialDarkroom
      .deletingLastPathComponent() // Sources
      .deletingLastPathComponent() // macos
      .appendingPathComponent("resources/luts")
    searchDirs.append(devPath)

    for dir in searchDirs {
      guard let urls = try? fm.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: nil,
        options: [.skipsHiddenFiles]
      ) else { continue }
      for url in urls where url.pathExtension.lowercased() == "cube" {
        let name = url.lastPathComponent
        if seen.contains(name) { continue }
        seen.insert(name)
        found.append(Entry(
          id: name,
          name: url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " "),
          url: url,
          isBundled: true
        ))
      }
    }

    lock.lock()
    entries = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    lock.unlock()
  }

  public func colorCubeFeature(filename: String?, customPath: String?, intensity: Double) -> ColorCubeFeature? {
    guard intensity > 0.005 else { return nil }
    let url: URL?
    if let customPath, !customPath.isEmpty {
      url = URL(fileURLWithPath: customPath)
    } else if let filename {
      lock.lock()
      let match = entries.first { $0.id == filename || $0.url.lastPathComponent == filename }
      lock.unlock()
      url = match?.url
    } else {
      url = nil
    }
    guard let targetURL = url else { return nil }
    let key = targetURL.path

    lock.lock()
    let cached = cache[key]
    lock.unlock()

    if var feature = cached {
      feature.intensity = min(max(intensity, 0), 1)
      return feature
    }

    guard let loaded = try? ColorCubeFeature(contentsOfCubeFile: targetURL, intensity: min(max(intensity, 0), 1)) else {
      return nil
    }
    lock.lock()
    cache[key] = loaded
    lock.unlock()
    return loaded
  }
}
