import cytoscape from "cytoscape";
import dagre from "cytoscape-dagre";
import { describe, expect, it } from "vitest";
import { graphStyle, readCardIcons } from "../graph_style.js";
import { layoutConfig } from "../layout_config.js";

cytoscape.use(dagre);

const styleFor = (styles, selector) =>
  styles.find((entry) => entry.selector === selector)?.style;

describe("graph layout proportions", () => {
  const dagreLayouts = [
    layoutConfig.baseLayout,
    layoutConfig.compactLayout,
    layoutConfig.expandLayout,
  ];

  it("keeps graph levels separated and leaves room between sibling branches", () => {
    for (const layout of dagreLayouts) {
      expect(layout.rankSep).toBeGreaterThan(layout.nodeSep);
      expect(layout.nodeSep).toBeGreaterThan(layout.edgeSep);
    }
    expect(layoutConfig.baseLayout).toMatchObject({ nodeSep: 76, edgeSep: 46, rankSep: 84 });
  });

  it("uses label dimensions and stable node ordering independently of edge routing", () => {
    for (const layout of dagreLayouts) {
      expect(layout.nodeDimensionsIncludeLabels).toBe(true);
      expect(layout).not.toHaveProperty("useDagreEdgeControlPoints");
      expect(layout).not.toHaveProperty("automaticDagreEdgeStyle");
      expect(layout).not.toHaveProperty("dagreEdgeStyle");
      expect(layout.sort({ id: () => "node-2" }, { id: () => "node-10" })).toBe(1);
    }
  });

  it("does not pass unsupported options to Dagre", () => {
    for (const layout of dagreLayouts) {
      expect(layout).not.toHaveProperty("weaveToward");
      expect(layout).not.toHaveProperty("gravity");
      expect(layout).not.toHaveProperty("nestingFactor");
    }
  });

  it("keeps initial and newly added edges on rounded orthogonal routes", () => {
    const cy = cytoscape({
      headless: true,
      styleEnabled: true,
      style: graphStyle("spaced"),
      elements: [
        { data: { id: "a" } },
        { data: { id: "b" } },
        { data: { id: "c" } },
        {
          classes: "selected-edge",
          data: { id: "a-b", source: "a", target: "b", relation: "clarify" },
        },
        { data: { id: "b-c", source: "b", target: "c" } },
        { data: { id: "a-c", source: "a", target: "c" } },
      ],
    });

    cy.layout({
      ...layoutConfig.baseLayout,
      animate: false,
      fit: false,
    }).run();

    expect(cy.getElementById("a-b").pstyle("label").value).toBe("clarifies");
    expect(cy.getElementById("a-b").pstyle("line-fill").value).toBe("solid");
    cy.add({ data: { id: "c-a", source: "c", target: "a" } });
    cy.edges().forEach((edge) => {
      expect(edge.pstyle("line-fill").value).toBe("solid");
      expect(edge.pstyle("curve-style").value).toBe("round-taxi");
      expect(edge.pstyle("taxi-direction").value).toBe("vertical");
      expect(edge.pstyle("taxi-radius").pfValue).toBe(12);
    });

    cy.destroy();
  });

  it("uses narrower spaced nodes while retaining readable text padding", () => {
    const nodeStyle = styleFor(graphStyle("spaced"), "node");
    const nodeWidth = nodeStyle.width({});

    expect(nodeWidth).toBeLessThan(312);
    expect(nodeStyle["text-max-width"]({})).toBeLessThan(nodeWidth);
  });

  it("uses compact idea labels without counting node padding twice", () => {
    const nodeStyle = styleFor(graphStyle("spaced"), "node");

    expect(nodeStyle["font-size"]).toBe(16);
    expect(nodeStyle["font-weight"]).toBe(500);
    expect(nodeStyle["text-metrics"]).toBe("font");
    expect(nodeStyle.height({ data: () => "Short title" })).toBe(16);
    expect(nodeStyle.padding).toBe("14px");
    expect(nodeStyle.ghost).toBe("no");
  });

  it("describes relationships on hovered and selected edges", () => {
    const styles = graphStyle("spaced");
    const edgeStyle = styleFor(styles, "edge");
    const hoverStyle = styleFor(styles, ".edge-hover");
    const selectedStyle = styleFor(styles, "edge.selected-edge");
    const relationEdge = {
      data: (key) => (key === "relation" ? "counterexample" : undefined),
      target: () => ({ classes: () => [] }),
    };
    const relatedIdeasEdge = {
      data: (key) => (key === "relation" ? "ideas" : undefined),
      target: () => ({ classes: () => [] }),
    };
    const answerEdge = {
      data: (key) => (key === "relation" ? "answer" : undefined),
      target: () => ({ classes: () => [] }),
    };
    const explanationEdge = {
      data: (key) => (key === "relation" ? "explain" : undefined),
      target: () => ({ classes: () => [] }),
    };
    const legacyEdge = {
      data: () => undefined,
      target: () => ({ classes: () => ["clarify"] }),
    };
    const unknownEdge = {
      data: () => "new_relation",
      target: () => ({ classes: () => [] }),
    };

    expect(edgeStyle.label).toBe("");
    expect(hoverStyle.label(relationEdge)).toBe("tests with a counterexample");
    expect(selectedStyle.label(relationEdge)).toBe("tests with a counterexample");
    expect(hoverStyle.label(relatedIdeasEdge)).toBe("explores related ideas");
    expect(hoverStyle.label(answerEdge)).toBe("is answered by");
    expect(hoverStyle.label(explanationEdge)).toBe("is explained by");
    expect(hoverStyle.label(legacyEdge)).toBe("clarifies");
    expect(hoverStyle.label(unknownEdge)).toBe("leads to");
    expect(hoverStyle["text-rotation"]).toBe("none");
    expect(selectedStyle["text-rotation"]).toBe("none");
  });

  it("keeps graph labels concise in reading and overview modes", () => {
    const longTitle = "A".repeat(140);
    const node = { data: () => longTitle };
    const spacedStyle = styleFor(graphStyle("spaced"), "node");
    const compactStyle = styleFor(graphStyle("compact"), "node");

    expect(spacedStyle.label(node)).toBe(`${"A".repeat(60)}…`);
    expect(compactStyle.label(node)).toBe(`${"A".repeat(36)}…`);
    expect(compactStyle["font-size"]).toBe(11);
  });
});

