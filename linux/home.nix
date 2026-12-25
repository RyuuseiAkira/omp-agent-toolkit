{ omp, qmd }:
{ pkgs, ... }:
let
  system = pkgs.stdenv.hostPlatform.system;
  service = executable: args: environment: {
    Unit.ConditionPathExists = executable;
    Service = {
      ExecStart = executable + args;
      Environment = environment;
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
in {
  home.packages = with pkgs; [
    omp.packages.${system}.default
    qmd.packages.${system}.default
    codegraph ast-grep uv nodejs jq curl
  ];
  home.sessionPath = [ "$HOME/.local/bin" ];

  systemd.user.services.ecpa-web = service "%h/.local/opt/ecpa/EasyCLIProxyAPI-web"
    " --host 127.0.0.1 --port 9317 --data-dir %h/.local/share/ecpa" [
      "NIX_LD=/run/current-system/sw/share/nix-ld/lib/ld.so"
      "NIX_LD_LIBRARY_PATH=/run/current-system/sw/share/nix-ld/lib"
    ];
  systemd.user.services.caveman-proxy = service "%h/.caveman/bin/caveman-proxy" "" [
    "CAVE_SSRF_ALLOWLIST=127.0.0.1"
    "CAVEMAN_CACHE_WARM=off"
  ];
}
