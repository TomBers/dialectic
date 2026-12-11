import { beforeEach, describe, expect, it, vi } from "vitest";
import ReaderScrollHook from "../reader_scroll_hook.js";
import TextSelectionHook from "../text_selection_hook.js";

describe("TextSelectionHook highlight scrolling", () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <div id="outline-layout">
        <div id="scroll-container">
          <span id="highlight">Highlighted text</span>
        </div>
      </div>
    `;
  });

  it("uses instant document scrolling", () => {
    const span = document.getElementById("highlight");
    span.scrollIntoView = vi.fn();

    const hook = { ...TextSelectionHook };

    hook.scrollHighlightIntoView(span, null);

    expect(span.scrollIntoView).toHaveBeenCalledWith({
      behavior: "instant",
      block: "center",
    });
  });

  it("uses instant container scrolling", () => {
    const container = document.getElementById("scroll-container");
    const span = document.getElementById("highlight");

    container.scrollTop = 40;
    container.getBoundingClientRect = () => ({ top: 100, height: 200 });
    container.scrollTo = vi.fn();
    span.getBoundingClientRect = () => ({ top: 250, height: 20 });

    const hook = { ...TextSelectionHook };

    hook.scrollHighlightIntoView(span, container);

    expect(container.scrollTo).toHaveBeenCalledWith({
      top: 100,
      behavior: "instant",
    });
  });

  it.each([false, true])("waits for the active reader scroller after resize: %s", (resize) => {
    document.body.innerHTML = `
      <div id="outline-layout">
        <div id="scroll-shell" phx-hook="ReaderScroll">
          <main id="reader-detail" data-reader-scroll-key="reader-position:test-grid" phx-hook="ReaderScroll">
            <div id="scroll-container" data-highlights-only="true">
              <span class="highlight-span" data-highlight-id="123">Highlighted text</span>
            </div>
          </main>
        </div>
      </div>
    `;
    const shell = document.getElementById("scroll-shell");
    const detail = document.getElementById("reader-detail");
    const el = document.getElementById("scroll-container");
    const span = el.querySelector(".highlight-span");
    const shellHook = { ...ReaderScrollHook, el: shell };
    const detailHook = { ...ReaderScrollHook, el: detail };
    const shellComplete = vi.fn();
    const detailComplete = vi.fn();
    shell.addEventListener("highlight-scroll-complete", shellComplete);
    detail.addEventListener("highlight-scroll-complete", detailComplete);
    shell.style.overflowY = resize ? "clip" : "auto";
    detail.style.overflowY = resize ? "auto" : "visible";

    const hook = {
      ...TextSelectionHook,
      el,
      handleEvent: vi.fn(),
      scrollHighlightIntoView: vi.fn(),
      closeHighlightsDrawerOnMobile: vi.fn(),
    };
    hook.mounted();

    try {
      shellHook.setRestoringScroll(true);
      detailHook.setRestoringScroll(true);
      hook.scrollToHighlight({ id: "123" });
      expect(hook.scrollHighlightIntoView).not.toHaveBeenCalled();

      if (resize) {
        shell.style.overflowY = "auto";
        detail.style.overflowY = "visible";
      }

      detailHook.setRestoringScroll(false);
      expect(hook.scrollHighlightIntoView).not.toHaveBeenCalled();
      expect(window.__pendingHighlightScrollRequest.status).toBe("requested");

      shellHook.setRestoringScroll(false);
      expect(hook.scrollHighlightIntoView).toHaveBeenCalledExactlyOnceWith(span, shell);
      expect(window.__pendingHighlightScrollRequest.status).toBe("handled");
      expect(shellComplete).toHaveBeenCalledTimes(1);
      expect(detailComplete).not.toHaveBeenCalled();
    } finally {
      hook.destroyed();
      delete window.__pendingHighlightScrollRequest;
    }
  });
});

describe("nested text selection containers", () => {
  it("routes a selection to its nearest container", () => {
    document.body.innerHTML = '<div id="outer" phx-hook="TextSelectionHook"><div id="inner" phx-hook="TextSelectionHook"><strong>Selected passage</strong></div></div>';
    const range = document.createRange();
    range.selectNodeContents(document.querySelector("#inner strong"));
    window.getSelection().removeAllRanges();
    window.getSelection().addRange(range);
    expect(TextSelectionHook.isClosestSelectionContainer.call({el: document.getElementById("inner")})).toBe(true);
    expect(TextSelectionHook.isClosestSelectionContainer.call({el: document.getElementById("outer")})).toBe(false);
    window.getSelection().removeAllRanges();
  });
});
