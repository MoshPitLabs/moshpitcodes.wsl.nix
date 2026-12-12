{
  config,
  pkgs,
  username,
  ...
}:
{
  environment.systemPackages = [
    pkgs.age
    pkgs.sops
  ];

  sops = {
    defaultSopsFile = ../../secrets/wsl.yaml;
    age = {
      keyFile = "/var/lib/sops-nix/key.txt";
      sshKeyPaths = [ ];
    };
    gnupg.sshKeyPaths = [ ];

    secrets = {
      gitEmail = { };
      "apiKeys/anthropic".owner = username;
      "apiKeys/openai".owner = username;
      "apiKeys/openrouter".owner = username;
    };

    templates."git-identity" = {
      owner = username;
      content = ''
        [user]
          email = "${config.sops.placeholder.gitEmail}"
      '';
    };
  };
}
