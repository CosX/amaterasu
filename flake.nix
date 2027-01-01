{
  description = "amaterasu: single NixOS homelab host";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Only for Immich 4, which nixos-unstable doesn't have yet. See modules/immich.nix.
    nixpkgs-immich.url = "github:NixOS/nixpkgs/8afdcc0a429582058cfd60abb9c5a8836a4db363";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      nixpkgs-immich,
      disko,
      sops-nix,
      comin,
      ...
    }:
    {
      nixosConfigurations.homelab = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit nixpkgs-immich; };
        modules = [
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
          comin.nixosModules.comin
          # From 0.15 on, the comin module takes its package from this overlay
          { nixpkgs.overlays = [ comin.overlays.default ]; }
          ./hosts/homelab
        ];
      };
    };
}
