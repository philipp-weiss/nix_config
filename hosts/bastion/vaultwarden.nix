{ config, unstable, ... }:
{
  age.secrets.vaultwarden-admin.rekeyFile = ../../secrets/vaultwarden-admin.age;

  services.vaultwarden = {
    enable = true;
    package = unstable.vaultwarden;
    environmentFile = [ config.age.secrets.vaultwarden-admin.path ];
    backupDir = "/var/backup/vaultwarden";
    config = {
      SIGNUPS_ALLOWED = false;
      DOMAIN = "https://vaultwarden.pweiss.org";
      ROCKET_PORT = 8222;
    };
  };
}
