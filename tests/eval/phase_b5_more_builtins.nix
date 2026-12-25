{
  m = map (x: x * 2) [ 1 2 3 ];
  f = builtins.filter (x: x > 1) [ 1 2 3 ];
  sep = builtins.concatStringsSep "," [ "a" "b" "c" ];
  sub = builtins.substring 1 3 "abcdef";
  sub_neg = builtins.substring 2 (-1) "abcdef";
  sub_past = builtins.substring 99 5 "abc";
  bn = baseNameOf "/a/b/c.nix";
  dn = dirOf "/a/b/c.nix";
  rm = removeAttrs { a = 1; b = 2; c = 3; } [ "b" ];
  all_t = builtins.all (x: x > 0) [ 1 2 3 ];
  all_f = builtins.all (x: x > 1) [ 1 2 3 ];
  any_t = builtins.any (x: x == 2) [ 1 2 3 ];
  any_f = builtins.any (x: x == 9) [ 1 2 3 ];
  tf = builtins.toFile "hello.txt" "hello";
}
