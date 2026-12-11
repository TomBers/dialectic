
// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html";
// Establish Phoenix Socket and LiveView configuration.
import { Socket } from "phoenix";
import { LiveSocket } from "phoenix_live_view";

import topbar from "../vendor/topbar";
import { initAuthReturn } from "./auth_return.js";
import { initThinkingToolsGuide } from "./thinking_tools_guide.js";
import { initDisclosureNavigation } from "./disclosure_navigation.js";
import NewGridDraft from "./new_grid_draft_hook.js";
import textSelectionHook from "./text_selection_hook.js";
import SelectionActionsHook from "./selection_actions_hook.js";
import graphHook from "./lazy_graph_hook.js";
import highlightNodeHook from "./highlight_node_hook.js";
import { retainHighlights } from "./highlight_cache.js";
import storyReadabilityHook from "./story_readability_hook.js";
import listDetectionHook from "./list_detection_hook.js";
import ScrollResetHook from "./scroll_reset_hook.js";
import ReaderScrollHook from "./reader_scroll_hook.js";
import SearchHighlights from "./search_highlights.js";
import OutlineNavHook from "./outline_nav_hook.js";

import MarkdownHook from "./markdown_hook.js";

import { ViewModeHook } from "./view_mode_hook.js";
import GraphKeyboardNavigation from "./graph_keyboard_navigation.js";
import AskFormShortcuts from "./ask_form_shortcuts.js";
import ToolsMenuHook from "./tools_menu_hook.js";
import WorkspaceDropdown from "./workspace_dropdown.js";
import AnswerLevelDropdown from "./answer_level_dropdown.js";
import AutoExpandTextareaHook from "./auto_expand_textarea_hook.js";
import SearchNav from "./search_nav_hook.js";
import { containModalFocus } from "./modal_focus.js";
import { createDrawerNavigation, syncDrawerAccessibility } from "./drawer_navigation.js";
import PresentationHook, {
  PresentationSetupHook,
} from "./presentation_hook.js";
import ShareHook from "./share_hook.js";
import GridChatFormHook from "./grid_chat_form_hook.js";
import GridChatHistoryHook from "./grid_chat_history_hook.js";
import AvatarCropper from "./avatar_cropper_hook.js";
import BannerCropper from "./banner_cropper_hook.js";
import YouTubeFacadeHook from "./youtube_facade_hook.js";
import DismissibleHintHook from "./dismissible_hint_hook.js";
import GenerationStatusHook from "./generation_status_hook.js";
import LearningDrag from "./learning_drag_hook.js";
import LearningSidebar from "./learning_sidebar_hook.js";
import { syncGraphAppearanceStorage } from "./appearance_preferences.js";
import {
  initAnalyticsEventTracking,
  initDelayedAnalytics,
  initProductAnalytics,
  loadGoogleAnalytics,
} from "./analytics.js";

loadGoogleAnalytics();
initAuthReturn();
initThinkingToolsGuide();
initDisclosureNavigation(document.getElementById("ai-assistants-feature"));
initDelayedAnalytics();
initAnalyticsEventTracking();
initProductAnalytics();

let hooks = {};
hooks.NewGridDraft = NewGridDraft;

// Hook - handles all positioning logic
hooks.TextSelectionHook = textSelectionHook;
hooks.SelectionActions = SelectionActionsHook;
hooks.Graph = graphHook;
hooks.HighlightNode = highlightNodeHook;
hooks.StoryReadability = storyReadabilityHook;
hooks.ListDetection = listDetectionHook;
hooks.ScrollReset = ScrollResetHook;
hooks.ReaderScroll = ReaderScrollHook;
hooks.SearchHighlights = SearchHighlights;
hooks.OutlineNav = OutlineNavHook;

hooks.Markdown = MarkdownHook;

hooks.ViewMode = ViewModeHook;
hooks.GraphKeyboardNavigation = GraphKeyboardNavigation;
hooks.AskFormShortcuts = AskFormShortcuts;
hooks.ToolsMenu = ToolsMenuHook;
hooks.WorkspaceDropdown = WorkspaceDropdown;
hooks.AnswerLevelDropdown = AnswerLevelDropdown;
hooks.AutoExpandTextarea = AutoExpandTextareaHook;
hooks.SearchNav = SearchNav;
hooks.Presentation = PresentationHook;
hooks.PresentationSetup = PresentationSetupHook;
hooks.Share = ShareHook;
hooks.GridChatForm = GridChatFormHook;
hooks.GridChatHistory = GridChatHistoryHook;
hooks.AvatarCropper = AvatarCropper;
hooks.BannerCropper = BannerCropper;
hooks.YouTubeFacade = YouTubeFacadeHook;
hooks.DismissibleHint = DismissibleHintHook;
hooks.GenerationStatus = GenerationStatusHook;
hooks.LearningDrag = LearningDrag;
hooks.LearningSidebar = LearningSidebar;

