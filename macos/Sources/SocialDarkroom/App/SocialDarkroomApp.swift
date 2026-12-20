import AppKit
import SwiftUI

@MainActor
final class AppInputMonitor {
  private var keyMonitor: Any?
  private var scrollMonitor: Any?
  private var resignObserver: NSObjectProtocol?
  private var swipeAccumX: CGFloat = 0
  private var swipeConsumed = false
  private var swipeTracking = false

  func install(store: DarkroomStore) {
    uninstall()

    resignObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.didResignKeyNotification,
      object: nil,
      queue: .main
    ) { [weak store] _ in
      MainActor.assumeIsolated {
        store?.holdOriginal = false
      }
    }

    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak store] event in
      guard let store else { return event }
      if event.window !== NSApp.keyWindow { return event }
      if NSApp.modalWindow != nil { return event }
      if store.showSaveTemplateSheet { return event }

      if let responder = NSApp.keyWindow?.firstResponder {
        if responder is NSTextView || responder is NSTextField {
          return event
        }
      }

      // Escape exits cheatsheet, reframe mode, or loupe zoom.
      if event.type == .keyDown && event.keyCode == 53 {
        if store.showShortcutsSheet {
          store.showShortcutsSheet = false
          return nil
        }
        if store.isReframeMode {
          store.isReframeMode = false
          return nil
        }
        if store.zoomScale > 1.01 {
          store.resetZoom()
          return nil
        }
        return event
      }

      if store.showShortcutsSheet { return event }

      // Spacebar: hold for original preview (only in darkroom view).
      if event.keyCode == 49 && store.workspaceMode == .darkroom && event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
        let down = (event.type == .keyDown)
        if store.holdOriginal != down {
          store.holdOriginal = down
        }
        return nil
      }

      guard event.type == .keyDown else { return event }

      let bare = event.modifierFlags.intersection([.command, .option, .control]).isEmpty
      guard bare else { return event }

      // Bare single-letter shortcuts routed here so TextFields never lose keystrokes.
      if let chars = event.charactersIgnoringModifiers?.lowercased(), chars.count == 1 {
        switch chars {
        case "p": store.setFlag(.pick); return nil
        case "x": store.setFlag(.reject); return nil
        case "u": store.setFlag(.none, advance: false); return nil
        case "1": store.toggleCarousel(1); return nil
        case "2": store.toggleCarousel(2); return nil
        case "3": store.toggleCarousel(3); return nil
        case "4": store.toggleCarousel(4); return nil
        case "a": store.autoEnhanceSelected(); return nil
        case "z": store.toggleLoupeZoom(); return nil
        case "\\": store.showSplitCompare.toggle(); return nil
        case "g": store.showSafeZone.toggle(); return nil
        case "c": store.isReframeMode.toggle(); return nil
        case "[": store.cycleLook(-1); return nil
        case "]": store.cycleLook(1); return nil
        default: break
        }
      }

      // Return key opens selected grid/carousel item in Darkroom.
      if event.keyCode == 36 || event.keyCode == 76 {
        if store.workspaceMode == .grid {
          if store.selectedItem != nil {
            store.workspaceMode = .darkroom
            return nil
          }
        } else if store.workspaceMode == .carousel {
          let deck = store.carouselItems(store.activeCarouselDeck)
          if !deck.isEmpty {
            let idx = min(max(store.activeCarouselSlideIndex, 0), deck.count - 1)
            store.select(deck[idx].id)
            store.workspaceMode = .darkroom
            return nil
          }
        }
      }

      // Let focused native sliders keep arrow key adjustment.
      let sliderFocused = (NSApp.keyWindow?.firstResponder is NSSlider)
      if !sliderFocused {
        switch event.keyCode {
        case 123: // Left
          switch store.workspaceMode {
          case .darkroom:
            if store.isReframeMode { store.nudgeCrop(dx: -0.04, dy: 0) } else { store.stepSelection(-1) }
          case .carousel:
            store.stepCarouselSlide(-1)
          case .grid:
            let picks = store.items.filter { $0.flag == .pick }
            let list = picks.isEmpty ? store.filteredItems : picks
            store.stepGridSelection(rowDelta: 0, colDelta: -1, items: list)
          }
          return nil
        case 124: // Right
          switch store.workspaceMode {
          case .darkroom:
            if store.isReframeMode { store.nudgeCrop(dx: 0.04, dy: 0) } else { store.stepSelection(1) }
          case .carousel:
            store.stepCarouselSlide(1)
          case .grid:
            let picks = store.items.filter { $0.flag == .pick }
            let list = picks.isEmpty ? store.filteredItems : picks
            store.stepGridSelection(rowDelta: 0, colDelta: 1, items: list)
          }
          return nil
        case 125: // Down
          switch store.workspaceMode {
          case .darkroom:
            if store.isReframeMode { store.nudgeCrop(dx: 0, dy: 0.04) } else { store.stepSelection(1) }
          case .grid:
            let picks = store.items.filter { $0.flag == .pick }
            let list = picks.isEmpty ? store.filteredItems : picks
            store.stepGridSelection(rowDelta: 1, colDelta: 0, items: list)
          case .carousel:
            return event
          }
          return nil
        case 126: // Up
          switch store.workspaceMode {
          case .darkroom:
            if store.isReframeMode { store.nudgeCrop(dx: 0, dy: -0.04) } else { store.stepSelection(-1) }
          case .grid:
            let picks = store.items.filter { $0.flag == .pick }
            let list = picks.isEmpty ? store.filteredItems : picks
            store.stepGridSelection(rowDelta: -1, colDelta: 0, items: list)
          case .carousel:
            return event
          }
          return nil
        default:
          break
        }
      }

      return event
    }

    // Trackpad two-finger horizontal swipe navigation over the center canvas / carousel.
    scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak store] event in
      guard let self, let store else { return event }
      guard event.hasPreciseScrollingDeltas,
            event.window === NSApp.keyWindow,
            NSApp.modalWindow == nil,
            !store.showShortcutsSheet,
            !store.showSaveTemplateSheet else {
        return event
      }

      let canSwipeDarkroom = (store.workspaceMode == .darkroom && store.zoomScale <= 1.01 && !store.isReframeMode && !store.showSplitCompare)
      let canSwipeCarousel = (store.workspaceMode == .carousel)
      guard canSwipeDarkroom || canSwipeCarousel else { return event }

      if let win = event.window, let content = win.contentView {
        let loc = content.convert(event.locationInWindow, from: nil)
        let leftEdge: CGFloat = 210
        let rightEdge = content.bounds.width - (store.showInspector ? 310 : 0)
        if loc.x < leftEdge || loc.x > rightEdge {
          return event
        }
      }

      if event.phase == .began {
        self.swipeAccumX = 0
        self.swipeConsumed = false
        self.swipeTracking = true
      } else if event.phase == .ended || event.phase == .cancelled {
        self.swipeAccumX = 0
        self.swipeConsumed = false
        self.swipeTracking = false
        return event
      }

      guard self.swipeTracking, !self.swipeConsumed else { return event }
      let dx = event.scrollingDeltaX
      let dy = event.scrollingDeltaY
      if abs(dx) > abs(dy) * 1.6 {
        self.swipeAccumX += dx
        let threshold: CGFloat = 45
        if abs(self.swipeAccumX) >= threshold {
          self.swipeConsumed = true
          let delta = self.swipeAccumX < 0 ? 1 : -1
          if store.workspaceMode == .carousel {
            store.stepCarouselSlide(delta)
          } else {
            store.stepSelection(delta)
          }
          return nil
        }
      }
      return event
    }
  }

  func uninstall() {
    if let keyMonitor {
      NSEvent.removeMonitor(keyMonitor)
      self.keyMonitor = nil
    }
    if let scrollMonitor {
      NSEvent.removeMonitor(scrollMonitor)
      self.scrollMonitor = nil
    }
    if let resignObserver {
      NotificationCenter.default.removeObserver(resignObserver)
      self.resignObserver = nil
    }
  }
}

