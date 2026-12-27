import SwiftUI

/// The web header owns the current page, account, appearance and contextual
/// actions. The app adds only navigation history, quick access and system tools.
@MainActor
struct ManagementContainer<Content: View>: View {
    @ObservedObject private var session: PortalSession
    @ObservedObject private var navigation: ManagementNavigation
    @State private var showMenu = false
    @Environment(\.dynamicTypeSize) private var textSize
    private let content: Content

    init(session: PortalSession, @ViewBuilder content: () -> Content) {
        self.session = session
        self.navigation = session.management
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            content
                .background { Color("Paper").ignoresSafeArea() }
                .toolbar(.hidden, for: .navigationBar)
                .toolbar(navigation.menu == nil ? .hidden : .visible, for: .bottomBar)
                .toolbar {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button(session.text("后退", "後退", "Back"), systemImage: "chevron.backward", action: session.back)
                            .keyboardShortcut("[")
                            .accessibilityIdentifier("management.back")
                            .disabled(navigation.menu == nil || !session.canGoBack)
                        Button(session.text("前进", "前進", "Forward"),
                               systemImage: "chevron.forward", action: session.forward)
                            .keyboardShortcut("]")
                            .accessibilityIdentifier("management.forward")
                            .disabled(navigation.menu == nil || !session.canGoForward)
                        Spacer()
                        Button {
                            showMenu = true
                        } label: {
                            let label = Label(session.text("查找功能", "查找功能", "Find a feature"), systemImage: "magnifyingglass")
                            if textSize.isAccessibilitySize {
                                label.labelStyle(.iconOnly)
                            } else {
                                label.labelStyle(.titleAndIcon).lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                        .keyboardShortcut("k")
                        .disabled(navigation.menu == nil)
                        .accessibilityIdentifier("management.search")
                        .popover(isPresented: $showMenu) {
                            ManagementMenu(session: session, navigation: navigation)
                                .frame(idealWidth: 390, idealHeight: 560)
                                .presentationCompactAdaptation(.sheet)
                                .presentationDragIndicator(.visible)
                        }
                        Spacer()
                        Button(session.text("工具", "工具", "Tools"), systemImage: "ellipsis", action: session.presentTools)
                            .accessibilityIdentifier("management.tools")
                    }
                }
                .onChange(of: navigation.menu == nil) { _, unavailable in
                    if unavailable { showMenu = false }
                }
        }
    }
}

@MainActor
private struct ManagementMenu: View {
    typealias Menu = ManagementNavigation.Menu

    @ObservedObject var session: PortalSession
    @ObservedObject var navigation: ManagementNavigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var expanded: String?

    private var input: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            if let menu = navigation.menu {
                List {
                    if input.isEmpty {
                        ForEach(menu.groups) { group in
                            if group.direct {
                                destination(group.title, current: group.current, id: group.id)
                            } else {
                                DisclosureGroup(isExpanded: expansion(group)) {
                                    ForEach(group.items) { entry in
                                        destination(entry.title, current: entry.current, id: entry.id)
                                    }
                                } label: {
                                    Text(group.title)
                                        .fontWeight(group.current ? .semibold : .regular)
                                        .foregroundStyle(group.current ? Color("Jade") : Color("Ink"))
                                        .frame(minHeight: 44)
                                }
                            }
                        }
                    } else if menu.query == input {
                        ForEach(menu.matches) { entry in
                            destination(entry.title, detail: entry.detail, current: entry.current, id: entry.id)
                        }
                    }
                }
                .overlay {
                    if !input.isEmpty && menu.query == input && menu.matches.isEmpty {
                        ContentUnavailableView.search(text: input)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .background(Color("Paper"))
                .scrollDismissesKeyboard(.interactively)
                .navigationTitle(menu.title.isEmpty ? session.role.title : menu.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if #available(iOS 27.0, *) {
                        ToolbarItem(placement: .topBarPinnedTrailing) { closeButton }
                            .visibilityPriority(.high)
                    } else {
                        ToolbarItem(placement: .cancellationAction) { closeButton }
                    }
                }
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                            prompt: Text(session.text("查找功能", "查找功能", "Find a feature")))
                .onSubmit(of: .search) {
                    if input == menu.query, menu.matches.count == 1, let match = menu.matches.first {
                        select(match.id)
                    }
                }
                .onChange(of: query) { _, value in
                    session.run(ManagementBridge.search(value))
                }
                .onAppear {
                    query = menu.query
                    expanded = menu.groups.first { $0.current && !$0.items.isEmpty }?.title
                }
                .sensoryFeedback(.selection, trigger: expanded)
            }
        }
        .onDisappear { session.run(ManagementBridge.finish) }
    }

    private var closeButton: some View {
        Button(session.text("关闭", "關閉", "Close"), systemImage: "xmark") { dismiss() }
    }

    private func select(_ id: Int) {
        session.run(ManagementBridge.choose(id))
        dismiss()
    }

    private func expansion(_ group: Menu.Group) -> Binding<Bool> {
        Binding(get: { expanded == group.title }, set: { open in
            // On a phone the website only mounts one group's children at a time.
            if open && group.items.isEmpty { session.run(ManagementBridge.choose(group.id)) }
            withAnimation(reduceMotion ? nil : .snappy) {
                expanded = open ? group.title : nil
            }
        })
    }

    private func destination(_ title: String, detail: String = "", current: Bool, id: Int) -> some View {
        Button {
            select(id)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer()
                if current { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("management.destination.\(id)")
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}
