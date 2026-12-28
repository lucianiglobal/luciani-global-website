#!/bin/bash
# Luciani Global web server setup. Runs once as root, and is safe to run again.
#
# On the Luciani Unlimited server (nginx already serves lucianiunlimited.com and Arcanum there),
# run from the Mac Terminal:
#   ssh root@46.224.129.17 "curl -fsSL https://raw.githubusercontent.com/lucianiglobal/luciani-global-website/main/luciani-global-setup.sh | bash"
#
# What it does, without touching any other site on the box:
#   * clones the site to /srv/lucianiglobal and pulls GitHub's main every two minutes
#   * adds lucianiglobal.com to the web server already running (nginx or Caddy),
#     or installs Caddy on an empty server
#   * HTTPS: Caddy does it by itself. With nginx, a free Let's Encrypt certificate is requested
#     automatically as soon as lucianiglobal.com points at this server.
set -e
export DEBIAN_FRONTEND=noninteractive
DOMAIN=lucianiglobal.com
REPO=https://github.com/lucianiglobal/luciani-global-website.git
DIR=/srv/lucianiglobal
[ "$(id -u)" = 0 ] || { echo "Run as root."; exit 1; }

echo "== Packages"
apt-get update -qq
apt-get install -y -qq git curl dnsutils >/dev/null

echo "== Web server"
if systemctl is-active --quiet nginx; then WEB=nginx
elif systemctl is-active --quiet caddy; then WEB=caddy
else
  apt-get install -y -qq gpg debian-keyring debian-archive-keyring apt-transport-https >/dev/null
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' -o /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -qq && apt-get install -y -qq caddy >/dev/null
  printf '# Sites live in /etc/caddy/sites\nimport /etc/caddy/sites/*.caddy\n' > /etc/caddy/Caddyfile
  systemctl enable caddy >/dev/null 2>&1
  WEB=caddy
fi
echo "   using $WEB"

echo "== Website files"
git config --system --add safe.directory "$DIR" 2>/dev/null || true
if [ -d "$DIR/.git" ]; then git -C "$DIR" pull --ff-only --quiet; else git clone --quiet "$REPO" "$DIR"; fi
chmod -R a+rX "$DIR"

case "$WEB" in
nginx)
  CONF=/etc/nginx/sites-available/$DOMAIN
  if [ ! -f "$CONF" ]; then
    cat > "$CONF" <<'NGINX'
server {
    listen 80;
    listen [::]:80;
    server_name lucianiglobal.com www.lucianiglobal.com;
    if ($host = www.lucianiglobal.com) { return 301 https://lucianiglobal.com$request_uri; } # www forwards
    root /srv/lucianiglobal/site;
    index index.html;
    server_tokens off;
    gzip on;
    gzip_types text/css application/javascript application/json image/svg+xml;
    add_header X-Content-Type-Options nosniff always;
    add_header Referrer-Policy strict-origin-when-cross-origin always;
    location ~ /\. { deny all; }
    location ~* \.(png|jpg|jpeg|webp|svg|ico)$ { expires 7d; add_header Cache-Control "public"; try_files $uri =404; }
    location / { add_header Cache-Control "no-cache"; try_files $uri $uri.html $uri/ =404; }
    error_page 404 /404.html;
}
NGINX
    ln -sf "$CONF" /etc/nginx/sites-enabled/$DOMAIN
    if nginx -t >/dev/null 2>&1; then systemctl reload nginx; echo "   nginx now answers for $DOMAIN"
    else rm -f /etc/nginx/sites-enabled/$DOMAIN "$CONF"; nginx -t; echo "nginx refused the new site, nothing was changed."; exit 1; fi
  else
    echo "   nginx already has $DOMAIN, left as it is"
  fi
  # Certbot from snap: self contained, so it never depends on the system Python libraries
  if ! certbot --version >/dev/null 2>&1; then
    command -v snap >/dev/null || apt-get install -y -qq snapd >/dev/null
    snap install --classic certbot >/dev/null && ln -sf /snap/bin/certbot /usr/bin/certbot
  fi
  ;;
caddy)
  mkdir -p /etc/caddy/sites
  grep -q 'import /etc/caddy/sites/\*.caddy' /etc/caddy/Caddyfile 2>/dev/null || printf '\nimport /etc/caddy/sites/*.caddy\n' >> /etc/caddy/Caddyfile
  cat > /etc/caddy/sites/$DOMAIN.caddy <<'CADDY'
