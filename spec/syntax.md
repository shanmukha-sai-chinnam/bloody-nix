# Nix Syntax Specification (`bloody-nix`)

Reference specification of the Nix expression language implemented in [`crates/nix-expr/`](../crates/nix-expr/). Grounded in upstream `NixOS/nix` (`1e58ec10a440517a3ff81decac8d501f369ac3d6`) `src/libexpr/parser/lexer.cc`, `parser.y`, and verified differentially against `nix 2.35.6`.

## 1. Lexical Rules (`crates/nix-expr/lexer.blood`)

- **Whitespace:** space (`' '`), tab (`'\t'`), LF (`'\n'`), CR (`'\r'`).
- **Comments:** `# ... \n` line comments and `/* ... */` block comments (`LexError.UnterminatedComment { line, col }`).
- **Spans:** Every token records `{ start, len, line, col }` (0-based byte offset `start`, 1-based `line` / `col`).
- **Identifiers & Keywords:** `[A-Za-z_][A-Za-z0-9_'-]*`; keywords `if`, `then`, `else`, `assert`, `with`, `let`, `in`, `rec`, `inherit`, `or`.
- **Numbers:** Signed `i64` integers (`IntOverflow` on overflow) and floats (`[0-9]+\.[0-9]+`, `[eE][+-]?[0-9]+`).
- **Strings:**
  - Double-quoted `"..."` with `\n`, `\r`, `\t`, `\\`, `\"`, `\${` escapes and brace-/quote-aware `${expr}` interpolation (parsed once into `ast.StringPart` nodes from raw source slices).
  - Indented `''...''` with `''$`, `'''`, `''\n`, `''\r`, `''\t`, `${expr}` interpolation, and `nix 2.35.6`-compatible leading-whitespace dedent (`parser.dedent_indented`).
- **Paths & Search Paths:** `./foo`, `../foo`, `/abs/path` (`TokenKind.PathLit`) and `<nixpkgs>` (`TokenKind.SPath`).
- **Operators & Punctuation:** `==`, `!=`, `<=`, `>=`, `&&`, `||`, `->`, `//`, `++`, `...`, `${`, `(`, `)`, `[`, `]`, `{`, `}`, `:`, `;`, `=`, `.`, `,`, `@`, `!`, `?`, `+`, `-`, `*`, `/`, `<`, `>`.

## 2. Grammar & Precedence (`crates/nix-expr/parser.blood`, `ast.blood`)

Single-pass recursive-descent parser producing an arena-indexed `Ast` (`ExprId = u32`) with exact source spans on every node (lowest to highest precedence, matching `parser.y`):

| Level | Form | Associativity | Status |
|---|---|---|---|
| 1 | `x: body`, `{ a, b ? d, ... } @ args: body`, `args @ { ... }: body` | right | Supported (closures + recursive `let`/`rec`) |
| 2 | `if c then a else b`, `assert c; body`, `with s; body`, `let ... in body` | prefix | Supported (short-circuit `if`, lexical shadows `with`) |
| 3 | `a -> b` | right | Supported (short-circuit) |
| 4 | `a \|\| b` | left | Supported (short-circuit) |
| 5 | `a && b` | left | Supported (short-circuit) |
| 6 | `a == b`, `a != b` | non-assoc | Supported |
| 7 | `a < b`, `a <= b`, `a > b`, `a >= b` | non-assoc | Supported |
| 8 | `a // b` | right | Supported |
| 9 | `!a` | prefix | Supported |
| 10 | `a ++ b` | right | Supported |
| 11 | `a + b`, `a - b` | left | Supported (checked `i64` + string concat w/ context merge) |
| 12 | `a * b`, `a / b` | left | Supported (checked `i64`) |
| 13 | `-a` | prefix | Supported |
| 14 | `s ? a.b` | left | Supported |
| 15 | `f x y` (curried application) | left | Supported |
| 16 | `s.a.${expr}.b`, `s.a or default` | left | Supported |
| 17 | Literals, paths, identifiers, `(e)`, `[ e... ]`, `{ inherit ...; k = v; }`, `rec { ... }` | atom | Supported |

## 3. Runtime, Values & Builtins (`thunk_eval.blood`, `string_context.blood`)

