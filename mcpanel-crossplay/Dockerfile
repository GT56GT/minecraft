# syntax=docker/dockerfile:1
# McPanel + playit agent + Paper/Geyser/Floodgate crossplay for Render.
# Target: linux/amd64 (Render instances), one container, panel on $PORT, /data disk.

FROM debian:trixie-slim

ARG MCPANEL_VERSION=v1.3.0
ARG MCPANEL_SHA256=87c9280aaa3eac1abe8b5bf85d41f6cd90129bc35ce33a188f1a4d77f745edb2
ARG PLAYIT_VERSION=v2.1.1
ARG PLAYIT_SHA256=b7ec3d5894257881b47b0955f67c5e23961338c934e5fdbbabfe44ad9330eb09

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      gosu \
      libstdc++6 \
      tzdata \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --uid 1000 --user-group --home-dir /data --no-create-home --shell /usr/sbin/nologin mcpanel \
 && mkdir -p /data \
 && chown mcpanel:mcpanel /data

RUN curl -fsSL -o /usr/local/bin/mcpanel \
      "https://github.com/Revise0592/McPanel/releases/download/${MCPANEL_VERSION}/mcpanel-linux-amd64" \
 && echo "${MCPANEL_SHA256}  /usr/local/bin/mcpanel" | sha256sum -c - \
 && curl -fsSL -o /usr/local/bin/playitd \
      "https://github.com/playit-cloud/playit-agent/releases/download/${PLAYIT_VERSION}/playit-linux-amd64" \
 && echo "${PLAYIT_SHA256}  /usr/local/bin/playitd" | sha256sum -c - \
 && chmod 0755 /usr/local/bin/mcpanel /usr/local/bin/playitd

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod 0755 /usr/local/bin/docker-entrypoint.sh

ENV MCPANEL_DATA=/data
WORKDIR /data
VOLUME /data

# Render injects PORT at runtime; 10000 is Render's default.
EXPOSE 10000

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s \
  CMD curl -fsS -o /dev/null "http://127.0.0.1:${PORT:-10000}/favicon.ico" || exit 1

# Entrypoint forwards SIGTERM to McPanel, which saves every world before exit.
STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