lucianiglobal.com {
	root * /srv/lucianiglobal/site
	encode zstd gzip
	try_files {path} {path}.html {path}/index.html
	file_server
	header {
		X-Content-Type-Options nosniff
		Referrer-Policy strict-origin-when-cross-origin
		Strict-Transport-Security "max-age=31536000"
		-Server
	}
	@static path /assets/* *.png *.jpg
	header @static Cache-Control "public, max-age=604800"
	handle_errors {
		@missing expression {err.status_code} == 404
		handle @missing {
			rewrite * /404.html
			file_server
		}
	}
}

www.lucianiglobal.com {
	redir https://lucianiglobal.com{uri} permanent
}
CADDY
  if caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1; then systemctl reload caddy 2>/dev/null || systemctl restart caddy; echo "   Caddy now answers for $DOMAIN"
  else rm -f /etc/caddy/sites/$DOMAIN.caddy; caddy validate --config /etc/caddy/Caddyfile 2>&1 | tail -5; echo "Caddy refused the new site, nothing was changed."; exit 1; fi
  ;;
esac

echo "== Updates every two minutes"
cat > /usr/local/bin/lg-deploy <<'SH'
#!/bin/sh
# Pull the latest Luciani Global website. With nginx, also fetch the HTTPS certificate
# once lucianiglobal.com and www point at this server (tried at most every 30 minutes).
DIR=/srv/lucianiglobal
if [ -d "$DIR/.git" ]; then git -C "$DIR" pull --ff-only --quiet
else git clone --quiet https://github.com/lucianiglobal/luciani-global-website.git "$DIR"; fi
chmod -R a+rX "$DIR" 2>/dev/null
if systemctl is-active --quiet nginx && [ ! -d /etc/letsencrypt/live/lucianiglobal.com ]; then
  STAMP=/var/lib/lg-certbot-last
  [ -f "$STAMP" ] && [ $(( $(date +%s) - $(cat "$STAMP") )) -lt 1800 ] && exit 0
  IP=$(curl -4 -fsS https://api.ipify.org 2>/dev/null)
  # Ask the domain's own nameserver, as Let's Encrypt does, so old cached answers do not delay HTTPS
  NS=$(dig +short NS lucianiglobal.com @1.1.1.1 | head -1)
  A=$(dig +short A lucianiglobal.com @"${NS:-1.1.1.1}" | tail -1)
  W=$(dig +short A www.lucianiglobal.com @"${NS:-1.1.1.1}" | tail -1)
  if [ -n "$IP" ] && [ "$A" = "$IP" ] && [ "$W" = "$IP" ]; then
    date +%s > "$STAMP"
    certbot --nginx -d lucianiglobal.com -d www.lucianiglobal.com --redirect --agree-tos -n --register-unsafely-without-email \
      && echo "HTTPS certificate installed for lucianiglobal.com"
  fi
fi
SH
chmod 755 /usr/local/bin/lg-deploy

cat > /etc/systemd/system/lg-deploy.service <<'UNIT'
[Unit]
Description=Pull the latest Luciani Global website from GitHub
[Service]
Type=oneshot
ExecStart=/usr/local/bin/lg-deploy
UNIT

cat > /etc/systemd/system/lg-deploy.timer <<'UNIT'
[Unit]
Description=Update the Luciani Global website every two minutes
[Timer]
OnBootSec=1min
OnUnitActiveSec=2min
[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now lg-deploy.timer >/dev/null 2>&1
/usr/local/bin/lg-deploy || true

IP=$(curl -4 -fsS https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')
echo
echo "DONE. Luciani Global is set up on this server ($IP)."
echo "At Squarespace, point lucianiglobal.com and www to $IP (A records)."
[ "$WEB" = nginx ] && echo "HTTPS follows by itself within about 30 minutes of the DNS change."
exit 0
