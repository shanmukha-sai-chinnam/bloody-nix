# Nix Syntax Specification (`bloody-nix`)

Reference specification of the Nix expression language implemented in [`crates/nix-expr/`](../crates/nix-expr/). Grounded in upstream `NixOS/nix` (`1e58ec10a440517a3ff81decac8d501f369ac3d6`) `src/libexpr/parser/lexer.cc`, `parser.y`, and verified differentially against `nix 2.35.6`.

## 1. Lexical Rules (`crates/nix-expr/lexer.blood`)

- **Whitespace:** space (`' '`), tab (`'\t'`), LF (`'\n'`), CR (`'\r'`).
- **Comments:** `# ... \n` line comments and `/* ... */` block comments (`LexError.UnterminatedComment { line, col }`).
- **Spans:** Every token records `{ start, len, line, col }` (0-based byte offset `start`, 1-based `line` / `col`).
- **Identifiers & Keywords:** `[A-Za-z_][A-Za-z0-9_'-]*`; keywords `if`, `then`, `else`, `assert`, `with`, `let`, `in`, `rec`, `inherit`, `or`.
- **Numbers:** Signed `i64` integers (`IntOverflow` on overflow) and floats (`[0-9]+\.[0-9]+`, `[eE][+-]?[0-9]+`).
- **Strings:**
  - Double-quoted `"..."` with `\n`, `\r`, `\t`, `\\`, `\"`, `\${` escapes and brace-/quote-aware `${expr}` interpolation.
  - Indented `''...''` with `''$`, `'''`, `''\n`, `''\r`, `''\t`, `${expr}` interpolation, and `nix 2.35.6`-compatible leading-whitespace dedent.
- **Paths & Search Paths:** `./foo`, `../foo`, `/abs/path` (`TokenKind.PathLit`) and `<nixpkgs>` (`TokenKind.SPath`).
- **Operators & Punctuation:** `==`, `!=`, `<=`, `>=`, `&&`, `||`, `->`, `//`, `++`, `...`, `${`, `(`, `)`, `[`, `]`, `{`, `}`, `:`, `;`, `=`, `.`, `,`, `@`, `!`, `?`, `+`, `-`, `*`, `/`, `<`, `>`.

## 2. Grammar & Precedence (`crates/nix-expr/eval_core.blood`)

Listed from lowest to highest precedence (matching `parser.y`):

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
| 11 | `a + b`, `a - b` | left | Supported (checked `i64` + string concat) |
| 12 | `a * b`, `a / b` | left | Supported (checked `i64`) |
| 13 | `-a` | prefix | Supported |
| 14 | `s ? a.b` | left | Supported |
| 15 | `f x y` (curried application) | left | Supported |
| 16 | `s.a.${expr}.b`, `s.a or default` | left | Supported |
| 17 | Literals, paths, identifiers, `(e)`, `[ e... ]`, `{ inherit ...; k = v; }`, `rec { ... }` | atom | Supported |

## 3. Values, Builtins & Serialization

- **Values (`value.blood`):** `Null`, `Bool`, `Int` (`i64`), `Float`, `Str`, `Path`, `List`, `Attrs`, `Lambda`, `PrimOp`.
- **Serialization:** canonical `nix eval` printing (`value.blood`, escapes `${` as `\${`), JSON (`json_value.blood`), and XML (`value_to_xml.blood`, verified byte-for-byte vs `builtins.toXML`).
- **Builtins (`44` curried primops + global aliases):** `typeOf`, `isNull`/`isBool`/`isInt`/`isFloat`/`isString`/`isPath`/`isList`/`isAttrs`/`isFunction`, `length`, `head`, `tail`, `elem`, `elemAt`, `concatLists`, `concatMap`, `genList`, `foldl'`, `map`, `filter`, `all`, `any`, `concatStringsSep`, `substring`, `baseNameOf`, `dirOf`, `removeAttrs`, `attrNames`, `hasAttr`, `getAttr`, `listToAttrs`, `toJSON`, `fromJSON`, `toXML`, `toString`, `stringLength`, `compareVersions`, `parseDrvName`, `hashString`, `toFile`, `derivation`, `throw`, `abort`.
- **`lib/*.nix`:** `lib/trivial.nix`, `lib/lists.nix`, and `lib/attrsets.nix` all evaluate natively via `bloody-nix-eval --file`.

## 4. Remaining / Deferred

- Phase B.4: lazy thunks, memoization, shared environment arena / GC (avoids cloning `captured_env` across closures), and string contexts.
- `import`, `builtins.toFile`, full `libexpr/primops.cc` (`5,412` lines) tail, and URI literals.
