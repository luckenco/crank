{
  self,
  homeManager ? false,
}:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.crank;
  serviceConfig = {
    ProgramArguments = [
      "${cfg.package}/Applications/Crank.app/Contents/MacOS/Crank"
    ];
    RunAtLoad = true;
    KeepAlive = cfg.launchd.keepAlive;
    ProcessType = "Interactive";
  };
in
{
  options.services.crank = {
    enable = lib.mkEnableOption "Crank macOS menu bar keep-awake utility";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "inputs.crank.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The Crank package to install.";
    };

    launchd = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Start Crank automatically at login via launchd.";
      };

      keepAlive = lib.mkOption {
        type = lib.types.either lib.types.bool (lib.types.attrsOf lib.types.bool);
        default = {
          SuccessfulExit = false;
        };
        description = "launchd KeepAlive policy (defaults to crash-restart only so Quit works).";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    if homeManager then
      {
        assertions = [
          {
            assertion = pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
            message = "services.crank is only supported on Apple Silicon macOS (aarch64-darwin).";
          }
        ];

        home.packages = [ cfg.package ];

        launchd.agents.crank = {
          inherit (cfg.launchd) enable;
          config = serviceConfig;
        };
      }
    else
      {
        assertions = [
          {
            assertion = pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
            message = "services.crank is only supported on Apple Silicon macOS (aarch64-darwin).";
          }
        ];

        environment.systemPackages = [ cfg.package ];

        launchd.user.agents.crank = lib.mkIf cfg.launchd.enable {
          inherit serviceConfig;
        };
      }
  );
}
