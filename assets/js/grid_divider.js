const preference = "dialectic:grid-reader-width";

export default {
  mounted() {
    const divider = this.el;
    const drawer = divider.closest("#side-drawer");
    const workspace = drawer.parentElement;
    const max = () => Math.min(768, Math.floor(workspace.clientWidth * 0.6));
    const width = () => Math.round(drawer.getBoundingClientRect().width);
    const sync = () => {
      if (width() === 0 || max() < 320) return;
      divider.setAttribute("aria-valuemax", max());
      divider.setAttribute("aria-valuenow", width());
      divider.setAttribute("aria-valuetext", `${width()} pixels`);
    };
    const apply = (value) => {
      const size = Math.min(768, Math.max(320, value));
      workspace.style.setProperty("--desktop-side-drawer-width", `min(${size}px, 60vw)`);
      sync();
    };
    const save = () => {
      try { localStorage.setItem(preference, String(width())); } catch {}
    };
    try {
      const saved = Number(localStorage.getItem(preference));
      if (saved >= 320 && saved <= 768) apply(saved);
    } catch {}
    this.controller = new AbortController();
    const listen = (type, handler) => divider.addEventListener(type, handler, { signal: this.controller.signal });
    listen("pointerdown", (event) => {
      if (event.button !== 0) return;
      divider.setPointerCapture(event.pointerId);
    });
    listen("pointermove", (event) => {
      if (divider.hasPointerCapture(event.pointerId)) {
        apply(Math.min(max(), event.clientX - workspace.getBoundingClientRect().left));
      }
    });
    listen("lostpointercapture", save);
    listen("keydown", (event) => {
      const sizes = { ArrowLeft: width() - 24, ArrowRight: width() + 24, Home: 320, End: max() };
      if (!Object.hasOwn(sizes, event.key)) return;
      event.preventDefault();
      event.stopPropagation();
      apply(Math.min(max(), sizes[event.key]));
      save();
    });
    listen("dblclick", () => {
      workspace.style.removeProperty("--desktop-side-drawer-width");
      try { localStorage.removeItem(preference); } catch {}
      sync();
    });
    this.observer = new ResizeObserver(sync);
    this.observer.observe(workspace);
    this.observer.observe(drawer);
    sync();
  },

  destroyed() {
    this.controller.abort();
    this.observer.disconnect();
  },
};
