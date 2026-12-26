{
  version = "0.1";
  packages = [
    { name = "linux"; role = "kernel"; }
    { name = "initramfs"; role = "boot"; }
    { name = "musl"; role = "libc"; }
    { name = "busybox"; role = "coreutils"; }
    { name = "tzdata"; role = "data"; }
    { name = "ca-certificates"; role = "security"; }
    { name = "iana-etc"; role = "network"; }
    { name = "iproute2"; role = "network"; }
    { name = "dhcpcd"; role = "network"; }
    { name = "openssh"; role = "service"; }
    { name = "doas"; role = "security"; }
    { name = "blood"; role = "toolchain"; }
    { name = "clang"; role = "toolchain"; }
    { name = "lld"; role = "toolchain"; }
    { name = "bloody-nix-hash"; role = "control-plane"; }
    { name = "bloody-nix-eval"; role = "control-plane"; }
    { name = "bloody-nix-store"; role = "control-plane"; }
    { name = "bloody-switch"; role = "control-plane"; }
    { name = "bloody-init"; role = "pid1"; }
  ];
}
