import { canvasPalette } from "./colors.js";
import { edgeRelationLabel } from "./graph_relations.js";

const nodeTones = {
  question: "info",
  user: "base-content",
  antithesis: "error",
  synthesis: "accent",
  thesis: "success",
  ideas: "secondary",
  origin: "base-content",
  answer: "primary",
  explain: "primary",
  learning_plan: "accent",
  clarify: "info",
  assumptions: "warning",
  counterexample: "error",
  implications: "accent",
  blind_spots: "secondary",
  says_who: "info",
  who_disagrees: "error",
  steel_man: "warning",
  what_if: "accent",
  default: "primary",
};

// Cytoscape paints to canvas. Read each bundled Heroicon once per renderer,
// then give it an intrinsic size and an explicit stroke for canvas and PNGs.
export function readCardIcons(root) {
  const icons = new Map();
  for (const entry of root.querySelectorAll("#grid-card-icons [data-card-type]")) {
    const icon = entry.firstElementChild;
    if (!icon) continue;
    const name = Array.from(icon.classList).find(c => c.startsWith("hero-"));
    const token = getComputedStyle(icon).getPropertyValue("--" + name).trim();
    const url = token.match(/^url\((["']?)data:image\/svg\+xml[^,]*,(.*)\1\)$/);
    const svg = url && decodeURIComponent(url[2]).replace(/\\"/g, '"');
    icons.set(entry.dataset.cardType, { label: entry.dataset.cardLabel, svg });
  }
  return icons;
}

function iconStyle(svg, color, compact) {
  const size = compact ? 16 : 22;
  const source = svg.replace("<svg ", '<svg width="64" height="64" ')
    .replaceAll("currentColor", color);
  return {
    "background-image": "data:image/svg+xml," + encodeURIComponent(source),
    "background-width": size,
    "background-height": size,
    "background-position-x": "50%",
    "background-position-y": 0,
    "background-height-relative-to": "inner",
    "text-margin-y": (size + (compact ? 4 : 6)) / 2,
    "text-justification": "center",
  };
}

const SPACED_NODE_TITLE_CUTOFF = 60;
const COMPACT_NODE_TITLE_CUTOFF = 36;
const SPACED_NODE_WIDTH = 280;
const SPACED_NODE_TEXT_PADDING = 28;
const SPACED_NODE_FONT_SIZE = 16;
const SPACED_NODE_LINE_HEIGHT = 1.35;
const COMPACT_NODE_FONT_SIZE = 11;
const COMPACT_NODE_LINE_HEIGHT = 1.25;
const GRAPH_LABEL_FONT_WEIGHT = 500;
const GRAPH_LABEL_FONT_FAMILY =
  'InterVariable, Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif';

const graphTaxiDirection = () => {
  const direction = localStorage.getItem("graph_direction") || "TB";
  return direction === "LR" || direction === "RL" ? "horizontal" : "vertical";
};

const stableTaxiTurn = (edge) => {
  const edgeId = String(typeof edge.id === "function" ? edge.id() : "");
  let hash = 0;

  for (const character of edgeId) {
    hash = (hash * 31 + character.charCodeAt(0)) >>> 0;
  }

  return `${38 + (hash % 7) * 4}%`;
};


const blendColors = (foreground, background, proportion) => {
  const channels = [1, 3, 5].map((offset) => {
    const from = parseInt(background.slice(offset, offset + 2), 16);
    const to = parseInt(foreground.slice(offset, offset + 2), 16);
    return Math.round(from + (to - from) * proportion);
  });

  return `rgb(${channels.join(", ")})`;
};

export function graphStyle(viewMode = "spaced", options = {}) {
  const isCompact = viewMode === "compact";
  const icons = options.icons || new Map();
  const fontSize = isCompact ? COMPACT_NODE_FONT_SIZE : SPACED_NODE_FONT_SIZE;
  const lineHeight = isCompact ? COMPACT_NODE_LINE_HEIGHT : SPACED_NODE_LINE_HEIGHT;
  const label = (node, summary = false) => {
    if (node.hasClass?.("presentation-slide")) {
      return processNodeContent(node.data("content") || "", true, isCompact ? 72 : 120);
    }
    const type = node.classes?.().find(name => icons.has(name));
    const icon = icons.get(type);
    const prefix = icon && !icon.svg ? icon.label + "\n" : "";
    const cutoff = summary ? 24 : isCompact ? COMPACT_NODE_TITLE_CUTOFF : SPACED_NODE_TITLE_CUTOFF;
    const title = processNodeContent(node.data("content") || "", true, cutoff);
    return prefix + (title || "In progress…");
  };
  const textWidth = (node) =>
    isCompact ? getCompactNodeWidth(node) - 8 : SPACED_NODE_WIDTH - SPACED_NODE_TEXT_PADDING;
  const questionFontSize = isCompact ? fontSize : 14;
  const questionTextWidth = isCompact ? textWidth : () => 200;
  const presentationFontWeight = isCompact ? "normal" : "bold";
  const presentationLineHeight = isCompact ? 1.2 : 1.3;
  let labelContext;
  const labelHeight = (
    node, size, maxWidth, weight = GRAPH_LABEL_FONT_WEIGHT, leading = lineHeight,
  ) => {
    const ownerDocument = node.cy?.().container()?.ownerDocument;
    labelContext ??= ownerDocument?.createElement("canvas").getContext("2d");
    if (labelContext) {
      labelContext.font = `${weight} ${size}px ${GRAPH_LABEL_FONT_FAMILY}`;
    }
    const text = label(node);
    const measure = (line) => Math.ceil(
      labelContext?.measureText(line).width ?? line.replaceAll("\u200b", "").length * size * 0.55,
    );

    let lines = 0;
    for (const paragraph of text.split("\n")) {
      lines++;
      let line = "";
      for (const [segment] of paragraph.matchAll(/[^\s\u200b]+[\s\u200b]*/g)) {
        if (line && measure(line + segment) > maxWidth) {
          lines++;
          line = "";
        }
        line += segment;
      }
    }
    return size * (1 + (lines - 1) * leading);
  };
  const highContrast = options.highContrast === true;
  const colors = canvasPalette();
  const surface = colors["base-100"];
  const canvas = colors["base-200"];
  const content = colors["base-content"];
  const line = blendColors(content, surface, 0.55);
  const muted = blendColors(content, surface, 0.8);
  const tintedSurface = (tone, strength) => blendColors(tone, surface, strength);
  const relationshipLabelStyle = {
    label: edgeRelationLabel,
    "font-family": GRAPH_LABEL_FONT_FAMILY,
    "font-size": isCompact ? 9 : 11,
    "font-weight": 600,
    color: highContrast ? content : muted,
    "text-rotation": "none",
    "text-wrap": "wrap",
    "text-max-width": isCompact ? 100 : 140,
    "text-margin-y": isCompact ? -6 : -9,
    "text-background-color": surface,
    "text-background-opacity": highContrast ? 1 : 0.92,
    "text-background-padding": isCompact ? 2 : 4,
    "text-background-shape": "roundrectangle",
    "text-border-color": highContrast ? muted : line,
    "text-border-width": highContrast ? 1 : 0.5,
    "text-border-opacity": highContrast ? 0.9 : 0.7,
  };

  const base_style = [
    {
      selector: "node",
      style: {
        /* sizing ---------------------------------------------------------- */
        width: (n) => {
          if (!isCompact) return SPACED_NODE_WIDTH;
          return getCompactNodeWidth(n);
        },
        height: (node) => labelHeight(node, fontSize, textWidth(node)),
        "min-width": isCompact ? 50 : 72,
        "min-height": isCompact ? 14 : 22,
        padding: isCompact ? "4px" : "14px",
        "text-wrap": "wrap",
        "text-max-width": textWidth,

        /* label ----------------------------------------------------------- */
        label,

        /* font & layout --------------------------------------------------- */
        "font-family": GRAPH_LABEL_FONT_FAMILY,
        "font-size": fontSize,
        "text-metrics": "font",
        "font-weight": GRAPH_LABEL_FONT_WEIGHT,
        "text-halign": "center",
        "text-valign": "center",
        "text-justification": isCompact ? "center" : "left",
        "line-height": lineHeight,

        /* aesthetics ------------------------------------------------------ */
        shape: "roundrectangle",
        "corner-radius": isCompact ? 9 : 14,
        "border-width": highContrast
          ? isCompact
            ? 1.5
            : 2
          : isCompact
            ? 1
            : 1.5,
        "border-color": highContrast ? muted : line,
        "background-color": surface,
        "background-opacity": 0.98,
        color: content,
        "text-outline-width": 0,
        "text-outline-opacity": 0,

        ghost: "no",

        /* Keep node and relationship state changes in the same frame. */

      },
    },
    {
      selector: "node:active",
      style: {
        "border-width": 3,
        "border-color": colors.primary,
        "background-color": tintedSurface(colors.primary, 0.18),
      },
    },
    { selector: ".hidden", style: { display: "none" } },
    { selector: ".depth-hidden", style: { display: "none" } },
    { selector: ".focus-hidden", style: { display: "none" } },
    { selector: ".presentation-hidden", style: { display: "none" } },
    /* Visual indicator for nodes whose children are collapsed */
    {
      selector: ".node-collapsed",
      style: {
        "border-style": "double",
        "border-width": isCompact ? 2.5 : 3.5,
      },
    },

    // Only reveal relationship text in context.
    {
      selector: "edge",
      style: {
        label: "",
        width: highContrast ? (isCompact ? 1.3 : 1.8) : isCompact ? 1 : 1.4,
        "line-color": highContrast ? muted : line,
        "line-fill": "solid",
        "line-cap": "round",
        // Cytoscape's WebGL edge renderer accepts straight and Bézier paths.
        "curve-style": options.webgl ? "bezier" : "round-taxi",
        "taxi-direction": graphTaxiDirection,
        "taxi-turn": stableTaxiTurn,
        "taxi-turn-min-distance": isCompact ? 12 : 18,
        "taxi-radius": isCompact ? 8 : 12,
        "edge-distances": "intersection",
        "target-arrow-shape": "triangle",
        "target-arrow-color": highContrast ? muted : line,
        "arrow-scale": isCompact ? 0.58 : 0.76,
        opacity: highContrast ? 0.86 : 0.74,

      },
    },

    {
      selector: ".edge-hover",
      style: {
        ...relationshipLabelStyle,
        width: isCompact ? 1.8 : 2.6,
        "line-fill": "solid",
        "line-color": colors.primary,
        "target-arrow-color": colors.primary,
        "z-index": 9998,
        opacity: 1,
      },
    },
  ];

  /* Fallback selected style for nodes without a specific type style.
     This comes BEFORE type-specific styles so they can override it. */
  base_style.push({
    selector: "node.selected",
    style: {
      "background-color": tintedSurface(colors.primary, 0.18),
      "border-color": colors.primary,
      "border-width": isCompact ? 2.5 : 3,
      "border-style": "solid",
      color: content,
      "underlay-color": colors.primary,
      "underlay-opacity": 0.08,
      "underlay-padding": isCompact ? 4 : 6,
      "underlay-shape": "roundrectangle",
      "z-index": 9997,
    },
  });

  base_style.push({
    selector: "node.node-hover",
    style: {
      "background-color": canvas,
      "border-color": colors.primary,
      "border-width": isCompact ? 2 : 2.5,
      "border-style": "solid",
    },
  });

  base_style.push({
    selector: "edge.selected-edge",
    style: {
      ...relationshipLabelStyle,
      width: isCompact ? 1.9 : 2.8,
      "line-fill": "solid",
      "line-color": colors.primary,
      "target-arrow-color": colors.primary,
      "arrow-scale": isCompact ? 0.66 : 0.94,
      opacity: 0.96,
      "z-index": 9996,
    },
  });

  for (const [nodeType, tone] of Object.entries(nodeTones)) {
    const nodeColor = colors[tone];
    const svg = icons.get(nodeType)?.svg;
    const badge = svg && iconStyle(svg, highContrast ? content : blendColors(content, nodeColor, 0.42), isCompact);
    const question = nodeType === "question";
    base_style.push({
      selector: `node.${nodeType}`, // ← has the class
      style: {
        "border-color": highContrast ? nodeColor : tintedSurface(nodeColor, 0.64),
        "background-color": highContrast
          ? surface
          : tintedSurface(nodeColor, 0.08),
        "border-width": highContrast
          ? isCompact
            ? 2
            : 2.5
          : isCompact
            ? 1
            : 1.5,
        "border-opacity": 1,
        color: content,
        ...(question ? {
          width: (node) => isCompact ? getCompactNodeWidth(node) : 220,
          height: (node) => labelHeight(node, questionFontSize, questionTextWidth(node)),
          "text-max-width": questionTextWidth,
          "font-size": questionFontSize,
          padding: isCompact ? "6px" : "10px",
          "corner-radius": isCompact ? 10 : 14,
          "background-color": highContrast ? surface : tintedSurface(nodeColor, 0.12),
          "border-color": highContrast ? nodeColor : tintedSurface(nodeColor, 0.72),
          "border-style": "dashed",
          color: highContrast ? content : nodeColor,
        } : {}),
        ...(badge ? {
          ...badge,
          height: node => labelHeight(node, question ? questionFontSize : fontSize,
            question ? questionTextWidth(node) : textWidth(node)) + 2 * badge["text-margin-y"],
        } : {}),
      },
    });

    /* Hover keeps the idea quiet while making its relationships prominent. */
    base_style.push({
      selector: `node.${nodeType}.node-hover`,
      style: {
        "background-color": tintedSurface(nodeColor, 0.12),
        "border-color": tintedSurface(nodeColor, 0.85),
        "border-width": isCompact ? 2 : 2.5,
        "border-style": nodeType === "question" ? "dashed" : "solid",
        color: content,
      },
    });

    /* Selection anchors the relationship labels without overwhelming the map. */
    base_style.push({
      selector: `node.${nodeType}.selected`,
      style: {
        "background-color": tintedSurface(nodeColor, 0.18),
        "border-color": nodeColor,
        "border-width": isCompact ? 2.5 : 3,
        "border-style": nodeType === "question" ? "dashed" : "solid",
        color: content,
        "underlay-color": nodeColor,
        "underlay-opacity": 0.08,
        "underlay-padding": isCompact ? 4 : 6,
        "underlay-shape": "roundrectangle",
        "z-index": 9997,
      },
    });

  }

  base_style.push({
    selector: "node.selected-neighbor",
    style: {
      "border-width": isCompact ? 2 : 2.75,
      "border-style": "solid",
      "background-color": canvas,
    },
  });

  /* ── Search highlighting ── */

  // Dimmed nodes: fade out so matches stand out
  base_style.push({
    selector: "node.search-dimmed",
    style: {
      opacity: 0.15,

    },
  });

  // Dimmed edges: fade out
  base_style.push({
    selector: "edge.search-dimmed",
    style: {
      opacity: 0.08,

    },
  });

  // Matched nodes: bright underlay glow to draw the eye
  base_style.push({
    selector: "node.search-match",
    style: {
      opacity: 1,
      "underlay-color": colors.accent,
      "underlay-opacity": 0.18,
      "underlay-padding": isCompact ? 10 : 14,
      "underlay-shape": "roundrectangle",
      "border-width": isCompact ? 3 : 4,

    },
  });

  // Matched edges: keep visible
  base_style.push({
    selector: "edge.search-match",
    style: {
      opacity: 0.7,

    },
  });

  /* ── Presentation mode: purple glow on nodes in the slide deck ── */
  base_style.push({
    selector: "node.presentation-slide",
    style: {
      "background-image": "none",
      "text-margin-y": 0,
      "text-justification": isCompact ? "center" : "left",
      "underlay-color": colors.accent,
      "underlay-opacity": 0.05,
      "underlay-padding": isCompact ? 6 : 10,
      "underlay-shape": "roundrectangle",
      "border-width": isCompact ? 2 : 3,
      "border-color": colors.accent,
      "border-style": "solid",
      "background-color": surface,
      height: (node) => labelHeight(
        node,
        fontSize,
        node.hasClass("question") ? questionTextWidth(node) : textWidth(node),
        presentationFontWeight,
        presentationLineHeight,
      ),
      "font-size": fontSize,
      "font-weight": presentationFontWeight,
      color: content,
      "line-height": presentationLineHeight,
      "ghost-opacity": 0.12,

    },
  });

  base_style.push({
    selector: "node.presentation-slide.selected",
    style: {
      "underlay-opacity": 0.18,
      "underlay-padding": isCompact ? 10 : 16,
      "border-width": isCompact ? 3 : 4.5,
      "border-color": colors.accent,
      "background-color": tintedSurface(colors.accent, 0.18),
      "ghost-opacity": 0.2,
    },
  });

  base_style.push({
    selector: "edge.presentation-edge",
    style: {
      width: isCompact ? 0.9 : 1.15,
      "line-fill": "solid",
      "line-color": line,
      "target-arrow-color": line,
      "arrow-scale": isCompact ? 0.52 : 0.7,
      opacity: 0.26,

    },
  });

  base_style.push({
    selector: "edge.presentation-edge-active",
    style: {
      ...relationshipLabelStyle,
      width: isCompact ? 1.4 : 2,
      "line-fill": "solid",
      "line-color": colors.accent,
      "target-arrow-color": colors.accent,
      "arrow-scale": isCompact ? 0.6 : 0.85,
      opacity: 0.62,
    },
  });

  /* ── Combine mode: violet glow on selected nodes for combining ── */
  base_style.push({
    selector: "node.combine-selected",
    style: {
      "underlay-color": colors.accent,
      "underlay-opacity": 0.2,
      "underlay-padding": isCompact ? 10 : 14,
      "underlay-shape": "roundrectangle",
      "border-width": isCompact ? 3 : 4,
      "border-color": colors.accent,
      "border-style": "solid",

    },
  });

  base_style.push({
    selector: "node.map-summary",
    style: {
      label: node => label(node, true),
      "font-weight": 600,
    },
  });
  return base_style;
}

// Function to process node content for display and size calculation
function processNodeContent(
  content,
  addEllipsis = true,
  truncate = SPACED_NODE_TITLE_CUTOFF,
) {
  let fullContent = content || "";
  fullContent = fullContent.replace(/\*\*/g, ""); // Remove all **

  // Get only the first line
  const firstLineCandidate = fullContent.split(/\r?\n/).find((line) => line.trim()) || "";

  // Strip leading Markdown heading hashes (e.g., "## ")
  const noHeading = firstLineCandidate.replace(/^\s*#{1,6}\s*/, "");

  // Remove "Title:" prefix if present (case-insensitive)
  const firstLineOnly = noHeading
    .replace(/^Title:\s*/i, "")
    .replace(/^\s*Please\s+explain\s*:?\s*/i, "")
    .replace(/\s+/g, " ")
    .trim();

  // Slice to cutoff for measurement and display purposes
  const raw = firstLineOnly;
  let sliced = raw.slice(0, truncate);
  if (raw.length > truncate && /\S/.test(raw[truncate])) {
    const lastSpace = sliced.lastIndexOf(" ");
    if (lastSpace > 0) sliced = sliced.slice(0, lastSpace);
  }
  sliced = sliced.trimEnd();
  const suffix = addEllipsis && raw.length > truncate ? "…" : "";

  // Add break opportunities to help wrapping with long slash/dash sequences
  // - Insert zero-width space after '/', '-', '–', '—'
  const withBreaks = sliced
    .replace(/\//g, "/\u200B")
    .replace(/([\-–—‑])/g, "$1\u200B");

  return `${withBreaks}${suffix}`;
}

function getCompactNodeWidth(n) {
  const processedContent = processNodeContent(
    n.data("content") || "",
    false,
    COMPACT_NODE_TITLE_CUTOFF,
  );
  const content = (processedContent || "").replace(/<br\s*\/?>/g, "\n");
  const measureText = content.replace(/\u200B/g, "");

  // Get the longest line to determine width
  const lines = measureText.split("\n");
  let maxLineLength = 0;
  for (const line of lines) {
    maxLineLength = Math.max(maxLineLength, line.trim().length);
  }

  // Estimate width: ~7.5px per character at 10px font + padding
  // 8px total padding (4px left + 4px right)
  const charWidth = 7.5;
  const padding = 8;
  const computed = Math.ceil(maxLineLength * charWidth) + padding;

  // Min 50px, max 140px to keep compact
  return Math.max(104, Math.min(140, computed));
}
