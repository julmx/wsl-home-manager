{
  config,
  pkgs,
  inputs,
  ...
}: let
  protonPassCli = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.proton-pass-cli;

  protonPassRefresh = pkgs.writeShellApplication {
    name = "proton-pass-refresh";
    runtimeInputs = [
      protonPassCli
      pkgs.coreutils
      pkgs.util-linux
    ];
    text = ''
      only_if_expired=0
      case "''${1:-}" in
        "") ;;
        --only-if-expired) only_if_expired=1 ;;
        *)
          printf 'Usage: proton-pass-refresh [--only-if-expired]\n' >&2
          exit 2
          ;;
      esac

      pat_file="''${XDG_CONFIG_HOME:-$HOME/.config}/proton-pass-cli/pat"
      if [[ ! -r "$pat_file" ]]; then
        printf 'Jeton Proton Pass introuvable (%s). Lance proton-cli-login.\n' "$pat_file" >&2
        exit 1
      fi

      lock_file="''${XDG_RUNTIME_DIR:-/tmp}/proton-pass-refresh.lock"
      exec 9>"$lock_file"
      flock -x 9

      if (( only_if_expired )) && pass-cli test >/dev/null 2>&1; then
        exit 0
      fi

      proton_pat="$(tr -d '\r\n' < "$pat_file")"
      if [[ -z "$proton_pat" ]]; then
        printf 'Le fichier de jeton Proton Pass est vide (%s).\n' "$pat_file" >&2
        exit 1
      fi

      pass-cli logout --force >/dev/null 2>&1 || true
      PROTON_PASS_PERSONAL_ACCESS_TOKEN="$proton_pat" pass-cli login >/dev/null
    '';
  };
in {
  home.packages = [
    protonPassCli
    protonPassRefresh
  ];

  systemd.user.services.proton-pass-refresh = {
    Unit = {
      Description = "Refresh Proton Pass CLI PAT session";
      After = ["network-online.target"];
      ConditionPathExists = "${config.xdg.configHome}/proton-pass-cli/pat";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${protonPassRefresh}/bin/proton-pass-refresh";
    };
  };

  systemd.user.timers.proton-pass-refresh = {
    Unit = {
      Description = "Periodically refresh Proton Pass CLI PAT session";
    };
    Timer = {
      OnStartupSec = "30s";
      OnUnitActiveSec = "90min";
      Persistent = true;
    };
    Install = {
      WantedBy = ["timers.target"];
    };
  };
}
