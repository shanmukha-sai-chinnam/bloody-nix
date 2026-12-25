# Pure Nix trivial helper functions (minimal nixpkgs/lib-style subset).
# Validated with `nix eval`; ready for `bloody-nix-eval` once lambdas land.
rec {
  id = x: x;

  const = x: _y: x;

  pipe = val: fns: builtins.foldl' (acc: f: f acc) val fns;

  boolToString = b: if b then "true" else "false";

  mergeAttrs = x: y: x // y;

  min = x: y: if x < y then x else y;

  max = x: y: if x > y then x else y;

  compare = a: b:
    if a < b then -1
    else if a > b then 1
    else 0;

  inRange = a: b: x: x >= a && x <= b;
}
