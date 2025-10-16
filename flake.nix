{
  description = "Neko XFCE with Cursor, Chromium, and VNC Server";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
          };
        };        
        # VNC startup script
        vncStartScript = pkgs.writeShellScriptBin "start-vnc" ''
          #!${pkgs.bash}/bin/bash
          
          # Wait for X server to be ready
          sleep 5
          
          # Create VNC password file if it doesn't exist
          if [ ! -f "$HOME/.vnc/passwd" ]; then
            mkdir -p "$HOME/.vnc"
            echo "''${VNC_PASSWORD:-neko}" | ${pkgs.x11vnc}/bin/x11vnc -storepasswd - "$HOME/.vnc/passwd"
          fi
          
          # Start VNC server
          ${pkgs.x11vnc}/bin/x11vnc \
            -display ''${DISPLAY:-:99} \
            -rfbauth "$HOME/.vnc/passwd" \
            -rfbport 5900 \
            -shared \
            -forever \
            -loop \
            -noxdamage \
            -repeat \
            -cursor arrow \
            -ncache 10 \
            -ncache_cr \
            -o "$HOME/.vnc/x11vnc.log"
        '';

        # Desktop entry creator script
        setupDesktop = pkgs.writeShellScriptBin "setup-desktop" ''
          #!${pkgs.bash}/bin/bash
          
          mkdir -p "$HOME/Desktop"
          
          # Cursor desktop entry
          cat > "$HOME/Desktop/cursor.desktop" << EOF
          [Desktop Entry]
          Version=1.0
          Type=Application
          Name=Cursor
          Exec=${pkgs.code-cursor}/bin/cursor --no-sandbox
          Icon=cursor
          Terminal=false
          Categories=Development;IDE;
          EOF
          
          # Chromium desktop entry
          cat > "$HOME/Desktop/chromium.desktop" << EOF
          [Desktop Entry]
          Version=1.0
          Type=Application
          Name=Chromium
          Exec=${pkgs.chromium}/bin/chromium --no-sandbox
          Icon=chromium
          Terminal=false
          Categories=Network;WebBrowser;
          EOF
          
          chmod +x "$HOME/Desktop"/*.desktop
        '';

        # Supervisor config for VNC
        supervisorVncConfig = pkgs.writeText "x11vnc.conf" ''
          [program:x11vnc]
          command=${vncStartScript}/bin/start-vnc
          autorestart=true
          user=neko
          stdout_logfile=/var/log/supervisor/x11vnc.log
          stderr_logfile=/var/log/supervisor/x11vnc_err.log
          priority=100
        '';

      in {
        packages = {
          default = pkgs.buildEnv {
            name = "neko-env";
            paths = with pkgs; [
              code-cursor
              chromium
              x11vnc
              git
              nodejs
              python3
              xdg-utils
              nettools
              htop
              vim
              curl
              wget
            ];
          };

          vnc-start = vncStartScript;
          setup-desktop = setupDesktop;
          supervisor-vnc-config = supervisorVncConfig;
        };

        # Development shell for testing
        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            code-cursor
            chromium
            x11vnc
            git
            nodejs
          ];
        };
      }
    );
}