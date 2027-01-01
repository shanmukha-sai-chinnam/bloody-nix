let
  base = import ../../modules/default.nix;
  pkgs = import ../../pkgs/default.nix;
in
{
  target = "wsl-x86_64";
  format = "tar.gz";
  wslConf = "/etc/wsl.conf";
  defaultUser = base.wsl.defaultUser;
  interop = base.wsl.interop;
  init = "/sbin/bloody-init";
  packageCount = builtins.length pkgs.packages;
  config = base;
}
