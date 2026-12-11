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

    const hook = {
      ...TextSelectionHook,
      findScrollContainer: vi.fn(() => null),
    };

    hook.scrollHighlightIntoView(span);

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

    const hook = {
      ...TextSelectionHook,
      findScrollContainer: vi.fn(() => container),
    };

    hook.scrollHighlightIntoView(span);

    expect(container.scrollTo).toHaveBeenCalledWith({
      top: 100,
      behavior: "instant",
    });
  });

  it("scrolls to a pending highlight when the reader finishes restoring its position", () => {
    const reader = document.getElementById("outline-layout");
    const el = document.getElementById("scroll-container");
    const span = document.getElementById("highlight");
    reader.dataset.readerScrollKey = "reader-position:test-grid";
    el.dataset.highlightsOnly = "true";
    span.className = "highlight-span";
    span.dataset.highlightId = "123";

    const hook = {
      ...TextSelectionHook,
      el,
      handleEvent: vi.fn(),
      scrollHighlightIntoView: vi.fn(),
      closeHighlightsDrawerOnMobile: vi.fn(),
    };
    const readerHook = { ...ReaderScrollHook, el: reader };
    hook.mounted();

    try {
      readerHook.setRestoringScroll(true);
      hook.scrollToHighlight({ id: "123" });
      expect(hook.scrollHighlightIntoView).not.toHaveBeenCalled();

      readerHook.setRestoringScroll(false);
      expect(hook.scrollHighlightIntoView).toHaveBeenCalledExactlyOnceWith(span);
      expect(window.__pendingHighlightScrollRequest.status).toBe("handled");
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
