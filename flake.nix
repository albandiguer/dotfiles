{
  description = "Alban Diguer's nix config";
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    claude-code.url = "github:sadjow/claude-code-nix";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    darwin = {
      url = "github:LnL7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Nix-managed Homebrew install (brew binary from the nix store)
    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
    };
    try.url = "github:tobi/try";
    herdr-worktreeinclude = {
      url = "github:tanshio/herdr-worktreeinclude";
      flake = false;
    };
    herdr-workspace-manager = {
      url = "github:razajamil/herdr-plugin-workspace-manager/v0.8.0";
      flake = false;
    };
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      darwin,
      claude-code,
      herdr-worktreeinclude,
      ...
    }@inputs:
    let
      user = "albandiguer";
      overlays = [
        inputs.claude-code.overlays.default
        (_: prev: {
          # ponytail: mise's oci setuid-bit test fails in the Nix build sandbox
          # and the pinned nixpkgs derivation misses cmake (libz-ng-sys needs it)
          mise = prev.mise.overrideAttrs (old: {
            doCheck = false;
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.cmake ];
          });

          # NOTE: sesh builds go-mockery 3.8.0 as a codegen step, but mockery's
          # vendored x/tools only reads Go export data v4 while Go 1.27 emits
          # v5, so mockery can't load packages. sesh's go.mod needs only 1.26.
          sesh = prev.sesh.override { buildGo127Module = prev.buildGo126Module; };

          # atuin's e2e (pty/capture) tests time out in the Nix build sandbox
          # on aarch64-darwin; the CLI itself is fine.
          atuin = prev.atuin.overrideAttrs (_: {
            doCheck = false;
          });

          # nixpkgs' cargo-setup-hook now exports RUSTONIG_SYSTEM_LIBONIG=1
          # (link against system oniguruma), but tuicr's derivation supplies
          # neither pkg-config nor oniguruma, so onig_sys fails to configure.
          tuicr = prev.tuicr.overrideAttrs (old: {
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.pkg-config ];
            buildInputs = (old.buildInputs or [ ]) ++ [
              prev.oniguruma
              prev.libgit2
            ];
            # shortcut: this test asserts a wall-clock concurrency win, which
            # flakes on a loaded builder; skip it rather than dropping the suite.
            checkFlags = (old.checkFlags or [ ]) ++ [
              "--skip=forge::pr_open::tests::should_fetch_diff_commits_and_review_metadata_concurrently"
            ];
          });
        })
      ];
      commonDarwinModules = [
        ./darwin/default.nix
        home-manager.darwinModules.home-manager
        {
          system.primaryUser = user;
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.extraSpecialArgs = {
            inherit herdr-worktreeinclude;
            inherit (inputs) herdr-workspace-manager;
            try = inputs.try;
            neovim-nightly-overlay = inputs.neovim-nightly-overlay;
          };
          home-manager.users.${user} = import ./home/users/${user}/home.nix;
          users.users.${user} = {
            name = user;
            home = "/Users/albandiguer";
          };
        }
        {
          nixpkgs.overlays = overlays;
        }
        inputs.nix-homebrew.darwinModules.nix-homebrew
        {
          nix-homebrew = {
            inherit user;
            enable = true;
            # Brewfiles manage taps; nix only provides the brew binary
            mutableTaps = true;
          };
        }
      ];
    in
    {
      # TODO: here we put everything in that darwin config when it shall be split and more granular
      # see https://github.com/Kidsan/nixos-config/blob/main/flake.nix
      darwinConfigurations = {
        # name figured with `scutil --get LocalHostName|pbcopy`
        Albans-MacBook-Air = darwin.lib.darwinSystem {
          modules = commonDarwinModules ++ [ ./specifics/alban.nix ];
        };
        Prettos-MacBook-Pro = darwin.lib.darwinSystem {
          modules = commonDarwinModules ++ [ ./specifics/pretto.nix ];
        };
      };
    };
}
