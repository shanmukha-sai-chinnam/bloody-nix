let
  d = derivation {
    name = "multi";
    system = "x86_64-linux";
    builder = "/bin/sh";
    outputs = [ "out" "dev" ];
  };
  s = builtins.derivationStrict {
    name = "multi";
    system = "x86_64-linux";
    builder = "/bin/sh";
    outputs = [ "out" "dev" ];
  };
in {
  dev = d.dev.outPath;
  drvPath = d.drvPath;
  out = d.out.outPath;
  outputName = d.outputName;
  outputs = d.outputs;
  strictSame = s.drvPath == d.drvPath && s.out == d.out.outPath && s.dev == d.dev.outPath;
}