private struct AppAboutCommands: Commands {
  @Environment(\.openWindow) private var openWindow

  var body: some Commands {
    CommandGroup(replacing: .appInfo) {
      Button("About Social Darkroom") {
        openWindow(id: "about")
      }
    }
  }
}

@main
struct SocialDarkroomApp: App {
  @State private var store = DarkroomStore()
  @State private var inputMonitor = AppInputMonitor()

  init() {
    let args = CommandLine.arguments
    if let idx = args.firstIndex(of: "--self-test"), idx + 2 < args.count {
      let inputURL = URL(fileURLWithPath: args[idx + 1])
      let outDir = URL(fileURLWithPath: args[idx + 2])
      Self.runSelfTest(inputURL: inputURL, outDir: outDir)
      exit(0)
    }
  }

  var body: some Scene {
    WindowGroup {
      MainWorkspaceView(store: store)
        .onAppear {
          let target = RecipeBridge.parseCLIArgs(CommandLine.arguments)
          if let recipe = target.recipe {
            store.loadRecipe(recipe)
          } else if let folder = target.folder {
            store.loadFolder(folder)
          }
          inputMonitor.install(store: store)
        }
        .onDisappear {
          inputMonitor.uninstall()
        }
        .onOpenURL { url in
          store.handleIncomingURL(url)
        }
    }
    .defaultSize(width: 1320, height: 840)
    .handlesExternalEvents(matching: Set(["*"]))
    .commands {
      AppAboutCommands()

      CommandGroup(replacing: .newItem) {
        Button("Open Folder…") { store.openFolderPanel() }
          .keyboardShortcut("o", modifiers: .command)
        Button("Open Pictures Folder") { store.openPicturesFolder() }
          .keyboardShortcut("p", modifiers: [.command, .shift])
        Button("Open AI Recipe…") { store.openRecipePanel() }
          .keyboardShortcut("o", modifiers: [.command, .shift])
        if !store.recentFolders.isEmpty {
          Menu("Open Recent") {
            ForEach(store.recentFolders, id: \.path) { folder in
              Button(folder.lastPathComponent) {
                store.loadFolder(folder)
              }
            }
          }
        }
        Button("Save Recipe JSON…") { store.saveRecipePanel() }
          .keyboardShortcut("s", modifiers: .command)
        Divider()
        Button("Export Current Photo") { store.exportCurrent() }
          .keyboardShortcut("e", modifiers: .command)
          .disabled(store.selectedItem == nil || store.isExporting)
        Button("Export Picks / Batch…") { store.exportBatch() }
          .keyboardShortcut("e", modifiers: [.command, .shift])
          .disabled(store.items.isEmpty || store.isExporting)
        Button("Reveal Last Export in Finder") { store.revealLastExport() }
          .disabled(store.lastExportedURL == nil)
      }

      CommandGroup(replacing: .undoRedo) {
        Button("Undo Grade") { store.undo() }
          .keyboardShortcut("z", modifiers: .command)
          .disabled(!store.canUndo)
        Button("Redo Grade") { store.redo() }
          .keyboardShortcut("z", modifiers: [.command, .shift])
          .disabled(!store.canRedo)
        Divider()
        Button("Copy Graded Image") { store.copyGradedImageToClipboard() }
          .keyboardShortcut("c", modifiers: [.command, .shift])
          .disabled(store.selectedItem == nil || store.isExporting)
        Button("Copy Grade") { store.copyGrade() }
          .keyboardShortcut("c", modifiers: [.command, .option])
          .disabled(store.selectedItem == nil)
        Button("Paste Grade") { store.pasteGrade() }
          .keyboardShortcut("v", modifiers: [.command, .option])
          .disabled(store.selectedItem == nil || store.copiedGrade == nil)
        Button("Paste Grade to All Picks") { store.pasteGradeToPicks() }
          .keyboardShortcut("v", modifiers: [.command, .option, .shift])
          .disabled(store.copiedGrade == nil || store.picksCount == 0)
        Button("Reset Grade") { store.resetCurrentGrade() }
          .keyboardShortcut("r", modifiers: [.command, .shift])
          .disabled(store.selectedItem == nil)
        Divider()
        Button("Search Photos…") { store.focusSearchTrigger += 1 }
          .keyboardShortcut("f", modifiers: .command)
      }

      CommandMenu("Cull") {
        Button("Pick (P)") { store.setFlag(.pick) }
        Button("Reject (X)") { store.setFlag(.reject) }
        Button("Clear Flag (U)") { store.setFlag(.none, advance: false) }
        Divider()
        ForEach(1...4, id: \.self) { n in
          Button("Toggle Carousel \(n) (\(n))") { store.toggleCarousel(n) }
        }
      }

      CommandMenu("Darkroom") {
        Button("Darkroom View") { store.workspaceMode = .darkroom }
          .keyboardShortcut("1", modifiers: .command)
        Button("IG 3:4 Grid Simulator") { store.workspaceMode = .grid }
          .keyboardShortcut("2", modifiers: .command)
        Button("Carousel Simulator") { store.workspaceMode = .carousel }
          .keyboardShortcut("3", modifiers: .command)
        Divider()
        Button("Auto Enhance (A)") { store.autoEnhanceSelected() }
          .disabled(store.selectedItem == nil)
        Button("Rotate Left 90°") { store.rotateSelected(clockwise: false) }
          .keyboardShortcut("[", modifiers: .command)
          .disabled(store.selectedItem == nil)
        Button("Rotate Right 90°") { store.rotateSelected(clockwise: true) }
          .keyboardShortcut("]", modifiers: .command)
          .disabled(store.selectedItem == nil)
        Divider()
        Menu("Templates") {
          ForEach(store.allTemplates) { tpl in
            Button(tpl.name) {
              store.applyTemplate(tpl)
            }
          }
          Divider()
          Button("Save Current as Template…") {
            store.showSaveTemplateSheet = true
          }
          .disabled(store.selectedItem == nil)
        }
        Divider()
        Button("Zoom In") { store.zoomIn() }
          .keyboardShortcut("=", modifiers: .command)
        Button("Zoom Out") { store.zoomOut() }
          .keyboardShortcut("-", modifiers: .command)
        Button("Zoom to Fit") { store.resetZoom() }
          .keyboardShortcut("0", modifiers: .command)
        Button("Toggle 200% Loupe (Z)") { store.toggleLoupeZoom() }
        Divider()
        Button("Before / After Split (\\)") { store.showSplitCompare.toggle() }
        Button("Safe Zone Guide (G)") { store.showSafeZone.toggle() }
        Button("Reframe Crop (C)") { store.isReframeMode.toggle() }
        Button("Toggle Inspector") { store.showInspector.toggle() }
          .keyboardShortcut("i", modifiers: .command)
        Divider()
        Button("Previous Look ([)") { store.cycleLook(-1) }
        Button("Next Look (])") { store.cycleLook(1) }
        Divider()
        Button("Keyboard & Touch Guide…") { store.showShortcutsSheet = true }
          .keyboardShortcut("/", modifiers: .command)
      }

      CommandMenu("LUT") {
        Button("Load Custom .cube LUT…") { store.openCustomLUTPanel() }
          .keyboardShortcut("l", modifiers: [.command, .shift])
        Button("Bake 33-pt .cube LUT for Camera…") { store.bakeCubeLUTPanel() }
          .keyboardShortcut("b", modifiers: [.command, .shift])
      }
    }

    Window("About Social Darkroom", id: "about") {
      AboutSocialDarkroomView()
        .preferredColorScheme(.dark)
    }
    .windowResizability(.contentSize)
    .windowStyle(.titleBar)
  }

