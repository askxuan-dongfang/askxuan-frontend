import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// The same end-of-speech rule as prayer.js. Ignore an isolated tap, then wait
// for a natural pause. Silence alone must not generate a billable question.
struct ShifangSpeechBoundary {
    enum Decision { case listen, finish, silent }
    private var loud = 0
    private var lastVoice: TimeInterval = 0
    private var heard = false

    mutating func observe(level: Double, elapsed: TimeInterval) -> Decision {
        if level > 0.018 {
            if elapsed - lastVoice > 0.23 { loud = 0 }
            lastVoice = elapsed
            loud += 1
            if loud >= 3 { heard = true }
        }
        if heard && (elapsed - lastVoice >= 1.25 || elapsed >= 45) { return .finish }
        if !heard && elapsed >= 9 { return .silent }
        return .listen
    }
}

struct ShifangPrayer: View {
    let place: ShifangPlace
    @StateObject private var dialogue = ShifangDialogue()
    @Environment(\.scenePhase) private var phase
    @State private var importing = false

    var body: some View {
        List {
            Section {
                if let config = dialogue.config {
                    Label(config.enabled ? (config.templeVoice ? L10n.text("问玄 AI · 合成语音") : L10n.text("问玄 AI · 文字回应")) : L10n.text("暂未开放"),
                          systemImage:config.enabled ? "waveform" : "mic.slash")
                        .foregroundStyle(Color.accentDefault)
                } else if dialogue.error == nil {
                    ProgressView()
                }
                ForEach(Array(dialogue.history.enumerated()),id:\.offset) { _, turn in
                    VStack(alignment:.leading,spacing:6) {
                        Text(turn["role"] == "user" ? L10n.text("我") : place.name).font(.caption).foregroundStyle(.secondary)
                        Text(turn["content"] ?? "").font(AppTypography.reading).textSelection(.enabled)
                    }.padding(.vertical,4)
                }
                if let error = dialogue.error {
                    Text(error).foregroundStyle(Color.stateError)
                    if dialogue.config == nil { Button(L10n.text("重试")) { Task { await dialogue.load(place) } } }
                }
            }
            if dialogue.config?.enabled == true {
                Section {
                    if dialogue.config?.templeVoice == true {
                        recordingControls
                    }
                    if dialogue.ready {
                        TextField(L10n.text("说说你的心愿"),text:$dialogue.text,axis:.vertical).lineLimit(2...8)
                        HStack {
                            Text("\(dialogue.text.utf16.count) / 800").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            Spacer()
                            Button(L10n.text("发送"),systemImage:"arrow.up") { dialogue.sendText(place) }
                                .buttonStyle(.borderedProminent)
                                .disabled(dialogue.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || dialogue.text.utf16.count > 800)
                        }
                    } else {
                        HStack {
                            if dialogue.stage == .sending || dialogue.stage == .preparing { ProgressView().controlSize(.small) }
                            Text(dialogue.status).font(.callout)
                            Spacer()
                            Button((dialogue.stage == .listening ? L10n.text("取消录音") : L10n.text("停止"))) { dialogue.stop() }.buttonStyle(.bordered)
                        }
                    }
                    if dialogue.ready && dialogue.hasReply {
                        Button(L10n.text("重听"),systemImage:"speaker.wave.2") { dialogue.replay() }
                    }
                    if !dialogue.history.isEmpty {
                        Button(L10n.text("清空本次对话"),role:.destructive) { dialogue.clear() }
                    }
                } footer: {
                    Text(L10n.text("录音发送至问玄服务听写，回复使用每日问答次数。开启连续对话后，播完会自动听下一句；点停止或离开页面即关闭。对话只在本次页面保留。"))
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .workspaceTitle(place.name)
        .task(id:place.id) { await dialogue.load(place) }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.audio]) { selection in
            if case .success(let url) = selection { dialogue.sendFile(url,place) }
        }
        .onChange(of:phase) { _,state in
            if state == .background || (state == .inactive && dialogue.stage != .preparing) { dialogue.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)) { _ in dialogue.stop() }
        .onDisappear { dialogue.clear() }
    }

    private var recordingControls: some View {
        Group {
            Toggle(L10n.text("连续对话"),isOn:$dialogue.continuous)
                .onChange(of:dialogue.continuous) { _, enabled in
                    if !enabled && dialogue.stage == .next { dialogue.stop() }
                }
            if dialogue.ready || dialogue.stage == .listening {
                HStack {
                    let recording = dialogue.stage == .listening
                    Button {
                        if recording { dialogue.finishRecording() } else { dialogue.listen(place) }
                    } label: {
                        Label((recording ? L10n.text("说完了") : L10n.text("说出心愿")),systemImage:recording ? "stop.fill" : "mic.fill")
                            .frame(maxWidth:.infinity,minHeight:42)
                    }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("shifang.mic")
                    if !recording {
                        Button { importing = true } label: {
                            Label(L10n.text("导入并发送短语音"),systemImage:"waveform.badge.plus").frame(minHeight:44)
                        }.buttonStyle(.borderless)
                    }
                }
            }
            if dialogue.stage == .listening {
                ProgressView(value:min(1,dialogue.level*6)).tint(Color.accentDefault)
                    .accessibilityLabel(L10n.text("麦克风音量"))
            }
        }
    }
}

@MainActor private final class ShifangDialogue: ObservableObject {
    struct Config: Decodable { let enabled, templeVoice: Bool }
    struct Reply: Decodable { let text: String; let heard, audio: String? }
    enum Stage { case idle, preparing, listening, sending, speaking, next }
    @Published var continuous = false
    @Published var text = ""
    @Published private(set) var config: Config?
    @Published private(set) var error: String?
    @Published private(set) var history = [[String:String]]()
    @Published private(set) var stage = Stage.idle
    @Published private(set) var elapsed = 0
    @Published private(set) var level = 0.0
    private var work: Task<Void,Never>?
    private var mic: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private let speech = AVSpeechSynthesizer()
    private var last: Reply?
    private var sessionActive = false
    private var manualFinish = false
    var ready: Bool { stage == .idle && config?.enabled == true }
    var hasReply: Bool { last != nil }
    var status: String {
        switch stage {
        case .idle: return ""
        case .preparing: return L10n.text("正在打开麦克风")
        case .listening: return L10n.text("正在听 · \(elapsed) / 45 秒")
        case .sending: return L10n.text("正在回应")
        case .speaking: return L10n.text("正在朗读")
        case .next: return L10n.text("准备听下一句")
        }
    }

