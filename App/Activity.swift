import SwiftUI

extension Browser {
  var logView: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(t("仅保留本次打开期间最近 100 批传输。", "Up to 100 recent transfers in this session."))
        .foregroundStyle(skin.soft)
      if w.records.isEmpty {
        Text(t("还没有传输记录", "No transfers yet")).foregroundStyle(skin.soft).frame(
          maxWidth: .infinity, maxHeight: .infinity
        ).card(skin)
      } else {
        ScrollView {
          LazyVStack(spacing: 10) {
            ForEach(w.records) { r in
              HStack(spacing: 15) {
                Image(systemName: r.op == .upload ? "arrow.up" : "arrow.down")
                  .frame(width: 34, height: 34).foregroundStyle(skin.action).background(
                    skin.tint, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 5) {
                  Text(r.title).lineLimit(1).truncationMode(.middle).fontWeight(.semibold)
                  Text(summary(r)).font(.caption).foregroundStyle(skin.soft)
                  if !r.result.error.isEmpty {
                    Text(explain(r.result.error, zh)).foregroundStyle(.orange)
                  }
                }
                Spacer()
                Text(r.date, style: .time).foregroundStyle(skin.soft)
                Image(
                  systemName: r.result.error.isEmpty
                    ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
                )
                .foregroundStyle(r.result.error.isEmpty ? skin.green : Color.orange)
              }.padding(16).card(skin, 12).padding(1)
            }
          }
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
  func summary(_ r: Record) -> String {
    let direction = r.op == .upload ? "Mac → Android" : "Android → Mac"
    return direction + t("   已完成 \(r.result.count) 个文件", "   \(r.result.count) files completed")
      + "   ·   " + bytes(r.result.bytes)
  }
  func success(_ r: Record) -> some View {
    HStack {
      Image(systemName: "checkmark.circle.fill").foregroundStyle(skin.green)
      Text(summary(r))
      Spacer()
      Button {
        w.finished = nil
      } label: {
        Image(systemName: "xmark")
      }.buttonStyle(.plain)
    }.padding(15).card(skin, 12)
  }
  var notice: some View {
    HStack {
      Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
      Text(explain(w.failure, zh)).lineLimit(3)
      Spacer()
      Button {
        w.failure = ""
      } label: {
        Image(systemName: "xmark")
      }.buttonStyle(.plain)
    }.padding(13).card(skin, 12)
  }
  var progress: some View {
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      let p = w.sample
      let stale = ProcessInfo.processInfo.systemUptime - p.stamp > 5
      let fraction = p.total == 0 ? 0 : min(1, Double(p.sent) / Double(p.total))
      VStack(spacing: 11) {
        HStack(spacing: 10) {
          Image(systemName: w.busy == .upload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
            .foregroundStyle(skin.action)
          Text(p.name.isEmpty ? t("正在统计文件…", "Preparing files…") : p.name)
            .fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
          if p.count > 0 { Text("\(p.index) / \(p.count)").foregroundStyle(skin.soft) }
          Spacer()
          if p.total > 0 {
            Text("\(Int(fraction*100))%").fontWeight(.bold).foregroundStyle(skin.action)
          }
          Button(w.cancelling ? t("正在取消…", "Cancelling…") : t("取消", "Cancel")) { w.cancel() }
            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(skin.action).padding(.horizontal, 11).frame(height: 26)
            .background(skin.tint, in: Capsule()).disabled(w.cancelling)
        }
        if p.count > 0 {
          TransferBar(skin: skin, value: fraction, label: t("整批传输进度", "Batch progress"))
          HStack {
            Text(bytes(p.sent) + " / " + bytes(p.total))
            Text("·")
            Text(stale || p.speed == 0 ? "—" : bytes(p.speed) + "/s")
            Spacer()
            Text(
              stale
                ? t("等待设备响应…", "Waiting for device…")
                : (zh && p.eta > 0 && p.eta != UInt64.max ? "预计剩余 " : "") + remaining(p.eta, zh)
            )
            .fontWeight(.semibold).foregroundStyle(skin.action)
            if !stale && p.eta > 0 && p.eta < 86400 {
              let end = Date().addingTimeInterval(Double(p.eta))
              let day = Calendar.current.isDateInTomorrow(end) ? t("明天 ", "Tomorrow ") : ""
              Text(day + localTime(end, chinese: zh, includeDate: false) + t(" 完成", " finish"))
            }
          }.font(.system(size: 12)).foregroundStyle(skin.soft).monospacedDigit()
        }
      }.padding(18).card(skin)
    }
  }
}