hooks.CommunityTopicDisclosure = {
  mounted() {
    const panel = document.getElementById("community-topic-panel");
    if (!panel) return;

    this.desktop = window.matchMedia("(min-width: 1024px)");
    this.sync = () => {
      if (!this.desktop.matches && panel.contains(document.activeElement)) {
        panel.querySelector("summary")?.focus();
      }
      panel.open = this.desktop.matches;
    };
    this.sync();
    this.desktop.addEventListener("change", this.sync);
  },
  destroyed() {
    this.desktop?.removeEventListener("change", this.sync);
  },
};
hooks.GlobalModalLayer = {
  mounted() {
    this.opener = document.activeElement;
    this.modalFocus = containModalFocus(this.el, {
      onEscape: () => this.el.querySelector("[data-modal-close]")?.click(),
    });
    this.focusFrame = requestAnimationFrame(() => this.modalFocus.focusFirst());
    const header = document.getElementById("userHeader");
    if (!header) return;

    const currentCount = Number(document.body.dataset.globalModalCount || "0");
    const nextCount = currentCount + 1;
    document.body.dataset.globalModalCount = String(nextCount);

    if (currentCount === 0) {
      document.documentElement.classList.add("global-modal-open");
      header.dataset.prevOpacity = header.style.opacity || "";
      header.dataset.prevPointerEvents = header.style.pointerEvents || "";
      header.style.opacity = "0";
      header.style.pointerEvents = "none";
    }
  },

  updated() {
    this.modalFocus.refresh();
  },

  destroyed() {
    cancelAnimationFrame(this.focusFrame);
    this.modalFocus.destroy();
    const opener = this.opener;
    const fallback = this.el.dataset.returnFocusId;
    requestAnimationFrame(() => {
      const target = opener?.isConnected && opener.matches('a[href],button,input,[tabindex]')
        ? opener : document.getElementById(fallback);
      target?.focus({ preventScroll: true });
    });
    const header = document.getElementById("userHeader");
    if (!header) return;

    const currentCount = Number(document.body.dataset.globalModalCount || "1");
    const nextCount = Math.max(0, currentCount - 1);

    if (nextCount === 0) {
      document.documentElement.classList.remove("global-modal-open");
      header.style.opacity = header.dataset.prevOpacity || "";
      header.style.pointerEvents = header.dataset.prevPointerEvents || "";
      delete header.dataset.prevOpacity;
      delete header.dataset.prevPointerEvents;
      delete document.body.dataset.globalModalCount;
    } else {
      document.body.dataset.globalModalCount = String(nextCount);
    }
  },
};

const MODE_SWITCH_TRANSITION_KEY = "mode-switch";
let modeSwitchCleanupTimer = null;

const clearModeSwitchClasses = () => {
  document.documentElement.classList.remove(
    "mode-switch-leave",
    "mode-switch-enter",
  );
  delete document.documentElement.dataset.viewTransitionDirection;
};

const scheduleModeSwitchCleanup = (delay = 180) => {
  window.clearTimeout(modeSwitchCleanupTimer);
  modeSwitchCleanupTimer = window.setTimeout(() => {
    clearModeSwitchClasses();
    delete document.documentElement.dataset.viewTransition;
  }, delay);
};

document.addEventListener(
  "click",
  (event) => {
    const link = event.target.closest('a[data-view-transition="mode-switch"]');
    if (!link || link.getAttribute("aria-current") === "page") return;
    if (
      event.defaultPrevented ||
      event.button !== 0 ||
      event.metaKey ||
      event.ctrlKey ||
      event.shiftKey ||
      event.altKey
    ) {
      return;
    }

    document.documentElement.dataset.viewTransition = MODE_SWITCH_TRANSITION_KEY;
    document.documentElement.dataset.viewTransitionDirection =
      link.dataset.viewTransitionDirection || "";
    document.documentElement.classList.remove("mode-switch-enter");
    document.documentElement.classList.add("mode-switch-leave");
    scheduleModeSwitchCleanup(900);
  },
  true,
);

hooks.PersistCollapse = {
  mounted() {
    this.restore();
  },
  updated() {
    this.restore();
  },
  restore() {
    const storageKey = this.el.dataset.collapseKey;
    if (!storageKey) return;

    const defaultState = this.el.dataset.collapseDefault;
    let collapsed = defaultState === "collapsed";
    try {
      const stored = localStorage.getItem(storageKey);
      if (stored === "collapsed") {
        collapsed = true;
      } else if (stored === "expanded") {
        collapsed = false;
      }
    } catch (_e) {
      collapsed = defaultState === "collapsed";
    }

    const body = this.el.querySelector("[data-collapse-body]");
    if (!body) return;

    const icon = this.el.querySelector("[data-collapse-icon]");
    const openState = this.el.querySelector("[data-collapse-open-state]");
    const closeState = this.el.querySelector("[data-collapse-close-state]");

    body.classList.toggle("hidden", collapsed);
    if (icon) icon.classList.toggle("rotate-180", collapsed);
    if (openState && closeState) {
      openState.classList.toggle("hidden", !collapsed);
      closeState.classList.toggle("hidden", collapsed);
    }
  },
};

