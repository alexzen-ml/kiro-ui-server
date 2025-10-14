{
  description = "Minimal NixOS Linux with LXQt desktop in Docker container";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Fontconfig configuration
      fontconfigConf = pkgs.writeText "fonts.conf" ''
        <fontconfig>
          <dir>${pkgs.dejavu_fonts}/share/fonts</dir>
          <dir>${pkgs.liberation_ttf}/share/fonts</dir>
          <dir>${pkgs.noto-fonts}/share/fonts</dir>
          
          <cachedir>/var/cache/fontconfig</cachedir>
          <cachedir>/home/user/.cache/fontconfig</cachedir>
          
          <alias>
            <family>sans-serif</family>
            <prefer><family>DejaVu Sans</family></prefer>
          </alias>
          <alias>
            <family>serif</family>
            <prefer><family>DejaVu Serif</family></prefer>
          </alias>
          <alias>
            <family>monospace</family>
            <prefer><family>DejaVu Sans Mono</family></prefer>
          </alias>
        </fontconfig>
      '';

      # D-Bus system configuration
      systemConf = pkgs.writeText "system.conf" ''
        <busconfig>
          <listen>unix:path=/run/dbus/system_bus_socket</listen>
          <policy context="default">
            <allow send_destination="*" eavesdrop="true"/>
            <allow eavesdrop="true"/>
            <allow own="*"/>
          </policy>
        </busconfig>
      '';

      # D-Bus session configuration
      sessionConf = pkgs.writeText "session.conf" ''
        <busconfig>
          <listen>unix:tmpdir=/tmp</listen>
          <policy context="default">
            <allow send_destination="*" eavesdrop="true"/>
            <allow eavesdrop="true"/>
            <allow own="*"/>
          </policy>
        </busconfig>
      '';

      # LXQt session startup script
      lxqtSession = pkgs.writeShellScript "lxqt-session.sh" ''
        #!/bin/sh
        export DISPLAY=:99
        export XDG_RUNTIME_DIR=/tmp/runtime-user
        export XDG_CONFIG_HOME=/home/user/.config
        export XDG_DATA_HOME=/home/user/.local/share
        export XDG_CACHE_HOME=/home/user/.cache
        export QT_QPA_PLATFORMTHEME=lxqt
        export QT_STYLE_OVERRIDE=kvantum
        export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket
        
        mkdir -p "$XDG_RUNTIME_DIR"
        chmod 700 "$XDG_RUNTIME_DIR"
        
        # Wait for X server
        until ${pkgs.xorg.xdpyinfo}/bin/xdpyinfo -display :99 >/dev/null 2>&1; do 
          sleep 0.1
        done
        
        # Start D-Bus session
        if [ -z "$DBUS_SESSION_BUS_ADDRESS" ]; then
          eval $(${pkgs.dbus}/bin/dbus-launch --config-file /etc/dbus-1/session.conf --sh-syntax)
          export DBUS_SESSION_BUS_ADDRESS
          export DBUS_SESSION_BUS_PID
        fi
        
        # Start LXQt session
        exec ${pkgs.lxqt.lxqt-session}/bin/startlxqt
      '';

      # Supervisord configuration
      supervisordConf = pkgs.writeText "supervisord.conf" ''
        [supervisord]
        nodaemon=true
        logfile=/tmp/supervisord.log
        pidfile=/tmp/supervisord.pid
        childlogdir=/tmp

        [program:dbus]
        command=${pkgs.dbus}/bin/dbus-daemon --system --nofork --nopidfile
        user=dbus
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=1

        [program:xvfb]
        command=${pkgs.xorg.xorgserver}/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset
        user=user
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=2

        [program:x11vnc]
        environment=DISPLAY=":99"
        command=sh -c 'until ${pkgs.xorg.xdpyinfo}/bin/xdpyinfo -display :99 >/dev/null 2>&1; do sleep 0.1; done; exec ${pkgs.x11vnc}/bin/x11vnc -forever -shared -nopw -display :99 -rfbport 5900 -xkb'
        user=user
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=3

        [program:novnc]
        command=sh -c 'until ${pkgs.bash}/bin/bash -c "</dev/tcp/localhost/5900" >/dev/null 2>&1; do sleep 0.1; done; exec ${pkgs.python3Packages.websockify}/bin/websockify --web ${pkgs.novnc}/share/webapps/novnc 6080 localhost:5900'
        user=user
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=4

        [program:lxqt]
        environment=HOME="/home/user",DISPLAY=":99",FONTCONFIG_FILE="/etc/fonts/fonts.conf",FONTCONFIG_PATH="/etc/fonts",DBUS_SYSTEM_BUS_ADDRESS="unix:path=/run/dbus/system_bus_socket"
        command=${lxqtSession}
        user=user
        autorestart=true
        stdout_logfile=/dev/stdout
        stdout_logfile_maxbytes=0
        stderr_logfile=/dev/stderr
        stderr_logfile_maxbytes=0
        priority=5
      '';

      # Container initialization script
      initScript = pkgs.writeShellScript "init-container.sh" ''
        #!/bin/sh
        set -e
        
        echo "Initializing container..."
        
        # Create system directories
        mkdir -p /run/dbus
        mkdir -p /var/lib/dbus
        mkdir -p /var/cache/fontconfig
        mkdir -p /tmp/.X11-unix
        mkdir -p /tmp/runtime-user
        
        # Initialize D-Bus
        ${pkgs.dbus}/bin/dbus-uuidgen --ensure=/var/lib/dbus/machine-id
        chown -R dbus:dbus /var/lib/dbus
        chown dbus:dbus /run/dbus
        
        # Create user directories
        mkdir -p /home/user/.config
        mkdir -p /home/user/.local/share
        mkdir -p /home/user/.cache/fontconfig
        mkdir -p /home/user/Desktop
        mkdir -p /home/user/Documents
        mkdir -p /home/user/Downloads
        
        # Set permissions
        chown -R user:user /home/user
        chmod -R 755 /home/user
        chmod 700 /tmp/runtime-user
        chown user:user /tmp/runtime-user
        chmod 1777 /var/cache/fontconfig /tmp/.X11-unix
        
        # Build font cache
        echo "Building font cache..."
        ${pkgs.fontconfig}/bin/fc-cache -fv
        
        echo "Initialization complete"
      '';

      # Docker image
      dockerImage = pkgs.dockerTools.buildLayeredImage {
        name = "nixos-lxqt";
        tag = "latest";
        
        contents = [
          # Core system
          pkgs.bashInteractive
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.gnused
          pkgs.gawk
          pkgs.procps
          pkgs.util-linux
          pkgs.iproute2
          pkgs.iputils
          
          # D-Bus
          pkgs.dbus
          
          # X11 server and utilities
          pkgs.xorg.xorgserver
          pkgs.xorg.xauth
          pkgs.xorg.xdpyinfo
          pkgs.xorg.xrandr
          pkgs.xorg.setxkbmap
          
          # VNC
          pkgs.x11vnc
          pkgs.novnc
          pkgs.python3Packages.websockify
          
          # LXQt desktop environment
          pkgs.lxqt.lxqt-session
          pkgs.lxqt.lxqt-panel
          pkgs.lxqt.lxqt-runner
          pkgs.lxqt.lxqt-config
          pkgs.lxqt.lxqt-notificationd
          pkgs.lxqt.lxqt-policykit
          pkgs.lxqt.lxqt-powermanagement
          pkgs.lxqt.lxqt-qtplugin
          pkgs.lxqt.pcmanfm-qt
          pkgs.lxqt.lxqt-about
          pkgs.lxqt.qterminal
          pkgs.openbox
          pkgs.lxqt.obconf-qt
          
          # Qt/Desktop support
          pkgs.qt5.qtbase
          pkgs.qt5.qtsvg
          pkgs.qt5.qtx11extras
          pkgs.libsForQt5.qtstyleplugin-kvantum
          pkgs.hicolor-icon-theme
          pkgs.adwaita-icon-theme
          
          # Fonts
          pkgs.fontconfig
          pkgs.dejavu_fonts
          pkgs.liberation_ttf
          pkgs.noto-fonts
          pkgs.noto-fonts-emoji
          
          # Process supervisor
          pkgs.python3Packages.supervisor
          
          # Basic applications
          pkgs.git
          pkgs.nano
          pkgs.wget
          pkgs.curl
          pkgs.htop
          
          # File system support
          pkgs.file
          pkgs.which
          pkgs.less
        ];

        extraCommands = ''
          # Create FHS directories
          mkdir -p tmp var/cache/fontconfig var/lib/dbus etc/fonts run/dbus
          chmod 1777 tmp
          
          # Create user home
          mkdir -p home/user
          
          # Set up /etc/passwd and /etc/group
          mkdir -p etc
          cat > etc/passwd << 'EOF'
root:x:0:0:Root:/root:/bin/sh
user:x:1000:1000:User:/home/user:${pkgs.bashInteractive}/bin/bash
dbus:x:81:81:D-Bus Daemon User:/var/lib/dbus:/bin/false
EOF
          
          cat > etc/group << 'EOF'
root:x:0:
user:x:1000:
video:x:44:user
audio:x:29:user
dbus:x:81:
EOF
          
          # Set up /etc/shadow (minimal)
          cat > etc/shadow << 'EOF'
root:!:1::::::
user:!:1::::::
dbus:!:1::::::
EOF
          chmod 640 etc/shadow
          
          # Copy fontconfig
          cp ${fontconfigConf} etc/fonts/fonts.conf
          
          # Copy supervisord config
          cp ${supervisordConf} etc/supervisord.conf
          
          # Copy D-Bus configs
          mkdir -p etc/dbus-1
          cp ${systemConf} etc/dbus-1/system.conf
          cp ${sessionConf} etc/dbus-1/session.conf
          
          # Create basic LXQt config directory structure
          mkdir -p home/user/.config/openbox
          cat > home/user/.config/openbox/rc.xml << 'EOF'
<?xml version="1.0"?>
<openbox_config xmlns="http://openbox.org/3.4/rc">
  <resistance>
    <strength>10</strength>
    <screen_edge_strength>20</screen_edge_strength>
  </resistance>
  <focus>
    <focusNew>yes</focusNew>
  </focus>
  <theme>
    <name>Clearlooks</name>
  </theme>
</openbox_config>
EOF

          # Set default window manager for LXQt
          mkdir -p home/user/.config/lxqt
          cat > home/user/.config/lxqt/session.conf << 'EOF'
[General]
window_manager=openbox
EOF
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
            "XDG_RUNTIME_DIR=/tmp/runtime-user"
            "QT_QPA_PLATFORMTHEME=lxqt"
            "PATH=${pkgs.lib.makeBinPath [
              pkgs.bashInteractive
              pkgs.coreutils
              pkgs.findutils
              pkgs.gnugrep
              pkgs.gnused
              pkgs.gawk
              pkgs.procps
              pkgs.util-linux
              pkgs.dbus
              pkgs.xorg.xorgserver
              pkgs.xorg.xdpyinfo
              pkgs.x11vnc
              pkgs.lxqt.lxqt-session
              pkgs.lxqt.qterminal
              pkgs.python3Packages.supervisor
              pkgs.git
              pkgs.nano
            ]}"
            "HOME=/root"
          ];
          WorkingDir = "/home/user";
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
          echo "Building NixOS LXQt Docker image..."
          nix build .#docker
          echo "Loading image into Docker..."
          docker load < result
          echo ""
          echo "✓ Done! Image loaded successfully."
          echo ""
          echo "Run with:"
          echo "  docker run -d -p 6080:6080 --name lxqt nixos-lxqt:latest"
          echo ""
          echo "Access via browser:"
          echo "  http://localhost:6080/vnc.html"
          echo ""
          echo "Or via VNC client (port 5900):"
          echo "  docker run -d -p 5900:5900 -p 6080:6080 --name lxqt nixos-lxqt:latest"
        '');
      };
    };
}