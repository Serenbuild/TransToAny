import Foundation

struct Storage: Identifiable {
  let id: UInt32
  let name: String
  let free, capacity: UInt64
}
struct Entry: Identifiable, Hashable {
  let id: UInt32
  let name: String
  let size, modified: UInt64
  let folder: Bool
}
struct Sample {
  var name = ""
  var index: UInt64 = 0, count: UInt64 = 0, sent: UInt64 = 0, total: UInt64 = 0
  var speed: UInt64 = 0, eta = UInt64.max
  var stamp = ProcessInfo.processInfo.systemUptime
}
enum Op: Int32 {
  case connect = 1
  case list, upload, download, mkdir, rename, remove, close
  var transfer: Bool { self == .upload || self == .download }
}
struct Response {
  var model = ""
  var stores: [Storage] = []
  var rows: [Entry] = []
  var error = ""
  var count: UInt64 = 0, bytes: UInt64 = 0
}
private final class Receiver {
  var response = Response()
  var sample = Sample()
  var last = -1.0
  let progress: (Sample) -> Void
  init(_ progress: @escaping (Sample) -> Void) { self.progress = progress }
  func accept(_ kind: Int32, _ text: String, _ a: UInt64, _ b: UInt64, _ c: UInt64, _ d: UInt64) {
    switch kind {
    case 1: response.model = text
    case 2: response.stores.append(Storage(id: UInt32(a), name: text, free: b, capacity: c))
    case 3:
      response.rows.append(Entry(id: UInt32(a), name: text, size: b, modified: c, folder: d != 0))
    case 4:
      sample.name = text
      sample.index = a
      sample.count = b
    case 5:
      sample.sent = a
      sample.total = b
      sample.speed = c
      sample.eta = d
      sample.stamp = ProcessInfo.processInfo.systemUptime
      if sample.stamp - last >= 0.1 || a == b && sample.index == sample.count {
        last = sample.stamp
        progress(sample)
      }
    case 6: response.error = text
    case 7:
      response.count = a
      response.bytes += b
    case 8:
      response.count = a
      response.bytes = b
    default: break
    }
  }
}
enum Bridge {
  static let worker = DispatchQueue(label: "transtoany.usb", qos: .userInitiated)
  static func run(
    _ op: Op, _ store: UInt32 = 0, _ parent: UInt32 = 0,
    _ args: [String] = [], progress: @escaping (Sample) -> Void = { _ in }
  ) -> Response {
    let receiver = Receiver(progress)
    var data = [UInt8]()
    for arg in args {
      if arg.utf8.contains(0) { return Response(error: "input") }
      data.append(contentsOf: arg.utf8)
      data.append(0)
    }
    data.withUnsafeBufferPointer { buffer in
      _ = transtoany_run(
        op.rawValue, store, parent, buffer.baseAddress, buffer.count,
        {
          ptr, kind, raw, a, b, c, d in
          guard let ptr, let raw else { return }
          let r = Unmanaged<Receiver>.fromOpaque(ptr).takeUnretainedValue()
          r.accept(kind, String(cString: raw), a, b, c, d)
        }, Unmanaged.passUnretained(receiver).toOpaque())
    }
    return receiver.response
  }
}
func bytes(_ n: UInt64) -> String {
  ByteCountFormatter.string(fromByteCount: Int64(clamping: n), countStyle: .file)
}
func remaining(_ n: UInt64, _ zh: Bool) -> String {
  if n == UInt64.max { return zh ? "正在估算…" : "Estimating…" }
  if n == 0 { return zh ? "正在确认…" : "Finalizing…" }
  if n >= 3600 { return zh ? "约 \(n/3600) 小时 \(n/60%60) 分" : "~\(n/3600)h \(n/60%60)m left" }
  if n >= 60 { return zh ? "约 \(n/60) 分 \(n%60) 秒" : "~\(n/60)m \(n%60)s left" }
  return zh ? "约 \(n) 秒" : "~\(n)s left"
}

// Use the app language independently of the Mac's regional display preferences.
func localTime(_ date: Date, chinese: Bool, includeDate: Bool) -> String {
  if chinese {
    let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
    let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    if includeDate {
      return String(format: "%04d/%02d/%02d  ", c.year ?? 0, c.month ?? 0, c.day ?? 0) + time
    }
    return time
  }
  let format = Date.FormatStyle(
    date: includeDate ? .numeric : .omitted, time: .shortened, locale: Locale(identifier: "en_US"))
  return date.formatted(format)
}
