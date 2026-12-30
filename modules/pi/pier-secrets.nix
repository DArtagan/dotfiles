{ config, lib, ... }:
# pier's credentials (pier's README, "Credentials"): the agents' own, never the user's,
# and each host's own: a host's token and key are in its own hosts/<host>/secrets.yaml,
# which only that host (and the users' keys) can decrypt, so a copy of one host's can't
# act from another, and either can be revoked alone. A NixOS module, since sops-nix is
# one here; pier.nix, home-manager's, names the paths. Readable only by the user the
# daemon runs as.
let
  cfg = config.my.pier.credentials;
in
{
  options.my.pier.credentials = {
    enable = lib.mkEnableOption ''
      the agents' credentials for this host's pier: a GitHub token, `pier/github_token`,
      and an SSH key, `pier/ssh_key`, in the host's sops file. Enable it once they're
      there: the host doesn't build with a secret sops-nix can't find
    '';
    user = lib.mkOption {
      type = lib.types.str;
      example = "will";
      description = "The user pier's daemon runs as, who alone may read them.";
    };
  };

  config = lib.mkIf cfg.enable {
    sops.secrets = {
      # A fine-grained GitHub token for this host's agents: contents and pull requests on
      # chosen repositories, nothing account-wide. Read at each tool call, so rotating it
      # needs only a switch, not a daemon restart.
      "pier/github_token" = {
        owner = cfg.user;
        mode = "0400";
      };
      # This host's agents' SSH key, without a passphrase: the daemon loads it into an
      # agent of its own, restricted to the hosts in pier.nix; tools get only that agent's
      # socket. The hosts accept it only from this host's addresses, without forwarding.
      "pier/ssh_key" = {
        owner = cfg.user;
        mode = "0400";
      };
    };
  };
}
