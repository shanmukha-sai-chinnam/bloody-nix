let
  base = import ../../modules/default.nix;
  pkgs = import ../../pkgs/default.nix;
in
{
  target = "qemu-x86_64";
  format = "qcow2";
  console = "ttyS0";
  network = "virtio-net-pci";
  init = "/sbin/bloody-init";
  packageCount = builtins.length pkgs.packages;
  config = base;
}
