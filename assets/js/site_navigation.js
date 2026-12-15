// The site header lives outside the LiveView that Phoenix replaces.
export function initSiteNavigation() {
  const header = document.getElementById("site-navigation");
  if (!header) return;

  const create = header.querySelector("#desktop-new-grid-nav-link");
  const createPath = create?.getAttribute("href");

  function syncCreateLink() {
    if (!create) return;
    // Use the library's own destination, including its current folder and filters.
    const local = document.getElementById("learning-new-grid-tab");
    const path = local?.getAttribute("href") || createPath;
    if (create.getAttribute("href") !== path) create.setAttribute("href", path);
  }

  let focusAfterMount = false;
  let pending;
  let timer;
  function clear() {
    clearTimeout(timer);
    pending?.removeAttribute("data-nav-pending");
    pending = null;
  }

  function start(event) {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey ||
        event.shiftKey || event.altKey) return;
    const link = event.target.closest?.("#site-navigation a[href], .workspace-site-links a[href], .workspace-site-home");
    if (!link || link.target || link.hasAttribute("download") || link.dataset.method ||
        link.origin !== location.origin) return;
    if (link === create) {
      const question = document.querySelector("#learning-create-grid:not([hidden]) #new-idea-input");
      if (question) {
        // Keep the current draft when the header action is used a second time.
        event.preventDefault();
        event.stopPropagation();
        question.focus();
        return;
      }
    }
    clear();
    pending = link;
    link.setAttribute("data-nav-pending", "");
    timer = setTimeout(clear, 5000);
  }

  function sync(event) {
    if (event.type === "pageshow") syncCreateLink();
    const fromMenu = pending?.closest("#account-menu");
    clear();
    if (event.type === "phx:navigate" && !event.detail?.patch) {
      header.querySelector("#account-menu")?.hidePopover?.();
      focusAfterMount = !!fromMenu && !location.hash;
    }
    for (const link of header.querySelectorAll("[data-site-page]")) {
      if (link.pathname === location.pathname) link.setAttribute("aria-current", "page");
      else link.removeAttribute("aria-current");
    }
    const signup = header.querySelector("#global-sign-up-link");
    if (signup) {
      const home = location.pathname === "/";
      signup.href = home ? signup.dataset.homeRegistration : signup.dataset.registration;
      if (home) signup.dataset.preserveAuthReturn = "false";
      else delete signup.dataset.preserveAuthReturn;
    }
  }

  // phx:navigate runs before LiveView inserts the destination's main element.
  function finishMount(event) {
    if (!focusAfterMount || event.detail?.kind !== "initial") return;
    focusAfterMount = false;
    document.getElementById("main-content")?.focus({ preventScroll: true });
  }

  function updateProfileLink({ detail }) {
    const link = header.querySelector("#account-profile-link");
    if (link && detail.path?.startsWith("/u/")) link.setAttribute("href", detail.path);
  }

  document.addEventListener("click", start);
  document.addEventListener("phx:update", syncCreateLink);
  window.addEventListener("phx:profile-path", updateProfileLink);
  window.addEventListener("phx:navigate", sync);
  window.addEventListener("phx:page-loading-stop", finishMount);
  window.addEventListener("pageshow", sync);
  window.addEventListener("pagehide", clear);
  return () => {
    clear();
    document.removeEventListener("click", start);
    document.removeEventListener("phx:update", syncCreateLink);
    window.removeEventListener("phx:profile-path", updateProfileLink);
    window.removeEventListener("phx:navigate", sync);
    window.removeEventListener("phx:page-loading-stop", finishMount);
    window.removeEventListener("pageshow", sync);
    window.removeEventListener("pagehide", clear);
  };
}
