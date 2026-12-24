#if canImport(CoreGraphics)
  import CoreGraphics
#endif
import Foundation
import Observation

struct Record: Identifiable {
  let id = UUID()
  let op: Op
  let title: String
  let date = Date()
  let result: Response
}
enum Panel: Hashable {
  case trail, themes, actions, mkdir, rename, remove, stores, localNew, localRename, phoneTools
  var modal: Bool { self == .mkdir || self == .rename || self == .remove || self == .localNew || self == .localRename }
}

@MainActor @Observable final class Workspace {
  let local = MacDirectory()
  var panel: Panel?
  var menuPoint = CGPoint.zero
  var draft = ""
  var target: Entry?
  func present(_ kind: Panel, entry: Entry? = nil) {
    if kind == .localNew || kind == .localRename {
      guard idle, local.usable, kind == .localNew || entry != nil else { return }
      target = entry
      draft = entry?.name ?? ""
      panel = kind
      return
    }
    guard ready, kind.modal else { return }
    guard kind == .mkdir || (entry != nil && (kind != .remove || entry?.folder == false)) else {
      return
    }
    target = entry
    draft = entry?.name ?? ""
    panel = kind
  }
  func dismiss() {
    panel = nil
    target = nil
    draft = ""
  }
  var model = ""
  var stores: [Storage] = []
  var sid: UInt32 = 0
  var path: [Entry] = []
  var rows: [Entry] = []
  var shortcuts: [Entry] = []
  static func favoriteFolders(in entries: [Entry]) -> [Entry] {
    ["dcim", "download", "pictures", "movies", "music", "documents"].compactMap { key in
      entries.first { $0.folder && $0.name.lowercased() == key }
    }
  }
  var selected = Set<UInt32>()
  var query = ""
  var history = false
  var records: [Record] = []
  var busy: Op?
  var cancelling = false
  var quitting = false
  var sample = Sample()
  var failure = ""
  var finished: Record?
  var connected: Bool { !stores.isEmpty }
  var idle: Bool { busy == nil }
  var ready: Bool { connected && idle && !history }
  var current: Storage? { stores.first { $0.id == sid } }
  var visible: [Entry] {
    query.isEmpty ? rows : rows.filter { $0.name.localizedCaseInsensitiveContains(query) }
  }
  func connect() {
    guard idle else { return }
    history = false
    path = []
    rows = []
    stores = []
    model = ""
    sid = 0
    shortcuts = []
    run(.connect)
  }
  func navigate(_ trail: [Entry], store: UInt32? = nil) {
    guard idle && connected else { return }
    history = false
    if let store {
      sid = store
      shortcuts = []
    }
    path = trail
    rows = []
    run(.list)
  }
  func sendLeftSelection() {
    guard panel == nil, local.usable else { return }
    let urls = local.sources
    guard urls.count == local.selected.count else { return }
    sendFiles(urls)
  }

  func sendFiles(_ urls: [URL]) {
    guard ready, let first = urls.first else { return }
    let title = first.lastPathComponent + (urls.count > 1 ? " +\(urls.count - 1)" : "")
    run(.upload, urls.map { $0.path(percentEncoded: false) }, title: title)
  }

  func saveToLeft(_ ids: Set<UInt32>) {
    guard panel == nil, local.usable, let folder = local.folder else { return }
    saveFiles(ids, to: folder)
  }

  func saveFiles(_ ids: Set<UInt32>, to folder: URL) {
    guard ready, let first = rows.first(where: { ids.contains($0.id) }) else { return }
    let title = first.name + (ids.count > 1 ? " +\(ids.count - 1)" : "")
    run(.download, [folder.path(percentEncoded: false)] + ids.sorted().map { String($0) }, title: title)
  }

