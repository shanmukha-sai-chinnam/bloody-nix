{
  description = "Reproducible dev shell and tooling for bloody-nix / BloodyOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAllSystems (pkgs: {
        default = import ./shell.nix { inherit pkgs; };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);

      # Pure metadata smoke check (does not require Blood inside the Nix sandbox).
      checks = forAllSystems (pkgs: {
        scripts-syntax = pkgs.runCommand "bloody-nix-scripts-syntax" {
          nativeBuildInputs = [
            pkgs.bash
            pkgs.python3
          ];
        } ''
          for s in ${self}/scripts/*.sh ${self}/tests/integration/run.sh; do
            bash -n "$s"
          done
          for p in ${self}/scripts/*.py ${self}/.agents/hooks/*.py; do
            python3 -B -c 'import py_compile, sys; py_compile.compile(sys.argv[1], cfile="/tmp/c.pyc", doraise=True)' "$p"
          done
          touch "$out"
        '';
      });
    };
}
