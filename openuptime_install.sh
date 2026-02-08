#!/bin/bash
#
#
#	OpenUptime Server Monitoring Agent — Install Script
#	Forked from HetrixTools Linux Agent v2.3.8
#	https://github.com/openuptime
#
#
#		DISCLAIMER OF WARRANTY
#
#	The Software is provided "AS IS" and "WITH ALL FAULTS," without warranty of any kind,
#	including without limitation the warranties of merchantability, fitness for a particular purpose and non-infringement.
#	OpenUptime makes no warranty that the Software is free of defects or is suitable for any particular purpose.
#	In no event shall OpenUptime be responsible for loss or damages arising from the installation or use of the Software,
#	including but not limited to any indirect, punitive, special, incidental or consequential damages of any character including,
#	without limitation, damages for loss of goodwill, work stoppage, computer failure or malfunction, or any and all other commercial damages or losses.
#	The entire risk as to the quality and performance of the Software is borne by you, the user.
#
#

# Set PATH
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Prefer IPv4 when fetching from GitHub, fallback to IPv6 if needed
github_fetch() {
	local url="$1"
	local output="$2"
	if curl -4 -sSL -o "$output" "$url" 2>/dev/null; then
		return 0
	fi
	echo "IPv4 request failed for $url, retrying with IPv6..."
	if curl -6 -sSL -o "$output" "$url" 2>/dev/null; then
		return 0
	fi
	echo "ERROR: Unable to fetch $url via IPv4 or IPv6." >&2
	return 1
}

# Branch
BRANCH="main"