  func cancel() {
    guard busy?.transfer == true else { return }
    cancelling = true
    transtoany_cancel()
  }
  func run(_ op: Op, _ args: [String] = [], title: String = "", preserving: Bool = false) {
    guard !quitting, idle, connected || op == .connect else { return }
    if !preserving {
      failure = ""
      finished = nil
    }
    dismiss()
    busy = op
    cancelling = false
    sample = Sample()
    selected = []
    query = ""
    let storage = sid
    let parent = path.last?.id ?? 0
    transtoany_prepare()
    Bridge.worker.async {
      var r = Bridge.run(op, storage, parent, args) { sample in
        DispatchQueue.main.async { self.sample = sample }
      }
      r.rows.sort { a, b in
        if a.folder != b.folder { return a.folder }
        return a.name.localizedStandardCompare(b.name) == .orderedAscending
      }
      let result = r
      DispatchQueue.main.async { self.done(op, result, title) }
    }
  }
  private func done(_ op: Op, _ r: Response, _ title: String) {
    if quitting { return }
    busy = nil
    cancelling = false
    if !r.error.isEmpty { failure = r.error }
    if op.transfer {
      let record = Record(op: op, title: title, result: r)
      records.insert(record, at: 0)
      if records.count > 100 { records.removeLast() }
      if r.error.isEmpty { finished = record }
    }
    switch op {
    case .connect:
      guard r.error.isEmpty, let first = r.stores.first else {
        Bridge.worker.async { _ = Bridge.run(.close) }
        return
      }
      model = r.model
      stores = r.stores
      sid = first.id
      navigate([])
    case .list:
      if r.error.isEmpty {
        rows = r.rows
        if path.isEmpty { shortcuts = Self.favoriteFolders(in: rows) }
      } else {
        rows = []
        stores = []
        model = ""
        path = []
        Bridge.worker.async { _ = Bridge.run(.close) }
      }
    case .download:
      if let folder = local.folder { local.open(folder) }
    case .close:
      stores = []
      rows = []
      model = ""
      path = []
    default:
      run(.list, preserving: true)
    }
  }
}

func explain(_ raw: String, _ zh: Bool) -> String {
  let pair = raw.split(separator: "|", maxSplits: 1)
  let messages: [String: (String, String)] = [
    "absent": ("未发现手机。请解锁并选择 USB 文件传输。", "Unlock your phone and select USB file transfer."),
    "usb": ("无法访问 USB，请重新连接设备。", "USB unavailable. Reconnect your device."),
    "locked": ("无法读取存储空间，请在手机上允许访问文件。", "Allow file access on your phone."),
    "multiple": ("请只连接一台 MTP 设备。", "Connect only one MTP device."),
    "busy": ("设备被占用。请退出 OpenMTP 等工具后重连。", "Close OpenMTP and other USB tools, then reconnect."),
    "listing": ("无法读取文件列表，请检查连接并重试。", "Cannot read this folder. Check USB and reconnect."),
    "exists": ("目标中有同名项目，请先改名。", "Name already exists. Rename it first."),
    "name": ("文件名无效或过长。", "Invalid or excessively long filename."),
    "link": ("不支持符号链接或特殊文件。", "Symbolic links and special files are unsupported."),
    "local": ("无法读写本地文件，请检查权限和空间。", "Check local permissions and free space."),
    "verify": ("手机返回的文件信息不符，请检查目标文件。", "Metadata mismatch. Check the uploaded file."),
    "upload": (
      "上传失败，请检查连接、空间和手机上的残留文件。", "Upload failed. Check the connection, space and partial files."
    ),
    "download": ("下载失败，未完成的文件已放弃。", "Download failed. Incomplete file discarded."),
    "publish": ("无法保存，可能出现了同名文件。", "Could not save. Check for a duplicate name."),
    "size": ("下载大小不符，已放弃该文件。", "Size mismatch. Download discarded."),
    "cancel": (
      "已取消。已完成的文件保留，请检查手机是否有残留文件。",
      "Cancelled. Completed files kept. Check for partial files on Android."
    ),
    "mkdir": ("无法新建文件夹。", "Cannot create folder."),
    "rename": ("重命名失败，请检查手机权限。", "Cannot rename this item."),
    "remove": ("删除失败，请检查手机权限。", "Cannot delete this file."),
    "changed": ("源文件已变化，请刷新重试。", "Source changed. Refresh and retry."),
    "encoding": ("设备返回的名称编码无效。", "Unsupported filename encoding."),
    "limit": ("目录层级或项目过多，请分批传输。", "Folder too deep or large. Use smaller batches."),
  ]
  let msg =
    messages[String(pair.first ?? "")] ?? ("操作未完成，请刷新后重试。", "Operation failed. Refresh and retry.")
  return (zh ? msg.0 : msg.1) + (pair.count == 2 ? "  " + pair[1] : "")
}

