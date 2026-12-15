import { afterEach, describe, expect, it, vi } from "vitest";
import { GridActions, GridOutline } from "../grid_controls.js";

let hook;
afterEach(() => {
  hook?.destroyed();
  document.body.replaceChildren();
  vi.restoreAllMocks();
});

describe("conversation outline", () => {
  it("finds folded ideas, restores folds and filters by personal activity", () => {
    document.body.innerHTML = `<dialog>
      <input id="grid-outline-search">
      <button data-outline-filter="all"></button>
      <button data-outline-filter="recent"></button>
      <button data-outline-filter="saved"></button>
      <button data-outline-filter="marked"></button>
      <nav id="grid-overview-items">
        <div data-outline-row="1" data-parents="[]" data-recent="1">
          <button data-outline-collapse="1"></button><span data-outline-title>Question</span>
        </div>
        <div data-outline-row="2" data-parents='["1"]' data-recent="0" data-saved="true">
          <span data-outline-title>Answer</span>
        </div>
      </nav>
      <p id="grid-outline-empty" hidden></p>
    </dialog>`;
    const el = document.querySelector("dialog");
    el.showModal = vi.fn(() => { el.open = true; });
    hook = { ...GridOutline, el, pushEvent: vi.fn() };
    hook.mounted();
    const search = el.querySelector("input");
    expect(document.activeElement).toBe(search);
    const [root, child] = el.querySelectorAll("[data-outline-row]");
    const collapse = el.querySelector("[data-outline-collapse]");
    collapse.click();
    expect(child.hidden).toBe(true);
    expect(collapse.getAttribute("aria-expanded")).toBe("false");
    search.value = "ANSWER";
    search.dispatchEvent(new Event("input"));
    expect(child.hidden).toBe(false);
    expect(root.hidden).toBe(true);
    search.value = "";
    search.dispatchEvent(new Event("input"));
    expect(child.hidden).toBe(true);
    el.querySelector('[data-outline-filter="saved"]').click();
    expect(child.hidden).toBe(false);
    expect(root.hidden).toBe(true);
    el.querySelector('[data-outline-filter="recent"]').click();
    expect(child.style.order).toBe("0");
    expect(root.style.order).toBe("1");
    el.querySelector('[data-outline-filter="marked"]').click();
    expect(el.querySelector("#grid-outline-empty").hidden).toBe(false);
    el.dispatchEvent(new Event("cancel"));
    expect(hook.pushEvent).toHaveBeenCalledWith("close_grid_overview", {});
  });
});

describe("selected idea actions", () => {
  it("preserves drafts and focuses the requested action without submitting", () => {
    document.body.innerHTML = `<div id="graph-layout">
      <div id="grid-action-menu">
        <button data-grid-compose="guide"></button>
        <button data-grid-compose="thought"></button>
        <button data-grid-compose="tools"></button>
      </div>
      <form><textarea id="global-chat-input">draft</textarea>
        <input id="global-chat-form-guided-learning" type="checkbox">
        <div id="global-chat-form-tools-toolbar"><button type="button">Explain</button></div>
      </form>
    </div>`;
    const input = document.querySelector("textarea");
    const tool = document.querySelector("form button");
    const guide = document.querySelector("input");
    const submit = vi.fn(e => e.preventDefault());
    input.form.addEventListener("submit", submit);
    const el = document.querySelector("#grid-action-menu");
    el.hidePopover = input.scrollIntoView = tool.scrollIntoView = vi.fn();
    hook = { ...GridActions, el };
    hook.mounted();
    el.querySelector('[data-grid-compose="guide"]').click();
    expect(document.activeElement).toBe(input);
    expect(guide.checked).toBe(true);
    el.querySelector('[data-grid-compose="thought"]').click();
    expect(guide.checked).toBe(false);
    expect(input.form.dataset.gridIntent).toBe("thought");
    el.querySelector('[data-grid-compose="tools"]').click();
    expect(document.activeElement).toBe(tool);
    expect(input.value).toBe("draft");
    expect(submit).not.toHaveBeenCalled();
  });
});
