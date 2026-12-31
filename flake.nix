{
  description = "OpenTofu monorepo for Robert's agent infrastructure: the IRC project definition, reusable modules, and examples.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.05";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      pkgsFor = system: import nixpkgs { inherit system; };
    in
    {
      # nix develop — everything needed to work on this repo:
      # OpenTofu itself plus the small tools the workflows lean on
      # (the Railway/Cloudflare CLIs are deliberately not here; API
      # access goes through tokens from the operator's files, as
      # the READMEs describe).
      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              opentofu
              jq
              curl
              openssl
              git
              gh
            ];

            shellHook = ''
              echo "agent-infra: tofu $(tofu version | head -1 | awk '{print $2}') — roots: projects/irc, examples/current"
            '';
          };
        }
      );

      formatter = forAllSystems (system: (pkgsFor system).nixpkgs-fmt);

      # nix flake new -t github:r33drichards/agent-infra <dir>
      # starts a new deployment root from the reference example.
      templates = {
        default = self.templates.agent-infra;
        agent-infra = {
          path = ./examples/current;
          description = "A deployment root instantiating the agent-infra modules (certificate delivery, HAProxy TLS, Boat agent manifest).";
        };
      };
    };
}
