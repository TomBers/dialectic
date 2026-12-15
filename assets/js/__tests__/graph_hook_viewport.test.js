import cytoscape from "cytoscape";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import graphHook from "../graph_hook.js";
import { createGraphRenderer } from "../graph_renderer.js";

// Exercise the actual hook, layout and viewport code with Cytoscape's headless renderer.
vi.mock("../graph_renderer.js", () => ({
  createGraphRenderer: vi.fn(({ styleForRenderer, webgl, ...options }) => {
    const cy = cytoscape({
      style: styleForRenderer(webgl),
      ...options, container: undefined, headless: true, styleEnabled: true,
    });
    cy.stopAnimationLoop();
    return cy;
  }),
}));

describe("graph viewport lifecycle", () => {
  let hook;
  let frames;

  const flushFrames = () => {
    for (let i = 0; frames.size && i < 20; i++) {
      const current = [...frames.values()];
      frames.clear();
      current.forEach((callback) => callback());
    }
    expect(frames.size).toBe(0);
  };

  const mount = () => {
    hook.mounted();
    flushFrames();
  };

  beforeEach(() => {
    localStorage.clear();
    sessionStorage.clear();
    frames = new Map();
    let nextFrame = 0;
    vi.stubGlobal("requestAnimationFrame", (callback) => {
      frames.set(++nextFrame, callback);
      return nextFrame;
    });
    vi.stubGlobal("cancelAnimationFrame", (id) => frames.delete(id));
    vi.stubGlobal("matchMedia", () => ({ matches: false }));
    const el = document.createElement("div");
    el.id = "cy";
    const container = document.createElement("div");
    container.id = "cy-inner";
    container.getBoundingClientRect = () => ({
      left: 0, top: 0, width: 1000, height: 700, right: 1000, bottom: 700,
    });
    el.append(container);
    document.body.append(el);
    const elements = Array.from({ length: 12 }, (_, i) => ({
      data: { id: String(i), content: `Idea ${i}` },
    }));
    for (let i = 1; i < 12; i++) {
      elements.push({ data: { id: `e${i}`, source: String(i - 1), target: String(i) } });
    }
    Object.assign(el.dataset, {
      graph: JSON.stringify(elements), node: "0", div: "cy-inner",
      graphId: "viewport-test", readerPathIds: "[]",
    });
    hook = {
      ...graphHook, el, pushEvent: vi.fn(),
      handleEvent: vi.fn((event) => event), removeHandleEvent: vi.fn(),
    };
  });

  afterEach(() => {
    const cy = hook.cy;
    hook.destroyed();
    if (cy) expect(cy.destroyed()).toBe(true);
    flushFrames();
    document.body.replaceChildren();
    window.history.replaceState({}, "", "/");
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
    vi.useRealTimers();
  });

  it("opens at a readable zoom without waiting for animation or the ready timeout", () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    hook.mounted();
    const first = hook.cy.getElementById("0");
    expect(first.hasClass("selected")).toBe(true);
    expect(first.renderedBoundingBox().y1).toBeGreaterThanOrEqual(32);
    expect(first.renderedPosition().y).toBeLessThan(700 / 3);
    expect(hook.cy.zoom()).toBe(0.85);
    expect(first.pstyle("label").value).toBe("Idea 0");
    expect(hook._container.dataset.graphReady).toBe("true");
    expect(hook._layoutRunning).toBe(false);
    expect(hook.cy.edges().first().pstyle("curve-style").value).toBe("round-taxi");
  });

  it.each([
    ["canvas", false, "round-taxi"],
    ["webgl", true, "bezier"],
  ])("uses the requested %s renderer for comparison", (renderer, webgl, curveStyle) => {
    window.history.replaceState({}, "", `/g/example/graph?renderer=${renderer}`);
    mount();
    expect(createGraphRenderer.mock.lastCall[0].webgl).toBe(webgl);
    expect(hook.cy.edges().first().pstyle("curve-style").value).toBe(curveStyle);
  });

  it("keeps grid positions and the viewport after losing the WebGL context", () => {
    window.history.replaceState({}, "", "/g/example/graph?renderer=webgl");
    mount();
    const previous = hook.cy;
    previous.viewport({ zoom: 0.65, pan: { x: 185, y: 120 } });
    flushFrames();
    const position = { ...previous.getElementById("2").position() };
    const pan = { ...previous.pan() };
    createGraphRenderer.mock.lastCall[1](previous);
    flushFrames();

    expect(previous.destroyed()).toBe(true);
    expect(hook.cy.getElementById("2").position()).toEqual(position);
    expect(hook.cy.zoom()).toBe(0.65);
    expect(hook.cy.pan()).toEqual(pan);
    expect(hook.cy.edges().first().pstyle("curve-style").value).toBe("round-taxi");
  });

  it("finishes teardown with viewport frames and pan timers pending", () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    mount();
    const cy = hook.cy;
    cy.scheduleViewportClamp();
    const clampFrame = [...frames.keys()][0];
    cy.nodes().dirtyBoundingBoxCache();
    cy.pan({ x: 150, y: 100 });

    hook.destroyed();
    expect(frames.has(clampFrame)).toBe(false);
    vi.advanceTimersByTime(100);

    expect(() => flushFrames()).not.toThrow();
    expect(cy.destroyed()).toBe(true);
    expect(hook.cy).toBeNull();
  });

  it("ignores viewport measurements during and after renderer teardown", () => {
    mount();
    const cy = hook.cy;
    const results = [];
    cy.one("destroy", () => {
      cy.nodes().dirtyBoundingBoxCache();
      results.push(cy.constrainViewport());
      cy.scheduleViewportClamp({ immediate: true });
    });

    expect(() => cy.destroy()).not.toThrow();
    expect(results).toEqual([false]);
    expect(cy.constrainViewport()).toBe(false);
    expect(() => flushFrames()).not.toThrow();
  });

  it("finishes destroying the previous renderer when switching view modes", () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    mount();
    const previous = hook.cy;
    previous.scheduleViewportClamp();
    previous.pan({ x: 150, y: 100 });

    hook.el.dispatchEvent(new CustomEvent("viewModeChanged", {
      detail: { view_mode: "compact" },
    }));
    vi.advanceTimersByTime(100);

    expect(() => flushFrames()).not.toThrow();
    expect(previous.destroyed()).toBe(true);
    expect(hook.cy).not.toBe(previous);
    expect(hook.cy.destroyed()).toBe(false);
    expect(hook.cy.getElementById("0").pstyle("label").value).toBe("Idea 0");
  });

  it("does not reload or rearrange nodes on the first unchanged LiveView update", () => {
    mount();
    const cy = hook.cy;
    const idea = cy.getElementById("2");
    idea.position({ x: 260, y: 380 });
    cy.viewport({ zoom: 0.6, pan: { x: 200, y: 150 } });
    flushFrames();
    const pan = { ...cy.pan() };
    const layout = vi.spyOn(cy, "layout");
    const json = vi.spyOn(cy, "json");

    hook.updated();
    flushFrames();

    expect(layout).not.toHaveBeenCalled();
    expect(json).not.toHaveBeenCalled();
    expect(idea.position()).toEqual({ x: 260, y: 380 });
    expect(cy.zoom()).toBe(0.6);
    expect(cy.pan()).toEqual(pan);
  });

  it("dismisses the graph hint on interaction and keeps it dismissed after server patches", () => {
    const hint = document.createElement("div");
    hint.dataset.graphHint = "";
    hook.el.append(hint);
    mount();
    expect(hint.hidden).toBe(false);

    hook.el.dispatchEvent(new Event("pointerdown", { bubbles: true }));
    expect(hint.hidden).toBe(true);

    hint.hidden = false;
    hook.updated();
    flushFrames();
    expect(hint.hidden).toBe(true);
    expect(hook.cy.zoom()).toBe(0.85);
  });

  it("restores the actual zoom display after LiveView patches its default text", () => {
    const indicator = document.createElement("span");
    indicator.dataset.zoomLevel = "";
    indicator.textContent = "100%";
    hook.el.append(indicator);
    mount();
    expect(indicator.textContent).toBe("85%");

    indicator.textContent = "100%";
    hook.updated();

    expect(indicator.textContent).toBe("85%");
    expect(hook.cy.zoom()).toBe(0.85);
  });

  it("uses short previews at low zoom and locates the selected idea at reading size", () => {
    const locate = document.createElement("button");
    locate.dataset.zoomAction = "locate";
    hook.el.append(locate);
    mount();
    hook.cy.zoom(0.17);
    flushFrames();
    const node = hook.cy.getElementById("0");
    expect(node.hasClass("map-summary")).toBe(true);
    locate.click();
    flushFrames();
    expect(hook.cy.zoom()).toBe(0.85);
    expect(node.hasClass("map-summary")).toBe(false);
    expect(node.renderedPosition().x).toBeCloseTo(500);
    expect(node.renderedPosition().y).toBeCloseTo(350);
    expect(hook.el.querySelector("#grid-node-actions").getAttribute("popovertarget")).toBe("grid-action-menu");
  });

  it("keeps the disclosure node in place when collapsing and reopening a wide branch", () => {
    const elements = JSON.parse(hook.el.dataset.graph);
    for (let i = 0; i < 5; i++) {
      elements.push(
        { data: { id: `sibling${i}`, content: `Another branch ${i}` } },
        { data: { id: `branch${i}`, source: "1", target: `sibling${i}` } },
      );
    }
    hook.el.dataset.graph = JSON.stringify(elements);
    mount();
    const node = hook.cy.getElementById("1");
    const position = { ...node.renderedPosition() };
    const zoom = hook.cy.zoom();

    hook.cy.applySelectionContext(node);
    expect(node.outgoers("edge.selected-edge")).toHaveLength(0);
    expect(node.incomers("edge.selected-edge")).toHaveLength(1);
    hook.cy.collapseNodeChildren(node);
    flushFrames();
    expect(hook.cy.getElementById("2").hasClass("depth-hidden")).toBe(true);
    expect(hook.el.querySelector('[data-node-id="1"] .depth-count').textContent).toBe("15");
    expect(node.renderedPosition().x).toBeCloseTo(position.x);
    expect(node.renderedPosition().y).toBeCloseTo(position.y);

    hook.cy.expandNodeChildren(node);
    flushFrames();
    expect(hook.cy.getElementById("2").hasClass("depth-hidden")).toBe(false);
    expect(node.renderedPosition().x).toBeCloseTo(position.x);
    expect(node.renderedPosition().y).toBeCloseTo(position.y);
    expect(hook.cy.zoom()).toBe(zoom);
  });

  it("keeps the chosen viewport when switching to compact mode", () => {
    mount();
    hook.cy.viewport({ zoom: 0.6, pan: { x: 200, y: 150 } });
    flushFrames();
    const pan = { ...hook.cy.pan() };

    hook.el.dispatchEvent(new CustomEvent("viewModeChanged", {
      detail: { view_mode: "compact" },
    }));
    flushFrames();

    expect(hook.cy.zoom()).toBe(0.6);
    expect(hook.cy.pan()).toEqual(pan);
  });

  it("still adds and selects ideas when the first LiveView update changes the graph", () => {
    mount();
    const elements = JSON.parse(hook.el.dataset.graph);
    elements.push(
      { data: { id: "12", content: "New idea" } },
      { data: { id: "e12", source: "11", target: "12" } },
    );
    Object.assign(hook.el.dataset, {
      graph: JSON.stringify(elements), node: "12", operation: "ideas",
    });

    hook.updated();
    flushFrames();

    const idea = hook.cy.getElementById("12");
    expect(hook.cy.nodes()).toHaveLength(13);
    expect(idea.hasClass("selected")).toBe(true);
    expect(idea.position().y).toBeGreaterThan(hook.cy.getElementById("11").position().y);
    expect(hook._layoutRunning).toBe(false);
  });

  it.each(["ask", "branch"])("lays out both new nodes immediately for %s", (operation) => {
    mount();
    // Headless Cytoscape cannot measure the browser's label-based node height.
    hook.cy.style().selector("node").style("height", 60).update();
    const elements = JSON.parse(hook.el.dataset.graph);
    const parent = operation === "ask" ? "question" : "pro";
    const child = operation === "ask" ? "answer" : "con";
    elements.push(
      { data: { id: parent, content: "A new question or supporting argument" } },
      { data: { id: child, content: "" } },
      { data: { id: "new-parent", source: "11", target: parent } },
      { data: { id: "new-child", source: operation === "ask" ? parent : "11", target: child } },
    );
    Object.assign(hook.el.dataset, {
      graph: JSON.stringify(elements), node: child, operation,
    });

    hook.updated();
    flushFrames();

    for (const id of [parent, child]) {
      const node = hook.cy.getElementById(id);
      expect(node.scratch("dagre").width).toBeGreaterThanOrEqual(node.width());
      expect(node.scratch("dagre").height).toBeGreaterThanOrEqual(60);
      expect(Number.isFinite(node.position().x)).toBe(true);
      expect(Number.isFinite(node.position().y)).toBe(true);
      expect(node.hidden()).toBe(false);
    }
    const first = hook.cy.getElementById(parent).boundingBox();
    const second = hook.cy.getElementById(child).boundingBox();
    expect(first.x2 < second.x1 || second.x2 < first.x1 ||
      first.y2 < second.y1 || second.y2 < first.y1).toBe(true);
    expect(hook.cy.batching()).toBe(false);
  });

  it("refits edited slides after applying their presentation styles", () => {
    Object.assign(hook.el.dataset, {
      presentationMode: "presenting", presentationSlideIds: '["0","1"]',
    });
    mount();

    const elements = JSON.parse(hook.el.dataset.graph);
    elements[0].data.content = "A longer title that needs more room after the slide is edited";
    hook.el.dataset.graph = JSON.stringify(elements);

    const getFitViewport = hook.cy.getFitViewport.bind(hook.cy);
    const fit = vi.spyOn(hook.cy, "getFitViewport").mockImplementation((nodes, padding) => {
      expect(hook.cy.batching()).toBe(false);
      expect(nodes[0].hasClass("presentation-slide")).toBe(true);
      expect(nodes[0].pstyle("font-weight").value).toBe("bold");
      return getFitViewport(nodes, padding);
    });
    hook.updated();
    flushFrames();

    expect(fit).toHaveBeenCalled();
    expect(hook.cy.nodes().map((node) => node.id())).toEqual(["0", "1"]);
  });

  it("restores a saved viewport after the initial framing", () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    sessionStorage.setItem("dialectic:graph-viewport:viewport-test", JSON.stringify({
      pathKey: "", zoom: 0.7, pan: { x: 250, y: 180 },
      anchor: { nodeId: "0", renderedPosition: { x: 300, y: 200 } },
    }));
    mount();

    expect(hook.cy.zoom()).toBe(0.7);
    expect(hook.cy.getElementById("0").renderedPosition()).toEqual({ x: 300, y: 200 });
    expect(hook._container.dataset.graphReady).toBe("true");
  });

  it("opens an explicit reader path without waiting for a layout timeout", () => {
    hook.el.dataset.readerPathIds = JSON.stringify(["0", "1", "2"]);
    hook.el.dataset.readerPathEndpoint = "2";
    hook.el.dataset.node = "2";
    mount();

    const visible = hook.cy.nodes().not(".focus-hidden");
    expect(visible.map((node) => node.id())).toEqual(["0", "1", "2"]);
    expect(visible.renderedBoundingBox().y1).toBeGreaterThanOrEqual(32);
    expect(visible.renderedBoundingBox().y2).toBeLessThanOrEqual(668);
    expect(hook._container.dataset.graphReady).toBe("true");
  });

  it("the Fit control fits the focused path and keeps other branches hidden", () => {
    const fitButton = document.createElement("button");
    fitButton.dataset.zoomAction = "fit";
    document.body.append(fitButton);
    hook.el.dataset.readerPathIds = JSON.stringify(["0", "1", "2"]);
    hook.el.dataset.readerPathEndpoint = "2";
    hook.el.dataset.node = "2";
    mount();
    hook.cy.viewport({ zoom: 0.2, pan: { x: 50, y: 50 } });

    fitButton.click();
    flushFrames();

    const visible = hook.cy.nodes().not(".focus-hidden");
    expect(hook.cy.zoom()).toBeGreaterThan(0.2);
    expect(visible.map((node) => node.id())).toEqual(["0", "1", "2"]);
    expect(visible.renderedBoundingBox().y1).toBeGreaterThanOrEqual(32);
    expect(visible.renderedBoundingBox().y2).toBeLessThanOrEqual(668);
  });

  it("highlights hovered nodes and selects a visible idea without changing the zoom", () => {
    mount();
    const cy = hook.cy;
    const idea = cy.getElementById("1");
    const neighbor = cy.getElementById("0");
    const question = cy.getElementById("2").addClass("question");
    const zoom = cy.zoom();
    const pan = { ...cy.pan() };

    idea.emit("mouseover");
    expect(idea.hasClass("node-hover")).toBe(true);
    expect(idea.connectedEdges().every((edge) => edge.hasClass("edge-hover"))).toBe(true);
    idea.emit("tap");
    expect(hook.pushEvent).toHaveBeenCalledWith("node_clicked", { id: "1" });
    expect(cy.nodes(".selected").map((node) => node.id())).toEqual(["1"]);
    expect(idea.connectedEdges().every((edge) => edge.hasClass("selected-edge"))).toBe(true);
    expect(neighbor.hasClass("selected-neighbor")).toBe(true);
    expect(question.hasClass("selected-neighbor")).toBe(false);
    expect(question.pstyle("border-style").value).toBe("dashed");
    idea.emit("mouseout");
    expect(idea.hasClass("node-hover")).toBe(false);
    expect(cy.edges(".edge-hover")).toHaveLength(0);
    expect(idea.hasClass("selected")).toBe(true);
    expect(cy.zoom()).toBe(zoom);
    expect(cy.pan()).toEqual(pan);
  });
});
