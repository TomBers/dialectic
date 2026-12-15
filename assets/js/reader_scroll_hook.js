let pendingHistoryFocus = null;

const ReaderScrollHook = {
  mounted() {
    this.storageKey = this.el.dataset.readerScrollKey;
    this.navigationVersion = 0;
    this.handleEvent?.("focus_reader_composer", ({ id }) => this.focusComposer(id));
    const historyFocus = window.history.state?.readerReturnFocus;
    const selectedNodeId = new URL(window.location.href).searchParams.get("node") || this.el.dataset.selectedReaderNodeId;
    if (historyFocus?.key === this.storageKey && historyFocus?.nodeId === selectedNodeId) {
      pendingHistoryFocus = historyFocus;
    }

    this.savedScrollTop = this.el.scrollTop;
    this.savedScrollLeft = this.el.scrollLeft;
    this.activeNodeId = null;
    this.scrollFrame = null;
    this.setRestoringScroll(false);
    this.onHighlightScrollComplete = () => {
      this.savedScrollTop = this.el.scrollTop;
      this.syncViewedSection();
    };
    this.onGraphNavigation = (event) => {
      const graphLink = event.target.closest(
        'a[data-view-transition-direction="graph"]',
      );
      if (!graphLink) return;

      const selectedNodeId = new URL(window.location.href).searchParams.get("node");
      if (selectedNodeId) {
        const graphUrl = new URL(graphLink.href, window.location.origin);
        graphUrl.searchParams.set("node", selectedNodeId);
        graphLink.href = graphUrl.toString();
      }

      this.storeReaderPosition();
    };
    this.onReaderNavigation = (event) => {
      const link = event.target.closest('a[data-phx-link="patch"]');
      if (!link || !link.closest("#outline-layout") || event.detail !== 0) return;
      const target = new URL(link.href, window.location.origin);
      if (!target.searchParams.get("node")) return;
      this.keyboardTarget = target.searchParams.get("node");
      const readerReturnFocus = {
        key: this.storageKey,
        id: link.id,
        nodeId: new URL(window.location.href).searchParams.get("node") || this.el.dataset.selectedReaderNodeId,
      };
      window.history.replaceState({...window.history.state, readerReturnFocus}, "", window.location.href);
    };
    this.onHistoryNavigation = (event) => {
      pendingHistoryFocus = event.state?.readerReturnFocus || null;
      this.keyboardTarget = null;
      if (pendingHistoryFocus && pendingHistoryFocus.key === this.storageKey) {
        this.setRestoringScroll(true);
        requestAnimationFrame(() => requestAnimationFrame(() => this.restoreKeyboardFocus()));
      }
    };
    if (this.storageKey) {
      document.addEventListener("click", this.onReaderNavigation, true);
      window.addEventListener("popstate", this.onHistoryNavigation, true);
    }
    this.onScroll = () => {
      if (
        this.restoringScroll ||
        this.highlightScrollActive() ||
        this.scrollFrame !== null
      )
        return;

      this.scrollFrame = requestAnimationFrame(() => {
        this.scrollFrame = null;
        if (this.highlightScrollActive()) return;
        this.syncViewedSection();
      });
    };
    this.el.addEventListener("scroll", this.onScroll, { passive: true });
    this.el.addEventListener(
      "highlight-scroll-complete",
      this.onHighlightScrollComplete,
    );
    if (this.storageKey)
      document.addEventListener("click", this.onGraphNavigation, true);
    this.handleEvent?.("scroll_to_reader_node", ({ id }) => {
      requestAnimationFrame(() => {
        requestAnimationFrame(() => this.scrollToNode(id));
      });
    });
    if (pendingHistoryFocus && pendingHistoryFocus.key === this.storageKey) {
      requestAnimationFrame(() => requestAnimationFrame(() => this.restoreKeyboardFocus()));
    }
    if (this.el.dataset.composerId) {
      this.focusComposer(this.el.dataset.composerId);
      return;
    }
    const restoredPosition = this.restoreReaderPosition();
    const requestedNodeId = this.el.dataset.selectedReaderNodeId;

    if (
      !restoredPosition &&
      requestedNodeId &&
      this.viewedNodeId() !== requestedNodeId
    ) {
      this.setRestoringScroll(true);
      requestAnimationFrame(() => {
        requestAnimationFrame(() => {
          if (!this.el.isConnected) return;
          this.scrollToNode(requestedNodeId);
        });
      });
    } else if (!restoredPosition && requestedNodeId) {
      this.activeNodeId = requestedNodeId;
    }
  },

  focusComposer(id) {
    const version = ++this.navigationVersion;
    requestAnimationFrame(() => requestAnimationFrame(() => {
      if (!this.el.isConnected || this.navigationVersion !== version) return;
      const drawer = document.getElementById(`reader-answer-drawer-${id}`);
      const input = drawer?.querySelector("textarea");
      if (!input || drawer.hidden) return;
      input.focus({ preventScroll: true });
      input.scrollIntoView({ block: "center", behavior: "instant" });
      this.savedScrollTop = this.el.scrollTop;
      this.setRestoringScroll(false);
      this.syncViewedSection();
    }));
  },

  destroyed() {
    this.el.removeEventListener("scroll", this.onScroll);
    this.el.removeEventListener(
      "highlight-scroll-complete",
      this.onHighlightScrollComplete,
    );
    if (this.storageKey)
      document.removeEventListener("click", this.onGraphNavigation, true);
    if (this.storageKey) {
      document.removeEventListener("click", this.onReaderNavigation, true);
      window.removeEventListener("popstate", this.onHistoryNavigation, true);
    }
    if (this.scrollFrame !== null) cancelAnimationFrame(this.scrollFrame);
  },

  storeReaderPosition() {
    if (!this.storageKey) return;

    const anchor = this.firstVisibleSection();
    const position = {
      top: this.el.scrollTop,
      left: this.el.scrollLeft,
      anchor,
      nodeId: this.viewedNodeId(),
    };

    sessionStorage.setItem(this.storageKey, JSON.stringify(position));
    sessionStorage.setItem(`${this.storageKey}:restore`, "true");
  },

  restoreReaderPosition() {
    if (
      !this.storageKey ||
      sessionStorage.getItem(`${this.storageKey}:restore`) !== "true"
    )
      return false;

    sessionStorage.removeItem(`${this.storageKey}:restore`);

    let position;
    try {
      position = JSON.parse(sessionStorage.getItem(this.storageKey) || "null");
    } catch (_error) {
      return false;
    }

    if (!position) return false;

    const requestedNodeId = this.el.dataset.selectedReaderNodeId;

    if (
      position.nodeId &&
      requestedNodeId &&
      position.nodeId !== requestedNodeId
    ) {
      this.setRestoringScroll(true);
      requestAnimationFrame(() => {
        requestAnimationFrame(() => {
          if (!this.el.isConnected) return;
          this.scrollToNode(requestedNodeId);
        });
      });
      return true;
    }

    this.setRestoringScroll(true);
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (!this.el.isConnected) return;

        this.el.scrollTop = position.top || 0;
        this.el.scrollLeft = position.left || 0;

        if (position.anchor?.id) {
          const section = document.getElementById(position.anchor.id);
          if (section && this.el.contains(section)) {
            const containerTop = this.el.getBoundingClientRect().top;
            const currentOffset = section.getBoundingClientRect().top - containerTop;
            this.el.scrollTop += currentOffset - position.anchor.offset;
          }
        }

        this.savedScrollTop = this.el.scrollTop;
        this.savedScrollLeft = this.el.scrollLeft;
        this.setRestoringScroll(false);
      });
    });

    return true;
  },

  highlightScrollActive() {
    const status = window.__pendingHighlightScrollRequest?.status;
    return status === "requested" || status === "scrolling";
  },

  beforeUpdate() {
    this.savedScrollTop = this.el.scrollTop;
    this.savedScrollLeft = this.el.scrollLeft;
    this.savedAnchor = this.firstVisibleSection();
    this.setRestoringScroll(true);
  },

  updated() {
    const version = this.navigationVersion;
    const top = this.savedScrollTop;
    const left = this.savedScrollLeft;
    const anchor = this.savedAnchor;

    this.setRestoringScroll(true);
    this.el.scrollTop = top;
    this.el.scrollLeft = left;

    requestAnimationFrame(() => {
      if (!this.el.isConnected || version !== this.navigationVersion) return;

      if (anchor) {
        const section = document.getElementById(anchor.id);
        if (section && this.el.contains(section)) {
          const containerTop = this.el.getBoundingClientRect().top;
          const currentOffset = section.getBoundingClientRect().top - containerTop;
          this.el.scrollTop += currentOffset - anchor.offset;
          this.el.scrollLeft = left;
          requestAnimationFrame(() => {
            this.setRestoringScroll(false);
            this.restoreKeyboardFocus();
          });
          return;
        }
      }

      this.el.scrollTop = top;
      this.el.scrollLeft = left;
      requestAnimationFrame(() => {
        this.setRestoringScroll(false);
        this.restoreKeyboardFocus();
      });
    });
  },

  restoreKeyboardFocus() {
    const target = pendingHistoryFocus;
    if (!target || !this.storageKey || target.key !== this.storageKey) return;
    if (this.el.dataset.selectedReaderNodeId && this.el.dataset.selectedReaderNodeId !== target.nodeId) return;
    const source = document.getElementById(target.id);
    if (!source) return;
    this.keyboardTarget = null;
    if (target.nodeId) this.scrollToNode(target.nodeId);
    const mobileOutline = source.closest("#outline-mobile-nav-panel");
    const outlineButton = Array.from(document.querySelectorAll("#outline-layout [data-explore-toggle]"))
      .find((button) => button.getClientRects().length);
    const focusTarget = mobileOutline?.inert ? outlineButton : source;
    focusTarget?.focus({ preventScroll: !!source.closest("#outline-tree") });
    pendingHistoryFocus = null;
  },

  scrollToNode(nodeId) {
    const section = document.getElementById(`reading-node-${nodeId}`);
    if (!section || !this.el.contains(section)) return;

    const containerTop = this.el.getBoundingClientRect().top;
    const sectionTop = section.getBoundingClientRect().top;
    const targetTop = Math.max(0, this.el.scrollTop + sectionTop - containerTop - 24);

    this.navigationVersion++;
    this.activeNodeId = String(nodeId);
    this.setRestoringScroll(true);
    this.el.scrollTop = targetTop;
    this.savedScrollTop = targetTop;
    if (this.keyboardTarget === String(nodeId)) {
      section.focus({ preventScroll: true });
      this.keyboardTarget = null;
    }

    requestAnimationFrame(() => {
      this.setRestoringScroll(false);
    });
  },

  setRestoringScroll(restoring) {
    const wasRestoring = this.restoringScroll;
    this.restoringScroll = restoring;
    this.el.dataset.readerScrollRestoring = restoring ? "true" : "false";
    if (wasRestoring && !restoring) {
      this.el.dispatchEvent(new CustomEvent("reader-scroll-restored"));
    }
  },

  syncViewedSection() {
    if (pendingHistoryFocus) return;
    const composerId = this.el.dataset.composerId;
    const editing = composerId && document.getElementById(`reader-answer-drawer-${composerId}`)?.contains(document.activeElement);
    const nodeId = editing ? composerId : this.viewedNodeId();
    if (!nodeId || nodeId === this.activeNodeId) return;

    this.activeNodeId = nodeId;
    this.pushEvent?.("reader_node_viewed", { id: nodeId });

    const url = new URL(window.location.href);
    if (url.searchParams.get("node") !== nodeId) url.searchParams.delete("ask");
    url.searchParams.set("node", nodeId);
    window.history.replaceState(window.history.state, "", url);
  },

  viewedNodeId() {
    const containerRect = this.el.getBoundingClientRect();
    const marker = containerRect.top + Math.min(120, containerRect.height * 0.25);
    const sections = Array.from(this.el.querySelectorAll("[id^='reading-node-']"));
    const visibleSections = sections.filter((section) => {
      const rect = section.getBoundingClientRect();
      return rect.bottom > containerRect.top && rect.top < containerRect.bottom;
    });

    if (visibleSections.length === 0) return null;

    const active =
      [...visibleSections]
        .reverse()
        .find((section) => section.getBoundingClientRect().top <= marker) ||
      visibleSections[0];

    return active.id.replace("reading-node-", "");
  },

  firstVisibleSection() {
    const containerTop = this.el.getBoundingClientRect().top;
    const sections = this.el.querySelectorAll("[id^='reading-node-']");

    for (const section of sections) {
      const rect = section.getBoundingClientRect();
      if (rect.bottom > containerTop) {
        return { id: section.id, offset: rect.top - containerTop };
      }
    }

    return null;
  },
};

export default ReaderScrollHook;