# Check if first argument is branch or UUID
if [ -n "$1" ] && [[ ! "$1" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]
then
	BRANCH=$1
	shift
fi

# Check if install script is run by root
echo "Checking root privileges..."
if [ "$EUID" -ne 0 ]
	then echo "ERROR: Please run the install script as root."
	exit 1
fi
echo "... done."

# Fetch Server UUID
OPENUPTIME_SERVER_UUID=$1

# Make sure UUID is not empty
echo "Checking Server UUID..."
if [ -z "$OPENUPTIME_SERVER_UUID" ]
	then echo "ERROR: Server UUID parameter missing."
	exit 1
fi
echo "... done."

# Fetch API Key
OPENUPTIME_API_KEY=$2

# Make sure API Key is not empty
echo "Checking API Key..."
if [ -z "$OPENUPTIME_API_KEY" ]
	then echo "ERROR: API Key parameter missing."
	exit 1
fi
echo "... done."

# Fetch Reporting URL
OPENUPTIME_REPORTING_URL=$3

# Make sure Reporting URL is not empty
echo "Checking Reporting URL..."
if [ -z "$OPENUPTIME_REPORTING_URL" ]
	then echo "ERROR: Reporting URL parameter missing."
	exit 1
fi
echo "... done."

# Check if user has selected to run agent as 'root' or as 'openuptime' user
RUN_AS_ROOT=0
if [ -n "$4" ] && [ "$4" -eq "1" ] 2>/dev/null
then
	RUN_AS_ROOT=1
fi

# Check for curl and cron/systemd availability
echo "Checking system utilities..."
command -v curl >/dev/null 2>&1 || { echo "ERROR: curl is required to run this agent." >&2; exit 1; }
USE_CRON=0
USE_SYSTEMD=0
SYSTEMCTL_AVAILABLE=0
EXISTING_CRON=0
CRON_ACTIVE=0
if command -v systemctl >/dev/null 2>&1; then
	if [ -d /run/systemd/system ] || systemctl list-units >/dev/null 2>&1; then
		SYSTEMCTL_AVAILABLE=1
	fi
fi
if command -v crontab >/dev/null 2>&1; then
	if crontab -u root -l 2>/dev/null | grep -q 'openuptime_agent.sh'; then
		EXISTING_CRON=1
	elif id -u openuptime >/dev/null 2>&1 && crontab -u openuptime -l 2>/dev/null | grep -q 'openuptime_agent.sh'; then
		EXISTING_CRON=1
	fi
	CRON_ACTIVE=$EXISTING_CRON
	if command -v pgrep >/dev/null 2>&1 && [ "$CRON_ACTIVE" -ne 1 ]; then
		for cron_process in cron crond cronie systemd-cron fcron busybox-cron busybox-crond; do
			if pgrep -x "$cron_process" >/dev/null 2>&1 || pgrep -f "$cron_process" >/dev/null 2>&1; then
				CRON_ACTIVE=1
				break
			fi
		done
	fi
	if [ "$CRON_ACTIVE" -ne 1 ] && [ "$SYSTEMCTL_AVAILABLE" -eq 1 ]; then
		for cron_service in cron crond cronie systemd-cron fcron busybox-cron busybox-crond; do
			if systemctl is-active --quiet "$cron_service"; then
				CRON_ACTIVE=1
				break
			fi
		done
		if [ "$CRON_ACTIVE" -ne 1 ]; then
			if systemctl list-units --type=service --state=active 2>/dev/null | grep -Ei '\bcron(ie)?\b' >/dev/null 2>&1; then
				CRON_ACTIVE=1
			fi
		fi
	fi
	if [ "$CRON_ACTIVE" -ne 1 ] && [ "$SYSTEMCTL_AVAILABLE" -ne 1 ]; then
		CRON_ACTIVE=1
	fi
	if [ "$CRON_ACTIVE" -eq 1 ]; then
		USE_CRON=1
	fi
fi
if [ "$USE_CRON" -ne 1 ] && [ "$SYSTEMCTL_AVAILABLE" -eq 1 ]; then
	USE_SYSTEMD=1
fi
if [ "$USE_CRON" -ne 1 ] && [ "$USE_SYSTEMD" -ne 1 ]; then
	echo "ERROR: Neither cron nor systemd is available to schedule the agent." >&2
	exit 1
fi
echo "... done."

# Remove old agent (if exists)
echo "Checking if there's any old openuptime agent already installed..."
if [ -d /etc/openuptime ]
then
	echo "Old openuptime agent found, deleting it..."
	rm -rf /etc/openuptime
else
	echo "No old openuptime agent found..."
fi
echo "... done."

# Creating agent folder
echo "Creating the openuptime agent folder..."
mkdir -p /etc/openuptime
echo "... done."

# Fetching the agent
echo "Fetching the agent..."
if ! github_fetch "https://raw.githubusercontent.com/open-uptime/agent-linux/$BRANCH/openuptime_agent.sh" "/etc/openuptime/openuptime_agent.sh"
then
	echo "ERROR: Failed to download the agent script from GitHub." >&2
	exit 1
fi
echo "... done."

# Fetching the config file
echo "Fetching the config file..."
if ! github_fetch "https://raw.githubusercontent.com/open-uptime/agent-linux/$BRANCH/openuptime.cfg" "/etc/openuptime/openuptime.cfg"
then
	echo "ERROR: Failed to download the agent configuration from GitHub." >&2
	exit 1
fi
echo "... done."

# Inserting configuration into the agent config
echo "Inserting Server UUID into agent config..."
sed -i "s|OPENUPTIME_SERVER_UUID=\"\"|OPENUPTIME_SERVER_UUID=\"$OPENUPTIME_SERVER_UUID\"|" /etc/openuptime/openuptime.cfg
echo "... done."

echo "Inserting Reporting URL into agent config..."
sed -i "s|OPENUPTIME_REPORTING_URL=\"\"|OPENUPTIME_REPORTING_URL=\"$OPENUPTIME_REPORTING_URL\"|" /etc/openuptime/openuptime.cfg
echo "... done."

echo "Inserting API Key into agent config..."
sed -i "s|OPENUPTIME_API_KEY=\"\"|OPENUPTIME_API_KEY=\"$OPENUPTIME_API_KEY\"|" /etc/openuptime/openuptime.cfg
echo "... done."

# Killing any running openuptime agents
echo "Making sure no openuptime agent scripts are currently running..."
ps aux | grep -ie openuptime_agent.sh | grep -v grep | awk '{print $2}' | xargs -r kill -9
echo "... done."

# Checking if openuptime user exists
echo "Checking if openuptime user already exists..."
if id -u openuptime >/dev/null 2>&1
then
	echo "The openuptime user already exists, killing its processes..."
	pkill -9 -u "$(id -u openuptime)"
	echo "Deleting openuptime user..."
	userdel openuptime
	echo "Creating the new openuptime user..."
	useradd openuptime -r -d /etc/openuptime -s /bin/false
	echo "Assigning permissions for the openuptime user..."
	chown -R openuptime:openuptime /etc/openuptime
	chmod -R 700 /etc/openuptime
else
	echo "The openuptime user doesn't exist, creating it now..."
	useradd openuptime -r -d /etc/openuptime -s /bin/false
	echo "Assigning permissions for the openuptime user..."
	chown -R openuptime:openuptime /etc/openuptime
	chmod -R 700 /etc/openuptime
fi
echo "... done."

# Removing old cronjob (if exists)
echo "Removing any old openuptime cronjob, if exists..."
if command -v crontab >/dev/null 2>&1
then
	crontab -u root -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u root - >/dev/null 2>&1
	crontab -u openuptime -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u openuptime - >/dev/null 2>&1
fi
echo "... done."

# Removing old systemd service/timer (if exists)
if [ "$SYSTEMCTL_AVAILABLE" -eq 1 ]; then
	systemctl stop openuptime_agent.timer >/dev/null 2>&1
	systemctl disable openuptime_agent.timer >/dev/null 2>&1
	systemctl stop openuptime_agent.service >/dev/null 2>&1
	systemctl disable openuptime_agent.service >/dev/null 2>&1
	systemctl daemon-reload >/dev/null 2>&1
fi
rm -f /etc/systemd/system/openuptime_agent.timer >/dev/null 2>&1
rm -f /etc/systemd/system/openuptime_agent.service >/dev/null 2>&1

# Setup the new systemd or cronjob timer to run the agent every minute
if [ "$USE_CRON" -eq 1 ]
then
	if [ "$RUN_AS_ROOT" -eq 1 ]
	then
		echo "Setting up the new cronjob as 'root' user..."
		crontab -u root -l 2>/dev/null | { cat; echo "* * * * * bash /etc/openuptime/openuptime_agent.sh >> /etc/openuptime/openuptime_cron.log 2>&1"; } | crontab -u root - >/dev/null 2>&1
	else
		echo "Setting up the new cronjob as 'openuptime' user..."
		crontab -u openuptime -l 2>/dev/null | { cat; echo "* * * * * bash /etc/openuptime/openuptime_agent.sh >> /etc/openuptime/openuptime_cron.log 2>&1"; } | crontab -u openuptime - >/dev/null 2>&1
	fi
elif [ "$USE_SYSTEMD" -eq 1 ]
then
	echo "Setting up systemd timer..."
	if [ "$RUN_AS_ROOT" -eq 1 ]
	then
		SERVICE_USER=root
	else
		SERVICE_USER=openuptime
	fi
	cat > /etc/systemd/system/openuptime_agent.service <<EOF
[Unit]
Description=OpenUptime Monitoring Agent

[Service]
Type=oneshot
User=$SERVICE_USER
ExecStart=/bin/bash /etc/openuptime/openuptime_agent.sh
EOF
	cat > /etc/systemd/system/openuptime_agent.timer <<EOF
[Unit]
Description=Runs OpenUptime agent every minute

[Timer]
OnBootSec=1min
OnCalendar=*-*-* *:*:00 UTC
AccuracySec=1s
RandomizedDelaySec=0
Persistent=true
Unit=openuptime_agent.service

[Install]
WantedBy=timers.target
EOF
	systemctl daemon-reload >/dev/null 2>&1
	systemctl enable --now openuptime_agent.timer >/dev/null 2>&1
	systemctl restart openuptime_agent.timer >/dev/null 2>&1
else
	echo "ERROR: Unable to configure scheduling for the agent." >&2
	exit 1
fi
echo "... done."

# Cleaning up install file
echo "Cleaning up the installation file..."
if [ -f "$0" ]
then
	rm -f "$0"
fi
echo "... done."

# Start the agent
if [ "$RUN_AS_ROOT" -eq 1 ]
then
	echo "Starting the agent under the 'root' user..."
	bash /etc/openuptime/openuptime_agent.sh > /dev/null 2>&1 &
else
	echo "Starting the agent under the 'openuptime' user..."
	sudo -u openuptime bash /etc/openuptime/openuptime_agent.sh > /dev/null 2>&1 &
fi
echo "... done."

# All done
echo "OpenUptime agent installation completed."
