import Combine
import Foundation

/// Only titles and opaque IDs cross the bridge. Vue keeps ownership of route
/// checks, aliases, unsaved changes, and the current account's visible menu.
enum ManagementBridge {
    static let script = #"""
    (() => {
      const portal = window.webkit?.messageHandlers?.portal
      if (!portal || window.askXuanAdminMenu) return
      const menu = () => document.querySelector('#admin-navigation .menu-navigation')
      const field = () => menu()?.querySelector('.menu-search input')
      const text = node => node?.textContent.trim() ?? ''
      const ids = new WeakMap()
      let sequence = 0, previous, restoreRail = false, searching = false
      function id(node) {
        if (!ids.has(node)) ids.set(node, ++sequence)
        return ids.get(node)
      }
      function eligible(node) {
        if (!node || node.matches('[aria-disabled=true],:disabled')) return false
        if (node.tagName === 'BUTTON') return node.matches('.menu-block > .menu-group')
        const base = location.pathname.split('/')[1]
        return node.matches('a.menu-group[href],a.menu-link[href]') &&
          node.origin === location.origin && node.pathname.startsWith('/' + base + '/')
      }
      function entry(node) {
        return {
          id: id(node), title: node.getAttribute('aria-label') || text(node),
          detail: text(node.querySelector('small')), current: node.getAttribute('aria-current') === 'page'
        }
      }
      function links(parent) {
        return parent ? Array.from(parent.querySelectorAll('a.menu-link')).filter(eligible).map(entry) : []
      }
      function snapshot(nav) {
        const panels = Array.from(nav.querySelectorAll('.menu-children'))
        const groups = []
        for (const block of nav.querySelectorAll('.menu-block')) {
          const head = block.querySelector('.menu-group,.menu-caption')
          if (!head || (head.tagName === 'A' && !eligible(head))) continue
          const title = text(head)
          const panel = block.querySelector('.menu-children') ??
            panels.find(node => node.getAttribute('aria-label') === title)
          groups.push({
            id: id(head), title, current: block.classList.contains('is-current-group'),
            direct: head.tagName === 'A', items: links(panel)
          })
        }
        const results = nav.querySelector('.menu-results')
        if (!groups.length && !results) return null
        return {
          title: nav.getAttribute('aria-label') || '', groups,
          query: results ? field()?.value.trim() ?? '' : '', matches: links(results)
        }
      }
      function publish() {
        const nav = menu()
        const blocked = !nav || nav.closest('.is-drawer-open') ||
          /\bel-\S+-parent--hidden\b/.test(document.body.className) ||
          document.querySelector('dialog[open]') ||
          document.activeElement?.matches('input,textarea,[contenteditable=true]')
        const state = blocked ? null : snapshot(nav)
        const fingerprint = JSON.stringify(state)
        if (fingerprint === previous) return
        previous = fingerprint
        portal.postMessage({type: 'management', menu: state})
      }
      // Observe the navigation subtree, not live graphs and tables in the page.
      const changes = new MutationObserver(publish)
      function connect() {
        changes.disconnect()
        changes.observe(document.body, {childList:true, attributes:true, attributeFilter:['class']})
        const aside = document.querySelector('#admin-navigation')
        if (aside) {
          changes.observe(aside, {subtree:true, childList:true, characterData:true, attributes:true,
            attributeFilter:['aria-current','aria-label','aria-disabled','class','href']})
          changes.observe(aside.parentElement, {attributes:true, attributeFilter:['class']})
        }
        publish()
      }
      const app = document.querySelector('#app')
      if (!app) return
      new MutationObserver(connect).observe(app, {childList:true})
      for (const event of ['focusin','focusout']) document.addEventListener(event, () => queueMicrotask(publish))
      window.addEventListener('pageshow', event => {
        if (event.persisted) previous = undefined
        connect()
      })
      connect()

      function setSearch(value) {
        const input = field()
        if (!input || input.value === value) return
        input.value = value
        input.dispatchEvent(new Event('input', {bubbles:true}))
        queueMicrotask(publish)
      }
      window.askXuanAdminMenu = {
        choose(key) {
          const nav = menu()
          if (!nav) return
          const node = Array.from(nav.querySelectorAll('.menu-group,a.menu-link')).find(el => ids.get(el) === key)
          if (eligible(node)) node.click()
        },
        search(value) {
          searching = true
          // The tablet's collapsed rail doesn't render its search field.
          if (menu()?.classList.contains('is-rail')) {
            restoreRail = true
            document.querySelector('.ax-admin-nav-toggle')?.click()
          }
          queueMicrotask(() => setSearch(value))
        },
        finish() {
          if (searching) setSearch('')
          if (restoreRail && menu()?.closest('.ax-admin-shell:not(.is-collapsed)') &&
              matchMedia('(min-width: 992px)').matches) document.querySelector('.ax-admin-nav-toggle')?.click()
          if (menu()?.matches('.is-rail:has(.menu-panel)')) {
            menu().dispatchEvent(new KeyboardEvent('keydown', {key:'Escape', bubbles:true}))
          }
          searching = restoreRail = false
        }
      }
    })()
    """#

    static func search(_ query: String) -> String {
        guard let encoded = try? JSONEncoder().encode(query) else { return "" }
        let argument = String(decoding: encoded, as: UTF8.self)
        return "window.askXuanAdminMenu?.search(\(argument))"
    }

    static func choose(_ id: Int) -> String {
        "window.askXuanAdminMenu?.choose(\(id))"
    }

    static let finish = "window.askXuanAdminMenu?.finish()"
}

@MainActor
final class ManagementNavigation: ObservableObject {
    struct Menu: Decodable {
        struct Entry: Decodable, Identifiable {
            let id: Int
            let title: String
            let detail: String
            let current: Bool
        }

        struct Group: Decodable, Identifiable {
            let id: Int
            let title: String
            let current: Bool
            let direct: Bool
            let items: [Entry]
        }

        let title: String
        let groups: [Group]
        let query: String
        let matches: [Entry]
    }

    @Published private(set) var menu: Menu?

    func receive(_ payload: [String: Any]) {
        guard let value = payload["menu"] as? [String: Any],
              let data = try? JSONSerialization.data(withJSONObject: value) else {
            reset()
            return
        }
        menu = try? JSONDecoder().decode(Menu.self, from: data)
    }

    func reset() {
        if menu != nil { menu = nil }
    }
}
