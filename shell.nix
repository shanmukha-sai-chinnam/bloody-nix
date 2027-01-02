# Reproducible dev playground for bloody-nix / BloodyOS (Phases A–G).
# Enter with:
#   nix-shell
#   # or: nix-shell --run './scripts/check.sh --sanitizers'
#
# Blood itself is managed outside Nix via ./scripts/upgrade_blood.sh
# (~/.blood/bin/blood) and added to PATH automatically in shellHook.
{
  pkgs ? let
    flake = builtins.getFlake "nixpkgs";
  in
  import flake.outPath { },
}:

pkgs.mkShell {
  name = "bloody-nix-dev";

  packages = with pkgs; [
    # Core build & compiler toolchain
    clang
    lld
    gnumake
    pkg-config
    git
    jq
    curl
    gh
    python3
    nodejs

    # Store, compression, crypto & daemon RPC (Phases A & D)
    sqlite
    openssl
    zstd
    xz
    bzip2
    gzip
    gnutar
    socat

    # Linux sandbox, kernel/initramfs & OS bring-up (Phases C & F)
    cpio
    qemu_kvm
    util-linux # unshare, nsenter, mount helpers
    e2fsprogs
    squashfsTools
    libseccomp

    # Debugging, profiling & local CI validation
    gdb
    strace
    diffutils
    act
    actionlint
  ];

  shellHook = ''
    if [ -d "$HOME/.blood/bin" ]; then
      export PATH="$HOME/.blood/bin:$PATH"
    fi
    echo "bloody-nix dev shell ready:"
    echo "  blood:  $(blood --version 2>/dev/null || echo 'missing (run ./scripts/upgrade_blood.sh --apply)')"
    echo "  nix:    $(nix --version)"
    echo "  sqlite: $(sqlite3 --version | awk '{print $1}')"
    echo "  qemu:   $(qemu-system-x86_64 --version | head -n1)"
  '';
}
