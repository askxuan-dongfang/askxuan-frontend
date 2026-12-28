import AVFoundation
import SwiftUI
@preconcurrency import WebRTC

/// Media stays in WebRTC. The booking service authorizes the conversation
/// and exchanges the same descriptions and ICE candidates as the other clients.
@MainActor final class ChatCallController: NSObject, ObservableObject {
    private struct Capabilities: Decodable {
        struct Server: Decodable { let urls: [String]; let username: String; let credential: String }
        let enabled: Bool
        let iceServers: [Server]
    }
    struct Call: Decodable {
        let id, kind, callerId, calleeId, state, offer, answer: String
    }
    private struct Response: Decodable {
        struct Signal: Decodable { let id: Int64; let candidate: String }
        let call: Call?
        let signals: [Signal]?
    }
    private struct Candidate: Codable {
        let candidate: String
        let sdpMid: String?
        let sdpMLineIndex: Int32
    }

    @Published private(set) var call: Call?
    @Published private(set) var enabled = false
    @Published private(set) var busy = false
    @Published private(set) var connectedAt: Date?
    @Published private(set) var local: RTCVideoTrack?
    @Published private(set) var remote: RTCVideoTrack?
    @Published var muted = false { didSet { audio?.isEnabled = !muted } }
    @Published var cameraOn = true { didSet { local?.isEnabled = cameraOn } }
    @Published var error: String?

    var presented: Bool { busy || call != nil }
    var incoming: Bool { call?.state == "ringing" && call?.calleeId == identity }
    private let base: String
    private let identity: String
    private var servers: [RTCIceServer] = []
    private var transport: RTCPeerConnection?
    private var camera: RTCCameraVideoCapturer?
    private var audio: RTCAudioTrack?
    private var outgoing: [Candidate] = []
    private var cursor: Int64 = 0
    private var active = false
    private let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
    private static let factory: RTCPeerConnectionFactory = {
        RTCInitializeSSL()
        return RTCPeerConnectionFactory(encoderFactory: RTCDefaultVideoEncoderFactory(),
                                        decoderFactory: RTCDefaultVideoDecoderFactory())
    }()

    init(thread: String, identity: String) {
        self.base = "chats/" + thread
        self.identity = identity
    }

    func monitor() async {
        active = true
        guard let options: Capabilities = try? await ChatNativeAPI.get(base + "/call-capabilities"),
              options.enabled, active else { return }
        servers = options.iceServers.map { RTCIceServer(urlStrings: $0.urls, username: $0.username, credential: $0.credential) }
        enabled = true
        var nextHeartbeat = Date()
        while !Task.isCancelled && active {
            if !busy && (call != nil || UIApplication.shared.applicationState == .active) {
                let id = call?.id
                let path = base + "/calls" + (id.map { "/" + $0 } ?? "")
                do {
                    let status: Response = try await ChatNativeAPI.get(path, query: [.init(name: "after", value: String(cursor))])
                    if active && !busy && id == call?.id {
                        try await apply(status)
                        if let call, call.state == "active", Date() >= nextHeartbeat {
                            let _: Response = try await ChatNativeAPI.post(base + "/calls/" + call.id, ["action":"heartbeat"])
                            nextHeartbeat = Date().addingTimeInterval(10)
                        }
                    }
                } catch {
                    if !Task.isCancelled && call != nil { self.error = "通话连接不稳定，正在重试" }
                }
            }
            try? await Task.sleep(for: .seconds(call == nil ? 3 : 1))
        }
    }

    private func apply(_ status: Response) async throws {
        guard let call = status.call else { return }
        if !["active", "ringing"].contains(call.state) {
            reset()
            if call.state == "rejected" { error = "对方暂不方便接听" }
            if call.state == "missed" { error = "对方未接听" }
            return
        }
        if transport == nil && (call.calleeId != identity || call.state != "ringing") { return }
        self.call = call
        guard let transport else { return }
        if call.callerId == identity && !call.answer.isEmpty && transport.remoteDescription == nil {
            try await transport.setRemoteDescription(RTCSessionDescription(type: .answer, sdp: call.answer))
        }
        guard transport.remoteDescription != nil else { return }
        for signal in status.signals ?? [] where signal.id > cursor {
            let value = try JSONDecoder().decode(Candidate.self, from: Data(signal.candidate.utf8))
            let candidate = RTCIceCandidate(sdp: value.candidate, sdpMLineIndex: value.sdpMLineIndex, sdpMid: value.sdpMid)
            try await transport.add(candidate)
            cursor = signal.id
        }
    }