hooks.PasswordToggle = {
  mounted() {
    this.el.addEventListener("click", () => {
      const wrapper = this.el.closest("[data-password-wrapper]");
      if (!wrapper) return;
      const input = wrapper.querySelector("input");
      if (!input) return;
      const isPassword = input.type === "password";
      input.type = isPassword ? "text" : "password";
      const eyeOpen = this.el.querySelector("[data-eye-open]");
      const eyeSlash = this.el.querySelector("[data-eye-slash]");
      if (eyeOpen && eyeSlash) {
        eyeOpen.classList.toggle("hidden", !isPassword);
        eyeSlash.classList.toggle("hidden", isPassword);
      }
      this.el.setAttribute("aria-pressed", isPassword ? "true" : "false");
      this.el.setAttribute(
        "aria-label",
        isPassword ? "Hide password" : "Show password",
      );
    });
  },
};

hooks.GraphLayout = {
  mounted() {
    this._releaseHighlights = retainHighlights(this.el.dataset.graphId);
    this.activePanelId = null;
    this.activePanelSection = null;
    this._drawerNavigation = createDrawerNavigation(this.el, (id) => {
      this.el.dispatchEvent(new CustomEvent("toggle-panel", { detail: { id } }));
      if (id === "presentation-drawer") this.pushEvent("close_presentation_setup", {});
      if (id === "combine-drawer") this.pushEvent("close_combine_setup", {});
    });
    this._reopenSideDrawerAfterPresentation = false;
    this._reopenSideDrawerAfterCombine = false;
    this._mobileOutlineCloseTimer = null;
    this._askFocusTimer = null;
    this._askFocusApplied = false;
    const desktopGrid = window.matchMedia("(min-width: 768px)");
    let wasDesktopGrid = desktopGrid.matches;

    this._handleMobileGraphResize = () => {
      this._redirectMobileGraphToReader();
      if (this.el.id === "graph-layout" && wasDesktopGrid !== desktopGrid.matches) {
        wasDesktopGrid = desktopGrid.matches;
        const needsCanvasSpace = ["presentation-drawer", "combine-drawer"].includes(this.activePanelId);
        const shouldOpen = (wasDesktopGrid || this.el.dataset.mobileInquiry === "true") && !needsCanvasSpace;
        this._applySideDrawerState(shouldOpen, {dispatchResize: false});
      }
      if (window.matchMedia("(min-width: 1024px)").matches) this._applyMobileOutlineState(false);
      this._syncExploreState();
      this._syncOutlineDetailForPanel(this.activePanelId);
    };
    const graphId = this.el.dataset.graphId;
    syncGraphAppearanceStorage(this.el.dataset);

    this.sideDrawerOpen = desktopGrid.matches || this.el.dataset.mobileInquiry === "true";
    this._applySideDrawerState(this.sideDrawerOpen, {dispatchResize: false});
    this._syncExploreState();
    this._redirectMobileGraphToReader();
    this._closeAllPanels();
    this._syncOutlineDetailForPanel(null);
    window.addEventListener("resize", this._handleMobileGraphResize);

    this.el.addEventListener("toggle-panel", (e) => {
      this._applyMobileOutlineState(false);
      const { id, section = null, open = false } = e.detail;
      const targetPanel = document.getElementById(id);

      if (!targetPanel) return;

      const isClosed =
        open || targetPanel.classList.contains("translate-x-full") ||
        (section !== null && section !== this.activePanelSection);

      if (id === "chat-drawer" && isClosed) {
        this.pushEvent("open_grid_chat", {});
      }

      const sideDrawer = document.getElementById("side-drawer");
      const sideDrawerIsOpen =
        sideDrawer && !sideDrawer.classList.contains("-translate-x-full");

      // Track whether the presentation drawer was open before we close everything
      const presDrawer = document.getElementById("presentation-drawer");
      const presWasOpen =
        presDrawer && !presDrawer.classList.contains("translate-x-full");

      // Track whether the combine drawer was open before we close everything
      const combineDrawer = document.getElementById("combine-drawer");
      const combineWasOpen =
        combineDrawer && !combineDrawer.classList.contains("translate-x-full");

      if (id === "presentation-drawer" && isClosed) {
        this._reopenSideDrawerAfterPresentation = true;
        if (sideDrawerIsOpen) {
          this._applySideDrawerState(false, {
            dispatchResize: false,
          });
        }
      }

      if (id === "combine-drawer" && isClosed) {
        this._reopenSideDrawerAfterCombine = true;
        if (sideDrawerIsOpen) {
          this._applySideDrawerState(false, {
            dispatchResize: false,
          });
        }
      }

      this._closeAllPanels();

      // If a *different* panel is opening and the presentation drawer was open,
      // notify the server so it can leave setup mode.
      // We skip this when the presentation button itself is toggled — that
      // button already pushes its own "enter_presentation_setup" server event.
      if (presWasOpen && id !== "presentation-drawer") {
        this.pushEvent("close_presentation_setup", {});
      }

      // If a *different* panel is opening and the combine drawer was open,
      // notify the server so it can leave combine setup mode.
      if (combineWasOpen && id !== "combine-drawer") {
        this.pushEvent("close_combine_setup", {});
      }

      const elementsToShift = document.querySelectorAll(".shift-with-panel");
      const bottomMenu = document.getElementById("bottom-menu");

      if (isClosed) {
        this.activePanelId = id;
        this.activePanelSection = section;
        // Open the target
        targetPanel.classList.remove(
          "translate-x-full",
          "opacity-0",
          "w-0",
          "overflow-hidden",
        );
        targetPanel.classList.add(
          "translate-x-0",
          "opacity-100",
          "w-full",
          "sm:w-96",
          "overflow-y-auto",
        );

        elementsToShift.forEach((el) => {
          el.classList.add("right-80", "sm:right-96");
        });

        if (bottomMenu) bottomMenu.classList.add("panel-open");
        this._syncOutlineDetailForPanel(id);

        if (section !== null) targetPanel.scrollTop = 0;
      } else {
        this.activePanelId = null;
        // Everything is closed now
        elementsToShift.forEach((el) => {
          el.classList.remove("right-80", "sm:right-96");
        });

        if (bottomMenu) bottomMenu.classList.remove("panel-open");
        this._syncOutlineDetailForPanel(null);
      }

      this._syncPanelToggles();

      if (isClosed) this._drawerNavigation.open(targetPanel, e.detail.dispatcher, section);
      else this._drawerNavigation.close();

      const shouldRestoreSideDrawer =
        (this._reopenSideDrawerAfterPresentation &&
          ((presWasOpen && id !== "presentation-drawer") ||
            (id === "presentation-drawer" && !isClosed))) ||
        (this._reopenSideDrawerAfterCombine &&
          ((combineWasOpen && id !== "combine-drawer") ||
            (id === "combine-drawer" && !isClosed)));

      if (shouldRestoreSideDrawer) {
        this._applySideDrawerState(true, {
          dispatchResize: false,
        });
        this._reopenSideDrawerAfterPresentation = false;
        this._reopenSideDrawerAfterCombine = false;
      }

      window.dispatchEvent(new Event("resize"));
    });

    this.el.addEventListener("close-panel-on-mobile", (e) => {
      if (!window.matchMedia("(max-width: 639px)").matches) return;

      const { id } = e.detail || {};
      if (!id) return;

      const targetPanel = document.getElementById(id);
      if (!targetPanel) return;

      if (targetPanel.classList.contains("translate-x-full")) return;

      this._closeAllPanels();
      this._drawerNavigation.close();
      window.dispatchEvent(new Event("resize"));
    });

    this.handleEvent("open_grid_tool", ({ section }) => {
      if (!["presentation", "configure", "workspace"].includes(section)) return;
      if (section === "presentation" && window.matchMedia("(max-width: 767px)").matches) return;

      if (section === "configure") {
        this.pushEvent("open_prompt_settings", {});
      } else if (section === "workspace") {
        this.pushEvent("open_access_settings", {});
      } else {
        this.el.dispatchEvent(new CustomEvent("toggle-panel", {detail: {id: "presentation-drawer", open: true}}));
        this.pushEvent("enter_presentation_setup", {});
      }
    });

    this.handleEvent("open_answer_level", () => {
      this._applySideDrawerState(true);
      requestAnimationFrame(() => {
        const toggle = document.getElementById("global-chat-form-answer-level-toggle");
        if (toggle?.getAttribute("aria-expanded") === "false") toggle.click();
      });
    });

    this.handleEvent("open_reader_tools", () => {
      this.el.dispatchEvent(new CustomEvent("toggle-panel", {
        detail: { id: "right-panel", section: "reading-style", open: true },
      }));
    });

    this.el.addEventListener("toggle-side-drawer", (e) => {
      const drawer = document.getElementById("side-drawer");
      if (!drawer) return;

      const isClosed = drawer.classList.contains("-translate-x-full");
      let shouldOpen = isClosed;

      if (e.detail && e.detail.force) {
        if (e.detail.force === "open") shouldOpen = true;
        if (e.detail.force === "close") shouldOpen = false;
      }

      this._applySideDrawerState(shouldOpen);
    });

    this.el.addEventListener("toggle-explore", () => {
      if (this.el.id === "graph-layout" && !desktopGrid.matches) {
        this._applySideDrawerState(!this.sideDrawerOpen);
      }
    });

    this.handleEvent("focus_reader_composer", ({id}) => {
      requestAnimationFrame(() => {
        const composer = document.getElementById(`reader-answer-drawer-${id}`);
        composer?.scrollIntoView({block: "center", behavior: "smooth"});
        composer?.querySelector("textarea, input:not([type=hidden])")?.focus({preventScroll: true});
      });
    });

    this.el.addEventListener("toggle-mobile-outline", () => {
      this._closeAllPanels();
      this._drawerNavigation.close();
      const panel = document.getElementById("outline-mobile-nav-panel");
      if (!panel) return;

      this._applyMobileOutlineState(panel.classList.contains("hidden"));
    });

    this.el.addEventListener("close-mobile-outline", () => {
      this._applyMobileOutlineState(false);
    });

    const readingStyles = ["book", "screen", "large_print", "compact"];
    this.handleEvent("reading_style_applied", ({style}) => {
      if (this.el.dataset.anonymous !== "true" || !readingStyles.includes(style)) return;
      try { sessionStorage.setItem("rg:reading-style", style); } catch (_error) {}
    });
    if (this.el.dataset.anonymous === "true") {
      try {
        const style = sessionStorage.getItem("rg:reading-style");
        if (readingStyles.includes(style) && style !== this.el.dataset.readingStyle) {
          this.pushEvent("save_reader_appearance", {style});
        }
      } catch (_error) {}
    }

    this.restoreState();
    this._focusAskInputFromUrl();

    // ── Presentation localStorage persistence ──────────────────────
    this.handleEvent(
      "presentation_persist",
      ({ graph_id, slide_ids, title }) => {
        if (!graph_id) return;
        const key = `rg:pres:${graph_id}`;
        try {
          const hasSlides = slide_ids && slide_ids.length > 0;
          const hasTitle = title && title.length > 0;
          if (!hasSlides && !hasTitle) {
            localStorage.removeItem(key);
          } else {
            localStorage.setItem(
              key,
              JSON.stringify({
                slide_ids: slide_ids || [],
                title: title || "",
                ts: Date.now(),
              }),
            );
          }
        } catch (_e) {
          // localStorage may be unavailable (private browsing, quota, etc.)
        }
      },
    );

    // On mount, check for a saved presentation for this graph and restore it.
    // Shared presentation URLs should win over any stale local draft.
    if (graphId) {
      try {
        const url = new URL(window.location.href);
        const hasSharedPresentation =
          url.searchParams.get("present") === "true" &&
          (url.searchParams.get("slides") || "").trim() !== "";

        if (hasSharedPresentation) {
          return;
        }

        const raw = localStorage.getItem(`rg:pres:${graphId}`);
        if (raw) {
          const saved = JSON.parse(raw);
          if (saved) {
            const hasSlides =
              Array.isArray(saved.slide_ids) && saved.slide_ids.length > 0;
            const hasTitle = saved.title && saved.title.length > 0;
            if (hasSlides || hasTitle) {
              this.pushEvent("restore_presentation", {
                slide_ids: Array.isArray(saved.slide_ids)
                  ? saved.slide_ids
                  : [],
                title: saved.title || "",
              });
            }
          }
        }
      } catch (_e) {
        // Ignore parse errors or missing storage
      }
    }
  },
  _panelIds() {
    return [
      "right-panel",
      "grid-history-panel",
      "highlights-drawer",
      "presentation-drawer",
      "combine-drawer",
      "chat-drawer",
    ];
  },
  _closeAllPanels() {
    this._panelIds().forEach((panelId) => {
      const panel = document.getElementById(panelId);
      if (panel) {
        panel.classList.add(
          "translate-x-full",
          "opacity-0",
          "w-0",
          "overflow-hidden",
        );
        panel.classList.remove(
          "translate-x-0",
          "opacity-100",
          "w-full",
          "sm:w-96",
          "overflow-y-auto",
        );
      }
    });

    const elementsToShift = document.querySelectorAll(".shift-with-panel");
    elementsToShift.forEach((el) => {
      el.classList.remove("right-80", "sm:right-96");
    });

    const bottomMenu = document.getElementById("bottom-menu");
    if (bottomMenu) bottomMenu.classList.remove("panel-open");
    this._syncOutlineDetailForPanel(null);

    this.activePanelId = null;
    this.activePanelSection = null;
    this._syncPanelToggles();
  },
  _syncPanelToggles() {
    this._panelIds().forEach((id) => {
      const panel = document.getElementById(id);
      if (panel) syncDrawerAccessibility(panel, id === this.activePanelId);
    });
    this.el.querySelectorAll("[data-panel-toggle]").forEach((button) => {
      const active =
        button.dataset.panelToggle === this.activePanelId &&
        (!button.dataset.panelSection || button.dataset.panelSection === this.activePanelSection);
      button.setAttribute("aria-expanded", String(active));
      button.classList.toggle("bg-base-300", active);
    });
    this._syncExploreState();
  },
  _syncOutlineDetailForPanel(activePanelId) {
    const outlineDetail = document.getElementById("outline-detail");
    if (!outlineDetail) return;

    const shell = document.getElementById("outline-scroll-shell");
    if (shell) shell.dataset.readerPanelOpen = String(Boolean(activePanelId));
    outlineDetail.classList.remove("lg:pr-96");
  },
  _syncExploreState() {
    const grid = this.el.id === "graph-layout";
    const open = grid ? Boolean(this.sideDrawerOpen) : Boolean(this.mobileOutlineOpen);
    const controls = grid ? "side-drawer" : "outline-mobile-nav-panel";

    this.el.querySelectorAll("[data-explore-toggle]").forEach((button) => {
      const action = `${open ? "Hide" : "Show"} ${grid ? "details" : "outline"}`;
      button.setAttribute("aria-expanded", String(open));
      button.setAttribute("aria-controls", controls);
      button.setAttribute("aria-label", action);
      button.setAttribute("title", open ? `${action} for full width` : action);
      const label = button.querySelector("[data-explore-label]");
      if (label) label.textContent = action;
      button.querySelector("[data-explore-hide-icon]")?.classList.toggle("hidden", !open);
      button.querySelector("[data-explore-show-icon]")?.classList.toggle("hidden", open);
    });
  },
  _applySideDrawerState(shouldOpen, { dispatchResize = true } = {}) {
    const drawer = document.getElementById("side-drawer");
    const toggleBtn = document.getElementById("drawer-toggle");
    const bottomElements = document.querySelectorAll(".shift-with-panel");

    if (!drawer) return;

    this.sideDrawerOpen = shouldOpen;
    drawer.inert = !shouldOpen;
    if (shouldOpen) drawer.removeAttribute("aria-hidden");
    else {
      if (drawer.contains(document.activeElement)) {
        const explore = Array.from(this.el.querySelectorAll("[data-explore-toggle]"))
          .find((button) => button.getClientRects().length);
        (explore || toggleBtn)?.focus({ preventScroll: true });
      }
      drawer.setAttribute("aria-hidden", "true");
    }

    if (shouldOpen) {
      drawer.classList.remove(
        "hidden",
        "-translate-x-full",
        "opacity-0",
        "w-0",
        "md:w-0",
        "overflow-hidden",
        "p-0",
      );
      drawer.classList.add(
        "flex",
        "translate-x-0",
        "opacity-100",
        "w-full",
        "p-4",
        "md:w-[var(--desktop-side-drawer-width)]",
        "md:p-0",
      );

      if (toggleBtn) {
        toggleBtn.classList.remove("left-2");
        toggleBtn.classList.add(
          "right-2",
          "md:left-[var(--desktop-side-drawer-width)]",
          "md:ml-2",
          "md:right-auto",
        );
        const path = toggleBtn.querySelector("path");
        if (path) path.setAttribute("d", "M11 19l-7-7 7-7");
        toggleBtn.setAttribute("aria-expanded", "true");
        toggleBtn.setAttribute("aria-label", "Hide menu");
      }

      bottomElements.forEach((el) => {
        el.classList.add("md:left-[var(--desktop-side-drawer-width)]");
      });
    } else {
      drawer.classList.remove(
        "translate-x-0",
        "opacity-100",
        "w-full",
        "p-4",
        "md:w-[var(--desktop-side-drawer-width)]",
        "md:p-0",
      );
      drawer.classList.add(
        "-translate-x-full",
        "opacity-0",
        "w-0",
        "md:w-0",
        "overflow-hidden",
        "p-0",
      );

      if (toggleBtn) {
        toggleBtn.classList.remove(
          "right-2",
          "md:left-[var(--desktop-side-drawer-width)]",
          "md:ml-2",
          "md:right-auto",
        );
        toggleBtn.classList.add("left-2");
        const path = toggleBtn.querySelector("path");
        if (path) path.setAttribute("d", "M13 5l7 7-7 7");
        toggleBtn.setAttribute("aria-expanded", "false");
        toggleBtn.setAttribute("aria-label", "Show menu");
      }

      bottomElements.forEach((el) => {
        el.classList.remove("md:left-[var(--desktop-side-drawer-width)]");
      });
    }

    this._syncExploreState();

    if (dispatchResize) {
      window.dispatchEvent(new Event("resize"));
    }
  },
  updated() {
    this._redirectMobileGraphToReader();
    this.restoreState();
    this._focusAskInputFromUrl();
  },
  reconnected() {
    this._redirectMobileGraphToReader();
    this.restoreState();
    this._focusAskInputFromUrl();
  },
  destroyed() {
    this._releaseHighlights?.();
    this._drawerNavigation?.destroy();
    this._mobileOutlineFocus?.destroy();
    if (this._mobileOutlineCloseTimer) {
      clearTimeout(this._mobileOutlineCloseTimer);
      this._mobileOutlineCloseTimer = null;
    }

    if (this._askFocusTimer) {
      clearTimeout(this._askFocusTimer);
      this._askFocusTimer = null;
    }

    if (this._handleMobileGraphResize) {
      window.removeEventListener("resize", this._handleMobileGraphResize);
    }
  },
  _redirectMobileGraphToReader() {
    const mobileReaderPath = this.el.dataset.mobileReaderPath;
    const isGraphLayout = this.el.id === "graph-layout";
    const isPresenting = this.el.dataset.presenting === "true";
    const requestedTool = new URL(window.location.href).searchParams.get("tools");

    if (
      !isGraphLayout ||
      this.el.dataset.mobileMapEnabled === "true" ||
      !mobileReaderPath ||
      isPresenting ||
      ["configure", "workspace"].includes(requestedTool) ||
      this.el.dataset.mobileInquiry === "true"
    ) return;
    if (!window.matchMedia("(max-width: 767px)").matches) return;

    const currentPath = `${window.location.pathname}${window.location.search}`;
    if (currentPath === mobileReaderPath) return;

    window.location.replace(mobileReaderPath);
  },
  _focusAskInputFromUrl() {
    if (this.el.id !== "graph-layout" || this._askFocusApplied) return;

    const url = new URL(window.location.href);
    this._pendingAskFocus = url.searchParams.get("focus") === "ask";

    if (!this._pendingAskFocus || this._askFocusTimer) return;

    const focusInput = (attemptsLeft) => {
      if (!this._pendingAskFocus) return;

      const input = document.getElementById("global-chat-input");

      if (!input || input.disabled) {
        if (attemptsLeft > 0 && this._pendingAskFocus) {
          this._askFocusTimer = window.setTimeout(() => {
            this._askFocusTimer = null;
            focusInput(attemptsLeft - 1);
          }, 100);
        }

        return;
      }

      input.focus({ preventScroll: true });
      if (
        this.el.dataset.mobileInquiry === "true" &&
        window.matchMedia("(max-width: 767px)").matches
      ) {
        input.scrollIntoView({ block: "center", behavior: "instant" });
      }
      this._pendingAskFocus = false;
      this._askFocusApplied = true;

      if (this.el.dataset.mobileInquiry === "true") return;

      const cleanUrl = new URL(window.location.href);
      cleanUrl.searchParams.delete("focus");
      window.history.replaceState(
        {},
        "",
        `${cleanUrl.pathname}${cleanUrl.search}${cleanUrl.hash}`,
      );
    };

    this._askFocusTimer = window.setTimeout(() => {
      this._askFocusTimer = null;
      focusInput(10);
    }, 120);
  },
  _applyMobileOutlineState(shouldOpen) {
    this.mobileOutlineOpen = Boolean(shouldOpen);
    const panel = document.getElementById("outline-mobile-nav-panel");

    if (!panel) return;

    if (this._mobileOutlineCloseTimer) {
      clearTimeout(this._mobileOutlineCloseTimer);
      this._mobileOutlineCloseTimer = null;
    }

    if (shouldOpen) {
      panel.inert = false;
      panel.removeAttribute("aria-hidden");
      panel.classList.remove("hidden", "pointer-events-none", "opacity-0", "translate-x-8");
      if (!this._mobileOutlineFocus) {
        this._mobileOutlineFocus = containModalFocus(panel, {onEscape: () => this._applyMobileOutlineState(false)});
        this._mobileOutlineFocus.focusFirst();
      }

      requestAnimationFrame(() => {
        panel.classList.remove("opacity-0", "translate-x-8");
        panel.classList.add("opacity-100", "translate-x-0");
      });
    } else {
      const returnFocus = panel.contains(document.activeElement);
      this._mobileOutlineFocus?.destroy();
      this._mobileOutlineFocus = null;
      panel.inert = true;
      panel.setAttribute("aria-hidden", "true");
      if (returnFocus) {
        const focusTarget = Array.from(this.el.querySelectorAll("[data-explore-toggle]"))
          .find((button) => button.getClientRects().length) ||
          document.querySelector('#outline-tree [aria-current="location"]') ||
          document.getElementById("reader-header-close-link");
        focusTarget?.focus({preventScroll: true});
      }
      panel.classList.remove("opacity-100", "translate-x-0");
      panel.classList.add("opacity-0", "translate-x-8", "pointer-events-none");

      this._mobileOutlineCloseTimer = setTimeout(() => {
        panel.classList.add("hidden");
        this._mobileOutlineCloseTimer = null;
      }, 500);
    }

    this._syncExploreState();
  },
  restoreState() {
    this._syncExploreState();
    this._applyMobileOutlineState(Boolean(this.mobileOutlineOpen));

    const presentationDrawer = document.getElementById("presentation-drawer");
    const combineDrawer = document.getElementById("combine-drawer");
    const shouldReopenAfterPresentation =
      this._reopenSideDrawerAfterPresentation &&
      this.activePanelId !== "presentation-drawer" &&
      (!presentationDrawer ||
        presentationDrawer.classList.contains("translate-x-full"));
    const shouldReopenAfterCombine =
      this._reopenSideDrawerAfterCombine &&
      this.activePanelId !== "combine-drawer" &&
      (!combineDrawer || combineDrawer.classList.contains("translate-x-full"));

    if (shouldReopenAfterPresentation || shouldReopenAfterCombine) {
      this.sideDrawerOpen = true;
      this._reopenSideDrawerAfterPresentation = false;
      this._reopenSideDrawerAfterCombine = false;
    }

    // Restore side drawer state
    const drawer = document.getElementById("side-drawer");
    if (drawer && this.sideDrawerOpen !== undefined) {
      this._applySideDrawerState(this.sideDrawerOpen, {dispatchResize: false});
    }

    if (!this.activePanelId) {
      this._closeAllPanels();
      this._drawerNavigation.close();
      return;
    }

    this._syncOutlineDetailForPanel(this.activePanelId);

    const panel = document.getElementById(this.activePanelId);
    if (!panel) return;

    // Check if it got closed by server update
    if (panel.classList.contains("translate-x-full")) {
      // Re-open it
      panel.classList.remove(
        "translate-x-full",
        "opacity-0",
        "w-0",
        "overflow-hidden",
      );
      panel.classList.add(
        "translate-x-0",
        "opacity-100",
        "w-full",
        "sm:w-96",
        "overflow-y-auto",
      );

      // Re-apply shift
      const elementsToShift = document.querySelectorAll(".shift-with-panel");
      elementsToShift.forEach((el) => {
        el.classList.add("right-80", "sm:right-96");
      });

      const bottomMenu = document.getElementById("bottom-menu");
      if (bottomMenu) bottomMenu.classList.add("panel-open");
    }
    this._syncPanelToggles();
    this._drawerNavigation.refresh();
  },
};

