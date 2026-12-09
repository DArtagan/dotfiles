{
  config,
  lib,
  pkgs,
  ...
}:
# pier: pi on Pi Durable. One daemon per host owns every conversation, and `pier` in any
# pane attaches to it. Imported per host; see README.md, "pier".
let
  pier = pkgs.callPackage ../../pkgs/pier/package.nix { };
  tools = import ./tools.nix { inherit pkgs; };

  # The skill directories pier offers, besides each project's own `.agents/skills` and
  # `.pi/skills`: the tools' (tools.nix), each a package's share/skills/<pname>. Web
  # search and fetch through ketch, Google Calendar through gog, Todoist through td.
  # Listed here, not taken from pi's settings, so pier's configuration stands on its own.
  skills = [
    "${tools.ketch}/share/skills/ketch"
    "${tools.gog}/share/skills/gog"
    "${tools.todoist-cli}/share/skills/todoist-cli"
  ];
  agentGitConfig = "${config.home.homeDirectory}/${config.xdg.configFile."git/config-agent".target}";
in
{
  home.packages = [ pier ];

  # pier's own configuration, read when the daemon starts (pier's README, "Configuration"):
  # a change reaches it at its next restart, which keep-old (below) leaves to you.
  # A tool call gets only the environment contract's variables: the login shell's, the
  # project's direnv, these, and pier's identity; nothing of the daemon's or a pane's.
  xdg.configFile."pier/config.yaml".source = (pkgs.formats.yaml { }).generate "pier-config.yaml" {
    inherit skills;
    tools.variables = {
      # Agents' git config: plain `git diff`, without difftastic (default.nix).
      GIT_CONFIG_GLOBAL = agentGitConfig;
      # No pager waits on a terminal that isn't there.
      PAGER = "cat";
      GIT_PAGER = "cat";
    };
  };

  systemd.user.services.pier = {
    Unit = {
      Description = "pier: pi on Pi Durable, one daemon for this host's conversations";
      # A restart interrupts every pane's run, and a tool not safe to rerun (bash) comes
      # back to the model as interrupted. So a switch leaves a running daemon on its old
      # version; restart it when idle: `systemctl --user restart pier`.
      X-SwitchMethod = "keep-old";
    };
    Service = {
      ExecStart = "${lib.getExe pier} daemon";
      Environment = [
        # pi-claude-code runs `claude` from the PATH otherwise.
        "PI_CLAUDE_CODE_COMMAND=${lib.getExe pkgs.claude-code}"
        # For the daemon and Claude Code themselves; tools get the login shell's PATH.
        "PATH=${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin"
        # Until a pier release reads config.yaml and its tools' variables (pier's
        # environment work, DArtagan/pier#23; 0.9.0 doesn't): its tools inherit these.
        # Remove both with that bump.
        "GIT_CONFIG_GLOBAL=${agentGitConfig}"
        "PIER_SKILLS=${lib.concatStringsSep ":" skills}"
      ];
      # Durable runs each tool, and pi-claude-code each Claude Code, in a process group of
      # its own, so only the cgroup kill reaps them when the daemon stops or dies.
      # systemd's default; spelled out so nothing weakens it.
      KillMode = "control-group";
      # Durable resumes every conversation's work when it comes back.
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