    private func connect(video: Bool) async throws -> RTCPeerConnection {
        guard await AVAudioApplication.requestRecordPermission() else { throw ChatUpload.Failure.microphone }
        if video, !(await AVCaptureDevice.requestAccess(for: .video)) {
            throw NSError(domain: "Chat", code: 1, userInfo: [NSLocalizedDescriptionKey: "请在系统设置中允许摄像头访问"])
        }
        guard active && busy else { throw CancellationError() }
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        config.iceServers = servers
        guard let pc = Self.factory.peerConnection(with: config, constraints: constraints, delegate: self) else {
            throw URLError(.cannotConnectToHost)
        }
        transport = pc
        let audio = Self.factory.audioTrack(withTrackId: "voice")
        self.audio = audio
        pc.add(audio, streamIds: ["consultation"])
        if video {
            let source = Self.factory.videoSource()
            let capture = RTCCameraVideoCapturer(delegate: source)
            guard let device = RTCCameraVideoCapturer.captureDevices().first(where: { $0.position == .front }),
                  let format = RTCCameraVideoCapturer.supportedFormats(for: device)
                    .filter({ $0.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 24 && $0.minFrameRate <= 24 } })
                    .min(by: { abs($0.formatDescription.dimensions.width - 640) < abs($1.formatDescription.dimensions.width - 640) })
            else { throw NSError(domain: "Chat", code: 2, userInfo: [NSLocalizedDescriptionKey: "摄像头不可用"]) }
            self.camera = capture
            try await capture.startCapture(with: device, format: format, fps: 24)
            guard transport === pc else { await capture.stopCapture(); throw CancellationError() }
            let track = Self.factory.videoTrack(with: source, trackId: "camera")
            local = track
            pc.add(track, streamIds: ["consultation"])
        }
        return pc
    }

    func start(video: Bool) async {
        guard !busy, enabled, call == nil || incoming else { return }
        busy = true
        error = nil
        let invitation = call
        defer { busy = false }
        do {
            let pc = try await connect(video: video)
            let localSDP: RTCSessionDescription
            if let invitation {
                try await pc.setRemoteDescription(RTCSessionDescription(type: .offer, sdp: invitation.offer))
                localSDP = try await pc.answer(for: constraints)
            } else {
                localSDP = try await pc.offer(for: constraints)
            }
            try await pc.setLocalDescription(localSDP)
            guard transport === pc else { return }
            let result: Response
            if let invitation {
                result = try await ChatNativeAPI.post(base + "/calls/" + invitation.id, ["action":"accept", "sdp": localSDP.sdp])
            } else {
                let payload = ["action":"start", "kind":video ? "video" : "audio", "sdp":localSDP.sdp, "clientId":UUID().uuidString]
                result = try await ChatNativeAPI.post(base + "/calls", payload)
            }
            guard let call = result.call else { throw URLError(.badServerResponse) }
            guard transport === pc else { terminate(call, reject: false); return }
            try await apply(result)
            let buffered = outgoing
            outgoing.removeAll()
            for candidate in buffered { send(candidate, to: call) }
        } catch {
            reset()
            if !(error is CancellationError) { self.error = error.localizedDescription }
        }
    }

    private func send(_ candidate: Candidate, to call: Call) {
        guard let data = try? JSONEncoder().encode(candidate) else { return }
        let event = ["action":"candidate", "clientId":UUID().uuidString, "candidate":String(decoding: data, as: UTF8.self)]
        Task {
            for i in 1...3 where self.call?.id == call.id {
                if let _: Response = try? await ChatNativeAPI.post(base + "/calls/" + call.id, event) { return }
                try? await Task.sleep(for: .milliseconds(500 * i))
            }
        }
    }

    private func terminate(_ call: Call, reject: Bool) {
        Task {
            let _: Response? = try? await ChatNativeAPI.post(base + "/calls/" + call.id, ["action":reject ? "reject" : "end"])
        }
    }

    func finish(leaving: Bool = false) {
        if leaving { active = false }
        if let call { terminate(call, reject: incoming) }
        reset()
    }

    private func reset() {
        transport?.delegate = nil
        transport?.close()
        transport = nil
        camera?.stopCapture()
        camera = nil
        local = nil
        remote = nil
        audio = nil
        call = nil
        busy = false
        muted = false
        cameraOn = true
        cursor = 0
        connectedAt = nil
        outgoing.removeAll()
    }
}

