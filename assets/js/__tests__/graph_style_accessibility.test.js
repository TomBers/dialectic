import { describe, expect, it } from "vitest";
import { graphStyle } from "../graph_style.js";

const styleFor = (styles, selector) =>
  styles.find((entry) => entry.selector.split(", ").includes(selector))?.style;

describe("graph accessibility styles", () => {
  it("strengthens node colour, borders, and edges in high contrast mode", () => {
    const regular = graphStyle("spaced");
    const highContrast = graphStyle("spaced", {
      highContrast: true,
    });

    expect(styleFor(highContrast, "node.thesis")["background-color"]).not.toBe(
      styleFor(regular, "node.thesis")["background-color"],
    );
    expect(styleFor(highContrast, "node.thesis")["border-width"]).toBeGreaterThan(
      styleFor(regular, "node.thesis")["border-width"],
    );
    expect(styleFor(highContrast, "node.question").color).not.toBe(
      styleFor(regular, "node.question").color,
    );
    for (const styles of [regular, highContrast]) {
      expect(styleFor(styles, "node.question")["border-style"]).toBe("dashed");
      expect(styleFor(styles, "node.question")["font-size"]).toBeLessThan(
        styleFor(styles, "node")["font-size"],
      );
      expect(styleFor(styles, "edge").label).toBe("");
      expect(styleFor(styles, "edge.selected-edge").label).toBeTypeOf("function");
      expect(styleFor(styles, ".edge-hover").label).toBeTypeOf("function");
    }
    expect(styleFor(highContrast, "edge").opacity).toBeGreaterThan(
      styleFor(regular, "edge").opacity,
    );
    expect(styleFor(highContrast, "edge")["line-color"]).not.toBe(
      styleFor(regular, "edge")["line-color"],
    );
  });

  it("keeps highlighted relationships readable on a solid accent colour", () => {
    const styles = graphStyle("spaced");
    const highContrast = graphStyle("spaced", {
      highContrast: true,
    });

    expect(styleFor(styles, ".edge-hover")["line-fill"]).toBe("solid");
    expect(styleFor(styles, "edge.selected-edge")["line-fill"]).toBe("solid");
    expect(styleFor(styles, "edge.presentation-edge")["line-fill"]).toBe("solid");
    expect(styleFor(styles, "edge.presentation-edge-active")["line-fill"]).toBe(
      "solid",
    );
    expect(
      styleFor(highContrast, "edge.selected-edge")["text-background-opacity"],
    ).toBe(1);
    expect(styleFor(highContrast, "edge.selected-edge")["text-border-width"]).toBe(
      1,
    );
  });

  it("applies hover, search and selection without intermediate texture states", () => {
    for (const mode of ["spaced", "compact"]) {
      for (const { style } of graphStyle(mode)) {
        expect(style).not.toHaveProperty("transition-property");
      }
    }
  });
});