- **Evaluation (`thunk_eval.blood`):** Memoized `ThunkId` heap (`Unevaluated -> BlackHole -> Evaluated`), `InfiniteRecursion` blackhole detection, shared `EnvId` parent-chain arena, multi-file `asts`/`ast_dirs` (`ast_id` carried on thunks/closures), IEEE 754 `f64` arithmetic/comparisons (`-0.0` normalization, `floor`/`ceil`), byte-oriented `LazyVal.Str` (`Vec<u8>`, arbitrary non-NUL bytes, byte-indexed `stringLength`/`substring`/`replaceStrings`/`hashString`, binary `readFile`, strict `toJSON` UTF-8 check), and real lazy `builtins.tryEval` (catches `Thrown` and `AssertionFailed` only). (`eval_core.blood` remains as a strict reference oracle.)
- **String contexts (`string_context.blood`):** `Opaque` (`<path>`), `DrvDeep` (`=<drvPath>`), and `Built` (`!<out>!<drvPath>`) propagated through `+`, `${...}`, `toString`, `concatStringsSep`, `replaceStrings`, `baseNameOf`, `dirOf`, `toFile`, `derivation`, and `derivationStrict`.
- **Serialization:** canonical `nix eval` printing (`value.blood`, escapes `${` as `\${`), JSON (`json_value.blood`), and XML (`value_to_xml.blood`, verified byte-for-byte vs `builtins.toXML`).
- **Builtins (`113` total + global aliases):**
  - Types, predicates & constants: `typeOf`, `isNull`, `isBool`, `isInt`, `isFloat`, `isString`, `isPath`, `isList`, `isAttrs`, `isFunction`, `functionArgs`, `true`, `false`, `null`, `builtins`, `langVersion`, `nixVersion`.
  - Arithmetic & bitwise: `add`, `sub`, `mul`, `div`, `floor`, `ceil`, `lessThan`, `bitAnd`, `bitOr`, `bitXor`.
  - Lists & attrsets: `length`, `head`, `tail`, `elem`, `elemAt`, `concatLists`, `concatMap`, `genList`, `foldl'`, `map`, `filter`, `all`, `any`, `sort`, `partition`, `groupBy`, `genericClosure`, `attrNames`, `attrValues`, `hasAttr`, `getAttr`, `listToAttrs`, `removeAttrs`, `intersectAttrs`, `catAttrs`, `mapAttrs`, `zipAttrsWith`.
  - Strings, paths & contexts: `toString`, `toPath`, `stringLength`, `substring`, `concatStringsSep`, `replaceStrings`, `match`, `split`, `baseNameOf`, `dirOf`, `compareVersions`, `parseDrvName`, `splitVersion`, `hashString`, `hashFile`, `convertHash`, `placeholder`, `hasContext`, `getContext`, `appendContext`, `unsafeDiscardStringContext`, `unsafeDiscardOutputDependency`, `addDrvOutputDependencies`, `storeDir`, `parseFlakeRef`, `flakeRefToString`.
  - Serialization, evaluation & derivations: `toJSON`, `fromJSON`, `fromTOML`, `toXML`, `toFile`, `derivation` (multi-output + transitive `inputMaskDerivation` + `__structuredAttrs`), `derivationStrict`, `unsafeGetAttrPos`, `seq`, `deepSeq`, `tryEval`, `addErrorContext`, `trace`, `traceVerbose`, `warn`, `break`, `throw`, `abort`, `getEnv`, `nixPath`, `storePath`.
  - Filesystem & offline fetch (enabled via `eval_str_lazy_fs` / `eval_file_lazy`, disabled in pure `eval_str_lazy`): `import` (incl. `default.nix` + caching), `scopedImport`, `findFile` (`NIX_PATH` `<name>` lookup via `nix_expr.search_path`), `readFile`, `readFileType`, `pathExists`, `readDir`, `filterSource`, `path`, `fetchurl` (`file://`), `fetchTarball` (`file://` `.tar`/`.gz`/`.xz`/`.zst`), `fetchTree` (`path:` / `file://`).
- **`tests/lib/*.nix`:** `tests/lib/trivial.nix`, `tests/lib/lists.nix`, and `tests/lib/attrsets.nix` all evaluate natively via `bloody-nix-eval --file`.

## 4. Remaining / Deferred

- Full `upstream/nix/tests/functional/lang/` suite (beyond the `9` curated `tests/lang/` differential suites) and non-core `libexpr/primops.cc` (`5,412` lines) tail.
- URI literals (`fetchurl`/`fetchTarball`/`fetchGit` network transports).
