{
  config,
  lib,
  osConfig,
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

  # This host's agents' credentials, when it has them (`my.pier.credentials`,
  # pier-secrets.nix): by path only, never a value, since the config is in the Nix store.
  secrets = osConfig.sops.secrets;
  hasCredentials = osConfig.my.pier.credentials.enable or false;
  credentials = {
    # Tier 1, standing: pushing and pull requests, in every conversation. git reaches
    # github.com over HTTPS with it, and a git@github.com: remote is rewritten to HTTPS.
    github = {
      token = secrets."pier/github_token".path;
      variables = [ "GH_TOKEN" ];
      git = [ "github.com" ];
      grant = "everywhere";
    };
    # Tier 2, per project: SSH to vulcanus and its hosts, and mini-nas, from the projects
    # that manage them. The agent signs only for these, checked against their host keys
    # in known_hosts; one without a known key is left out (the daemon logs which).
    infrastructure = {
      sshKey = secrets."pier/ssh_key".path;
      destinations = [
        "root@vulcanus.forge.local"
        # vulcanus's guests, reached through it (ProxyJump), or on the LAN.
        "root@192.168.0.103" # wireguard
        "root@192.168.0.105" # fileserver
        "root@192.168.0.107" # pbs-primary
        "root@192.168.0.108" # restic-repository
        "root@192.168.0.109" # pbs's container
        "root@mini-nas.forge.local"
      ];
      grant = [
        "${config.home.homeDirectory}/repositories/vulcanus-proxmox"
        "${config.home.homeDirectory}/repositories/mini-nas"
      ];
    };
  };
in
{
  home.packages = [ pier ];

  # pier's own configuration, read when the daemon starts (pier's README, "Configuration"):
  # a change reaches it at its next restart, which keep-old (below) leaves to you.
  # A tool call gets only the environment contract's variables: the login shell's, the
  # project's direnv, these, and pier's identity; nothing of the daemon's or a pane's.
  xdg.configFile."pier/config.yaml".source = (pkgs.formats.yaml { }).generate "pier-config.yaml" (
    {
      inherit skills;
      tools.variables = {
        # Agents' git config: plain `git diff`, without difftastic (default.nix).
        GIT_CONFIG_GLOBAL = agentGitConfig;
        # No pager waits on a terminal that isn't there.
        PAGER = "cat";
        GIT_PAGER = "cat";
      };
    }
    // lib.optionalAttrs hasCredentials { inherit credentials; }
  );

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
        # Nothing else: config.yaml (above) says what pier runs with.
        "PATH=${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin"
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
