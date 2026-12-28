import SwiftUI
import AVKit

struct ModerationMedia:View {
    let session: AdminSession
    let record: AdminRecord
    @State private var movie: Video?
    @State private var image: ImageItem?
    private struct Video:Identifiable { let id:URL }
    private struct ImageItem:Identifiable { let id:URL }

    private func url(_ item: AdminRecord) -> URL? {
        let raw=item.firstText("url","playbackUrl","coverUrl")
        guard !raw.isEmpty,let value=URL(string:raw,relativeTo:session.origin)?.absoluteURL,
              value.user == nil,value.password == nil,
              value.scheme=="https" || (value.scheme=="http" && value.host=="127.0.0.1" && session.origin.host=="127.0.0.1") else { return nil }
        return value
    }

    var body:some View {
        let pictures = ["evidenceUrls","images","proofImages","credentialUrls","certUrls","certificateUrls"].flatMap { TempleContract.pictures(record[$0]) }
        let items=((record["assets"] as? [AdminRecord]) ?? []) + pictures.map { ["assetType":"image","url":$0] as AdminRecord }
        if !items.isEmpty {
            Section(L10n.text("内容预览")) {
                ForEach(items.indices,id:\.self) { index in
                    let item=items[index]
                    if let source=url(item) {
                        if item.firstText("assetType") == "video" {
                            Button { movie=Video(id:source) } label: {
                                Label(L10n.text("播放视频"),systemImage:"play.rectangle")
                            }
                        } else {
                            Button { image=ImageItem(id:source) } label: { picture(source).frame(maxHeight:236) }
                                .buttonStyle(.plain).accessibilityLabel(L10n.text("查看原图"))
                        }
                    } else { Label(L10n.text("暂时无法预览"),systemImage:"photo.badge.exclamationmark") }
                }
            }
            .sheet(item:$movie) { source in
                NavigationStack {
                    VideoPlayer(player:AVPlayer(url:source.id))
                        .toolbar { Button(L10n.text("关闭")) { movie=nil } }
                }.managementSheet()
            }
            .sheet(item:$image) { source in
                NavigationStack {
                    ScrollView([.horizontal,.vertical]) { picture(source.id).frame(maxWidth:1100) }
                        .toolbar { Button(L10n.text("关闭")) { image=nil } }
                }.managementSheet()
            }
        }
    }

    private func picture(_ source:URL) -> some View {
        AsyncImage(url:source) { phase in
            switch phase {
            case .success(let value): value.resizable().scaledToFit()
            case .failure: Text(L10n.text("图片加载失败"))
            default: ProgressView()
            }
        }
    }
}

struct RecipientPicker: View {
    let session: AdminSession
    @Binding var selected: String
    @State private var term=""
    @State private var rows:[AdminRecord]=[]
    @State private var busy=false
    @State private var failure=""
    @State private var page=1
    @State private var total=0
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        List {
            if busy { ProgressView() }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            ForEach(rows,id:\.identifier) { row in
                Button {
                    selected=row.identifier
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment:.leading) {
                            Text(row.recordTitle)
                            Text(L10n.text("编号 \(row.identifier)")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if selected==row.identifier { Image(systemName:"checkmark") }
                    }.frame(minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if !busy && rows.isEmpty && failure.isEmpty { ContentUnavailableView.search(text:term) }
            if total > 20 {
                HStack {
                    Button(L10n.text("上一页")) { page -= 1 }.disabled(page==1)
                    Spacer()
                    Text(String(page))
                    Spacer()
                    Button(L10n.text("下一页")) { page += 1 }.disabled(page*20 >= total)
                }.buttonStyle(.borderless)
            }
        }.navigationTitle(L10n.text("选择收件人"))
        .searchable(text:$term,prompt:Text(L10n.text("搜索昵称或编号")))
        .onChange(of:term) { _,_ in page=1 }
        .task(id:"\(page):"+term) {
            busy=true; failure=""
            defer { if !Task.isCancelled { busy=false } }
            do {
                if !term.isEmpty { try await Task.sleep(for:.milliseconds(260)) }
                let result=try await session.object("GET","/admin/users",query:["page":String(page),"size":"20","keyword":term])
                try Task.checkCancellation()
                rows=result["list"] as? [AdminRecord] ?? []
                total=result["total"] as? Int ?? rows.count
            } catch { if !Task.isCancelled { rows=[]; failure=error.localizedDescription } }
        }
    }
}

struct OriginalOrderHistory: View {
    let session:AdminSession
    @State private var kind="booking"
    @State private var id=""
    @State private var request=""
    @State private var history:[AdminRecord]=[]
    @State private var error=""
    @State private var loaded=false
    @State private var loading=false
    var body:some View {
        Form {
            Section {
                Picker(L10n.text("原单类型"),selection:$kind) {
                    Text(L10n.text("预约")).tag("booking")
                    Text(L10n.text("加持")).tag("blessing")
                }.pickerStyle(.segmented)
                TextField(L10n.text("原单编号"),text:$id)
                Button(L10n.text("查询跟进记录")) {
                    if let key=TempleContract.exceptionKey(kind,id) { request=key;Task { await load(key) } }
                }.disabled(loading || TempleContract.exceptionKey(kind,id)==nil)
            }
            if loading { ProgressView() }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if loaded {
                Section(request) {
                    if history.isEmpty { Text(L10n.text("暂无跟进记录")) }
                    ForEach(history,id:\.identifier) { row in RecordFields(data:row) }
                }
            }
        }.formStyle(.grouped).navigationTitle(L10n.text("历史跟进"))
    }
    private func load(_ key:String) async {
        loading=true;loaded=false;error=""
        defer { loading=false }
        do {
            let data=try await session.object("GET","/admin/platform/temple-exceptions/"+TempleContract.segment(key))
            history=try TempleContract.list(data)
            loaded=true
        } catch { self.error=error.localizedDescription }
    }
}
