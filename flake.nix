{
  description = "Rust + htmx + tailwind + nix + redb metric tracking service";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-utils.url = "github:numtide/flake-utils";
    flakebox = {
      url = "github:rustshop/flakebox/e636b157992d950f0a07b2feed787d9ae9f5ee9a";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
    };
    fenix = {
      # This revision pins the Rust 1.100.1 stable toolchain.
      url = "github:nix-community/fenix/609e13405ef28bce28bde1715bed15f6585e8ef5";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      flakebox,
      ...
    }:
    {
      nixosModules = {
        perfitd = import ./nix/modules/perfitd.nix;
      };
    }
    // flake-utils.lib.eachDefaultSystem (
      system:
      let
        projectName = "perfit";

        pkgs = nixpkgs.legacyPackages.${system};

        flakeboxLib = flakebox.lib.mkLib pkgs {
          config = {
            github.ci.enable = true;
            # Both package outputs build the same two binaries.
            github.ci.buildOutputs = [ ".#ci.perfit" ];
            just.importPaths = [
              "justfile.custom"
            ];
            rootDir.".envrc".text = pkgs.lib.mkAfter ''
              [ -f ".env" ] && source .env
            '';
            rust.rustfmt.content = builtins.readFile ./rustfmt.toml + ''
              edition = "2021"
            '';
            vale.enable = false;
          };
        };

        buildPaths = [
          "Cargo.toml"
          "Cargo.lock"
          ".cargo"
          "src"
          "assets"
          "build.rs"
          "tailwind.config.js"
        ];

        buildSrc = flakeboxLib.source.fromPaths {
          root = ./.;
          paths = buildPaths;
        };

        multiBuild = (flakeboxLib.craneMultiBuild { }) (
          craneLib':
          let
            craneLib = (
              craneLib'.overrideArgs {
                pname = projectName;
                src = buildSrc;
                nativeBuildInputs = [ pkgs.tailwindcss_3 ];
              }
            );
            package =
              bin:
              craneLib.buildPackage {
                meta.mainProgram = bin;

                preBuild = ''
                  export PERFITD_BUILD_OUT_DIR=$out/share
                '';
              };
          in
          {
            perfitd = package "perfitd";
            perfit = package "perfit";
          }
        );
      in
      {
        packages = {
          default = multiBuild.perfit;
          perfit = multiBuild.perfit;
          perfitd = multiBuild.perfitd;
        };

        legacyPackages = multiBuild;

        devShells = flakeboxLib.mkShells {
          packages = [ ];
          nativeBuildInputs = [
            pkgs.tailwindcss_3
            pkgs.cargo-insta
          ];
        };
      }
    );
}