it("keeps type glyphs out of the title at both zoom levels", () => {
  const title = "How individual liberty and social responsibility shape John Stuart Mill's account of human flourishing";
  const styles = graphStyle("spaced");
  const node = { classes: () => ["answer"], data: () => `\n\n## **${title}**\nLonger body text` };
  expect(styleFor(styles, "node").label(node)).toBe("How individual liberty and social responsibility shape John…");
  expect(styleFor(styles, "node.map-summary").label(node)).toBe("How individual liberty…");
});

it.each(["spaced", "compact"])("uses SVG type icons above titles in %s view", mode => {
  const root = document.createElement("div");
  root.innerHTML = `<div id="grid-card-icons" hidden>
    <span data-card-type="question" data-card-label="Question"><span class="hero-question-mark-circle"></span></span>
    <span data-card-type="assumptions" data-card-label="Assumptions"><span class="hero-cube-transparent"></span></span>
  </div>`;
  for (const [index, element] of root.querySelectorAll("[data-card-type] span").entries()) {
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" stroke="currentColor" viewBox="0 0 24 24"><path d="M0 0 L${index + 1} 4"/></svg>`;
    element.style.setProperty("--" + element.className, `url('data:image/svg+xml;utf8,${svg}')`);
  }
  document.body.append(root);
  const icons = readCardIcons(root);
  root.remove();
  const cy = cytoscape({
    headless: true, styleEnabled: true, style: graphStyle(mode, { icons }),
    elements: ["question", "assumptions"].map(type => ({
      classes: type, data: { id: type, content: "What must hold?" },
    })),
  });
  const images = new Set();
  cy.nodes().forEach(node => {
    const image = node.pstyle("background-image").value[0];
    images.add(image);
    expect(decodeURIComponent(image)).toContain('<svg width="64" height="64"');
    expect(image).not.toContain("currentColor");
    expect(node.pstyle("label").value).toBe("What must hold?");
    const band = 2 * node.pstyle("text-margin-y").pfValue;
    expect(band).toBeGreaterThan(node.pstyle("background-height").pfValue[0]);
    expect(node.height()).toBeGreaterThanOrEqual(band + node.pstyle("font-size").pfValue);
    node.addClass("map-summary");
    expect(node.pstyle("background-image").value[0]).toBe(image);
    node.removeClass("map-summary").addClass("presentation-slide");
    expect(node.pstyle("background-image").value[0]).toBe("none");
    expect(node.pstyle("text-margin-y").pfValue).toBe(0);
  });
  expect(images.size).toBe(2);
  cy.destroy();
});

it("cuts long labels at word boundaries and uses rendered label height", () => {
  for (const [mode, cutoff] of [["spaced", 60], ["compact", 36]]) {
    const style = styleFor(graphStyle(mode), "node");
    const title = "Understanding the relationship between individual freedom and collective responsibility in democratic societies requires careful consideration";
    const node = { data: () => title };
    const label = style.label(node);
    const visible = label.replace(/…$/, "");
    expect(label.endsWith("…")).toBe(true);
    expect(visible.length).toBeLessThanOrEqual(cutoff);
    expect(title[visible.length]).toBe(" ");
    expect(style.height(node)).toBeGreaterThan(style["font-size"]);
  }
});

it("sizes question bodies for their narrower labels using canvas font metrics", () => {
  const context = {
    measureText: (text) => ({ width: text.length * 10 }),
  };
  const ownerDocument = {
    createElement: () => ({ getContext: () => context }),
  };
  const node = {
    data: () => "Several related threads",
    cy: () => ({ container: () => ({ ownerDocument }) }),
  };
  const styles = graphStyle("spaced");
  const regular = styleFor(styles, "node");
  const question = styleFor(styles, "node.question");

  expect(regular.height(node)).toBe(regular["font-size"]);
  expect(question.height(node)).toBeCloseTo(question["font-size"] * (1 + regular["line-height"]));
  expect(context.font).toContain("500 14px InterVariable");
});

it.each(["spaced", "compact"])("sizes %s slide questions with presentation font metrics", (mode) => {
  const context = {
    measureText: (text) => ({
      width: text.length * (context.font.startsWith("bold 16px") ? 16 : 10),
    }),
  };
  const ownerDocument = {
    createElement: () => ({ getContext: () => context }),
  };
  const node = {
    data: () => "Exploring related evidence and ideas",
    hasClass: (name) => name === "question",
    cy: () => ({ container: () => ({ ownerDocument }) }),
  };
  const slide = styleFor(graphStyle(mode), "node.presentation-slide");

  expect(slide.height(node)).toBeCloseTo(
    slide["font-size"] * (1 + 3 * slide["line-height"]),
  );
  expect(context.font).toContain(`${slide["font-weight"]} ${slide["font-size"]}px InterVariable`);
});
