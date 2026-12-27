// Standalone simulator test host. This file is deliberately outside all six product targets.
#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import Foundation
#if ROLE_MASTER
@testable import MasterApp
#else
@testable import DongFangApp
#endif

@main @MainActor
struct NativeScreensHost: App {
    private struct Sample: Decodable {
        struct User: Decodable { let userId:Int }
        let accessToken:String
        let userInfo:User
    }

    private let routes:[String]
    private let values:[String:String]
    private let selected:Set<String>
    @State private var active=""
    @State private var mounted=""
    @State private var running=false
    @StateObject private var store=AuthStore.shared
    private let folder = FileManager.default.temporaryDirectory

    init() {
        precondition(AppConfig.usingLocalFixture && AppConfig.baseURL.host=="127.0.0.1")
        precondition([28080,28521].contains(AppConfig.baseURL.port ?? 0))
        APIClient.shared.configureBaseURL(AppConfig.baseURL)
        let folder=FileManager.default.temporaryDirectory
        let decoder=JSONDecoder()
        do {
            let login=try decoder.decode(Sample.self,from:Data(contentsOf:folder.appendingPathComponent("check.login")))
            let plan=try decoder.decode([String:[String:String]].self,from:Data(contentsOf:folder.appendingPathComponent("plan.json")))
            self.values=plan["samples"] ?? [:]
            self.routes=(plan["routes"] ?? [:]).keys.sorted()
            self.selected=Set((plan["capture"] ?? [:]).keys)
            #if ROLE_MASTER
            AuthStore.shared.didLogin(token:login.accessToken,refreshToken:nil)
            NativeChatNotifications.shared.configure { AuthStore.shared.chatIdentity }
            #else
            AuthStore.shared.didLogin(accessToken:login.accessToken,refreshToken:nil,userId:String(login.userInfo.userId),
                                      nickname:"本机验收",avatar:nil,mobile:nil)
            NativeChatNotifications.shared.configure {
                let a=AuthStore.shared
                guard a.isLoggedIn,let token=a.accessToken else { return nil }
                return ChatNotificationIdentity(role:"customer",accountID:a.userId,userID:a.userId,token:token,nickname:a.nickname)
            }
            #endif
        } catch { preconditionFailure("Missing local test fixtures") }
        AppTheme.configureAppearance()
    }

    private func destination(_ route:String) -> some View {
        NavigationStack {
            #if ROLE_MASTER
            MasterScreens(path:route,samples:values).onAppear { mounted=route }
            #else
            CustomerScreens(path:route,samples:values) { mounted=$0 }
            #endif
        }.id(route)
        .environmentObject(store)
        .appLanguage()
        .appVisualDefaults()
        .tint(Color.brandDefault)
    }

    var body:some Scene {
        WindowGroup {
            ZStack {
                if !active.isEmpty { destination(active).id(active) }
            }
            .task {
                guard !running else { return }
                running=true
                var list=[String]()
                for route in routes {
                    active=route
                    for _ in 0..<32 {
                        if mounted==route {break}
                        try? await Task.sleep(for:.milliseconds(100))
                    }
                    try? await Task.sleep(for:.milliseconds(selected.contains(route) ? 1650 : 480))
                    let ok=mounted==route
                    if selected.contains(route), ok,
                       let window=UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first?.keyWindow {
                        let shot=UIGraphicsImageRenderer(bounds:window.bounds).image { _ in
                            window.drawHierarchy(in:window.bounds,afterScreenUpdates:true)
                        }
                        let filename=route.split(separator:"/").joined(separator:"-").replacingOccurrences(of:":",with:"")+".png"
                        try? shot.pngData()?.write(to:folder.appendingPathComponent(filename))
                    }
                    list.append((ok ? "MOUNT ":"MISS ")+route)
                    try? list.joined(separator:"\n").write(to:folder.appendingPathComponent("mounted.txt"),atomically:true,encoding:.utf8)
                }
                print("END ROUTES",list.count)
                fflush(stdout)
                exit(0)
            }
        }
    }
}
#endif
