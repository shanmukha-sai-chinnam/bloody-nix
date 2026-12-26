let
  d = derivation {
    name = "sa";
    system = "x86_64-linux";
    builder = "/bin/sh";
    __structuredAttrs = true;
    foo = [ 1 "two" ];
  };
in {
  drv = d.drvPath;
  out = d.outPath;
}
