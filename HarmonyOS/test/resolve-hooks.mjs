// The HAR sources import each other without an extension (as hvigor wants);
// Node needs one. This hook adds `.ts` for relative imports.
// It also loads an `.ets` file that holds plain TypeScript (no ArkUI struct): the types are stripped,
// the system kit `@kit.ArkUI` is replaced by `kit-arkui.mjs`.
import { existsSync, readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

export async function resolve(specifier, context, nextResolve) {
  if (specifier === '@kit.ArkUI') return { url: new URL('./kit-arkui.mjs', import.meta.url).href, shortCircuit: true };
  if (specifier.startsWith('.') && !/\.[a-z]+$/.test(specifier) && context.parentURL) {
    const candidate = new URL(`${specifier}.ts`, context.parentURL);
    if (existsSync(fileURLToPath(candidate))) return nextResolve(candidate.href, context);
  }
  return nextResolve(specifier, context);
}

export async function load(url, context, nextLoad) {
  if (!url.endsWith('.ets')) return nextLoad(url, context);
  // `import { A, B } from 'x'` may name types only, which fails to link: read the names off the namespace.
  let n = 0;
  const source = readFileSync(fileURLToPath(url), 'utf8').replace(
    /^import \{([^}]*)\} from ('[^']+');$/gm,
    (_line, names, from) => `import * as ets${n} from ${from}; const {${names}} = ets${n++};`,
  );
  return { format: 'module', source: stripTypeScriptTypes(source), shortCircuit: true };
}
