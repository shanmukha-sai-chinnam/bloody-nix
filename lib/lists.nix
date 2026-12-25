# Pure Nix list helper functions (minimal nixpkgs/lib-style subset).
# Validated with `nix eval`; ready for `bloody-nix-eval` once lambdas land.
rec {
  singleton = x: [ x ];

  isEmpty = xs: xs == [ ];

  concatLists = builtins.concatLists;

  flatten = x:
    if builtins.isList x then
      builtins.concatMap flatten x
    else
      [ x ];

  reverseList = xs:
    let
      len = builtins.length xs;
    in
    builtins.genList (i: builtins.elemAt xs (len - 1 - i)) len;

  range = first: last:
    if first > last then [ ]
    else builtins.genList (n: first + n) (last - first + 1);

  unique = builtins.foldl' (acc: e: if builtins.elem e acc then acc else acc ++ [ e ]) [ ];
}