extension ChatCallController: RTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCSignalingState) {}
    nonisolated func peerConnectionShouldNegotiate(_ pc: RTCPeerConnection) {}
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCIceGatheringState) {}
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didOpen channel: RTCDataChannel) {}

    nonisolated func peerConnection(_ pc: RTCPeerConnection, didAdd stream: RTCMediaStream) {
        Task { @MainActor in if transport === pc { remote = stream.videoTracks.first } }
    }
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didAdd receiver: RTCRtpReceiver, streams: [RTCMediaStream]) {
        Task { @MainActor in if transport === pc, let track = receiver.track as? RTCVideoTrack { remote = track } }
    }
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCIceConnectionState) {
        Task { @MainActor in
            guard transport === pc else { return }
            switch state {
            case .connected, .completed:
                if connectedAt == nil { connectedAt = Date() }
                error = nil
            case .failed: error = "网络连接中断，请结束后重新呼叫"
            default: break
            }
        }
    }
    nonisolated func peerConnection(_ pc: RTCPeerConnection, didGenerate ice: RTCIceCandidate) {
        let value = Candidate(candidate: ice.sdp, sdpMid: ice.sdpMid, sdpMLineIndex: ice.sdpMLineIndex)
        Task { @MainActor in
            guard transport === pc else { return }
            if let call { send(value, to: call) } else { outgoing.append(value) }
        }
    }
}

private struct CallVideo: UIViewRepresentable {
    let track: RTCVideoTrack
    func makeCoordinator() -> RTCVideoTrack { track }
    func makeUIView(context: Context) -> RTCMTLVideoView {
        let view = RTCMTLVideoView(frame: .zero)
        view.videoContentMode = .scaleAspectFill
        track.add(view)
        return view
    }
    func updateUIView(_ view: RTCMTLVideoView, context: Context) {}
    static func dismantleUIView(_ view: RTCMTLVideoView, coordinator: RTCVideoTrack) { coordinator.remove(view) }
}

struct ChatCallPanel: View {
    @ObservedObject var calls: ChatCallController
    let peer: String
    var body: some View {
        ZStack {
            Color.bgPrimary.ignoresSafeArea()
            if let remote = calls.remote { CallVideo(track: remote).id(ObjectIdentifier(remote)) }
            VStack(spacing: 18) {
                if let local = calls.local, calls.cameraOn {
                    CallVideo(track: local).frame(width: 112, height: 156)
                        .clipShape(RoundedRectangle(cornerRadius: 18)).frame(maxWidth: .infinity, alignment: .trailing)
                }
                Spacer()
                VStack(spacing: 8) {
                    Text(verbatim: peer).font(.title2)
                    if let error = calls.error { Text(L10n.lookup(error)) }
                    else if let started = calls.connectedAt { Text(started, style: .timer).monospacedDigit() }
                    else {
                        let incoming = calls.call?.kind == "video" ? "邀请你视频通话" : "邀请你语音通话"
                        Text(L10n.lookup(calls.busy ? "正在准备通话…" : calls.incoming ? incoming : calls.call?.state == "active" ? "正在建立连接…" : "正在等待对方接听…"))
                    }
                }.padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
                HStack(spacing: 18) {
                    if calls.incoming {
                        Button(L10n.text("接听"), systemImage: "phone.fill") {
                            Task { await calls.start(video: calls.call?.kind == "video") }
                        }.tint(.green).disabled(calls.busy)
                    } else {
                        Button(L10n.text("静音"), systemImage: calls.muted ? "mic.slash" : "mic") { calls.muted.toggle() }
                        if calls.local != nil {
                            Button(L10n.text("摄像头"), systemImage: calls.cameraOn ? "video" : "video.slash") { calls.cameraOn.toggle() }
                        }
                    }
                    Button(L10n.lookup(calls.incoming ? "拒绝" : "挂断"), systemImage: "phone.down.fill") { calls.finish() }.tint(.red)
                }
                .labelStyle(.iconOnly).buttonStyle(.borderedProminent).buttonBorderShape(.circle).controlSize(.extraLarge)
            }.padding()
        }
    }
}
