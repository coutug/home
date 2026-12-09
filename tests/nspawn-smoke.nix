# Run this first to distinguish nspawn runner failures from profile failures.
{ pkgs }:
pkgs.testers.runNixOSTest {
  name = "home-manager-nspawn-smoke";
  containers.machine =
    { pkgs, ... }:
    {
      # Nix's sandbox cannot run the PAM unix helper used by systemd-user.
      # Match the nspawn test backend's login-only PAM exemption.
      security.pam.services.systemd-user.text = ''
        auth sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
        account sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
        password sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
        session sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
      '';
      systemd.services."user@" = {
        serviceConfig.Environment = "XDG_RUNTIME_DIR=/run/user/%i";
      };
      users.users.gabriel = {
        isNormalUser = true;
        uid = 1000;
        linger = true;
      };
    };
  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("user@1000.service")
    machine.succeed("test -d /run/user/1000 && test -S /run/user/1000/bus")
    machine.succeed("runuser -u gabriel -- env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user is-active default.target")
  '';
}
