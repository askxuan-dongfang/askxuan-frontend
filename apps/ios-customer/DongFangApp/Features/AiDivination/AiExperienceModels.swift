import Foundation

// Same versioned payload contract as H5; results are calculated and saved by the server.
struct AiNamingInput: Codable, Equatable {
    var purpose = "name"
    var style = "nature"
    var surname = ""
    var avoid = ""
}
struct AiDecisionFactor: Codable, Equatable {
    var label: String
    var weight: Int
    var a: Int
    var b: Int
}
struct AiDecisionInput: Codable, Equatable {
    var a = "方案 A"
    var b = "方案 B"
    var constraintA = ""
    var constraintB = ""
    var factors = [AiDecisionFactor(label: L10n.text("长期价值"), weight: 3, a: 3, b: 3),
                   AiDecisionFactor(label: L10n.text("时间精力"), weight: 3, a: 3, b: 3),
                   AiDecisionFactor(label: L10n.text("当前感受"), weight: 3, a: 3, b: 3)]
}
struct AiExperienceInput: Codable, Equatable {
    var skill: String
    var naming: AiNamingInput?
    var decision: AiDecisionInput?
}
struct AiNameCharacter: Codable {
    let text: String
    let reading: String
    let meaning: String
    let source: String
}
struct AiNameCandidate: Codable, Identifiable {
    let id: String
    let name: String
    let idea: String
    let characters: [AiNameCharacter]
}
struct AiDecisionContribution: Codable {
    let label: String
    let weight: Int
    let a: Int
    let b: Int
    let contributionA: Double
    let contributionB: Double
}
struct AiDecisionComparison: Codable {
    let scoreA: Double
    let scoreB: Double
    let eligibleA: Bool
    let eligibleB: Bool
    let factors: [AiDecisionContribution]
}
struct AiExperienceResult: Codable {
    let skill: String
    let version: String
    let basis: String
    let summary: String
    let nextSteps: [String]
    let candidates: [AiNameCandidate]?
    let comparison: AiDecisionComparison?
}
struct AiExperienceData: Codable {
    let input: AiExperienceInput
    let result: AiExperienceResult
    let favorites: [String]
    let note: String
}
extension AiExperienceData {
    // Historic entries may omit optional private notes and favorites.
    init(from decoder: Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        input = try row.decode(AiExperienceInput.self, forKey: .input)
        result = try row.decode(AiExperienceResult.self, forKey: .result)
        favorites = try row.decodeIfPresent([String].self, forKey: .favorites) ?? []
        note = try row.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

extension AiExperienceInput {
    var validationIssue: String? {
        if let naming, skill == "naming" {
            let han = #"^\p{Han}*$"#
            if naming.purpose == "pen" && !naming.surname.isEmpty { return "笔名不需要填写姓氏" }
            if naming.surname.unicodeScalars.count > 2 || naming.surname.range(of: han, options: .regularExpression) == nil {
                return "姓氏最多填写两个汉字"
            }
            if naming.avoid.unicodeScalars.count > 16 || naming.avoid.range(of: han, options: .regularExpression) == nil {
                return "避用字最多填写十六个汉字"
            }
            return nil
        }
        guard let decision, skill == "decision" else { return "请检查填写的资料" }
        let alternatives = [decision.a, decision.b].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard alternatives.allSatisfy({ (1...60).contains($0.unicodeScalars.count) }), alternatives[0] != alternatives[1] else {
            return "请填写两个不同的方案，每项限 60 字"
        }
        guard [decision.constraintA, decision.constraintB].allSatisfy({
            $0.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count <= 200
        }) else { return "每项底线最多填写 200 字" }
        let names = decision.factors.map { $0.label.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard (2...6).contains(names.count), names.allSatisfy({ (1...30).contains($0.unicodeScalars.count) }),
              Set(names).count == names.count else { return "请填写 2–6 项不同的因素，每项限 30 字" }
        guard decision.factors.contains(where: { $0.weight > 0 }) else { return "至少为一个因素设置大于 0 的重要性" }
        return nil
    }
}

struct AiExperienceNote: Codable, Identifiable {
    let id: Int64
    let createdAt: String
    let data: AiExperienceData
    var displayTime: String { String(createdAt.replacingOccurrences(of: "T", with: " ").prefix(16)) }
    var title: String { data.input.skill == "naming" ? "姓名灵感" : "两难梳理" }
}
struct AiNoteSaveRequest: Encodable, Equatable {
    let input: AiExperienceInput
    let favorites: [String]
    let note: String
    let requestKey: String
}

// A stable key is retained across uncertain network retries; any payload edit gets a new key.
struct AiNoteSaveIdentity {
    private var previous: AiNoteSaveRequest?
    mutating func request(input: AiExperienceInput, favorites: [String], note: String) -> AiNoteSaveRequest {
        let ordered = favorites.sorted()
        if let previous, previous.input == input, previous.favorites == ordered, previous.note == note { return previous }
        let next = AiNoteSaveRequest(input: input, favorites: ordered, note: note, requestKey: UUID().uuidString)
        previous = next
        return next
    }
}
