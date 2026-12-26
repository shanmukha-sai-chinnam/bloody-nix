{
  sd = builtins.storeDir;
  av = builtins.attrValues { b = 2; a = 1; };
  ia = builtins.intersectAttrs { a = 1; c = 3; } { a = 10; b = 20; c = 30; };
  ca = builtins.catAttrs "a" [ { a = 1; } { b = 2; } { a = 3; } ];
  ma = builtins.mapAttrs (n: v: "${n}=${toString v}") { a = 1; b = 2; };
  pt = builtins.partition (x: x > 2) [ 1 2 3 4 ];
  gb = builtins.groupBy (x: if x > 2 then "hi" else "lo") [ 1 3 2 4 ];
  sr = builtins.sort (a: b: a < b) [ 3 1 2 1 ];
  rs1 = builtins.replaceStrings [ "" "a" ] [ "-" "b" ] "ab";
  rs2 = builtins.replaceStrings [ "foo" "bar" ] [ "baz" "qux" ] "foo-bar-foo";
  ph = builtins.placeholder "out";
  fa = builtins.functionArgs ({ a, b ? 1, ... }: a + b);
  ar = [ (builtins.add 2 3) (builtins.sub 10 4) (builtins.mul 3 5) (builtins.lessThan 1 2) (builtins.lessThan "a" "b") ];
}
