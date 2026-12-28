#!/bin/bash
# Luciani Global web server setup. Runs once on a new Hetzner server,
# either pasted as "Cloud config" when the server is created, or run as root.
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq git curl gpg debian-keyring debian-archive-keyring apt-transport-https >/dev/null
if ! command -v caddy >/dev/null 2>&1; then
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' -o /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -qq && apt-get install -y -qq caddy >/dev/null
fi

cat > /etc/caddy/Caddyfile <<'CADDY'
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

cat > /usr/local/bin/lg-deploy <<'SH'
#!/bin/sh
if [ -d /srv/lucianiglobal/.git ]; then
  git -C /srv/lucianiglobal pull --ff-only --quiet
else
  git clone --quiet https://github.com/lucianiglobal/luciani-global-website.git /srv/lucianiglobal
fi
SH
chmod 755 /usr/local/bin/lg-deploy
git config --system --add safe.directory /srv/lucianiglobal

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
/usr/local/bin/lg-deploy || echo "Repository not reachable yet. The server keeps checking every two minutes."
systemctl enable caddy >/dev/null 2>&1
systemctl restart caddy
echo "DONE. Luciani Global is set up on this server."
