FROM ghcr.io/m1k1o/neko/xfce:latest

USER root

# Install only essential non-Nix dependencies
RUN apt-get update && apt-get install -y \
    curl \
    xz-utils \
    git \
    ca-certificates \
    supervisor \
    bash \
    && rm -rf /var/lib/apt/lists/*

# Enable Nix flakes configuration BEFORE installing Nix
# RUN mkdir -p /etc/nix && \
#     echo "experimental-features = nix-command flakes" > /etc/nix/nix.conf && \
#     echo "max-jobs = auto" >> /etc/nix/nix.conf && \
#     echo "trusted-users = root neko" >> /etc/nix/nix.conf

# Install Nix (official installer) - Fixed syntax
RUN curl -L https://nixos.org/nix/install -o /tmp/install-nix.sh && \
    bash /tmp/install-nix.sh --daemon && \
    rm /tmp/install-nix.sh

# Enable Nix flakes configuration AFTER installing Nix
RUN mkdir -p /root/.config/nix && \
    echo "experimental-features = nix-command flakes" > /root/.config/nix/nix.conf && \
    echo "max-jobs = auto" >> /root/.config/nix/nix.conf

# Set up Nix environment
ENV PATH="/nix/var/nix/profiles/default/bin:/root/.nix-profile/bin:${PATH}" \
    NIX_PROFILES="/nix/var/nix/profiles/default /root/.nix-profile" \
    NIX_SSL_CERT_FILE="/etc/ssl/certs/ca-certificates.crt"

# Source Nix and verify installation
RUN . /root/.nix-profile/etc/profile.d/nix.sh && \
    nix --version && \
    nix-channel --update

# Copy flake configuration
COPY flake.nix /tmp/neko-flake/flake.nix

# Install packages using flake
RUN . /root/.nix-profile/etc/profile.d/nix.sh && \
    cd /tmp/neko-flake && \
    nix profile install .#default && \
    nix profile install .#vnc-start && \
    nix profile install .#setup-desktop

# Copy supervisor config for VNC
RUN . /root/.nix-profile/etc/profile.d/nix.sh && \
    cd /tmp/neko-flake && \
    nix build .#supervisor-vnc-config && \
    cp result /etc/supervisor/conf.d/x11vnc.conf

# Set ownership
RUN chown -R neko:neko /home/neko

USER neko
WORKDIR /home/neko

# Run desktop setup
RUN /nix/var/nix/profiles/default/bin/setup-desktop || true

USER root