import cytoscape from "cytoscape";

let webglUnavailable = false;

export function refreshGraphLabels(cy) {
  if (!cy || cy.destroyed()) return;
  const renderer = cy.renderer();
  if (!renderer.webgl) return;

  // A loaded web font changes glyph widths without changing Cytoscape's style
  // keys. Invalidate both the wrapping/measurement cache and its GPU textures.
  const elements = cy.elements();
  elements.forEach((element) => {
    const scratch = element._private.rscratch;
    for (const prefix of ["", "source", "target"]) {
      delete scratch[prefix ? `${prefix}LabelWrapKey` : "labelWrapKey"];
      delete scratch[prefix ? `${prefix}PrefixedLabelDimsKey` : "prefixedLabelDimsKey"];
    }
  });
  elements.dirtyBoundingBoxCache();
  renderer.recalculateRenderedStyle(elements, false);
  renderer.drawing.atlasManager.invalidate(elements, {
    forceRedraw: true,
    filterType: (type) => ["label", "edge-source-label", "edge-target-label"].includes(type),
  });
  cy.forceRender();
}

export function prepareWebglRenderer(renderer) {
  // The GPU picker ignores interactiveElementsOnly and isTouch. Use geometric
  // picking to preserve node/edge precedence and mouse and touch tolerances.
  renderer.findNearestElements =
    cytoscape("renderer", "canvas").prototype.findNearestElements;
}

function initializeRenderer({ styleForRenderer, ...options }, webgl) {
  // Cytoscape retains a fourth canvas layer after WebGL initialization.
  // Request a 2D context in the unused layer when starting the fallback.
  const canvasTypes = cytoscape("renderer", "canvas").prototype.CANVAS_TYPES;
  const previousType = canvasTypes[3];
  if (!webgl) canvasTypes[3] = "2d";
  try {
    const style = styleForRenderer ? styleForRenderer(webgl) : options.style;
    return cytoscape({ ...options, style, renderer: { name: "canvas", webgl } });
  } finally {
    canvasTypes[3] = previousType;
  }
}

export function createGraphRenderer(options, onContextLost) {
  const { webgl = true, ...graphOptions } = options;
  const useWebgl = webgl && !webglUnavailable;
  let cy;

  try {
    cy = initializeRenderer(graphOptions, useWebgl);
  } catch (error) {
    if (!useWebgl) throw error;
    webglUnavailable = true;
    // A failed constructor registers its partial core on the container.
    graphOptions.container?._cyreg?.cy?.destroy();
    console.warn("WebGL initialization failed; using Canvas.", error);
    cy = initializeRenderer(graphOptions, false);
  }

  const container = cy.container();
  const canvas = container.querySelector('canvas[data-id="layer3-webgl"]');
  container.dataset.renderer = cy.renderer().webgl ? "webgl" : "canvas";
  if (!cy.renderer().webgl) return cy;
  prepareWebglRenderer(cy.renderer());

  const gl = canvas.getContext("webgl2");
  let recoveryFrame = null;
  const handleContextLost = (event) => {
    event.preventDefault();
    if (cy.destroyed() || recoveryFrame !== null) return;
    webglUnavailable = true;
    recoveryFrame = requestAnimationFrame(() => {
      recoveryFrame = null;
      if (!cy.destroyed()) onContextLost(cy);
    });
  };

  canvas.addEventListener("webglcontextlost", handleContextLost);
  cy.one("destroy", () => {
    canvas.removeEventListener("webglcontextlost", handleContextLost);
    if (recoveryFrame !== null) cancelAnimationFrame(recoveryFrame);
    if (!gl.isContextLost()) gl.getExtension("WEBGL_lose_context")?.loseContext();
  });
  return cy;
}
