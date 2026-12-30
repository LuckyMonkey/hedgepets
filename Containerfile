# HedgePets as one self-contained image: the Godot web export served by nginx. The export is made outside
# (tools/deploy_web.sh up to its upload step, Godot 4.7.2) and handed over as the build context "web":
#   portable-build.sh hedgepets --with web=build/web          (fridge-go infrastructure/portable; docs/PORTABLE.md)
ARG BASE=portable-static:1.27
FROM ${BASE}
ENV BASE_PATH=/hedgepets
USER root
COPY --from=web . /srv/www/
COPY deploy/portable/hedgepets.conf /etc/portable/hedgepets.conf
RUN test -s /srv/www/index.html && test -s /srv/www/index.pck && test -s /srv/www/index.wasm \
 && rm -f /srv/www/*.import && portable-gzip /srv/www
USER 101:101
