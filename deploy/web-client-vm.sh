#!/usr/bin/env bash
# Team Support: WSS reverse proxy so technicians can use the RustDesk web client (rustdesk.com/web).
# Runs ON the VM:  sudo bash web-client-vm.sh <domain> <email>
set -euo pipefail
DOMAIN="${1:-ts.simpleaccessms.com}"
EMAIL="${2:-support@mobile-lab.org}"

iptables -C INPUT -p tcp --dport 80 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 80 -j ACCEPT
iptables -C INPUT -p tcp --dport 443 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 443 -j ACCEPT
netfilter-persistent save >/dev/null

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq nginx certbot python3-certbot-nginx >/dev/null

cat > /etc/nginx/sites-available/team-support <<NGINX
map \$http_origin \$ts_cors_origin {
    default "";
    "https://rustdesk.com" \$http_origin;
    "https://www.rustdesk.com" \$http_origin;
}
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;

    location = / {
        default_type text/plain;
        return 200 "Team Support server (M Mobile Lab). Downloads: https://www.simpleaccessms.com/team-support\n";
    }
    location /ws/id {
        proxy_pass http://127.0.0.1:21118;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "Upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
        add_header Access-Control-Allow-Origin \$ts_cors_origin always;
    }
    location /ws/relay {
        proxy_pass http://127.0.0.1:21119;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "Upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 120s;
        add_header Access-Control-Allow-Origin \$ts_cors_origin always;
    }
}
NGINX
ln -sf /etc/nginx/sites-available/team-support /etc/nginx/sites-enabled/team-support
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl reload nginx

certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos -m "$EMAIL" --redirect
systemctl reload nginx
echo "WEBCLIENT_OK https://$DOMAIN"
