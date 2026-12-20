import AppKit
import CoreGraphics
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
public final class DarkroomStore {
  public let engine = DarkroomEngine()
  public var items: [PhotoItem] = []
  public var selectedID: String? = nil
  public var sourceLabel: String = ""
  public var exportDirectory: URL? = nil
  public var activeRecipeURL: URL? = nil

  public var workspaceMode: WorkspaceMode = .darkroom
  public var sidebarFilter: SidebarFilter = .all
  public var activeCarouselDeck: Int = 1

  public var showInspector: Bool = true
  public var showSplitCompare: Bool = false
  public var splitPosition: Double = 0.5
  public var holdOriginal: Bool = false
  public var showSafeZone: Bool = false

  public var previewAfter: CGImage? = nil
  public var previewBefore: CGImage? = nil
  public var previewOutputSize: CGSize = .zero
  public var histogram: HistogramData = .empty
  public var isRendering: Bool = false

  public var thumbnails: [String: CGImage] = [:]
  public var gridPreviews: [String: CGImage] = [:]
  public var copiedGrade: GradeParameters? = nil

  public var statusToast: String? = nil
  public var exportProgress: Double? = nil
  public var isExporting: Bool = false

  private var undoStack: [String: [GradeParameters]] = [:]
  private var redoStack: [String: [GradeParameters]] = [:]
  private var renderTask: Task<Void, Never>? = nil
  private var toastTask: Task<Void, Never>? = nil
  private var dragCache: [String: URL] = [:]

  public init() {}

  public var selectedIndex: Int? {
    guard let id = selectedID else { return nil }
    return items.firstIndex { $0.id == id }
  }

  public var selectedItem: PhotoItem? {
    guard let idx = selectedIndex else { return nil }
    return items[idx]
  }

  public var filteredItems: [PhotoItem] {
    switch sidebarFilter {
    case .all: return items
    case .picks: return items.filter { $0.flag == .pick }
    case .rejected: return items.filter { $0.flag == .reject }
    case .carousel(let n): return items.filter { $0.carousel == n }
    }
  }

  public var picksCount: Int { items.filter { $0.flag == .pick }.count }
  public func carouselItems(_ number: Int) -> [PhotoItem] {
    let tagged = items.filter { $0.carousel == number }
    return tagged.isEmpty ? items.filter { $0.flag == .pick } : tagged
  }

  // MARK: - Loading Folders & AI Recipes

