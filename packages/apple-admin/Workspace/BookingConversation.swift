import SwiftUI
import UniformTypeIdentifiers

struct BookingConversation: View {
    @ObservedObject var session: AdminSession
    let booking: String
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var messages = [AdminRecord]()
    @State private var conversation: AdminRecord = [:]
    @State private var draft = ""
    @State private var pending: (String,String)?
    @State private var sending = false
    @State private var more = false
    @State private var readingOlder = false
    @State private var latestVisible = true
    @State private var error = ""
    @State private var reload = 0
    @State private var export = AdminExport(data:Data())
    @State private var exporting = false
    @State private var filename = ""
    private var root: String { "/chats/"+booking }

    var body: some View {
        VStack(spacing:0) {
            if !error.isEmpty {
                HStack {
                    Text(error).font(.callout).foregroundStyle(.red)
                    Button(L10n.text("重试")) { reload += 1 }
                }.padding()
            }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing:14) {
                        if more {
                            Button(L10n.text("更早的消息")) { Task { await older() } }.disabled(readingOlder)
                        }
                        ForEach(messages.indices,id:\.self) { index in
                            let row = messages[index]
                            bubble(row).id(row.identifier)
                        }
                        Color.clear.frame(height:1).id("end")
                            .onAppear { latestVisible = true; Task { await read() } }
                            .onDisappear { latestVisible = false }
                    }.padding(16)
                }
                .onChange(of:messages.last?.identifier) { old,_ in
                    guard old == nil || latestVisible else { return }
                    withAnimation(reduceMotion ? nil : .snappy) { reader.scrollTo("end",anchor:.bottom) }
                    Task { await read() }
                }
                .overlay(alignment:.bottomTrailing) {
                    if !latestVisible {
                        Button { reader.scrollTo("end",anchor:.bottom) } label: {
                            Label(L10n.text("最新消息"),systemImage:"arrow.down")
                        }.managementTab(selected:false).padding(12)
                    }
                }
            }
            Divider()
            if conversation["canChat"] as? Bool == true {
                HStack(alignment:.bottom) {
                    TextField(L10n.text("输入消息"),text:$draft,axis:.vertical)
                        .lineLimit(1...6).textFieldStyle(.roundedBorder)
                        .disabled(sending)
                    Button { Task { await send() } } label: {
                        Label(L10n.text("发送"),systemImage:"arrow.up")
                    }
                    .managementTab(selected:true)
                    .disabled(sending || draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || draft.count > 2000)
                }.padding()
            } else if !conversation.isEmpty {
                Text(L10n.text("仅可查看历史消息")).foregroundStyle(.secondary).padding()
            }
        }
        .background(Color("Paper"))
        .navigationTitle(conversation.firstText("peerName").isEmpty ? L10n.text("预约沟通") : conversation.firstText("peerName"))
        .fileExporter(isPresented:$exporting,document:export,contentType:.data,defaultFilename:filename) { result in
            if case .failure(let e) = result { error = e.localizedDescription }
        }
        .task(id:"\(phase):\(reload)") {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await sync()
                do { try await Task.sleep(for:.seconds(4)) } catch { return }
            }
        }
    }

    @ViewBuilder private func bubble(_ row:AdminRecord) -> some View {
        let mine = row.firstText("senderType") == "temple"
        HStack {
            if mine { Spacer(minLength:36) }
            VStack(alignment:mine ? .trailing:.leading,spacing:5) {
                Text(row.firstText("createTime")).font(.caption).foregroundStyle(.secondary)
                let text = row.firstText("content")
                if !text.isEmpty {
                    Text(text).textSelection(.enabled).padding(12)
                        .background(Color("Jade").opacity(mine ? 0.14 : 0.05),in:RoundedRectangle(cornerRadius:14))
                }
                if let attachment = row["attachment"] as? AdminRecord {
                    Button { Task { await retrieve(attachment) } } label:{ Label(attachment.firstText("name"),systemImage:"paperclip") }
                }
            }
            if !mine { Spacer(minLength:36) }
        }
    }
    private func merge(_ added:[AdminRecord]) {
        var merged = [Int:AdminRecord]()
        for item in messages + added {
            if let id = item["id"] as? Int { merged[id] = item }
        }
        messages = merged.keys.sorted().compactMap { merged[$0] }
    }
    private func sync() async {
        do {
            let info = try await session.object("GET",root)
            var query = ["size":"100"]
            if let id = messages.last?.identifier { query["afterId"] = id }
            let reply = try await session.object("GET",root+"/messages",query:query)
            if Task.isCancelled { return }
            if messages.isEmpty { more = reply["hasMore"] as? Bool == true }
            conversation = info
            merge(reply["list"] as? [AdminRecord] ?? [])
            error = ""
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func read() async {
        guard phase == .active && latestVisible, let id = messages.last?["id"] as? Int else { return }
        do { _ = try await session.request("POST",root+"/read",body:["throughId":id]) }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func older() async {
        guard let id = messages.first?.identifier else { return }
        readingOlder = true
        defer { readingOlder = false }
        do {
            let page = try await session.object("GET",root+"/messages",query:["size":"100","beforeId":id])
            merge(page["list"] as? [AdminRecord] ?? [])
            more = page["hasMore"] as? Bool == true
        } catch { self.error = error.localizedDescription }
    }

    private func send() async {
        let content = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !content.isEmpty, !sending, conversation["canChat"] as? Bool == true else { return }
        let key = pending?.0 == content ? pending!.1 : UUID().uuidString
        pending = (content,key)
        sending = true
        defer { sending = false }
        do {
            let message = try await session.object("POST",root+"/messages",body:["clientMessageId":key,"content":content])
            latestVisible = true
            merge([message])
            pending = nil
            draft = ""
            error = ""
        } catch { self.error = error.localizedDescription }
    }

    private func retrieve(_ item:AdminRecord) async {
        guard let id = item.identifier.addingPercentEncoding(withAllowedCharacters:.alphanumerics) else { return }
        do {
            let data = try await session.attachment(root+"/attachments/"+id)
            export = AdminExport(data:data)
            filename = (item.firstText("name") as NSString).lastPathComponent
            exporting = true
        } catch { self.error = error.localizedDescription }
    }
}

extension AdminSession {
    func attachment(_ path:String) async throws -> Data {
        let (data,response) = try await send(authorizedRequest(path))
        guard !data.isEmpty, response.mimeType != "application/json" else { throw AdminIssue("附件暂时无法读取") }
        return data
    }
}
