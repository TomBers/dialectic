// See the Tailwind configuration guide for advanced usage
// https://tailwindcss.com/docs/configuration

const fs = require("fs");
const path = require("path");

module.exports = {
  theme: {
    extend: {
      colors: {
        brand: "#FD4F00",
      },
    },
  },
  plugins: [
    function ({ matchComponents, theme }) {
      const iconsDir = path.join(__dirname, "icons/brands");
      const values = Object.fromEntries(
        fs.readdirSync(iconsDir)
          .filter((file) => file.endsWith(".svg"))
          .map((file) => [path.basename(file, ".svg"), file]),
      );

      matchComponents(
        {
          brand: (file) => {
            const content = fs.readFileSync(path.join(iconsDir, file), "utf8");
            const mask = `url("data:image/svg+xml,${encodeURIComponent(content)}")`;
            return {
              "-webkit-mask-image": mask,
              "mask-image": mask,
              "mask-repeat": "no-repeat",
              "mask-position": "center",
              "mask-size": "contain",
              "background-color": "currentColor",
              display: "inline-block",
              width: theme("spacing.5"),
              height: theme("spacing.5"),
            };
          },
        },
        { values },
      );
    },
    // Embeds Heroicons (https://heroicons.com) into your app.css bundle
    // See your `CoreComponents.icon/1` for more information.
    //
    function ({ matchComponents, theme }) {
      let iconsDir = path.join(__dirname, "../deps/heroicons/optimized");
      let values = {};
      let icons = [
        ["", "/24/outline"],
        ["-solid", "/24/solid"],
        ["-mini", "/20/solid"],
        ["-micro", "/16/solid"],
      ];
      icons.forEach(([suffix, dir]) => {
        fs.readdirSync(path.join(iconsDir, dir)).forEach((file) => {
          let name = path.basename(file, ".svg") + suffix;
          values[name] = { name, fullPath: path.join(iconsDir, dir, file) };
        });
      });
      matchComponents(
        {
          hero: ({ name, fullPath }) => {
            let content = fs
              .readFileSync(fullPath)
              .toString()
              .replace(/\r?\n|\r/g, "");
            let size = theme("spacing.6");
            if (name.endsWith("-mini")) {
              size = theme("spacing.5");
            } else if (name.endsWith("-micro")) {
              size = theme("spacing.4");
            }
            return {
              [`--hero-${name}`]: `url('data:image/svg+xml;utf8,${content}')`,
              "-webkit-mask": `var(--hero-${name})`,
              mask: `var(--hero-${name})`,
              "mask-repeat": "no-repeat",
              "background-color": "currentColor",
              "vertical-align": "middle",
              display: "inline-block",
              width: size,
              height: size,
            };
          },
        },
        { values },
      );
    },
  ],
};
