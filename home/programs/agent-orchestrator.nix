{ config, pkgs, agent-orchestrator, ... }:
let
  lock = builtins.fromJSON (builtins.readFile ../../flake.lock);
  release = lock.nodes.${lock.nodes.root.inputs.agent-orchestrator}.locked.url;
  app = pkgs.appimageTools.wrapType2 {
    pname = "agent-orchestrator";
    version = baseNameOf (dirOf release);
    src = agent-orchestrator.outPath;
  };
  wrappedApp = config.lib.nixGL.wrap app;
  launcher = pkgs.writeShellApplication {
    name = "agent-orchestrator";
    text = ''
      export AO_TELEMETRY_RENDERER=off
      export AO_TELEMETRY_EVENTS=off
      export AO_TELEMETRY_REMOTE=off
      exec ${wrappedApp}/bin/agent-orchestrator "$@"
    '';
  };
in
{
  home.packages = [ launcher ];

  xdg.desktopEntries.agent-orchestrator = {
    name = "Agent Orchestrator";
    comment = "Plan and supervise coding agents";
    exec = "${launcher}/bin/agent-orchestrator";
    terminal = false;
    categories = [ "Development" ];
  };
}
