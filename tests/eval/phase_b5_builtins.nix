let
  range = first: last:
    if first > last then [ ]
    else builtins.genList (n: first + n) (last - first + 1);
  rev = xs:
    let len = builtins.length xs; in
    builtins.genList (i: builtins.elemAt xs (len - 1 - i)) len;
  uniq = builtins.foldl' (acc: e: if builtins.elem e acc then acc else acc ++ [ e ]) [ ];
  k = "fo" + "o";
in {
  rng = range 2 6;
  rev = rev [ 1 2 3 4 ];
  sum = builtins.foldl' (a: b: a + b) 0 (range 1 10);
  uniq = uniq [ 1 2 1 3 2 ];
  names = builtins.attrNames { z = 1; a = 2; };
  has = builtins.hasAttr "z" { z = 1; };
  got = builtins.getAttr "z" { z = 42; };
  dyn = { foo = 99; }.${k};
  lta = builtins.listToAttrs [
    { name = "a"; value = 1; }
    { name = "a"; value = 2; }
    { name = "b"; value = 3; }
  ];
  cmp = builtins.compareVersions "3000000000" "2";
  drv = builtins.parseDrvName "apache-httpd-2.0.48";
  json_rt = builtins.fromJSON (builtins.toJSON { x = 1; y = [ true "hi" ]; });
  str_len = builtins.stringLength "bloody-nix";
  to_s = builtins.toString [ 1 "a" true null ];
  types = [
    (builtins.isInt 1)
    (builtins.isList [ ])
    (builtins.isAttrs { })
    (builtins.isFunction (x: x))
    (builtins.isNull null)
    (builtins.typeOf (x: x))
  ];
}
