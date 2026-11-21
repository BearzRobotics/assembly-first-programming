// run_wasm.js FILE.wasm FUNCTION ARG...: instantiate a module in Node (which embeds the V8 WebAssembly engine) and call one export.
// Imports of the module "env" are provided as functions that print their argument.
const fs = require("fs");
const [file, fn, ...args] = process.argv.slice(2);
const mod = new WebAssembly.Module(fs.readFileSync(file));
const env = {};
for (const imp of WebAssembly.Module.imports(mod)) {
  if (imp.module === "env" && imp.kind === "function") env[imp.name] = (...a) => console.log("import " + imp.name + "(" + a.join(", ") + ")");
}
const inst = new WebAssembly.Instance(mod, { env });
console.log(inst.exports[fn](...args.map(Number)));
