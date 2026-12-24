import Foundation

@main struct Integration {
  static func main() throws {
    let time = Calendar(identifier: .gregorian).date(
      from: DateComponents(year: 2026, month: 12, day: 16, hour: 17, minute: 5))!
    precondition(localTime(time, chinese: true, includeDate: true) == "2026/12/16  17:05")
    precondition(localTime(time, chinese: true, includeDate: false) == "17:05")
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let source = root.appendingPathComponent("相册")
    let dest = root.appendingPathComponent("Mac")
    try fm.createDirectory(
      at: source.appendingPathComponent("夏天"), withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    try fm.createDirectory(at: dest, withIntermediateDirectories: true)
    let payload = Data([0, 1, 2, 3, 255, 0, 5])
    try payload.write(to: source.appendingPathComponent("夏天/海边 🌊.jpg"))
    try Data().write(to: source.appendingPathComponent("空文件"))
    transtoany_prepare()
    let info = Bridge.run(.connect)
    precondition(info.model == "Test Android" && info.stores.first?.id == 9)
    precondition(Bridge.run(.list, 9).rows.isEmpty)
    let send = Bridge.run(.upload, 9, 0, [source.path])
    precondition(send.error.isEmpty && send.bytes == 7 && send.count == 2)
    precondition(Bridge.run(.upload, 9, 0, [source.path]).error.hasPrefix("exists"))
    let folder = Bridge.run(.list, 9).rows[0]
    precondition(folder.name == "相册" && folder.folder)
    let args = [dest.path, String(folder.id)]
    let result = Bridge.run(.download, 9, 0, args)
    precondition(result.error.isEmpty && result.count == 2 && result.bytes == 7)
    let copied = try Data(contentsOf: dest.appendingPathComponent("相册/夏天/海边 🌊.jpg"))
    precondition(copied == payload)
    precondition(Bridge.run(.download, 9, 0, args).error.hasPrefix("exists"))
    let children = Bridge.run(.list, 9, folder.id).rows
    let sub = children.first(where: { $0.folder })!
    let file = Bridge.run(.list, 9, sub.id).rows[0]
    let cancel = Bridge.run(.download, 9, sub.id, [dest.path, String(file.id)]) { _ in
      transtoany_cancel()
    }
    precondition(cancel.error == "cancel")
    let after = try fm.contentsOfDirectory(atPath: dest.path)
    precondition(after == ["相册"])
    transtoany_prepare()
    precondition(Bridge.run(.mkdir, 9, 0, ["../unsafe"]).error.hasPrefix("name"))
    precondition(Bridge.run(.mkdir, 9, 0, ["照片"]).error.isEmpty)
    precondition(Bridge.run(.remove, 9, 0, [String(folder.id), folder.name]).error == "input")
    precondition(
      Bridge.run(.rename, 9, sub.id, [String(file.id), file.name, "new.jpg"]).error.isEmpty)
    precondition(Bridge.run(.remove, 9, sub.id, [String(file.id), file.name]).error == "changed")
    precondition(Bridge.run(.remove, 9, sub.id, [String(file.id), "new.jpg"]).error.isEmpty)
    setenv("TRANSTOANY_TEST_UNPLUG", "1", 1)
    precondition(Bridge.run(.list, 9).error == "listing")
    precondition(Bridge.run(.close).error.isEmpty)
    precondition(remaining(61, true) == "约 1 分 1 秒")
    precondition(remaining(UInt64.max, false) == "Estimating…")
    print(
      "PASS • Swift → Rust → C → simulated device • round trip, cancellation, conflicts, rename/delete, unplug"
    )
  }
}
