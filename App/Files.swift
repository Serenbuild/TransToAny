import AppKit
import SwiftUI

extension Browser {
  var directory: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Button {
          w.navigate(Array(w.path.dropLast()))
        } label: {
          Image(systemName: "chevron.left").frame(width: 20, height: 24)
        }.disabled(!w.ready || w.path.isEmpty).keyboardShortcut(.upArrow, modifiers: .command)
        Button {
          w.navigate(w.path)
        } label: {
          Image(systemName: "arrow.clockwise")
        }
        .keyboardShortcut("r").disabled(!w.ready)
        Divider().frame(height: 16)
        if w.path.isEmpty {
          Label(storageLabel(w.current?.name ?? "Android"), systemImage: "internaldrive")
            .fontWeight(.semibold).foregroundStyle(skin.action).lineLimit(1)
        } else {
          Button {
            w.panel = .trail
          } label: {
            HStack(spacing: 7) {
              Image(systemName: "folder.fill")
              Text(w.path.last?.name ?? "").lineLimit(1).truncationMode(.middle)
              Image(systemName: w.panel == .trail ? "chevron.up" : "chevron.down").font(.caption)
            }.fontWeight(.semibold).padding(.horizontal, 10).frame(height: 32)
              .foregroundStyle(skin.action).background(
                skin.tint, in: RoundedRectangle(cornerRadius: 9))
          }.disabled(!w.ready).panelAnchor(.trail)
            .help(([w.current?.name ?? ""] + w.path.map(\.name)).joined(separator: " / "))
        }
        Spacer()
        HStack(spacing: 7) {
          Image(systemName: "magnifyingglass")
          TextField(t("搜索当前文件夹", "Search folder"), text: $w.query)
            .textFieldStyle(.plain).focused($search)
            .onChange(of: w.query) { _, _ in w.selected = [] }
          if w.query.isEmpty {
            Button("⌘ K") { search = true }.keyboardShortcut("k").font(.caption)
          } else {
            Button {
              w.query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }
          }
        }.foregroundStyle(skin.soft).padding(.horizontal, 10).frame(width: 211, height: 33)
          .background(skin.ground, in: RoundedRectangle(cornerRadius: 9))
          .overlay(RoundedRectangle(cornerRadius: 9).stroke(search ? skin.light : skin.edge))
          .disabled(!w.ready)
      }.buttonStyle(.plain).padding(.horizontal, 18).frame(height: 58)
      Divider()
      fileTable
      Divider()
      HStack {
        Text(t("\(w.visible.count) 项", "\(w.visible.count) items"))
        if !w.selected.isEmpty {
          Text(t("已选 \(w.selected.count) 项", "\(w.selected.count) selected")).foregroundStyle(
            skin.action)
        }
        Spacer()
        Text(t("从访达拖入文件或文件夹即可发送", "Drop files or folders here from Finder"))
      }.font(.caption).foregroundStyle(skin.soft).padding(.horizontal, 18).frame(height: 39)
    }.card(skin)
      .overlay(
        RoundedRectangle(cornerRadius: 15).stroke(
          targeted && w.ready ? skin.action : .clear, lineWidth: 2)
      )
      .dropDestination(for: URL.self) { urls, _ in
        guard w.panel == nil, w.ready, !urls.isEmpty, urls.allSatisfy({ $0.isFileURL }) else {
          return false
        }
        upload(urls)
        return true
      } isTargeted: {
        targeted = $0
      }
  }

  var fileTable: some View {
    Table(w.visible, selection: $w.selected) {
      TableColumn(t("名称", "Name")) { row in
        HStack(spacing: 10) {
          Image(systemName: symbol(row)).font(.system(size: 17))
            .foregroundStyle(row.folder ? skin.action : skin.soft).frame(width: 23)
          Text(row.name).lineLimit(1).truncationMode(.middle).help(row.name)
        }.padding(.vertical, 5)
      }
      TableColumn(t("大小", "Size")) { row in
        Text(row.folder ? "—" : bytes(row.size)).monospacedDigit().foregroundStyle(skin.soft)
      }.width(min: 78, ideal: 92, max: 120)
      TableColumn(t("修改日期", "Modified")) { row in
        if row.modified == 0 {
          Text("—")
        } else {
          Text(
            localTime(
              Date(timeIntervalSince1970: Double(row.modified)), chinese: zh, includeDate: true)
          ).foregroundStyle(skin.soft)
        }
      }.width(min: 135, ideal: 162, max: 200)
    }.tableStyle(.inset(alternatesRowBackgrounds: false))
      .scrollContentBackground(.hidden)
      .background {
        TableClicks { row, point, secondary in
          guard w.ready, w.panel == nil, w.visible.indices.contains(row) else { return }
          let entry = w.visible[row]
          if !w.selected.contains(entry.id) { w.selected = [entry.id] }
          if secondary {
            w.menuPoint = point
            w.panel = .actions
          } else if entry.folder && w.selected.count == 1 {
            w.navigate(w.path + [entry])
          } else {
            download(w.selected)
          }
        }
      }.panelAnchor(.actions)
      .overlay {
        if w.visible.isEmpty && w.idle {
          VStack(spacing: 10) {
            Image(systemName: w.query.isEmpty ? "folder" : "magnifyingglass").font(.largeTitle)
            Text(w.query.isEmpty ? t("空文件夹", "Empty folder") : t("没有匹配的文件", "No matches"))
          }.foregroundStyle(skin.soft).allowsHitTesting(false)
        }
      }.disabled(!w.ready)
  }

  func symbol(_ i: Entry) -> String {
    if i.folder { return "folder.fill" }
    switch (i.name as NSString).pathExtension.lowercased() {
    case "jpg", "png", "heic", "webp", "jpeg", "gif": return "photo"
    case "mp4", "mkv", "mov", "avi", "webm": return "film"
    case "mp3", "flac", "wav", "aac", "m4a": return "music.note"
    case "zip", "rar", "7z", "tar", "gz": return "doc.zipper"
    default: return "doc.text"
    }
  }

  func chooseDestination() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.directoryURL = geek ? (w.local.folder ?? mac) : mac
    panel.prompt = t("选取", "Choose")
    if panel.runModal() == .OK, let url = panel.url {
      if geek { w.local.open(url) } else { destination = url.path(percentEncoded: false) }
    }
  }
  func chooseUpload() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = true
    panel.resolvesAliases = false
    panel.prompt = t("发送", "Send")
    if panel.runModal() == .OK { upload(panel.urls) }
  }
  func upload(_ urls: [URL]) {
    w.sendFiles(urls)
  }
  func download(_ ids: Set<UInt32>) {
    if geek { w.saveToLeft(ids) }
    else { w.saveFiles(ids, to: mac) }
  }
}
