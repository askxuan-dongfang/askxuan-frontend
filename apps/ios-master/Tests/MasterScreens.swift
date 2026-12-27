import SwiftUI
@testable import MasterApp

/// For the isolated screenshot target only. The host supplies the navigation
/// stack, language, session and sample IDs keyed by the web route templates.
@MainActor
struct MasterScreens: View {
    let path: String
    let samples: [String: String]

    private var sample: String? {
        guard let value = samples[path]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    var body: some View {
        destination
            .appVisualDefaults()
            .tint(Color.brandDefault)
    }

    @ViewBuilder private var destination: some View {
        switch path {
        case "/m":
            WorkspaceView().rootTabPage()
        case "/m/announcements":
            NativeAnnouncementList(role: "master")
        case "/m/blessings":
            BlessingTasksView()
        case "/m/blessings/:id":
            if let sample, let task = Int64(sample), task > 0 {
                BlessingTaskDetailView(taskId: task)
            } else {
                BlessingTasksView()
            }
        case "/m/bookings":
            BookingsView().rootTabPage()
        case "/m/bookings/:id":
            if let sample {
                BookingDetailView(bookingId: sample)
            } else {
                BookingsView().rootTabPage()
            }
        case "/m/calendar":
            CalendarView()
        case "/m/chats":
            MessagesView().rootTabPage()
        case "/m/chats/:id":
            if let sample {
                ChatView(conversationID: sample)
            } else {
                MessagesView().rootTabPage()
            }
        case "/m/content":
            MediaStudioView()
        case "/m/earnings":
            EarningsView()
        case "/m/earnings/history":
            EarningsHistoryView()
        case "/m/fulfillment":
            JourneyCenterView()
        case "/m/fulfillment/:id":
            if let sample {
                JourneyDetailView(bookingId: sample)
            } else {
                JourneyCenterView()
            }
        case "/m/growth":
            GrowthProviderView().id(AuthStore.shared.sessionID)
        case "/m/login":
            LoginView()
        case "/m/onboarding":
            if AuthStore.shared.isApplicant {
                MasterOnboardingView()
            } else {
                LoginView()
            }
        case "/m/pricing":
            PricingView()
        case "/m/profile":
            ProfileView().rootTabPage()
        case "/m/reviews":
            ReviewsView()
        case "/m/service-tags":
            ServiceTagsView()
        case "/m/settings":
            SettingsView()
        default:
            ContentUnavailableView("未登记的大师端路径", systemImage: "questionmark.folder", description: Text(verbatim: path))
        }
    }
}
