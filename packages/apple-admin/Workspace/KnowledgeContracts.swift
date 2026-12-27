import Foundation

extension Dictionary where Key == String, Value == Any {
    func kbRows(_ key: String) -> [AdminRecord] { self[key] as? [AdminRecord] ?? [] }
    func kbObject(_ key: String) -> AdminRecord { self[key] as? AdminRecord ?? [:] }
    func kbInt(_ key: String) -> Int { self[key] as? Int ?? 0 }
    func kbFlag(_ key: String) -> Bool { self[key] as? Bool == true }
    func kbStrings(_ key: String) -> [String] { self[key] as? [String] ?? [] }
    var kbNode: String { firstText("slug", "id") }
}

enum KnowledgeContract {
    static let root = "/ai/admin/knowledge-bases"
    static let library = "/ai/admin/model-library"
    static let formats = ["pdf", "docx", "xlsx", "csv", "txt", "md"]

    static func modelOptions(_ library: AdminRecord, role: String) -> [AdminRecord] {
        library.kbRows("list").compactMap { model in
            let id = model.kbObject("bindings").firstText(role)
            guard !id.isEmpty else { return nil }
            let name = model.firstText("name", "model")
            let detail = model.firstText("model")
            let provider = model.firstText("provider")
            return ["id": id, "label": [name, name == detail ? "" : detail, provider].filter { !$0.isEmpty }.joined(separator: " · ")]
        }
    }

    static func source(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (1...500).contains(value.unicodeScalars.count) ? value : nil
    }

    static func locator(_ row: AdminRecord) -> String {
        var parts = [String]()
        for (key, title) in [("page","页码"), ("slide","幻灯片"), ("block","段落")] where row.kbInt(key) > 0 {
            parts.append(L10n.lookup(title) + " " + row.firstText(key))
        }
        if !row.firstText("sheet").isEmpty { parts.append(row.firstText("sheet")) }
        let a = row.kbInt("row_start"), b = row.kbInt("row_end")
        if a > 0 { parts.append(L10n.lookup("行") + " " + (b > a ? "\(a)–\(b)" : "\(a)")) }
        return parts.joined(separator: " · ")
    }

    static func validSlug(_ slug: String) -> Bool {
        (1...200).contains(slug.unicodeScalars.count)
            && slug.rangeOfCharacter(from: CharacterSet(charactersIn: "\\%?#\0\r\n")) == nil
            && !slug.components(separatedBy: "/").contains(where: { ["", ".", ".."].contains($0) })
    }

    static func status(_ raw: String) -> String {
        L10n.lookup([
            "completed":"解析完成", "pending":"等待处理", "processing":"解析中", "finalizing":"知识整理中",
            "deleting":"删除中", "failed":"处理失败", "draft":"草稿", "published":"已发布", "archived":"已归档",
            "concept":"概念", "entity":"实体", "overview":"综述", "summary":"摘要", "index":"索引",
            "failed_fallback":"重排失败，已使用混合检索", "no_matching_entities":"未找到关联实体",
            "unavailable_fallback":"图谱暂不可用"
        ][raw] ?? raw)
    }
}

struct KnowledgeRetrieval {
    var candidateCount = 12
    var resultCount = 5
    var rerankModel = ""
    var rerankRequired = false
    var graphEnabled = false

    func payload(_ query: String) -> AdminRecord {
        let policy: AdminRecord = [
            "candidateCount": candidateCount, "resultCount": min(candidateCount, resultCount),
            "rerankModel": rerankModel, "rerankRequired": !rerankModel.isEmpty && rerankRequired,
            "graphEnabled": graphEnabled
        ]
        return ["query": query.trimmingCharacters(in: .whitespacesAndNewlines), "retrieval": policy]
    }
}

struct KnowledgeWikiDraft: Equatable {
    var slug = ""
    var title = ""
    var summary = ""
    var content = ""
    var status = "draft"
    var version = 0

    init(_ value: AdminRecord = [:]) {
        slug = value.firstText("slug")
        title = value.firstText("title")
        summary = value.firstText("summary")
        content = value.firstText("content")
        status = value["status"] as? String ?? "draft"
        version = value.kbInt("version")
    }

    var valid: Bool {
        KnowledgeContract.validSlug(slug) && !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
            && title.unicodeScalars.count <= 200 && summary.unicodeScalars.count <= 1000
            && content.unicodeScalars.count <= 60000 && content.utf8.count <= 180000
            && ["draft", "published", "archived"].contains(status)
    }
    var payload: AdminRecord {
        ["slug":slug,"title":title,"summary":summary,"content":content,"status":status,"version":version]
    }
    func restore(_ target: Int) -> AdminRecord? {
        guard target > 0 && target < version else { return nil }
        return ["slug":slug, "version":version, "issue":String(target)]
    }
}
