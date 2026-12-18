#!/usr/bin/env bash
# Team Support: forward the app's /api calls (check-ins, system info, connection log, technician
# sign-in) to MML's Odoo console. Runs ON the VM:
#   sudo TS_PROXY_KEY=<key from Odoo: team_support.api_proxy_key> bash console-api-vm.sh
set -euo pipefail
: "${TS_PROXY_KEY:?set TS_PROXY_KEY}"
ODOO_HOST="${ODOO_HOST:-www.simpleaccessms.com}"
SITE=/etc/nginx/sites-available/team-support

cat > /etc/nginx/conf.d/ts-api-limit.conf <<'NGINX'
limit_req_zone $binary_remote_addr zone=ts_api:10m rate=5r/s;
NGINX

cat > /etc/nginx/snippets/ts-api.conf <<NGINX
location /api/ {
    limit_req zone=ts_api burst=30 nodelay;
    client_max_body_size 128k;
    if (\$request_method = OPTIONS) {
        add_header Access-Control-Allow-Origin \$ts_cors_origin always;
        add_header Access-Control-Allow-Methods "GET, POST, OPTIONS" always;
        add_header Access-Control-Allow-Headers "Authorization, Content-Type" always;
        add_header Access-Control-Max-Age 86400 always;
        return 204;
    }
    rewrite ^/api/(.*)\$ /team-support/rd-api/\$1 break;
    proxy_pass https://$ODOO_HOST;
    proxy_ssl_server_name on;
    proxy_set_header Host $ODOO_HOST;
    proxy_set_header X-TS-Proxy-Key "$TS_PROXY_KEY";
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header Cookie "";
    proxy_hide_header Set-Cookie;
    proxy_hide_header Access-Control-Allow-Origin;
    add_header Access-Control-Allow-Origin \$ts_cors_origin always;
    proxy_read_timeout 30s;
}
NGINX
chmod 640 /etc/nginx/snippets/ts-api.conf

grep -q "snippets/ts-api.conf" "$SITE" || \
    sed -i '0,/    location \/ws\/id {/s//    include snippets\/ts-api.conf;\n\n    location \/ws\/id {/' "$SITE"
nginx -t
systemctl reload nginx
echo "Console API proxy ready: https://\$(hostname -f)/api/ -> https://$ODOO_HOST/team-support/rd-api/"
