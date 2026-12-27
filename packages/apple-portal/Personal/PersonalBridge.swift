import Combine
import Foundation

@MainActor
final class PersonalNavigation: ObservableObject {
    struct Tabs: Decodable, Equatable {
        struct Item: Decodable, Equatable {
            let path: String
            let title: String
            let badge: String

            var symbol: String {
                switch path {
                case "/c": "house"
                case "/m": "square.grid.2x2"
                case "/c/chats": "bubble.left.and.bubble.right"
                case "/m/chats": "envelope"
                case "/c/ai": "safari"
                case "/c/shop": "bag"
                case "/m/bookings": "calendar"
                case "/c/profile", "/m/profile": "person.crop.circle"
                default: "circle.grid.2x2"
                }
            }
        }

        let items: [Item]
        let selected: Int
        let revision: Int
        let dark: Bool
        let language: String
    }

    @Published private(set) var tabs: Tabs?

    func receive(_ payload: [String: Any]) {
        guard payload["items"] != nil,
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let state = try? JSONDecoder().decode(Tabs.self, from: data),
              state.items.indices.contains(state.selected) else {
            reset()
            return
        }
        if tabs != state { tabs = state }
    }

    func reset() {
        if tabs != nil { tabs = nil }
    }
}

/// Mirror the mounted React links, including the role's translated titles, badges
/// and selected tab. React owns replace/push semantics and any login redirects.
enum PersonalBridge {
    static let script = #"""
    (() => {
      const portal = window.webkit?.messageHandlers?.portal;
      if (!portal || window.askXuanPersonalTabs) return;
      const root = document.documentElement;
      let current, last = '', revision = 0, frame = 0;

      function read() {
        const prefix = location.pathname.split('/')[1];
        const role = { c: 'customer', m: 'master' }[prefix];
        if (!role || matchMedia('(min-width: 900px)').matches ||
            document.fullscreenElement || root.dataset.aiKeyboard === 'true' ||
            document.body.style.overflow === 'hidden' ||
            document.querySelector('dialog[open], [aria-modal="true"]')) return;

        const nav = document.querySelector(`.h5-screen[data-side="${role}"][data-tab-page="true"]:not([data-immersive], [data-courtyard-home]) > nav.h5-bottom-nav`);
        if (!nav?.offsetHeight || getComputedStyle(nav).position !== 'fixed' ||
            nav.closest('[inert], [hidden], [aria-hidden="true"]')) return;
        const links = Array.from(nav.querySelectorAll(':scope > a.h5-nav-item[href]'));
        if (links.length < 2 || links.length > 5 ||
            links.length !== nav.querySelectorAll('a,button,[role="button"]').length) return;
        const selected = links.findIndex(link => link.getAttribute('aria-current') === 'page');
        if (selected < 0) return;

        const items = [];
        for (const link of links) {
          if (!link.offsetWidth || link.origin !== location.origin || link.pathname.split('/')[1] !== prefix ||
              link.target || link.matches('[download],[inert],[hidden],[aria-hidden="true"],[aria-disabled="true"]')) return;
          const label = link.querySelector('.h5-nav-content > span:last-child');
          const title = label?.textContent.trim();
          if (!title) return;
          const sibling = label.previousElementSibling;
          const badge = sibling?.matches('span') ? sibling.textContent.trim() : '';
          items.push({ path: link.pathname, title, badge });
        }
        return { nav, links, state: { items, selected, dark: root.dataset.theme === 'dark', language: root.lang } };
      }

      function sync() {
        frame = 0;
        const next = read();
        const signature = JSON.stringify(next?.state) || '';
        if (current?.nav !== next?.nav) {
          if (current) {
            current.nav.style.removeProperty('visibility');
            current.nav.style.removeProperty('min-height');
          }
          revision++;
        } else if (signature === last) return;
        last = signature;
        current = next;
        portal.postMessage({ type: 'personal', revision, ...next?.state });
      }

      function schedule() {
        // Inactive WebKit pages can update history while their frame clock is paused.
        if (!frame) frame = document.hidden ? setTimeout(sync, 0) : requestAnimationFrame(sync);
      }

      window.askXuanPersonalTabs = {
        mounted(id, height) {
          if (!current || id !== revision) return;
          // Keep the measured box. The AI composer subtracts this exact height.
          current.nav.style.visibility = 'hidden';
          current.nav.style.minHeight = height + 'px';
        },
        select(id, index) {
          const live = read();
          if (!live || id !== revision || live.nav !== current?.nav ||
              live.state.items[index]?.path !== current.state.items[index]?.path) return;
          live.links[index]?.click();
        }
      };

      const observer = new MutationObserver(schedule);
      observer.observe(root, {
        subtree: true, childList: true, characterData: true,
        attributeFilter: ['data-side', 'data-tab-page', 'data-courtyard-home', 'data-immersive',
          'data-ai-keyboard', 'data-theme', 'lang', 'aria-current', 'href', 'aria-disabled',
          'hidden', 'inert', 'aria-hidden', 'target', 'download', 'open', 'aria-modal']
      });
      new MutationObserver(schedule).observe(document.body, { attributeFilter: ['style'] });
      window.addEventListener('resize', schedule);
      document.addEventListener('fullscreenchange', schedule);
      window.addEventListener('pageshow', () => { last = ''; schedule(); });
      schedule();
    })();
    """#
}
