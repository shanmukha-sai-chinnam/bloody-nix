# Nix Syntax Specification (`bloody-nix`)

Reference subset of the Nix expression language implemented in [`crates/nix-expr/`](../crates/nix-expr/). Grounded in upstream `NixOS/nix` (`1e58ec10a440517a3ff81decac8d501f369ac3d6`) `src/libexpr/parser/lexer.cc`, `parser.y`, and verified differentially against `nix 2.35.6`.

## 1. Lexical Rules (`crates/nix-expr/lexer.blood`)

- **Whitespace:** space (`' '`), tab (`'\t'`), LF (`'\n'`), CR (`'\r'`).
- **Comments:** `# ... \n` line comments and `/* ... */` block comments (unterminated block comment raises `LexError.UnterminatedComment { line, col }`).
- **Spans:** Every token records `{ start, len, line, col }` with 0-based byte offset `start` and 1-based `line` / `col`.
- **Identifiers:** `[A-Za-z_][A-Za-z0-9_'-]*`.
- **Keywords:** `if`, `then`, `else`, `assert`, `with`, `let`, `in`, `rec`, `inherit`, `or`.
- **Numbers:**
  - Integers: `[0-9]+` parsed as signed `i64` (overflow raises `LexError.IntOverflow`).
  - Floats: `[0-9]+\.[0-9]+` or scientific notation `[eE][+-]?[0-9]+`.
- **Strings:**
  - Double-quoted `"..."` with escapes `\n`, `\r`, `\t`, `\\`, `\"`, and literal `\x` → `x`.
  - Indented `''...''` with escapes `''$` → `$`, `'''` → `''`, `''\n`, `''\r`, `''\t`, `''\x` → `x`.
  - Unterminated string literals raise `LexError.UnterminatedString { line, col }`.
- **Search paths:** `<nixpkgs>` (`TokenKind.SPath`); unterminated raises `LexError.UnterminatedSPath`.
- **Operators & punctuation:** `==`, `!=`, `<=`, `>=`, `&&`, `||`, `->`, `//`, `++`, `...`, `(`, `)`, `[`, `]`, `{`, `}`, `:`, `;`, `=`, `.`, `,`, `@`, `!`, `?`, `+`, `-`, `*`, `/`, `<`, `>`.

## 2. Grammar & Precedence (`crates/nix-expr/eval_core.blood`)

Listed from lowest to highest precedence (matching `parser.y`):

| Level | Form | Associativity | Status |
|---|---|---|---|
| 1 | `if cond then a else b`, `assert cond; body`, `let bindings in body` | prefix | Supported (short-circuit `if`) |
| 2 | `a -> b` (implication) | right | Supported (short-circuit) |
| 3 | `a \|\| b` | left | Supported (short-circuit) |
| 4 | `a && b` | left | Supported (short-circuit) |
| 5 | `a == b`, `a != b` | non-assoc | Supported |
| 6 | `a < b`, `a <= b`, `a > b`, `a >= b` | non-assoc | Supported |
| 7 | `a // b` (attrset update) | right | Supported |
| 8 | `!a` | prefix | Supported |
| 9 | `a ++ b` (list concat) | right | Supported |
| 10 | `a + b`, `a - b` | left | Supported (`i64` checked) |
| 11 | `a * b`, `a / b` | left | Supported (`i64` checked) |
| 12 | `-a` (unary negate) | prefix | Supported |
| 13 | `s ? a.b` (has-attr) | left | Supported |
| 14 | `s.a.b`, `s.a or default` | left | Supported |
| 15 | Literals, identifiers, `(e)`, `[ e... ]`, `{ k = v; ... }`, `rec { ... }` | atom | Supported |

Maximum recursive parse/evaluation depth is `MAX_DEPTH = 128` (`EvalError.DepthExceeded`).

## 3. Values & Canonical Printing (`crates/nix-expr/value.blood`, `json_value.blood`)

- Supported runtime values: `Null`, `Bool`, `Int` (`i64`), `Float` (raw lexical form), `Str`, `List`, `Attrs` (sorted key map).
- Canonical printing matches `nix eval`: `{ a = 1; b = [ 2 3 ]; }`.
- JSON serialization (`--json`) matches `nix eval --json`: `{"a":1,"b":[2,3]}`.
- Integer overflow (`IntOverflow`) and division by zero (`DivisionByZero`) fail with typed errors instead of panicking or wrapping.

## 4. Deferred Constructs

Tracked in [`docs/roadmap.md`](../docs/roadmap.md):
- String interpolation (`${expr}`) and indented-string leading-whitespace stripping
- Filesystem path literals (`./foo`, `/abs/path`) and URI literals
- Lambdas / closures (`x: expr`, `{ a, b ? 1, ... }: expr`) and function application
- Lazy thunks and memoized forcing
- `with expr; body` and `inherit (src) a b;`
- `import` and `builtins.*` primops
