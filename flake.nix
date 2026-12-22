{
  description = "harpoon development shell";

  inputs = {
    my-nixpkgs.url = "github:evictedcucumber/nixpkgs";
    nixpkgs.follows = "my-nixpkgs/nixpkgs";
  };

  outputs =
    { nixpkgs, my-nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ my-nixpkgs.overlays.default ];
      };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          neovim
          stylua
          luajitPackages.luacheck
          just
          lefthook
          nixfmt
        ];
        shellHook = "lefthook install >/dev/null";
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
