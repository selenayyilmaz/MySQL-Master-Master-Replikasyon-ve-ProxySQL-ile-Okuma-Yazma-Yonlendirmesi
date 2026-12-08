#!/usr/bin/env bash
# ProxySQL servisini yapılandırır (Kişi 2) ve Kişi 1'in kural dosyasını uygular.
#   1) monitor kimlik bilgilerini .env'den yazar
#   2) proxysql/01_servers_users_rules.sql varsa admin arayüzünde çalıştırır
#   3) tüm modülleri LOAD ... TO RUNTIME + SAVE ... TO DISK yapar
#   4) PX-06 tutarlılık kontrolünü çalıştırır
source "$(dirname "$0")/lib.sh"
require_running "$PX_CONTAINER"

log "Monitor değişkenleri ayarlanıyor (kullanıcı: $MONITOR_USER)"
px_admin <<SQL
UPDATE global_variables SET variable_value='${MONITOR_USER}'     WHERE variable_name='mysql-monitor_username';
UPDATE global_variables SET variable_value='${MONITOR_PASSWORD}' WHERE variable_name='mysql-monitor_password';
SQL

RULES="$ROOT_DIR/proxysql/01_servers_users_rules.sql"
if [[ -f "$RULES" ]]; then
  log "Uygulanıyor: proxysql/01_servers_users_rules.sql"
  px_admin < "$RULES"
else
  log "UYARI: $RULES henüz yok (Kişi 1). Sunucu/kullanıcı/kural tanımları boş kalacak."
fi

log "LOAD TO RUNTIME / SAVE TO DISK"
px_admin <<'SQL'
LOAD MYSQL VARIABLES TO RUNTIME;     SAVE MYSQL VARIABLES TO DISK;
LOAD ADMIN VARIABLES TO RUNTIME;     SAVE ADMIN VARIABLES TO DISK;
LOAD MYSQL SERVERS TO RUNTIME;       SAVE MYSQL SERVERS TO DISK;
LOAD MYSQL USERS TO RUNTIME;         SAVE MYSQL USERS TO DISK;
LOAD MYSQL QUERY RULES TO RUNTIME;   SAVE MYSQL QUERY RULES TO DISK;
SQL

log "Monitor ayarları (runtime):"
px_admin --table -e "SELECT variable_name, variable_value FROM runtime_global_variables
  WHERE variable_name LIKE 'mysql-monitor_%' AND variable_name <> 'mysql-monitor_password'
  ORDER BY variable_name;"

"$ROOT_DIR/scripts/check_px06.sh"
