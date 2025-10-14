# container.nix (Final, Truly Corrected Version)
{ pkgs, ... }:

{
  # This is the key. It tells NixOS this configuration is for a container.
  boot.isContainer = true;
  
  # Install all the necessary tools inside the container
  # CRITICAL FIX: The package is called 'python3Packages.supervisor'
  environment.systemPackages = [ pkgs.python3Packages.supervisor ];

  # Give the container a private network that can still access the internet
  networking.firewall.enable = false;

  # Create a normal user to run everything
  users.users.dev = {
    isNormalUser = true;
    home = "/home/dev";
  };

  # Create a systemd service inside the container to launch our process manager
  systemd.services.desktop = {
    description = "Start VNC Desktop Environment";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    serviceConfig = {
      Type = "simple";
      User = "root"; # Supervisor will drop privileges to 'dev'
      ExecStart =
        let
          # Use supervisord to manage all the processes needed for our desktop.
          supervisordConf = pkgs.writeText "supervisord.conf" ''
            [supervisord]
            nodaemon=true
            user=dev

            [program:xvfb]
            command=${pkgs.xorg.xvfb}/bin/Xvfb :99 -screen 0 1280x800x24
            priority=100
            autorestart=true

            [program:fluxbox]
            environment=DISPLAY=":99"
            command=${pkgs.fluxbox}/bin/fluxbox
            priority=200
            autorestart=true

            [program:vscodium]
            environment=DISPLAY=":99"
            command=${pkgs.vscodium}/bin/codium --no-sandbox --user-data-dir=/home/dev/codium-data
            priority=300
            autorestart=true

            [program:x11vnc]
            environment=DISPLAY=":99"
            command=${pkgs.x11vnc}/bin/x11vnc -forever -nopw -display :99 -rfbport 5900
            priority=400
            autorestart=true

            [program:novnc]
            command=${pkgs.novnc}/bin/novnc --listen 6080 --vnc localhost:5900
            priority=500
            autorestart=true
          '';
        in
        # CRITICAL FIX: The package is called 'python3Packages.supervisor'
        "${pkgs.python3Packages.supervisor}/bin/supervisord -c ${supervisordConf}";
    };
  };
  
  # Set system state version for compatibility
  system.stateVersion = "23.11";
}