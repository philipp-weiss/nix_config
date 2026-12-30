{ ... }:
{
  imports = [
    ../../modules/ssh.nix
    ../../modules/auto-upgrade.nix
    ./hardware-configuration.nix
    ./vaultwarden.nix
    ./restic-server.nix
    ./gatus.nix
    ./wireguard.nix
  ];

  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/sda";

  networking.hostName = "bastion";

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILnyW+Axdl5aI0Q3mXVTgjqIH7XZpvJP0H8XiEmS5suV";

  networking.firewall.allowedTCPPorts = [
    80
    443
  ];

  services.nginx = {
    enable = true;
    recommendedTlsSettings = true;
    recommendedProxySettings = true;
    recommendedGzipSettings = true;
    recommendedOptimisation = true;
    appendHttpConfig = ''
      add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
      add_header X-Content-Type-Options "nosniff" always;
      add_header X-Frame-Options "SAMEORIGIN" always;
      add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    '';
  };
  services.nginx.virtualHosts."vaultwarden.pweiss.org" = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:8222";
    };
  };

  security.acme = {
    acceptTerms = true;
    defaults.email = "philipp.weiss@web.de";
  };

  system.autoUpgrade.dates = "05:00";

  system.stateVersion = "25.05";
}
