{
  description = "jailhand: run the Freehand harness as a jailed subagent";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          py = pkgs.python3Packages;

          # Freehand needs anthropic >=1.13,<2; nixpkgs still ships 0.x, so take the 1.x wheel.
          anthropic = py.buildPythonPackage rec {
            pname = "anthropic";
            version = "1.17.0";
            format = "wheel";
            src = pkgs.fetchPypi {
              inherit pname version format;
              dist = "py3";
              python = "py3";
              hash = "sha256-zLmLheGhT4HPHiujSDk/NB80K62eB+AU+WybafhTqqc=";
            };
            dependencies = with py; [
              anyio
              docstring-parser
              httpx2
              jiter
              opentelemetry-api
              pydantic
              sniffio
              typing-extensions
            ];
            pythonImportsCheck = [ "anthropic" ];
          };

          # microsoft/FreeHand has no releases or tags; pinned to the commit that is 0.1.5.
          freehand = py.buildPythonApplication {
            pname = "freehand-ai";
            version = "0.1.5";
            pyproject = true;
            src = pkgs.fetchFromGitHub {
              owner = "microsoft";
              repo = "FreeHand";
              rev = "67a968330f376e5b3791e2778caf27cd908c5781";
              hash = "sha256-k7MbrMRx+Vsm+Dp+Si65HtZhPc6JA/uracDyL3pxeAA=";
            };
            build-system = [ py.setuptools ];
            dependencies = [
              py.prompt-toolkit
              py.rich
              anthropic
            ];
            pythonImportsCheck = [ "freehand" ];
            meta = {
              description = "An agent harness that leaves the decisions to the model";
              homepage = "https://github.com/microsoft/FreeHand";
              license = pkgs.lib.licenses.mit;
              mainProgram = "freehand";
            };
          };
        in
        {
          inherit freehand;
          default = freehand;
        }
      );
    };
}
