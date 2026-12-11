import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    environment: "jsdom",
    setupFiles: ["./js/__tests__/browser_storage.js"],
    // Test the real texture allocator while mocking its unused source utilities.
    server: {
      deps: { inline: [/cytoscape\/src\/extensions\/renderer\/canvas\/webgl\/atlas\.mjs/] },
    },
  },
});
