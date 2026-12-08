# Test istemcisi: sysbench 1.0.20 + MySQL 8.0 istemcisi (caching_sha2_password destekli)
FROM ubuntu:24.04
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      sysbench mysql-client netcat-openbsd iputils-ping dnsutils ca-certificates \
 && rm -rf /var/lib/apt/lists/*
CMD ["sleep", "infinity"]
