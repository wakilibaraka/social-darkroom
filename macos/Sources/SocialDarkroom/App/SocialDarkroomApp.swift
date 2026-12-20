import AppKit
import SwiftUI

@main
struct SocialDarkroomApp: App {
  @State private var store = DarkroomStore()

  init() {
    // Headless programmatic self-test mode:
    //   SocialDarkroom --self-test <input_photo> <output_dir>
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
          installKeyMonitor()
        }
        .onOpenURL { url in
          store.handleIncomingURL(url)
        }
    }
    .commands {
      CommandGroup(replacing: .newItem) {
        Button("Open Folder…") { store.openFolderPanel() }
          .keyboardShortcut("o", modifiers: .command)
        Button("Open AI Recipe…") { store.openRecipePanel() }
          .keyboardShortcut("o", modifiers: [.command, .shift])
        Button("Save Recipe JSON…") { store.saveRecipePanel() }
          .keyboardShortcut("s", modifiers: .command)
        Divider()
        Button("Export Current Photo") { store.exportCurrent() }
          .keyboardShortcut("e", modifiers: .command)
        Button("Export Picks / Batch…") { store.exportBatch() }
          .keyboardShortcut("e", modifiers: [.command, .shift])
      }

      CommandGroup(after: .undoRedo) {
        Button("Undo Grade") { store.undo() }
          .keyboardShortcut("z", modifiers: .command)
        Button("Redo Grade") { store.redo() }
          .keyboardShortcut("z", modifiers: [.command, .shift])
        Divider()
        Button("Copy Grade") { store.copyGrade() }
          .keyboardShortcut("c", modifiers: [.command, .option])
        Button("Paste Grade") { store.pasteGrade() }
          .keyboardShortcut("v", modifiers: [.command, .option])
        Button("Paste Grade to All Picks") { store.pasteGradeToPicks() }
          .keyboardShortcut("v", modifiers: [.command, .option, .shift])
      }

      CommandMenu("Cull") {
        Button("Pick") { store.setFlag(.pick) }
          .keyboardShortcut("p", modifiers: [])
        Button("Reject") { store.setFlag(.reject) }
          .keyboardShortcut("x", modifiers: [])
        Button("Clear Flag") { store.setFlag(.none, advance: false) }
          .keyboardShortcut("u", modifiers: [])
        Divider()
        ForEach(1...4, id: \.self) { n in
          Button("Toggle Carousel \(n)") { store.toggleCarousel(n) }
            .keyboardShortcut(KeyEquivalent(Character("\(n)")), modifiers: [])
        }
      }

      CommandMenu("Darkroom") {
        Button("Before / After Split") { store.showSplitCompare.toggle() }
          .keyboardShortcut("\\", modifiers: [])
        Button("Safe Zone Guide") { store.showSafeZone.toggle() }
          .keyboardShortcut("g", modifiers: [])
        Button("Toggle Inspector") { store.showInspector.toggle() }
          .keyboardShortcut("i", modifiers: .command)
        Divider()
        Button("Darkroom View") { store.workspaceMode = .darkroom }
        Button("IG 3:4 Grid Simulator") { store.workspaceMode = .grid }
        Button("Carousel Simulator") { store.workspaceMode = .carousel }
      }

      CommandMenu("LUT") {
        Button("Load Custom .cube LUT…") { store.openCustomLUTPanel() }
          .keyboardShortcut("l", modifiers: [.command, .shift])
        Button("Bake 33-pt .cube LUT for Camera…") { store.bakeCubeLUTPanel() }
          .keyboardShortcut("b", modifiers: [.command, .shift])
      }
    }
  }

  private func installKeyMonitor() {
    NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
      if let responder = NSApp.keyWindow?.firstResponder, responder is NSTextView {
        return event
      }
      if event.keyCode == 49 { // Spacebar: hold for original
        let down = (event.type == .keyDown)
        if store.holdOriginal != down {
          store.holdOriginal = down
        }
        return nil
      }
      if event.type == .keyDown && event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
        if event.keyCode == 123 { store.stepSelection(-1); return nil } // Left
        if event.keyCode == 124 { store.stepSelection(1); return nil }  // Right
      }
      return event
    }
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

      let lutURL = outDir.appendingPathComponent("test_baked_33.cube")
      try engine.bakeCubeLUT(params: p1, title: "TestPortraBaked", to: lutURL, dimension: 33)
      let lutText = try String(contentsOf: lutURL, encoding: .utf8)
      let rowCount = lutText.split(separator: "\n").filter { line in
        line.first?.isNumber == true
      }.count
      print("SELF-TEST baked .cube: \(rowCount) rows (expected \(33*33*33)) -> \(lutURL.path)")
      assert(rowCount == 33 * 33 * 33, "Unexpected LUT row count: \(rowCount)")

      let recipeURL = outDir.appendingPathComponent("test_recipe.json")
      let item = PhotoItem(url: inputURL, params: p1, flag: .pick, carousel: 1)
      try RecipeBridge.saveRecipe(items: [item], to: recipeURL)
      let loaded = try RecipeBridge.loadRecipe(from: recipeURL)
      assert(loaded.count == 1 && loaded[0].params.look == .portra400 && loaded[0].flag == .pick)
      print("SELF-TEST recipe roundtrip: OK")
    } catch {
      fputs("SELF-TEST FAILED: \(error)\n", stderr)
      exit(1)
    }
  }
}
