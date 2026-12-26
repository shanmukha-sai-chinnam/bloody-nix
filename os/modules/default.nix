let
  system = import ./system.nix;
  users = import ./users.nix;
  networking = import ./networking.nix;
  wsl = import ./wsl.nix;
  services = import ./services.nix;
in
{
  inherit system users networking wsl services;
}
