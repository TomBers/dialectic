import { expect, it, vi } from "vitest";
import GridDivider from "../grid_divider.js";

it("resizes by keyboard, respects the canvas minimum and resets the saved width", () => {
  vi.stubGlobal("ResizeObserver", class { observe() {} disconnect() {} });
  document.body.innerHTML = '<main><div id="side-drawer"><div role="separator"></div></div></main>';
  const main = document.querySelector("main");
  const drawer = document.querySelector("#side-drawer");
  const el = document.querySelector("[role=separator]");
  Object.defineProperty(main, "clientWidth", { value: 1000 });
  drawer.getBoundingClientRect = () => ({
    width: Number(main.style.getPropertyValue("--desktop-side-drawer-width").match(/\d+/)?.[0]) || 384,
  });
  const hook = { ...GridDivider, el };
  const press = key => el.dispatchEvent(new KeyboardEvent("keydown", { key }));
  try {
    hook.mounted();
    press("ArrowRight");
    expect(el.getAttribute("aria-valuenow")).toBe("408");
    press("End");
    expect(el.getAttribute("aria-valuenow")).toBe("600");
    press("Home");
    expect(localStorage.getItem("dialectic:grid-reader-width")).toBe("320");
    el.dispatchEvent(new MouseEvent("dblclick"));
    expect(el.getAttribute("aria-valuenow")).toBe("384");
    expect(localStorage.getItem("dialectic:grid-reader-width")).toBeNull();
  } finally {
    hook.destroyed();
    vi.unstubAllGlobals();
    localStorage.clear();
    document.body.replaceChildren();
  }
});
