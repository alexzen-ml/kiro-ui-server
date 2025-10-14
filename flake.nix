{
  description = "Build a robust, rootless Docker application container for VSCodium using Nix";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Create fontconfig configuration
      fontconfigConf = pkgs.writeText "fonts.conf" ''
        <?xml version="1.0"?>
        <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
        <fontconfig>
          <dir>${pkgs.dejavu_fonts}/share/fonts</dir>
          <dir>${pkgs.liberation_ttf}/share/fonts</dir>
          <dir>${pkgs.freefont_ttf}/share/fonts</dir>
          <dir>${pkgs.noto-fonts}/share/fonts</dir>
          <dir>${pkgs.noto-fonts-emoji}/share/fonts</dir>
          
          <cachedir>/var/cache/fontconfig</cachedir>
          <cachedir>/home/dev/.cache/fontconfig</cachedir>
          
          <alias>
            <family>sans-serif</family>
            <prefer>
              <family>DejaVu Sans</family>
              <family>Liberation Sans</family>
              <family>Noto Sans</family>
            </prefer>
          </alias>
          
          <alias>
            <family>serif</family>
            <prefer>
              <family>DejaVu Serif</family>
              <family>Liberation Serif</family>
              <family>Noto Serif</family>
            </prefer>
          </alias>
          
          <alias>
            <family>monospace</family>
            <prefer>
              <family>DejaVu Sans Mono</family>
              <family>Liberation Mono</family>
              <family>Noto Sans Mono</family>
            </prefer>
          </alias>
        </fontconfig>
      '';

      # Create the supervisord configuration
      supervisordConf = pkgs.writeText "supervisord.conf" ''
        [supervisord]
        nodaemon=true
        logfile=/tmp/supervisord.log
        pidfile=/tmp/supervisord.pid
        childlogdir=/tmp

        [program:xvfb]
        command=${pkgs.xorg.xvfb}/bin/Xvfb :99 -screen 0 1280x800x24
        user=dev
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=1

        [program:fluxbox]
        environment=HOME="/home/dev",DISPLAY=":99",FONTCONFIG_FILE="/etc/fonts/fonts.conf"
        command=sh -c 'until ${pkgs.xorg.xdpyinfo}/bin/xdpyinfo -display :99 >/dev/null 2>&1; do sleep 0.1; done; exec ${pkgs.fluxbox}/bin/fluxbox'
        user=dev
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=2

        [program:x11vnc]
        environment=HOME="/home/dev",DISPLAY=":99",FONTCONFIG_FILE="/etc/fonts/fonts.conf"
        command=sh -c 'until ${pkgs.xorg.xdpyinfo}/bin/xdpyinfo -display :99 >/dev/null 2>&1; do sleep 0.1; done; exec ${pkgs.x11vnc}/bin/x11vnc -forever -nopw -display :99 -rfbport 5900 -verbose'
        user=dev
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=3

        [program:novnc]
        environment=HOME="/home/dev",DISPLAY=":99",FONTCONFIG_FILE="/etc/fonts/fonts.conf"
        command=sh -c 'until ${pkgs.bash}/bin/bash -c "</dev/tcp/localhost/5900" >/dev/null 2>&1; do sleep 0.1; done; exec ${pkgs.python3Packages.websockify}/bin/websockify --web ${pkgs.novnc}/share/webapps/novnc 6080 localhost:5900'
        user=dev
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=4
        startretries=10
        stopasgroup=true
        killasgroup=true

        [program:vscodium]
        environment=HOME="/home/dev",DISPLAY=":99",FONTCONFIG_FILE="/etc/fonts/fonts.conf",FONTCONFIG_PATH="/etc/fonts"
        command=sh -c 'until ${pkgs.xorg.xdpyinfo}/bin/xdpyinfo -display :99 >/dev/null 2>&1; do sleep 0.1; done; exec ${pkgs.vscodium}/bin/codium --wait --no-sandbox --disable-gpu --verbose --user-data-dir=/home/dev/codium-data'
        user=dev
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=5
      '';

      # Create initialization script
      initScript = pkgs.writeShellScript "init-container.sh" ''
        #!/bin/sh
        set -e
        
        # Create necessary directories
        mkdir -p /home/dev/.fluxbox
        mkdir -p /home/dev/.vscode-oss
        mkdir -p /home/dev/.cache/fontconfig
        mkdir -p /home/dev/codium-data
        mkdir -p /var/cache/fontconfig
        mkdir -p /tmp/.X11-unix
        
        # Set ownership
        chown -R dev:dev /home/dev
        chmod -R 755 /home/dev
        chmod -R 777 /var/cache/fontconfig /tmp/.X11-unix
        
        # Build font cache
        echo "Building font cache..."
        ${pkgs.fontconfig}/bin/fc-cache -fv
        
        # Create fluxbox config
        cat > /home/dev/.fluxbox/init << 'EOF'
session.screen0.toolbar.visible: true
session.screen0.workspaces: 1
EOF
        chown dev:dev /home/dev/.fluxbox/init
        
        echo "Container initialization complete"
      '';

      # Build the Docker image
      dockerImage = pkgs.dockerTools.buildLayeredImage {
        name = "vscodium-vnc";
        tag = "latest";
        
        contents = [
          # Core packages
          pkgs.bashInteractive
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.gnused
          pkgs.procps
          pkgs.util-linux
          
          # X11 and VNC
          pkgs.xorg.xvfb
          pkgs.xorg.xdpyinfo
          pkgs.xorg.xauth
          pkgs.fluxbox
          pkgs.x11vnc
          
          # NoVNC and websockify
          pkgs.novnc
          pkgs.python3Packages.websockify
          
          # VSCodium
          pkgs.vscodium
          
          # Supervisor
          pkgs.python3Packages.supervisor
          
          # Font infrastructure - CRITICAL FIX
          pkgs.fontconfig
          pkgs.dejavu_fonts
          pkgs.liberation_ttf
          pkgs.freefont_ttf
          pkgs.noto-fonts
          pkgs.noto-fonts-emoji
          
          # Optional
          pkgs.git
        ];

        extraCommands = ''
          # Create necessary directories
          mkdir -p tmp var/cache/fontconfig etc/fonts
          chmod 1777 tmp
          
          # Create dev user home
          mkdir -p home/dev
          
          # Set up /etc files
          mkdir -p etc
          echo "dev:x:1000:1000:Developer:/home/dev:/bin/sh" > etc/passwd
          echo "dev:x:1000:" > etc/group
          echo "root:x:0:0:Root:/root:/bin/sh" >> etc/passwd
          echo "root:x:0:" >> etc/group
          
          # Copy fontconfig configuration
          cp ${fontconfigConf} etc/fonts/fonts.conf
          
          # Create supervisor config
          mkdir -p etc/supervisor/conf.d
          cp ${supervisordConf} etc/supervisord.conf
        '';

        config = {
          Cmd = [ 
            "${pkgs.bash}/bin/bash"
            "-c"
            "${initScript} && exec ${pkgs.python3Packages.supervisor}/bin/supervisord -c /etc/supervisord.conf"
          ];
          ExposedPorts = {
            "5900/tcp" = {};
            "6080/tcp" = {};
          };
          Env = [
            "DISPLAY=:99"
            "FONTCONFIG_FILE=/etc/fonts/fonts.conf"
            "FONTCONFIG_PATH=/etc/fonts"
            "PATH=${pkgs.lib.makeBinPath [
              pkgs.bashInteractive
              pkgs.coreutils
              pkgs.findutils
              pkgs.gnugrep
              pkgs.gnused
              pkgs.procps
              pkgs.util-linux
              pkgs.xorg.xvfb
              pkgs.xorg.xdpyinfo
              pkgs.fluxbox
              pkgs.x11vnc
              pkgs.novnc
              pkgs.python3Packages.websockify
              pkgs.vscodium
              pkgs.python3Packages.supervisor
              pkgs.fontconfig
              pkgs.git
            ]}"
            "HOME=/root"
          ];
          WorkingDir = "/home/dev";
        };
      };

    in
    {
      packages.${system} = {
        default = dockerImage;
        docker = dockerImage;
      };

      apps.${system}.default = {
        type = "app";
        program = toString (pkgs.writeShellScript "build-and-load" ''
          set -e
          echo "Building Docker image..."
          nix build .#docker
          echo "Loading image into Docker..."
          docker load < result
          echo "Done! Run with:"
          echo "  docker run -d -p 5900:5900 -p 6080:6080 vscodium-vnc:latest"
        '');
      };
    };
}