import Foundation

// Offline fixture. From packages/apple-admin, extract the two value models,
// preserving the real implementation and the same dictionary decoding helpers.
// out=$(mktemp -d)
// awk '/^struct ProductCategories:/{hide=1} /^struct BraceletSnapshot /{hide=0} /^struct BraceletModeration:/{hide=1} !hide' Workspace/ManagementCatalog.swift > "$out/Catalog.swift"
// swiftc ../localization/native/AppLanguage.swift Identity/Admin{Directory.generated,Access,Session}.swift \
//   Workspace/{ResourceCatalog,AdminDisplay}.swift "$out/Catalog.swift" Tests/ManagementCatalogChecks.swift -o "$out/check"
// "$out/check"
@main enum ManagementCatalogChecks {
    static func main() throws {
        var count = 0
        func check(_ pass: Bool, _ label: String) {
            precondition(pass, label)
            count += 1
        }
        let rows: [AdminRecord] = [
            ["id":9,"parentId":3,"name":"三","level":3,"sort":0],
            ["id":4,"parentId":1,"name":"四","level":2,"sort":1],
            ["id":3,"parentId":1,"name":"二","level":2,"sort":1],
            ["id":1,"parentId":0,"name":"一","level":1,"sort":2],
            ["id":7,"parentId":0,"name":"七","level":1,"sort":1]
        ]
        let tree = try CatalogTree(rows)
        check(tree.items.map(\.id) == [7,1,3,9,4],"parents before children, sort by sort then ID")
        check(tree.items[3].title == "一 / 二 / 三","preview paths")
        check(tree.visible(collapsed:[1],search:"").map(\.id) == [7,1],"collapse entire subtree")
        check(tree.visible(collapsed:[1],search:"三").map(\.id) == [9],"search collapsed descendants")
        check(tree.parents(for:tree.items[1].category).map(\.id) == [7],"exclude self and descendants")
        let child = CatalogCategory(parent:tree.items[2].category)
        check(child.parent == 3 && child.level == 3,"new child linkage")
        check(child.payload["id"] == nil && child.payload["parentId"] as? Int == 3,"write shape")
        check((try? CatalogTree([rows[0]])) == nil,"orphan category")
        check((try? CatalogTree([rows[4],rows[4]])) == nil,"duplicate category")
        let modern = try BraceletSnapshot(#"{"version":2,"wristSizeMm":158,"fitAllowanceMm":8,"beads":[{"position":2,"materialId":1,"spec":"8mm"},{"position":0,"materialId":2,"spec":"6mm"},{"position":1,"materialId":1,"spec":"8mm"}],"cord":{"materialId":4,"subtype":"cord"}}"#)
        check(modern.beads.map { $0.firstText("materialId") } == ["2","1","1"],"published bead order")
        check(modern.wrist == 158 && modern.allowance == 8,"snapshot sizing")
        check(modern.materials.count == 3 && modern.materials[1]["quantity"] as? Int == 2,"bill grouped by material and spec")
        let legacy = try BraceletSnapshot(#"[{"materialId":3,"quantity":50},{"materialId":1,"subtype":"cord"}]"#)
        check(legacy.beads.count == 30 && legacy.cord != nil,"web-compatible legacy item cap")
        check((try? BraceletSnapshot("{}")) == nil,"invalid design has no substitute")
        check(BraceletSnapshot.removal(["status":"approved","revision":9]) == nil,"only public designs")
        check(BraceletSnapshot.removal(["status":"public","revision":0]) == nil,"missing revision")
        let removal = BraceletSnapshot.removal(["status":"public","revision":9])
        check(removal?["revision"] as? Int == 9 && removal?["status"] as? String == "rejected","revisioned removal")
        print("Management catalog PASS · \(count) checks")
    }
}
