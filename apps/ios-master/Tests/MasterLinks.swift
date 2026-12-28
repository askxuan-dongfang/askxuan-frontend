import Foundation

@main enum MasterLinks {
    static func main() {
        let pages = ["", "/announcements", "/blessings", "/blessings/15", "/bookings", "/bookings/B11",
                     "/calendar", "/chats", "/chats/C-10", "/content", "/earnings", "/earnings/history",
                     "/fulfillment", "/fulfillment/B11", "/growth", "/pricing", "/profile", "/reviews",
                     "/service-tags", "/settings"]
        for page in pages {
            let target = MasterLink(URL(string: "askxuan-master://open/m" + page)!)
            precondition(target?.route == "/m" + page)
        }
        let active = MasterLink(URL(string: "askxuan-master://open/m/fulfillment/B11?q=day%201#receipts")!)
        precondition(active?.focusReceipts == true && active?.record == "B11" && active?.query.first?.value == "day 1")
        let invalid = ["master://open/m", "askxuan-master://open/admin", "askxuan-master://other/m/bookings",
                       "askxuan-master://user@open/m", "askxuan-master://open/m/unknown",
                       "askxuan-master://open/m/earnings/private", "askxuan-master://open/m/blessings/0",
                       "askxuan-master://open/m/bookings/A%2FB", "askxuan-master://open/m/reviews/1",
                       "askxuan-master://open/m/login", "askxuan-master://open/m/onboarding"]
        for url in invalid { precondition(MasterLink(URL(string: url)!) == nil) }
        print("PASS \(pages.count) authenticated master routes, query and receipt fragment, \(invalid.count) invalid or identity-specific routes")
    }
}
