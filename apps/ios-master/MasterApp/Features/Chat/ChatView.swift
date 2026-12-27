import SwiftUI

struct ChatView: View {
    let conversationID: String
    let bookingID: String?
    @ObservedObject private var auth = AuthStore.shared

    init(conversation: MasterBookingChatConversation) {
        conversationID = conversation.id
        bookingID = conversation.bookingId.isEmpty ? nil : conversation.bookingId
    }

    init(conversationID: String) {
        self.conversationID = conversationID
        bookingID = conversationID.hasPrefix("B") ? conversationID : nil
    }

    var body: some View {
        ChatExperienceView(conversationID: conversationID, role: "master", accountID: auth.masterId ?? "")
            .toolbar {
                if let bookingID {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { BookingDetailView(bookingId: bookingID) } label: {
                            Label(L10n.text("查看预约"), systemImage: "calendar")
                        }
                    }
                }
            }
    }
}
