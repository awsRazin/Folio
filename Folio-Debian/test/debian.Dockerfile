FROM debian:13-slim
COPY out/Folio-Debian.deb /tmp/Folio-Debian.deb
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -qy --no-install-recommends \
      /tmp/Folio-Debian.deb dbus-x11 xvfb xauth fonts-dejavu-core libgl1-mesa-dri \
    && dpkg -V folio-notes && useradd --create-home notebook
WORKDIR /test
COPY test test
COPY ["test-results/Offline lecture.pdf", "test-results/Offline lecture.pdf"]
USER notebook
CMD ["sh", "test/installed.sh"]