  public func openFolderPanel() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.prompt = "Open Folder"
    if panel.runModal() == .OK, let url = panel.url {
      loadFolder(url)
    }
  }

  public func openRecipePanel() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowedContentTypes = [.json]
    panel.prompt = "Open Recipe"
    if panel.runModal() == .OK, let url = panel.url {
      loadRecipe(url)
    }
  }

  public func openCustomLUTPanel() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
    panel.prompt = "Load .cube LUT"
    if panel.runModal() == .OK, let url = panel.url {
      updateSelectedParams { p in
        p.customLUTPath = url.path
        if p.lutIntensity < 0.1 { p.lutIntensity = 0.55 }
      }
      showToast("Loaded LUT: \(url.lastPathComponent)")
    }
  }

  public func loadFolder(_ url: URL) {
    let fm = FileManager.default
    var loaded: [PhotoItem] = []
    if let enumerator = fm.enumerator(
      at: url,
      includingPropertiesForKeys: [.isRegularFileKey],
      options: [.skipsHiddenFiles, .skipsPackageDescendants]
    ) {
      for case let fileURL as URL in enumerator {
        if DarkroomEngine.supportedExtensions.contains(fileURL.pathExtension.lowercased()) {
          loaded.append(PhotoItem(url: fileURL, params: LookPreset.editorial.defaultParameters()))
        }
      }
    }
    loaded.sort { $0.filename.localizedStandardCompare($1.filename) == .orderedAscending }
    guard !loaded.isEmpty else {
      showToast("No supported photos found in \(url.lastPathComponent)")
      return
    }
    items = loaded
    sourceLabel = url.lastPathComponent
    exportDirectory = url.appendingPathComponent("Social_Exports")
    activeRecipeURL = exportDirectory?.appendingPathComponent("recipe.json")
    thumbnails.removeAll()
    gridPreviews.removeAll()
    dragCache.removeAll()
    sidebarFilter = .all
    select(loaded[0].id)
    preloadThumbnails()
    showToast("Loaded \(loaded.count) photo\(loaded.count == 1 ? "" : "s")")
  }

  public func loadRecipe(_ url: URL) {
    do {
      let loaded = try RecipeBridge.loadRecipe(from: url)
      guard !loaded.isEmpty else {
        showToast("Recipe contained no accessible photos")
        return
      }
      items = loaded
      sourceLabel = url.lastPathComponent
      activeRecipeURL = url
      exportDirectory = url.deletingLastPathComponent()
      thumbnails.removeAll()
      gridPreviews.removeAll()
      dragCache.removeAll()
      sidebarFilter = .all
      select(loaded[0].id)
      preloadThumbnails()
      showToast("Opened AI recipe (\(loaded.count) photos)")
    } catch {
      showToast("Recipe error: \(error.localizedDescription)")
    }
  }

  public func handleIncomingURL(_ url: URL) {
    guard let target = RecipeBridge.parseURL(url) else { return }
    if let recipe = target.recipe, FileManager.default.fileExists(atPath: recipe.path) {
      loadRecipe(recipe)
    } else if let folder = target.folder, FileManager.default.fileExists(atPath: folder.path) {
      loadFolder(folder)
    }
  }

  private func preloadThumbnails() {
    let snapshot = items
    let eng = engine
    Task.detached(priority: .utility) {
      for item in snapshot {
        if let cg = eng.makeThumbnail(from: item.url, maxDimension: 260) {
          await MainActor.run {
            self.thumbnails[item.id] = cg
          }
        }
      }
    }
  }

  public func refreshGridPreview(for item: PhotoItem) {
    let eng = engine
    Task.detached(priority: .utility) {
      if let rendered = try? eng.renderPreview(url: item.url, params: item.params, maxDimension: 420) {
        await MainActor.run {
          self.gridPreviews[item.id] = rendered.after
        }
      }
    }
  }

  // MARK: - Selection & Editing

  public func select(_ id: String) {
    guard selectedID != id else { return }
    selectedID = id
    scheduleRender()
  }

  public func stepSelection(_ delta: Int) {
    let list = filteredItems
    guard !list.isEmpty else { return }
    guard let cur = selectedID, let idx = list.firstIndex(where: { $0.id == cur }) else {
      select(list[0].id)
      return
    }
    let next = max(0, min(list.count - 1, idx + delta))
    select(list[next].id)
  }

  public func updateSelectedParams(recordUndo: Bool = true, _ mutate: (inout GradeParameters) -> Void) {
    guard let idx = selectedIndex else { return }
    let id = items[idx].id
    let before = items[idx].params
    mutate(&items[idx].params)
    guard items[idx].params != before else { return }
    if recordUndo {
      undoStack[id, default: []].append(before)
      if undoStack[id]!.count > 40 { undoStack[id]!.removeFirst() }
      redoStack[id] = []
    }
    dragCache.removeValue(forKey: id)
    scheduleRender()
  }

  public func applyLook(_ look: LookPreset) {
    updateSelectedParams { current in
      current = look.defaultParameters(keeping: current)
    }
  }

  public func resetCurrentGrade() {
    updateSelectedParams { current in
      current = LookPreset.editorial.defaultParameters(keeping: current)
      current.exposureEV = 0
      current.contrast = 0
      current.highlights = 0
      current.shadows = 0
      current.temperature = 0
      current.tint = 0
      current.saturation = 0
      current.vibrance = 0
      current.clarity = 0
      current.fade = 0
      current.grain = 0
      current.vignette = 0
      current.lutIntensity = 0
      current.customLUTPath = nil
    }
    showToast("Reset grade")
  }

  public func undo() {
    guard let idx = selectedIndex else { return }
    let id = items[idx].id
    guard let prev = undoStack[id]?.popLast() else { return }
    redoStack[id, default: []].append(items[idx].params)
    items[idx].params = prev
    scheduleRender()
  }

  public func redo() {
    guard let idx = selectedIndex else { return }
    let id = items[idx].id
    guard let next = redoStack[id]?.popLast() else { return }
    undoStack[id, default: []].append(items[idx].params)
    items[idx].params = next
    scheduleRender()
  }

  public func copyGrade() {
    guard let item = selectedItem else { return }
    copiedGrade = item.params
    showToast("Copied grade (\(item.params.look.label))")
  }

  public func pasteGrade() {
    guard let grade = copiedGrade else {
      showToast("Copy a grade first (⌘⌥C)")
      return
    }
    updateSelectedParams { p in
      p = p.applyingGrade(from: grade)
    }
    showToast("Pasted grade")
  }

  public func pasteGradeToPicks() {
    guard let grade = copiedGrade else {
      showToast("Copy a grade first (⌘⌥C)")
      return
    }
    var count = 0
    for i in items.indices where items[i].flag == .pick {
      items[i].params = items[i].params.applyingGrade(from: grade)
      dragCache.removeValue(forKey: items[i].id)
      count += 1
    }
    scheduleRender()
    showToast("Applied grade to \(count) pick\(count == 1 ? "" : "s")")
  }

  // MARK: - Culling & Carousel Tagging

  public func setFlag(_ flag: CullFlag, advance: Bool = true) {
    guard let idx = selectedIndex else { return }
    items[idx].flag = flag
    if advance { stepSelection(1) }
  }

  public func toggleCarousel(_ number: Int) {
    guard let idx = selectedIndex else { return }
    if items[idx].carousel == number {
      items[idx].carousel = nil
      showToast("Removed from Carousel \(number)")
    } else {
      items[idx].carousel = number
      if items[idx].flag == .none { items[idx].flag = .pick }
      showToast("Added to Carousel \(number)")
    }
  }

  // MARK: - Live Metal Preview

  public func scheduleRender() {
    renderTask?.cancel()
    guard let item = selectedItem else { return }
    let eng = engine
    let targetID = item.id
    let url = item.url
    let params = item.params

    isRendering = true
    renderTask = Task {
      try? await Task.sleep(for: .milliseconds(35))
      if Task.isCancelled { return }
      do {
        let result = try await Task.detached(priority: .userInitiated) {
          try eng.renderPreview(url: url, params: params, maxDimension: 1200)
        }.value
        if Task.isCancelled || self.selectedID != targetID { return }
        self.previewAfter = result.after
        self.previewBefore = result.before
        self.previewOutputSize = result.outputSize
        self.histogram = result.histogram
        self.gridPreviews[targetID] = result.after
      } catch {
        if !Task.isCancelled {
          self.showToast("Preview error: \(error.localizedDescription)")
        }
      }
      if self.selectedID == targetID {
        self.isRendering = false
      }
    }
  }

  // MARK: - Export, Drag-Out & Recipe Save

  public func exportCurrent() {
    guard let idx = selectedIndex else { return }
    let item = items[idx]
    let outDir = exportDirectory ?? item.url.deletingLastPathComponent().appendingPathComponent("Social_Exports")
    let outName = item.outputName ?? "\(item.url.deletingPathExtension().lastPathComponent)_\(item.params.platform.rawValue)_\(item.params.look.rawValue).jpg"
    let destURL = item.outputFolder.map { outDir.appendingPathComponent($0).appendingPathComponent(outName) } ?? outDir.appendingPathComponent(outName)
    let eng = engine
    isExporting = true
    Task {
      do {
        let info = try await Task.detached(priority: .userInitiated) {
          try eng.exportPhoto(url: item.url, params: item.params, to: destURL)
        }.value
        self.items[idx].isExported = true
        self.dragCache[item.id] = destURL
        try? self.saveRecipeSilently()
        self.showToast("Exported \(outName) (\(info.width)×\(info.height), \(info.bytes / 1000) KB)")
      } catch {
        self.showToast("Export failed: \(error.localizedDescription)")
      }
      self.isExporting = false
    }
  }

  public func exportBatch() {
    let targets = items.filter { $0.flag == .pick }
    let list = targets.isEmpty ? filteredItems : targets
    guard !list.isEmpty else { return }
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = "Export \(list.count) Photos Here"
    panel.directoryURL = exportDirectory
    guard panel.runModal() == .OK, let outDir = panel.url else { return }
    exportDirectory = outDir
    activeRecipeURL = outDir.appendingPathComponent("recipe.json")

    let eng = engine
    isExporting = true
    exportProgress = 0
    Task {
      var done = 0
      var failed = 0
      for item in list {
        let outName = item.outputName ?? "\(item.url.deletingPathExtension().lastPathComponent)_\(item.params.platform.rawValue)_\(item.params.look.rawValue).jpg"
        let folder = item.outputFolder ?? item.carousel.map { "Carousel_\(String(format: "%02d", $0))" }
        let dest = folder.map { outDir.appendingPathComponent($0).appendingPathComponent(outName) } ?? outDir.appendingPathComponent(outName)
        do {
          _ = try await Task.detached(priority: .userInitiated) {
            try eng.exportPhoto(url: item.url, params: item.params, to: dest)
          }.value
          if let idx = self.items.firstIndex(where: { $0.id == item.id }) {
            self.items[idx].isExported = true
            self.dragCache[item.id] = dest
          }
        } catch {
          failed += 1
        }
        done += 1
        self.exportProgress = Double(done) / Double(list.count)
      }
      try? self.saveRecipeSilently()
      self.isExporting = false
      self.exportProgress = nil
      self.showToast(failed == 0 ? "Exported \(done) photos to \(outDir.lastPathComponent)" : "Exported \(done - failed)/\(done) (\(failed) failed)")
      NSWorkspace.shared.open(outDir)
    }
  }

  public func makeShareFileURL(for item: PhotoItem) -> URL? {
    if let cached = dragCache[item.id], FileManager.default.fileExists(atPath: cached.path) {
      return cached
    }
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("SocialDarkroomShare")
    let outName = "\(item.url.deletingPathExtension().lastPathComponent)_\(item.params.platform.rawValue).jpg"
    let dest = tmpDir.appendingPathComponent(outName)
    if (try? engine.exportPhoto(url: item.url, params: item.params, to: dest)) != nil {
      dragCache[item.id] = dest
      return dest
    }
    return nil
  }

  public func saveRecipePanel() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "recipe.json"
    panel.directoryURL = exportDirectory
    if panel.runModal() == .OK, let url = panel.url {
      do {
        try RecipeBridge.saveRecipe(items: items, to: url)
        activeRecipeURL = url
        showToast("Saved \(url.lastPathComponent) (\(items.count) items)")
      } catch {
        showToast("Save recipe failed: \(error.localizedDescription)")
      }
    }
  }

  private func saveRecipeSilently() throws {
    guard let url = activeRecipeURL else { return }
    try RecipeBridge.saveRecipe(items: items, to: url)
  }

  public func bakeCubeLUTPanel() {
    guard let item = selectedItem else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .data]
    panel.nameFieldStringValue = "Custom_\(item.params.look.rawValue).cube"
    panel.prompt = "Bake 33-pt .cube"
    panel.message = "Export a 33-point .cube LUT ready for Lumix S5 II Real-Time LUT or DaVinci Resolve (color/tone only)."
    if panel.runModal() == .OK, let url = panel.url {
      do {
        let title = url.deletingPathExtension().lastPathComponent
        try engine.bakeCubeLUT(params: item.params, title: title, to: url, dimension: 33)
        showToast("Baked 33-pt LUT: \(url.lastPathComponent)")
      } catch {
        showToast("LUT bake failed: \(error.localizedDescription)")
      }
    }
  }

  public func showToast(_ msg: String) {
    statusToast = msg
    toastTask?.cancel()
    toastTask = Task {
      try? await Task.sleep(for: .seconds(3.0))
      if !Task.isCancelled { self.statusToast = nil }
    }
  }
}
