// Cytoscape expects sRGB values, including when it runs without a document.
const dimCanvasColors = {
  "base-100": "#2a303c",
  "base-200": "#242933",
  "base-content": "#b2ccd6",
  primary: "#9fe88d",
  secondary: "#ff7d5d",
  accent: "#c792e9",
  info: "#28ebff",
  success: "#62efbd",
  warning: "#efd057",
  error: "#ffae9b",
};

export function canvasPalette() {
  if (typeof document === "undefined") return dimCanvasColors;

  const styles = getComputedStyle(document.documentElement);
  if (!styles.getPropertyValue("--color-base-100").trim()) return dimCanvasColors;

  const canvas = document.createElement("canvas");
  canvas.width = 1;
  canvas.height = 1;
  const context = canvas.getContext("2d", { willReadFrequently: true });
  if (!context) return dimCanvasColors;

  return Object.fromEntries(
    Object.entries(dimCanvasColors).map(([name, fallback]) => {
      context.fillStyle = fallback;
      context.fillStyle = styles.getPropertyValue(`--color-${name}`).trim();
      context.fillRect(0, 0, 1, 1);
      const [red, green, blue] = context.getImageData(0, 0, 1, 1).data;
      return [name, "#" + [red, green, blue].map((channel) => channel.toString(16).padStart(2, "0")).join("")];
    }),
  );
}
