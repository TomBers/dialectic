// Use jsdom's isolated storage even when Node exposes its own storage globals.
for (const key of ["localStorage", "sessionStorage"]) {
  Object.defineProperty(globalThis, key, {
    configurable: true,
    value: globalThis.jsdom.window[key],
    writable: true,
  });
}
