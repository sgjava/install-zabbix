#!/bin/sh
#
# Created on June 6, 2020
#
# Updated for MariaDB and Ubuntu 26.04 LTS
#
# @author: sgoldsmith
#
# Move MariaDB database directory from default location to another location. This
# script assumes you ran install.sh already.
#
# Steven P. Goldsmith
# sgjava@gmail.com
#

# MariaDB data destination directory
destdir="/tmp"

# stdout and stderr for commands logged
logfile="$PWD/movedb.log"
rm -f "$logfile"

# Simple logger
log(){
	timestamp=$(date +"%m-%d-%Y %k:%M:%S")
	echo "$timestamp $1"
	echo "$timestamp $1" >> "$logfile" 2>&1
}

# Shut down Zabbix
log "Stopping Zabbix Server..."
sudo -E systemctl stop zabbix-server >> "$logfile" 2>&1
log "Stopping Zabbix Agent 2..."
sudo -E systemctl stop zabbix-agent2 >> "$logfile" 2>&1

# Shut down MariaDB
log "Stopping MariaDB..."
sudo -E systemctl stop mariadb >> "$logfile" 2>&1

# Copy MariaDB data directory preserving ownership and permissions
log "Copying MariaDB data directory to $destdir..."
sudo mkdir -p "$destdir" >> "$logfile" 2>&1
sudo rsync -av /var/lib/mysql "$destdir/" >> "$logfile" 2>&1
sudo chown -R mysql:mysql "$destdir/mysql" >> "$logfile" 2>&1

# Remove original MariaDB data directory
log "Removing original MariaDB data directory..."
sudo rm -rf /var/lib/mysql >> "$logfile" 2>&1

# Update MariaDB datadir configuration (with fallback to MySQL path if present)
if [ -f /etc/mysql/mariadb.conf.d/50-server.cnf ]; then
	log "Updating /etc/mysql/mariadb.conf.d/50-server.cnf..."
	sudo -E sed -i "s|^[#[:space:]]*datadir[[:space:]]*=.*|datadir = $destdir/mysql|g" /etc/mysql/mariadb.conf.d/50-server.cnf >> "$logfile" 2>&1
elif [ -f /etc/mysql/mysql.conf.d/mysqld.cnf ]; then
	log "Updating /etc/mysql/mysql.conf.d/mysqld.cnf..."
	sudo -E sed -i "s|^[#[:space:]]*datadir[[:space:]]*=.*|datadir = $destdir/mysql|g" /etc/mysql/mysql.conf.d/mysqld.cnf >> "$logfile" 2>&1
fi

# Configure AppArmor alias if AppArmor is active so MariaDB can access new datadir
if [ -f /etc/apparmor.d/tunables/alias ]; then
	if ! grep -q "alias /var/lib/mysql/ -> $destdir/mysql/," /etc/apparmor.d/tunables/alias; then
		log "Adding AppArmor alias for $destdir/mysql/..."
		echo "alias /var/lib/mysql/ -> $destdir/mysql/," | sudo tee -a /etc/apparmor.d/tunables/alias >> "$logfile" 2>&1
		sudo systemctl reload apparmor >> "$logfile" 2>&1 || true
	fi
fi

# Start MariaDB
log "Starting MariaDB..."
sudo -E systemctl start mariadb >> "$logfile" 2>&1

# Start up Zabbix
log "Starting Zabbix Server..."
sudo -E systemctl start zabbix-server >> "$logfile" 2>&1
log "Starting Zabbix Agent 2..."
sudo -E systemctl start zabbix-agent2 >> "$logfile" 2>&1
