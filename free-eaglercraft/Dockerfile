# Free browser-client Minecraft (Eaglercraft) on a Render free web service.
# Paper 1.12.2 + EaglerXServer WebSocket bridge on Render's HTTPS port.
# Free tier: 512 MB, 0.1 CPU, sleeps after 15 min idle, ephemeral /data.
FROM itzg/minecraft-server:java17

COPY --chmod=755 render-start.sh /render-start.sh

ENV COPY_CONFIG_DEST=/data

ENTRYPOINT ["/render-start.sh"]