// Chat scroll management hook
hooks.ChatScroll = {
  mounted() {
    this.scrollToBottom();
  },

  updated() {
    this.scrollToBottom();
  },

  scrollToBottom() {
    requestAnimationFrame(() => {
      this.el.scrollTop = this.el.scrollHeight;
    });
  },
};

let csrfToken = document
  .querySelector("meta[name='csrf-token']")
  ?.getAttribute("content");
let liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  hooks: hooks,
  params: { _csrf_token: csrfToken },
  metadata: {
    keydown: (e, el) => {
      // console.log(e);
      // console.log(el);
      const target = e.target instanceof Element ? e.target : null;
      const tag = (target && target.tagName) || "";
      const isEditable =
        tag === "INPUT" ||
        tag === "TEXTAREA" ||
        (target &&
          (target.isContentEditable ||
            target.closest('[contenteditable="true"], [contenteditable=""]')));
      return {
        key: e.key,
        cmdKey: e.ctrlKey,
        metaKey: e.metaKey,
        repeat: e.repeat,
        isEditable: !!isEditable,
      };
    },
  },
});

// Show progress bar on live navigation and form submits
topbar.config({ barColors: { 0: getComputedStyle(document.documentElement).getPropertyValue("--color-primary").trim() || "#9fe88d" }, shadowColor: "rgba(0, 0, 0, .3)" });
const shouldShowTopbar = (event) => {
  const kind = event.detail?.kind;
  return kind !== "initial" && kind !== "error";
};

window.addEventListener("phx:page-loading-start", (event) => {
  if (shouldShowTopbar(event)) topbar.show(300);
});
window.addEventListener("phx:page-loading-stop", (event) => {
  if (shouldShowTopbar(event)) topbar.hide();

  if (document.documentElement.dataset.viewTransition !== MODE_SWITCH_TRANSITION_KEY) {
    return;
  }

  document.documentElement.classList.remove("mode-switch-leave");
  requestAnimationFrame(() => {
    document.documentElement.classList.add("mode-switch-enter");
    scheduleModeSwitchCleanup();
  });
});

// connect if there are any LiveViews on the page
liveSocket.connect();

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket;
