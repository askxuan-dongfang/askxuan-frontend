import AVFAudio
import Foundation
import Speech

@main
struct GardenTranscriber {
    static func main() async throws {
        let installed = await SpeechTranscriber.installedLocales
        guard let chinese = installed.first(where: { $0.identifier.replacingOccurrences(of: "-", with: "_") == "zh_CN" }) else {
            throw CocoaError(.featureUnsupported)
        }
        if CommandLine.arguments.last == "--check" {
            print(chinese.identifier)
            return
        }
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let file = try AVAudioFile(forReading: url)
        let model = SpeechTranscriber(locale: chinese, preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [model])
        async let text = collect(model)
        if let end = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        print(try await text)
    }

    static func collect(_ model: SpeechTranscriber) async throws -> String {
        var output = ""
        for try await result in model.results {
            output.append(contentsOf: result.text.characters)
        }
        return output
    }
}