    func load(_ place:ShifangPlace) async {
        error = nil
        do {
            let data: Config = try await ShifangAPI.request("voiceInfo",site:place.site,["hall":place.hall])
            if !Task.isCancelled { config = data }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func clear() {
        stop()
        text = ""
        history = []
        error = nil
        last = nil
    }

    func stop() {
        work?.cancel()
        work = nil
        continuous = false
        release()
        stage = .idle
    }

    private func release() {
        mic?.stop()
        mic?.deleteRecording()
        mic = nil
        level = 0
        player?.stop()
        player = nil
        if speech.isSpeaking { speech.stopSpeaking(at:.immediate) }
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
            sessionActive = false
        }
    }

    func finishRecording() { manualFinish = true }

    private func perform(_ action:@escaping @MainActor () async throws -> Void) {
        guard ready else { return }
        error = nil
        stage = .preparing
        work = Task {
            do { try await action() }
            catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
                continuous = false
            }
            if !Task.isCancelled {
                release()
                stage = .idle
                work = nil
            }
        }
    }

    func sendText(_ place: ShifangPlace) {
        let question = text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !question.isEmpty && question.utf16.count <= 800 else { return }
        perform { [self] in try await ask(place,question:question) }
    }

    func sendFile(_ file:URL,_ place:ShifangPlace) {
        perform { [self] in
            stage = .sending
            let bytes = try await Task.detached(priority:.userInitiated) {
                let scoped = file.startAccessingSecurityScopedResource()
                defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                return try Self.wave(file)
            }.value
            try Task.checkCancellation()
            try await ask(place,audio:bytes)
        }
    }

    func replay() {
        guard let last else { return }
        perform { [self] in try await play(last) }
    }

    func listen(_ place:ShifangPlace) {
        guard config?.templeVoice == true else { return }
        perform { [self] in
            let handsFree = continuous
            guard await AVAudioApplication.requestRecordPermission() else {
                throw APIError.serverError(403,L10n.text("请在系统设置中允许使用麦克风，或改用文字。"))
            }
            repeat {
                try Task.checkCancellation()
                guard UIApplication.shared.applicationState == .active else { return }
                let audio = try await record()
                try Task.checkCancellation()
                try await ask(place,audio:audio)
                if !handsFree || !continuous { return }
                stage = .next
                try await Task.sleep(for:.milliseconds(350))
            } while continuous
        }
    }