// IDs belong to a single directory listing. Keep original URLs for names that
// cannot safely be reconstructed by splitting or joining display strings.
struct MacListing {
  var rows: [Entry] = []
  var urls: [UInt32: URL] = [:]

  static func read(_ folder: URL) throws -> MacListing {
    let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey,
      .fileSizeKey, .contentModificationDateKey]
    let children = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
    var listing = MacListing()
    for url in children {
      guard let info = try? url.resourceValues(forKeys: keys), info.isSymbolicLink != true,
        info.isDirectory == true || info.isRegularFile == true else { continue }
      let id = UInt32(listing.rows.count + 1)
      listing.urls[id] = url
      listing.rows.append(Entry(id: id, name: url.lastPathComponent,
        size: UInt64(max(0, info.fileSize ?? 0)),
        modified: UInt64(max(0, info.contentModificationDate?.timeIntervalSince1970 ?? 0)),
        folder: info.isDirectory == true))
    }
    listing.rows.sort {
      if $0.folder != $1.folder { return $0.folder }
      return $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
    return listing
  }
}

@MainActor @Observable final class MacDirectory {
  private(set) var folder: URL?
  private(set) var listing = MacListing()
  var selected = Set<UInt32>()
  var query = "" { didSet { if oldValue != query { selected = [] } } }
  var loading = false
  var unreadable = false
  var error = ""
  private var generation = 0
  var usable: Bool { folder != nil && !loading && !unreadable }
  var visible: [Entry] {
    query.isEmpty ? listing.rows : listing.rows.filter { $0.name.localizedCaseInsensitiveContains(query) }
  }
  var sources: [URL] {
    guard usable else { return [] }
    return visible.filter { selected.contains($0.id) }.compactMap { listing.urls[$0.id] }
  }

  func open(_ url: URL) {
    let next = url.standardizedFileURL
    generation += 1
    let request = generation
    folder = next
    query = ""
    selected = []
    loading = true
    error = ""
    unreadable = false
    listing = MacListing()
    DispatchQueue.global(qos: .userInitiated).async {
      let result = try? MacListing.read(next)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.generation == request else { return }
        self.listing = result ?? MacListing()
        self.unreadable = result == nil
        self.loading = false
      }
    }
  }

  func edit(_ name: String, replacing entry: Entry?) {
    guard usable, let folder, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      ![".", ".."].contains(name), !name.contains("/"), !name.contains("\0") else {
      error = "name"
      return
    }
    let fm = FileManager.default
    let target = folder.appendingPathComponent(name, isDirectory: entry?.folder ?? true)
    do {
      if fm.fileExists(atPath: target.path) { error = "exists"; return }
      if let entry {
        guard let url = listing.urls[entry.id], entry.name == url.lastPathComponent else {
          error = "changed"
          return
        }
        try fm.moveItem(at: url, to: target)
      } else {
        try fm.createDirectory(at: target, withIntermediateDirectories: false)
      }
      open(folder)
    } catch { self.error = "local" }
  }
}

struct PaneSelection {
  static func update(_ id: UInt32, in rows: [Entry], selected: Set<UInt32>,
    anchor: UInt32?, extend: Bool, toggle: Bool) -> Set<UInt32> {
    if extend, let anchor, let from = rows.firstIndex(where: { $0.id == anchor }),
      let to = rows.firstIndex(where: { $0.id == id }) {
      let range = Set(rows[min(from, to)...max(from, to)].map(\.id))
      return toggle ? selected.union(range) : range
    }
    return toggle ? selected.symmetricDifference([id]) : [id]
  }
}
