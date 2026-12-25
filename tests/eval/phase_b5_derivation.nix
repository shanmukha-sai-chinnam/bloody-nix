let
  d = derivation {
    name = "bloody-test";
    system = "x86_64-linux";
    builder = "/bin/sh";
    args = [ "-c" "echo hi > $out" ];
  };
in {
  name = d.name;
  kind = d.type;
  outp = d.outPath;
  drvp = d.drvPath;
  str = builtins.toString d;
  sha256 = builtins.hashString "sha256" "abc";
}
