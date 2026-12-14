#!/bin/sh
#
# Created on June 7, 2020
#
# Updated for Zabbix 8.0 LTS and Ubuntu 26.04 LTS
#
# Install Zabbix Agent 2
#

# Zabbix Server URL
zabbixurl="https://cdn.zabbix.com/zabbix/sources/stable/8.0/zabbix-8.0.0.tar.gz"
zabbixarchive=$(basename "$zabbixurl")
srcdir="/usr/local/src"
zabbixconf="/usr/local/etc/zabbix_agent2.conf"
zabbixhost="192.168.1.69"
tmpdir="/tmp/zabbix-install"
logfile="$PWD/install-agent2.log"

# Ensure script is run as root
if [ "$(id -u)" -ne 0 ]; then
    echo "Please run this script as root (sudo $0)"
    exit 1
fi

rm -f "$logfile"

log(){
	timestamp=$(date +"%m-%d-%Y %k:%M:%S")
	echo "$timestamp $1"
	echo "$timestamp $1" >> "$logfile" 2>&1
}

log "Removing temp dir $tmpdir"
rm -rf "$tmpdir" >> "$logfile" 2>&1
mkdir -p "$tmpdir" >> "$logfile" 2>&1

log "Downloading $zabbixarchive to $tmpdir"
wget -q --directory-prefix="$tmpdir" "$zabbixurl" >> "$logfile" 2>&1
tar -xf "$tmpdir/$zabbixarchive" -C "$tmpdir" >> "$logfile" 2>&1
filename="${zabbixarchive%.tar.gz}"

rm -rf "${srcdir}/${filename}"
mv "$tmpdir/$filename" "${srcdir}" >> "$logfile" 2>&1

log "Installing Zabbix Agent 2..."
if [ -f /etc/systemd/system/zabbix-agent2.service ]; then
	systemctl stop zabbix-agent2 >> "$logfile" 2>&1
	log "Saving existing configuration to ${zabbixconf}.bak"
	cp "${zabbixconf}" "${zabbixconf}.bak" 2>/dev/null || true
else
	if ! getent group zabbix >/dev/null; then
		addgroup --system --quiet zabbix >> "$logfile" 2>&1
	fi
	if ! getent passwd zabbix >/dev/null; then
		adduser --quiet --system --disabled-login --ingroup zabbix --home /var/lib/zabbix --no-create-home zabbix >> "$logfile" 2>&1
	fi
	apt-get -y update >> "$logfile" 2>&1
	# Updated for Ubuntu 26.04 and Zabbix 8.0 (zlib1g-dev & libc-ares-dev)
	apt-get -y install build-essential pkg-config libpcre2-dev zlib1g-dev libc-ares-dev golang-go >> "$logfile" 2>&1
fi

# Ensure go is in path
export PATH=$PATH:/usr/local/go/bin

cd "${srcdir}/${filename}" >> "$logfile" 2>&1
log "Patching source to work on 32 bit platforms..."
if [ -f src/go/plugins/proc/procfs_linux.go ]; then
	sed -i 's/strconv.Atoi(strings.TrimSpace(line\[:len(line)-2\]))/strconv.ParseInt(strings.TrimSpace(line[:len(line)-2]),10,64)/' src/go/plugins/proc/procfs_linux.go >> "$logfile" 2>&1
fi

./configure --enable-agent2 --with-ares --prefix=/usr/local >> "$logfile" 2>&1
make install >> "$logfile" 2>&1

sed -i "s|Server=127.0.0.1|Server=$zabbixhost|g" "$zabbixconf" >> "$logfile" 2>&1
sed -i "s|ServerActive=127.0.0.1|ServerActive=$zabbixhost|g" "$zabbixconf" >> "$logfile" 2>&1
sed -i "s|Hostname=|#Hostname=|g" "$zabbixconf" >> "$logfile" 2>&1

if [ ! -f /etc/systemd/system/zabbix-agent2.service ]; then
	log "Installing Zabbix Agent 2 Service..."
	cat <<EOT > /etc/systemd/system/zabbix-agent2.service
[Unit]
Description=Zabbix Agent 2
After=syslog.target network.target

[Service]
Type=simple
User=zabbix
ExecStart=/usr/local/sbin/zabbix_agent2 -c /usr/local/etc/zabbix_agent2.conf
Restart=on-failure
RestartSec=10s

[Install]
WantedBy=multi-user.target
EOT
	systemctl daemon-reload >> "$logfile" 2>&1
	systemctl enable zabbix-agent2 >> "$logfile" 2>&1
fi

log "Starting Zabbix Agent 2..."
systemctl restart zabbix-agent2 >> "$logfile" 2>&1
rm -rf "$tmpdir"
