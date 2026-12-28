#if DEBUG && NATIVE_ADMIN_CHECK
import SwiftUI
import Combine
import Foundation

// This URLProtocol has no upstream transport. It never contacts an account,
// resolves a hostname or sends mutations to a server.
private final class FixtureTransport: URLProtocol {
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url, url.host == "fixture.invalid" else {
            client?.urlProtocol(self,didFailWithError:URLError(.badURL)); return
        }
        let temple = request.value(forHTTPHeaderField:"X-Client-Type") == "temple-admin"
        let item:AdminRecord = ["id":"1","name":"示例记录","title":"示例项目","status":"pending","createdAt":"2026-12-27 10:00:00"]
        var response:Any = ["list":[],"total":0,"page":1,"size":20] as AdminRecord
        switch url.path {
        case "/api/v1/auth/admin/login":
            response = ["accessToken":"local-fixture","userInfo":["userId":912,"nickname":"示例管理员"]] as AdminRecord
        case "/api/v1/auth/access":
            response = ["roles":[temple ? "temple_admin":"platform_super"],"userId":912,
                "clientId":temple ? "temple-admin":"platform-admin","authzScope":temple ? "temple":"platform",
                "permissions":[],"templeCode":temple ? "example":"", "templeName":temple ? "示例寺院":""] as AdminRecord
        case "/api/v1/admin/platform/temples/1":
            response = ["temple":["id":"1","name":"示例寺院","beliefCode":"han_buddhism","shelfStatus":"off_shelf","platformStatus":"normal","regionName":"杭州","version":3] as AdminRecord, "services":[item]] as AdminRecord
        case "/api/v1/admin/platform/masters/1":
            response = ["id":"1","dharmaName":"示例师傅","manageBy":"temple","regionInherited":true,"platformStatus":"normal"] as AdminRecord
        case "/api/v1/admin/temples/masters":
            response = ["list":[["id":"1","dharmaName":"示例师傅"]],"total":1] as AdminRecord
        case "/api/v1/service-types":
            response = ["list":[["code":"S001","name":"祈福","priceRange":"88–188 元"],["code":"S002","name":"供灯"]]]
        case "/api/v1/intentions/tags":
            response = ["list":[["code":"peace","name":"求平安"]]]
        case "/api/v1/admin/temples/services", "/api/v1/admin/temples/services/1":
            let service:AdminRecord = ["id":1,"serviceCode":"S001","serviceName":"祈福","price":88.50,
                "status":"on_shelf","intentMode":"custom","intentTags":["peace"],
                "slots":[["code":"am","label":"上午场","startTime":"09:00","endTime":"11:00","capacity":12,"participationMode":"onsite","status":"enabled"],
                         ["code":"pm","label":"下午场","startTime":"14:00","endTime":"16:30","capacity":6,"participationMode":"proxy","status":"enabled"]]]
            if url.path.hasSuffix("/1") { response = service } else { response = ["list":[service]] }
        case "/api/v1/admin/temples/schedules":
            response = ["list":[["revision":1,"status":"available","timeSlots":["09:00-11:00","14:00-16:30"]] as AdminRecord]]
        case "/api/v1/admin/bookings":
            response = ["list":[["id":"1","serviceName":"祈福","status":"pending","masterName":"示例师傅","bookingDate":"2026-12-27"]],"total":1] as AdminRecord
        case "/api/v1/admin/orders":
            response = ["list":[["id":1,"orderNo":"DEMO-1","payAmount":128,"status":"paid","createTime":"2026-12-27 10:35"] as AdminRecord],"total":1] as AdminRecord
        case "/api/v1/admin/finance/overview":
            response = ["totalIncome":3860,"commissionIncome":395,"templeIncome":1280,"masterIncome":980,"shopIncome":1205]
        case "/api/v1/admin/bookings/report": response = ["totalOrders":12,"totalIncome":860,"completed":7]
        case "/api/v1/admin/temples/info": response = ["name":"示例寺院","id":"example"]
        case "/api/v1/ai/admin/agent":
            let skill:AdminRecord = ["code":"general","enabled":true,"useTool":false,"prompt":"请以中文回答。"]
            let input: AdminRecord = ["key":"topic","label":"分类","options":[["value":"a","label":"寺院"],["value":"b","label":"师傅"]]]
            let info:AdminRecord = ["code":"general","name":"日常问事","inputSchema":["fields":[input]]]
            let agent:AdminRecord = ["name":"问玄","instruction":"基于已审核的资料回答问题。","skills":[skill],"maxOutputTokens":2048,
                                     "knowledgeEnabled":true,"memoryEnabled":true,"knowledgeBaseIds":["1"]]
            response = ["revision":1,"activeVersion":1,"draftSaved":true,"runtimeMode":"harness","catalog":[info],"draft":agent] as AdminRecord
        case "/api/v1/ai/admin/knowledge-bases": response = ["list":[item]]
        case "/yunxiu/api": response = ["job":"owner","rooms":[["site":1,"title":"示例场地","zone":"东区"] as AdminRecord],"halls":[],"version":1] as AdminRecord
        default: break
        }
        let data = try! JSONSerialization.data(withJSONObject:["code":0,"data":response])
        client?.urlProtocol(self,didReceive:HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:["Content-Type":"application/json"])!,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:data)
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor enum AdminProbe {
    static let closeCreation = PassthroughSubject<Void, Never>()
    static var appeared = ""
    static var missing = Set<String>()
    static var events: [String] = []
    static var destination = ""
    static var live:Bool { ProcessInfo.processInfo.environment["ASKXUAN_LOCAL_ACCEPTANCE"]=="1" }

    static var interactive: Bool {
        live && ProcessInfo.processInfo.environment["ASKXUAN_LOCAL_INTERACTIVE"] == "1"
    }

    static func record(_ method:String, _ url:URL?, _ status:Int, _ code:Int) {
        guard live else {return}
        let path = url?.path ?? ""
        events.append([destination,method,path,String(status),String(code)].joined(separator:"\t"))
        if interactive, let file = ProcessInfo.processInfo.environment["ASKXUAN_FLOW_LOG"] {
            try? events.joined(separator:"\n").write(toFile:file,atomically:true,encoding:.utf8)
        }
    }
    static func report(_ session:AdminSession,_ suffix:String,_ text:String) {
        let name="native-"+session.role.rawValue+"-"+suffix+".txt"
        try? text.write(to:FileManager.default.temporaryDirectory.appendingPathComponent(name),atomically:true,encoding:.utf8)
    }
    static func makeSession(_ role:AdminRole) -> AdminSession {
        if live {
            let garden=ProcessInfo.processInfo.environment["ASKXUAN_LOCAL_GARDEN"]=="1"
            let base=garden ? "http://127.0.0.1:28522":"http://127.0.0.1:28080"
            return AdminSession(role:role,origin:URL(string:base)!,persistSession:false)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FixtureTransport.self]
        return AdminSession(role:role,origin:URL(string:"https://fixture.invalid")!,transport:URLSession(configuration:config))
    }

    static func signIn(_ session:AdminSession) async {
        do {
            if live {
                guard let file=ProcessInfo.processInfo.environment["ASKXUAN_INTEGRATION_LOGIN"] else { throw AdminIssue("缺少本地配置") }
                let input=try JSONDecoder().decode([String:String].self,from:Data(contentsOf:URL(fileURLWithPath:file)))
                if interactive && URL(fileURLWithPath: file).lastPathComponent == "flow.input" {
                    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("flow.input")
                    if URL(fileURLWithPath: file).resolvingSymlinksInPath() == temporary.resolvingSymlinksInPath() {
                        try FileManager.default.removeItem(at: temporary)
                    }
                }
                guard let name=input["account"],let password=input["password"],name.hasPrefix("apple") else { throw AdminIssue("非本机专用账号") }
                destination="login"
                try await session.login(account:name,password:password,proof:input)
            } else { try await session.login(account:"local",password:"fixture",proof:[:]) }
        } catch {
            report(session,"navigation","MISS login")
            if live { report(session,"http",events.joined(separator:"\n")) }
            #if os(macOS)
            NSApplication.shared.terminate(nil)
            #endif
        }
    }

    static func walk(_ session:AdminSession,_ navigation:AdminNavigation) async {
        guard session.signedIn else { return }
        let all = session.groups.flatMap(\.items)
        var paths = [String]()
        for link in all {
            for option in [link] + link.pages + link.shortcuts {
                let path = String(option.path.prefix { $0 != "?" && $0 != "#" })
                if !paths.contains(path) { paths.append(path) }
            }
        }
        let primary = paths.count
        let access = session.access?.paths.sorted() ?? []
        for template in access where !["/access-denied","/onboarding","/login"].contains(template) {
            let sample: String
            if !live { sample="1" }
            else if template.contains("/temple/detail/") { sample="T001" }
            else if template.contains("/master/detail/") || template.contains("/masters/edit/") { sample="M001" }
            else if template.hasPrefix("/bookings/") { sample="B20260630001" }
            else if template.hasPrefix("/user/detail/") { sample="4" }
            else if template.hasPrefix("/commerce/products/edit/") { sample="2" }
            else { sample="1" }
            let actual = template.replacingOccurrences(of:":id?",with:sample).replacingOccurrences(of:":id",with:sample)
            let resolved = AdminRoutes.canonical(actual,role:session.role)
            if !paths.contains(resolved) { paths.append(resolved) }
        }
        let folder = FileManager.default.temporaryDirectory
        let prefix = "native-" + session.role.rawValue + "-"
        var report = ["\(session.groups.count) groups, \(all.count) primary links, \(primary) menu destinations, \(paths.count) distinct screens"]
        for path in paths {
            guard session.canOpen(path) else { report.append("DENIED " + path); continue }
            #if os(macOS)
            NSLog("CHECK %@",path)
            #endif
            destination=path
            navigation.show(path)
            for _ in 0..<40 {
                if appeared == path { break }
                try? await Task.sleep(for:.milliseconds(75))
            }
            report.append((appeared == path ? "MOUNT " : "MISS ") + path)
            if ["/dashboard","/commerce/dashboard","/commerce/logistics","/ai/topics","/finance/overview","/settings/service-intentions","/wallet","/report","/master/detail/M001","/temple/detail/T001","/commerce/orders","/schedules","/ai","/ai/debug","/ai/context","/master/detail/1","/temple/detail/1","/services","/services/edit/1","/bookings"].contains(path) {
                // Give the crossfade and first response a chance to render before capturing.
                try? await Task.sleep(for:.seconds(path == "/services/edit/1" ? 3 : 1.5))
                let name = prefix + path.split(separator:"/").joined(separator:"-") + ".png"
                #if os(macOS)
                if let view = NSApp.windows.first(where:{$0.isVisible && $0.contentView != nil})?.contentView,
                   let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                    view.cacheDisplay(in:view.bounds,to:bitmap)
                    try? bitmap.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent(name))
                }
                #else
                if let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first?.keyWindow {
                    let image = UIGraphicsImageRenderer(bounds:window.bounds).image { _ in
                        window.drawHierarchy(in:window.bounds,afterScreenUpdates:true)
                    }
                    try? image.pngData()?.write(to:folder.appendingPathComponent(name))
                }
                #endif
            }
            // The creation form presents a system sheet. Give its open and
            // close transitions time to finish before replacing the detail.
            if path == "/master/create" {
                try? await Task.sleep(for:.milliseconds(1200))
                closeCreation.send(())
                try? await Task.sleep(for:.milliseconds(700))
            } else {
                try? await Task.sleep(for:.milliseconds(250))
            }
        }
        for path in missing.sorted() { report.append("UNMAPPED " + path) }
        navigation.show(session.homePath)
        if live { Self.report(session,"http",events.joined(separator:"\n")+"\n") }
        let summary = report.joined(separator:"\n")+"\n"
        try? summary.write(to:folder.appendingPathComponent(prefix+"navigation.txt"),atomically:true,encoding:.utf8)
        await session.logout()
        #if os(macOS)
        NSApplication.shared.terminate(nil)
        #endif
    }
}
#endif