  private static func runSelfTest(inputURL: URL, outDir: URL) {
    do {
      let engine = DarkroomEngine()
      var p1 = LookPreset.portra400.defaultParameters()
      p1.platform = .igFeed
      let out1 = outDir.appendingPathComponent("test_ig_feed_portra400.jpg")
      let r1 = try engine.exportPhoto(url: inputURL, params: p1, to: out1)
      print("SELF-TEST ig-feed: \(r1.width)x\(r1.height) \(r1.bytes / 1000) KB -> \(out1.path)")

      var p2 = LookPreset.moodyAmber.defaultParameters()
      p2.platform = .whatsappHD
      let out2 = outDir.appendingPathComponent("test_whatsapp_hd.jpg")
      let r2 = try engine.exportPhoto(url: inputURL, params: p2, to: out2)
      print("SELF-TEST whatsapp-hd: \(r2.width)x\(r2.height) \(r2.bytes / 1000) KB -> \(out2.path)")
      assert(r2.bytes <= 1_450_000, "whatsapp-hd exceeded 1.45 MB")

      let preview = try engine.renderPreview(url: inputURL, params: p1, maxDimension: 900)
      let nonZeroBins = preview.histogram.luma.filter { $0 > 0.01 }.count
      let midtoneBins = preview.histogram.luma[8..<56].filter { $0 > 0.01 }.count
      print("SELF-TEST histogram: \(nonZeroBins)/64 non-zero bins, \(midtoneBins)/48 midtone bins")
      assert(midtoneBins >= 10, "Histogram looks flat/degenerate: \(midtoneBins) midtone bins")

      let exif = engine.readEXIF(from: inputURL)
      print("SELF-TEST EXIF: \(exif.summaryLine)")

      let autoParams = try engine.computeAutoEnhance(url: inputURL, base: LookPreset.editorial.defaultParameters())
      print("SELF-TEST auto-enhance: EV=\(autoParams.exposureEV) C=\(autoParams.contrast) H=\(autoParams.highlights) S=\(autoParams.shadows) Temp=\(autoParams.temperature)")

      var rotParams = LookPreset.editorial.defaultParameters()
      rotParams.platform = .fbAlbum
      rotParams.rotationQuarterTurns = 1
      let rotData = try engine.exportJPEGData(url: inputURL, params: rotParams)
      let uprightParams = rotParams
      var up0 = uprightParams; up0.rotationQuarterTurns = 0
      let upData = try engine.exportJPEGData(url: inputURL, params: up0)
      print("SELF-TEST rotate-90: upright=\(upData.width)x\(upData.height) rotated=\(rotData.width)x\(rotData.height)")
      assert(rotData.width == upData.height && rotData.height == upData.width, "Rotation did not swap dimensions")

      var strParams = up0
      strParams.straightenDegrees = 5.0
      let strData = try engine.exportJPEGData(url: inputURL, params: strParams)
      print("SELF-TEST straighten-5deg: \(strData.width)x\(strData.height) \(strData.data.count / 1000) KB")
      assert(strData.data.count > 10_000, "Straightened export too small")

      assert(TemplatePreset.builtIn.count >= 8, "Expected >=8 built-in templates")
      let tplURL = outDir.appendingPathComponent("test_templates.json")
      let customTpl = TemplatePreset(id: "t1", name: "Test", subtitle: "Sub", symbol: "star", isBuiltIn: false, params: p1)
      try TemplateLibrary.saveCustom([customTpl], to: tplURL)
      let loadedTpls = TemplateLibrary.loadCustom(from: tplURL)
      assert(loadedTpls.count == 1 && loadedTpls[0].name == "Test", "Template roundtrip failed")
      print("SELF-TEST templates: \(TemplatePreset.builtIn.count) built-in + custom roundtrip OK")

      let lutURL = outDir.appendingPathComponent("test_baked_33.cube")
      try engine.bakeCubeLUT(params: p1, title: "TestPortraBaked", to: lutURL, dimension: 33)
      let lutText = try String(contentsOf: lutURL, encoding: .utf8)
      let rowCount = lutText.split(separator: "\n").filter { line in
        line.first?.isNumber == true
      }.count
      print("SELF-TEST baked .cube: \(rowCount) rows (expected \(33*33*33)) -> \(lutURL.path)")
      assert(rowCount == 33 * 33 * 33, "Unexpected LUT row count: \(rowCount)")

      let recipeURL = outDir.appendingPathComponent("test_recipe.json")
      let item = PhotoItem(url: inputURL, params: strParams, flag: .pick, carousel: 1)
      try RecipeBridge.saveRecipe(items: [item], to: recipeURL)
      let loaded = try RecipeBridge.loadRecipe(from: recipeURL)
      assert(loaded.count == 1 && loaded[0].params.straightenDegrees == 5.0 && loaded[0].flag == .pick)
      print("SELF-TEST recipe roundtrip: OK")
    } catch {
      fputs("SELF-TEST FAILED: \(error)\n", stderr)
      exit(1)
    }
  }
}
