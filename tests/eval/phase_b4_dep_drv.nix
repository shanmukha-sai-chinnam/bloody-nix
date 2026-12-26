let
  src = builtins.toFile "s.txt" "hi";
  d1 = derivation {
    name = "d1";
    system = "x86_64-linux";
    builder = "/bin/sh";
    src = src;
  };
  d2 = derivation {
    name = "d2";
    system = "x86_64-linux";
    builder = "/bin/sh";
    dep = d1;
  };
in {
  src = src;
  d1Drv = d1.drvPath;
  d1Out = d1.outPath;
  d2Drv = d2.drvPath;
  d2Out = d2.outPath;
}
