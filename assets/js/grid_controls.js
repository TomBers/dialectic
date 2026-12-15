export const GridOutline = {
  mounted() {
    const dialog = this.el;
    const search = dialog.querySelector("#grid-outline-search");
    const list = dialog.querySelector("#grid-overview-items");
    const collapsed = new Set();
    let filter = "all";
    const refresh = () => {
      const query = search.value.trim().toLocaleLowerCase();
      const tree = !query && filter === "all";
      let count = 0;
      for (const row of list.querySelectorAll("[data-outline-row]")) {
        const data = row.dataset;
        const title = row.querySelector("[data-outline-title]").textContent.trim();
        const matches = filter === "all" || (filter === "recent"
          ? data.recent !== undefined : data[filter] === "true");
        row.hidden = !matches || !title.toLocaleLowerCase().includes(query) ||
          (tree && JSON.parse(data.parents).some(id => collapsed.has(id)));
        if (!row.hidden) count++;
        row.style.order = filter === "recent" ? data.recent || "" : "";
        const toggle = row.querySelector("[data-outline-collapse]");
        if (toggle) {
          toggle.hidden = !tree;
          const expanded = !collapsed.has(data.outlineRow);
          toggle.setAttribute("aria-expanded", String(expanded));
          toggle.setAttribute("aria-label", (expanded ? "Collapse " : "Expand ") + title);
        }
      }
      list.classList.toggle("flat-results", !tree);
      dialog.querySelector("#grid-outline-empty").hidden = count > 0;
      for (const button of dialog.querySelectorAll("[data-outline-filter]")) {
        button.setAttribute("aria-pressed", String(button.dataset.outlineFilter === filter));
      }
    };
    const dismiss = () => this.pushEvent("close_grid_overview", {});
    this.listeners = new AbortController();
    const options = { signal: this.listeners.signal };
    dialog.addEventListener("cancel", e => { e.preventDefault(); dismiss(); }, options);
    dialog.addEventListener("click", e => {
      if (e.target === dialog) return dismiss();
      const button = e.target.closest("button");
      if (!button) return;
      const { outlineFilter, outlineCollapse } = button.dataset;
      if (outlineFilter) {
        filter = outlineFilter;
        list.scrollTop = 0;
        refresh();
      } else if (outlineCollapse) {
        if (!collapsed.delete(outlineCollapse)) collapsed.add(outlineCollapse);
        refresh();
      }
    }, options);
    search.addEventListener("input", () => { list.scrollTop = 0; refresh(); }, options);
    this.refreshOutline = refresh;
    this.trigger = document.activeElement;
    dialog.showModal();
    search.focus();
    dialog.querySelector('[aria-current="location"]')?.scrollIntoView({ block: "nearest" });
  },
  updated() {
    this.refreshOutline();
  },
  destroyed() {
    this.listeners.abort();
    this.trigger?.focus({ preventScroll: true });
  },
};

function openComposer(action, replyId) {
  document.getElementById("graph-layout")?.dispatchEvent(
    new CustomEvent("toggle-side-drawer", { detail: { force: "open" } }),
  );
  const reply = replyId && document.getElementById(replyId);
  if (reply && reply.getAttribute("aria-expanded") === "false") {
    reply.click();
    return;
  }
  const input = document.getElementById("global-chat-input");
  if (!input || input.disabled) return;
  const guide = document.getElementById("global-chat-form-guided-learning");
  if (guide && action !== "tools" && guide.checked !== (action === "guide")) guide.click();
  const form = input.form;
  if (form) form.dataset.gridIntent = action;
  const target = action === "tools"
    ? document.querySelector("#global-chat-form-tools-toolbar button:not(:disabled)") || input
    : input;
  target.focus({ preventScroll: true });
  (target.closest("[data-keyboard-composer]") || target).scrollIntoView({ block: "nearest" });
  target.scrollIntoView({ block: "nearest" });
}

export const GridActions = {
  mounted() {
    const menu = this.el;
    this.listeners = new AbortController();
    const options = { signal: this.listeners.signal };
    menu.addEventListener("beforetoggle", event => {
      if (event.newState !== "open") return;
      const source = event.source || document.activeElement;
      const rect = source.getBoundingClientRect();
      requestAnimationFrame(() => {
        const left = Math.min(rect.left, window.innerWidth - menu.offsetWidth - 8);
        const top = rect.bottom + 6 + menu.offsetHeight <= window.innerHeight
          ? rect.bottom + 6 : rect.top - menu.offsetHeight - 6;
        menu.style.left = Math.max(8, left) + "px";
        menu.style.top = Math.max(8, top) + "px";
      });
    }, options);
    menu.addEventListener("click", event => {
      const button = event.target.closest("button");
      if (!button) return;
      menu.hidePopover();
      const { gridCompose, gridReply } = button.dataset;
      if (gridCompose) openComposer(gridCompose, gridReply);
    }, options);
  },
  destroyed() {
    this.listeners.abort();
  },
};
