// Built only for CI. Uses the production Browser view with deterministic local fixtures.
// The mock USB library is linked instead of libmtp. Never capture the desktop.
import AppKit
import SwiftUI

@main struct WindowCheck {
  @MainActor static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try checkCopies()
    for (skin, chinese) in Skin.allCases.map({ ($0, true) }) + [(Skin.rose, false)] {
      let state = Workspace()
      state.model = "Pixel 9 Pro"
      state.stores = [
        Storage(id: 9, name: "内部共享存储空间", free: 102_400_000_000, capacity: 256_000_000_000)
      ]
      state.sid = 9
      let now: UInt64 = 1_797_443_400
      let names = ["Download", "DCIM", "Movies", "Pictures", "Documents", "Music", "Android"]
      let top = names.enumerated().map { index, name in
        Entry(id: UInt32(index + 1), name: name, size: 0, modified: now, folder: true)
      }
      state.shortcuts = Workspace.favoriteFolders(in: top)
      precondition(
        state.shortcuts.map(\.name) == [
          "DCIM", "Download", "Pictures", "Movies", "Music", "Documents",
        ])
      state.path = [top[1]]
      state.rows = [
        Entry(id: 11, name: "Camera", size: 0, modified: now, folder: true),
        Entry(id: 12, name: "Screenshots", size: 0, modified: now - 43200, folder: true),
        Entry(id: 13, name: "视频剪辑", size: 0, modified: now - 124800, folder: true),
        Entry(
          id: 14, name: "IMG_20261216_164252.jpg", size: 6_800_000, modified: now - 2040,
          folder: false),
        Entry(
          id: 15, name: "VID_20261216_172348.mp4", size: 3_120_000_000, modified: now - 60,
          folder: false),
        Entry(id: 16, name: "山谷 · 日落.jpg", size: 8_300_000, modified: now - 223300, folder: false),
        Entry(id: 17, name: "周末露营.mp4", size: 1_250_000_000, modified: now - 321000, folder: false),
      ]
      let cameraRows = state.rows
      state.query = "mp4"
      precondition(state.visible.map(\.id) == [15, 17])
      state.query = ""
      state.busy = .download
      state.sample = Sample(
        name: state.rows[4].name, index: 2, count: 3, sent: 3_840_000_000, total: 6_000_000_000,
        speed: 48_000_000, eta: 45)
      let settings = UserDefaults(suiteName: "test.transtoany.\(chinese).\(skin.rawValue)")!
      settings.set(false, forKey: "geek")
      settings.set(false, forKey: "macIcons")
      settings.set(true, forKey: "phoneIcons")
      settings.set(skin.rawValue, forKey: "appearance")
      settings.set(chinese, forKey: "chinese")
      settings.set("/Users/Shared/Downloads", forKey: "destination")
      let view = Browser(w: state).defaultAppStorage(settings).frame(width: 1130, height: 740)
      let host = NSHostingView(rootView: view)
      let rect = NSRect(x: 0, y: 0, width: 1130, height: 740)
      let window = NSWindow(
        contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.appearance = NSAppearance(named: skin == .monochrome ? .darkAqua : .aqua)
      window.contentView = host
      window.orderFrontRegardless()
      RunLoop.main.run(until: Date().addingTimeInterval(0.75))
      host.layoutSubtreeIfNeeded()
      host.displayIfNeeded()
      guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
        fatalError("Missing rendered surface")
      }
      host.cacheDisplay(in: host.bounds, to: bitmap)
      guard let data = bitmap.representation(using: .png, properties: [:]), data.count > 15000
      else { fatalError("Empty view") }
      let suffix = chinese ? skin.rawValue : "en"
      try data.write(to: directory.appendingPathComponent("transtoany-\(suffix).png"))
      print("Window check passed", suffix, bitmap.pixelsWide, bitmap.pixelsHigh)
      state.busy = nil
      state.selected = [15]
      func capture(_ name: String) throws -> Data {
        RunLoop.main.run(until: Date().addingTimeInterval(0.38))
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = bitmap.representation(using: .png, properties: [:])!
        try png.write(to: directory.appendingPathComponent("transtoany-\(name).png"))
        return png
      }
      if chinese {
        let browse = try capture("browse-\(suffix)")
        state.panel = .trail
        let pathMenu = try capture("trail-\(suffix)")
        precondition(pathMenu != browse)
        state.panel = .themes
        let themes = try capture("themes-\(suffix)")
        precondition(themes != pathMenu && themes != browse)
        state.dismiss()
        state.present(.remove, entry: state.rows[0])
        precondition(state.panel == nil)
        let longFile = Entry(
          id: 15, name: String(repeating: "Summer · 夏日旅行 ", count: 12) + ".mp4",
          size: state.rows[4].size, modified: now, folder: false)
        state.present(.remove, entry: skin == .monochrome ? longFile : state.rows[4])
        let deletion = try capture("delete-\(suffix)")
        precondition(deletion != browse && state.target?.id == 15)
        state.dismiss()
        precondition(state.draft.isEmpty && state.target == nil && state.panel == nil)
        state.present(.rename, entry: state.rows[4])
        precondition(state.draft == state.rows[4].name)
        let rename = try capture("rename-\(suffix)")
        precondition(rename != deletion && rename != browse)
        state.dismiss()
        if skin == .rose {
          func find<T: NSView>(_ type: T.Type, inside view: NSView) -> T? {
            if let match = view as? T { return match }
            for child in view.subviews {
              if let match = find(type, inside: child) { return match }
            }
            return nil
          }
          let table = find(NSTableView.self, inside: host)!
          let listener = find(TableClicks.Listener.self, inside: host)!
          let row = table.rect(ofRow: 4)
          let location = table.convert(CGPoint(x: row.midX, y: row.midY), to: nil)
          let click = NSEvent.mouseEvent(
            with: .rightMouseDown, location: location, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1)!
          state.selected = []
          let result = listener.handle(click)
          precondition(
            result == nil && state.panel == .actions && state.selected == [15],
            "Table secondary click")
          print("Window check passed: right click to file actions")
          _ = try capture("actions")
          state.dismiss()
          state.present(.mkdir)
          _ = try capture("create")
          state.dismiss()
          state.path = []
          state.rows = top
          state.selected = []
          _ = try capture("root")
        }
      }
      let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      let local = scratch.appendingPathComponent("Mac/Downloads")
      let fm = FileManager.default
      try fm.createDirectory(at: local, withIntermediateDirectories: true)
      defer { try? fm.removeItem(at: scratch) }
      for name in ["Design", "Photos", "Travel", "Music"] {
        try fm.createDirectory(at: local.appendingPathComponent(name), withIntermediateDirectories: false)
      }
      for name in ["Notes.pdf", "Sunset.jpg", "Archive.zip", "夏日旅行.mp4", "README.txt"] {
        try Data(repeating: 42, count: 148_000).write(to: local.appendingPathComponent(name))
      }
      try fm.createSymbolicLink(at: local.appendingPathComponent("Link"), withDestinationURL: scratch)
      let disk = state.local
      func waitForDisk() {
        let deadline = Date().addingTimeInterval(4)
        while disk.loading && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        precondition(disk.usable)
      }
      disk.open(scratch)
      disk.open(local)
      waitForDisk()
      precondition(disk.visible.count == 9 && disk.visible.first?.folder == true)
      disk.edit("Design", replacing: nil)
      precondition(disk.error == "exists")
      disk.edit("../escape", replacing: nil)
      precondition(disk.error == "name")
      disk.edit("Trip", replacing: nil)
      waitForDisk()
      disk.edit("Road", replacing: disk.visible.first { $0.name == "Trip" }!)
      waitForDisk()
      precondition(fm.fileExists(atPath: local.appendingPathComponent("Road").path))
      let rows = disk.visible
      disk.selected = PaneSelection.update(rows[2].id, in: rows, selected: [rows[0].id],
        anchor: rows[0].id, extend: true, toggle: false)
      precondition(disk.sources.count == 3)
      disk.query = ".jpg"
      precondition(disk.selected.isEmpty && disk.visible.count == 1)
      disk.query = ""
      disk.selected = [rows[1].id, rows[5].id]
      let sources = disk.sources
      state.path = [top[1]]
      state.rows = cameraRows
      state.selected = [15]
      settings.set(true, forKey: "geek")
      let dual = try capture("dual-\(suffix)")
      settings.set(true, forKey: "macIcons")
      settings.set(false, forKey: "phoneIcons")
      let swapped = try capture("swapped-\(suffix)")
      precondition(swapped != dual && disk.sources == sources && state.selected == [15])
      if skin == .rose {
        settings.set(false, forKey: "macIcons")
        let bothLists = try capture("lists-\(suffix)")
        settings.set(true, forKey: "macIcons")
        settings.set(true, forKey: "phoneIcons")
        let bothGrids = try capture("grids-\(suffix)")
        precondition(bothLists != bothGrids && bothGrids != swapped && bothLists != dual)
        precondition(disk.sources == sources && state.selected == [15])
        state.busy = .download
        state.sample.stamp = ProcessInfo.processInfo.systemUptime
        _ = try capture("transferring-\(suffix)")
        state.busy = nil
      }
      settings.set(false, forKey: "geek")
      let original = try capture("returned-\(suffix)")
      precondition(original != swapped && state.path == [top[1]])
      print("Dual browser passed", suffix, "navigation, selection, view modes and local edits")
      window.orderOut(nil)
    }
  }

  // Drive the two arrow commands through the same queue and mock device as the app.
  @MainActor static func checkCopies() throws {
    let w = Workspace()
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let input = base.appendingPathComponent("Mac")
    let output = base.appendingPathComponent("Received")
    let album = input.appendingPathComponent("相册")
    try fm.createDirectory(at: album, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: base) }
    try fm.createDirectory(at: output, withIntermediateDirectories: true)
    let bytes = Data([0, 19, 42, 128, 255])
    try bytes.write(to: album.appendingPathComponent("photo.jpg"))
    try bytes.write(to: input.appendingPathComponent("Project.txt"))
    func settle() {
      let deadline = Date().addingTimeInterval(5)
      while (!w.idle || w.local.loading) && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
      }
      precondition(w.idle && w.local.usable && w.failure.isEmpty, "Transfer: \(w.failure)")
    }
    w.local.open(input)
    w.connect()
    settle()
    w.run(.mkdir, ["Inbox"])
    settle()
    precondition(w.rows.first?.name == "Inbox")
    w.navigate([w.rows[0]])
    settle()
    w.local.selected = Set(w.local.visible.map(\.id))
    w.sendLeftSelection()
    settle()
    precondition(w.rows.count == 2 && w.records.first?.result.count == 2)
    w.local.open(output)
    settle()
    w.selected = Set(w.rows.map(\.id))
    w.saveToLeft(w.selected)
    settle()
    precondition(w.local.visible.count == 2 && w.records.count == 2)
    for name in ["相册/photo.jpg", "Project.txt"] {
      let original = try Data(contentsOf: input.appendingPathComponent(name))
      let copy = try Data(contentsOf: output.appendingPathComponent(name))
      precondition(copy == bytes && original == bytes)
    }
    w.run(.close)
    settle()
    print("Dual arrows passed: Mac folder + file to phone subfolder and back, byte-for-byte")
  }
}