    private func record() async throws -> Data {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord,mode:.default,options:[.defaultToSpeaker])
        try session.setActive(true)
        sessionActive = true
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
        let recorder = try AVAudioRecorder(url:file,settings:[
            AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:16000.0,AVNumberOfChannelsKey:1,
            AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false
        ])
        mic = recorder
        defer {
            recorder.stop()
            recorder.deleteRecording()
            if mic === recorder { mic = nil; release() }
        }
        recorder.isMeteringEnabled = true
        guard recorder.record(forDuration:45) else { throw URLError(.cannotCreateFile) }
        elapsed = 0
        manualFinish = false
        stage = .listening
        var gate = ShifangSpeechBoundary()
        while recorder.isRecording && !manualFinish {
            try await Task.sleep(for:.milliseconds(65))
            recorder.updateMeters()
            let current = recorder.currentTime
            elapsed = Int(current)
            level = pow(10,Double(recorder.averagePower(forChannel:0))/20)
            let step = gate.observe(level:level,elapsed:current)
            if step == .silent { throw APIError.serverError(400,L10n.text("没有听到说话，已关闭麦克风。")) }
            if step == .finish { break }
        }
        try Task.checkCancellation()
        recorder.stop()
        return try Self.wave(file)
    }

    private func ask(_ place:ShifangPlace,question:String? = nil,audio:Data? = nil) async throws {
        stage = .sending
        var body:[String:Any] = ["hall":place.hall,"turns":Array(history.suffix(8))]
        body["audio"] = audio?.base64EncodedString()
        body["text"] = question
        let reply:Reply = try await ShifangAPI.request(audio == nil ? "ask":"talk",site:place.site,body)
        try Task.checkCancellation()
        if question != nil { text = "" }
        history.append(["role":"user","content":reply.heard ?? question ?? L10n.text("语音心愿")])
        history.append(["role":"assistant","content":reply.text])
        last = reply
        try await play(reply)
    }

    private func play(_ reply:Reply) async throws {
        try Task.checkCancellation()
        guard UIApplication.shared.applicationState == .active else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback,mode:.spokenAudio)
        try session.setActive(true)
        sessionActive = true
        stage = .speaking
        if let encoded = reply.audio, let data = Data(base64Encoded:encoded) {
            let sound = try AVAudioPlayer(data:data)
            player = sound
            guard sound.play() else { throw APIError.serverError(500,L10n.text("暂时无法播放，请重听。")) }
            while sound.isPlaying { try await Task.sleep(for:.milliseconds(80)) }
        } else {
            let utterance = AVSpeechUtterance(string:reply.text)
            utterance.voice = AVSpeechSynthesisVoice(language:"zh-CN")
            speech.speak(utterance)
            while speech.isSpeaking { try await Task.sleep(for:.milliseconds(80)) }
        }
        try Task.checkCancellation()
        release()
    }

    // AVAudioRecorder can include metadata chunks. Send only canonical mono PCM.
    nonisolated static func wave(_ file:URL) throws -> Data {
        let input = try AVAudioFile(forReading:file)
        let duration = Double(input.length)/input.processingFormat.sampleRate
        guard duration >= 0.25, duration <= 45, let format = AVAudioFormat(commonFormat:.pcmFormatInt16,sampleRate:16000,channels:1,interleaved:false),
              let converter = AVAudioConverter(from:input.processingFormat,to:format),
              let source = AVAudioPCMBuffer(pcmFormat:input.processingFormat,frameCapacity:4096),
              let result = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(ceil(duration*16000)))
        else { throw APIError.serverError(400,L10n.text("请选择 45 秒以内的清晰语音。")) }
        var problem: NSError?
        let status = converter.convert(to:result,error:&problem) { requested,state in
            let remaining = input.length - input.framePosition
            guard remaining > 0 else { state.pointee = .endOfStream; return nil }
            do {
                let count = min(requested,source.frameCapacity,AVAudioFrameCount(clamping:remaining))
                try input.read(into:source,frameCount:count)
                state.pointee = source.frameLength == 0 ? .endOfStream : .haveData
                return source.frameLength == 0 ? nil : source
            } catch {
                state.pointee = .noDataNow
                return nil
            }
        }
        if let problem { throw problem }
        guard status != .error && status != .inputRanDry, result.frameLength >= 4000, let samples = result.int16ChannelData?[0] else {
            throw APIError.serverError(400,L10n.text("无法读取语音，请重新录制。"))
        }
        let length = Int(result.frameLength)*2
        var payload = Data()
        func field(_ value:Int,_ count:Int=4) {
            for i in 0..<count { payload.append(UInt8(truncatingIfNeeded:value >> (8*i))) }
        }
        payload.append(contentsOf:"RIFF".utf8)
        field(36+length)
        payload.append(contentsOf:"WAVEfmt ".utf8)
        field(16); field(1,2); field(1,2); field(16000); field(32000); field(2,2); field(16,2)
        payload.append(contentsOf:"data".utf8)
        field(length)
        payload.append(Data(bytes:samples,count:length))
        return payload
    }
}
