#!/bin/bash
#
#
#	OpenUptime Server Monitoring Agent — Update Script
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

# Old Agent Path
AGENT="/etc/openuptime/openuptime_agent.sh"

# Old Config Path
CONFIG="/etc/openuptime/openuptime.cfg"

# Check if user specified branch to update to
if [ -z "$1" ]
then
	BRANCH="main"
else
	BRANCH=$1
fi

# Check if update script is run by root
echo "Checking root privileges..."
if [ "$EUID" -ne 0 ]
	then echo "ERROR: Please run the update script as root."
	exit 1
fi
echo "... done."

# Check for required system utilities (curl + either cron or systemd)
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

# Look for the old agent
echo "Looking for the old agent..."
if [ -f "$AGENT" ]
then
	echo "... done."
else
	echo "ERROR: No old agent found. Nothing to update." >&2; exit 1;
fi

# Look for the old config
echo "Looking for the old config file..."
if [ -f "$CONFIG" ]
then
	echo "... done."
else
	echo "ERROR: No config file found at $CONFIG." >&2; exit 1;
fi

# Extract data from the old config
echo "Extracting configs from the old agent..."
OPENUPTIME_SERVER_UUID=$(grep 'OPENUPTIME_SERVER_UUID="' "$CONFIG" | awk -F'"' '{ print $2 }')
OPENUPTIME_REPORTING_URL=$(grep 'OPENUPTIME_REPORTING_URL="' "$CONFIG" | awk -F'"' '{ print $2 }')
OPENUPTIME_API_KEY=$(grep 'OPENUPTIME_API_KEY="' "$CONFIG" | awk -F'"' '{ print $2 }')
NetworkInterfaces=$(grep 'NetworkInterfaces="' "$CONFIG" | awk -F'"' '{ print $2 }')
CheckServices=$(grep 'CheckServices="' "$CONFIG" | awk -F'"' '{ print $2 }')
CheckSoftRAID=$(grep 'CheckSoftRAID=' "$CONFIG" | awk -F'=' '{ print $2 }')
CheckDriveHealth=$(grep 'CheckDriveHealth=' "$CONFIG" | awk -F'=' '{ print $2 }')
RunningProcesses=$(grep 'RunningProcesses=' "$CONFIG" | awk -F'=' '{ print $2 }')
if [ -z "$RunningProcesses" ]; then RunningProcesses=0; fi
ConnectionPorts=$(grep 'ConnectionPorts="' "$CONFIG" | awk -F'"' '{ print $2 }')
CustomVars=$(grep 'CustomVars="' "$CONFIG" | awk -F'"' '{ print $2 }')
CollectEveryXSeconds=$(grep 'CollectEveryXSeconds=' "$CONFIG" | awk -F'=' '{ print $2 }')
OutgoingPings=$(grep 'OutgoingPings="' "$CONFIG" | awk -F'"' '{ print $2 }')
OutgoingPingsCount=$(grep 'OutgoingPingsCount=' "$CONFIG" | awk -F'=' '{ print $2 }')
echo "... done."

# Fetching the new agent
echo "Fetching the new agent..."
if ! github_fetch "https://raw.githubusercontent.com/open-uptime/agent-linux/$BRANCH/openuptime_agent.sh" "$AGENT"
then
	echo "ERROR: Failed to download the agent script from GitHub." >&2
	exit 1
fi
echo "... done."

# Fetching the new config file
echo "Fetching the new config file..."
if ! github_fetch "https://raw.githubusercontent.com/open-uptime/agent-linux/$BRANCH/openuptime.cfg" "/etc/openuptime/openuptime.cfg"
then
	echo "ERROR: Failed to download the agent configuration from GitHub." >&2
	exit 1
fi
echo "... done."

# Inserting preserved configuration into the new config
echo "Inserting Server UUID into agent config..."
sed -i "s|OPENUPTIME_SERVER_UUID=\"\"|OPENUPTIME_SERVER_UUID=\"$OPENUPTIME_SERVER_UUID\"|" /etc/openuptime/openuptime.cfg
echo "... done."

echo "Inserting Reporting URL into agent config..."
sed -i "s|OPENUPTIME_REPORTING_URL=\"\"|OPENUPTIME_REPORTING_URL=\"$OPENUPTIME_REPORTING_URL\"|" /etc/openuptime/openuptime.cfg
echo "... done."

echo "Inserting API Key into agent config..."
sed -i "s|OPENUPTIME_API_KEY=\"\"|OPENUPTIME_API_KEY=\"$OPENUPTIME_API_KEY\"|" /etc/openuptime/openuptime.cfg
echo "... done."

# Restore optional settings
if [ -n "$NetworkInterfaces" ]; then
	sed -i "s/NetworkInterfaces=\"\"/NetworkInterfaces=\"$NetworkInterfaces\"/" /etc/openuptime/openuptime.cfg
fi
if [ -n "$CheckServices" ]; then
	sed -i "s/CheckServices=\"\"/CheckServices=\"$CheckServices\"/" /etc/openuptime/openuptime.cfg
fi
if [ "$CheckSoftRAID" = "1" ]; then
	sed -i "s/CheckSoftRAID=0/CheckSoftRAID=1/" /etc/openuptime/openuptime.cfg
fi
if [ "$CheckDriveHealth" = "1" ]; then
	sed -i "s/CheckDriveHealth=0/CheckDriveHealth=1/" /etc/openuptime/openuptime.cfg
fi
if [ "$RunningProcesses" = "1" ]; then
	sed -i "s/RunningProcesses=0/RunningProcesses=1/" /etc/openuptime/openuptime.cfg
fi
if [ -n "$ConnectionPorts" ]; then
	sed -i "s/ConnectionPorts=\"\"/ConnectionPorts=\"$ConnectionPorts\"/" /etc/openuptime/openuptime.cfg
fi
if [ -n "$CustomVars" ]; then
	sed -i "s/CustomVars=\"custom_variables.json\"/CustomVars=\"$CustomVars\"/" /etc/openuptime/openuptime.cfg
fi
if [ -n "$CollectEveryXSeconds" ]; then
	sed -i "s/CollectEveryXSeconds=3/CollectEveryXSeconds=$CollectEveryXSeconds/" /etc/openuptime/openuptime.cfg
fi
if [ -n "$OutgoingPings" ]; then
	sed -i "s/OutgoingPings=\"\"/OutgoingPings=\"$OutgoingPings\"/" /etc/openuptime/openuptime.cfg
fi
if [ -n "$OutgoingPingsCount" ]; then
	sed -i "s/OutgoingPingsCount=20/OutgoingPingsCount=$OutgoingPingsCount/" /etc/openuptime/openuptime.cfg
fi
echo "Configuration restored."

# Refresh scheduler configuration (prefer cron when available)
if [ "$USE_CRON" -eq 1 ]
then
	echo "Ensuring cron schedule is configured..."
	CRON_TARGET_USER=""
	if crontab -u root -l 2>/dev/null | grep -q 'openuptime_agent.sh'; then
		CRON_TARGET_USER=root
	elif id -u openuptime >/dev/null 2>&1 && crontab -u openuptime -l 2>/dev/null | grep -q 'openuptime_agent.sh'; then
		CRON_TARGET_USER=openuptime
	fi
	if [ -z "$CRON_TARGET_USER" ]; then
		FILE_OWNER=$(stat -c '%U' /etc/openuptime/openuptime_agent.sh 2>/dev/null || echo openuptime)
		if [ "$FILE_OWNER" = "root" ]; then
			CRON_TARGET_USER=root
		elif [ "$FILE_OWNER" = "openuptime" ] && id -u openuptime >/dev/null 2>&1; then
			CRON_TARGET_USER=openuptime
		elif id -u openuptime >/dev/null 2>&1; then
			CRON_TARGET_USER=openuptime
		else
			CRON_TARGET_USER=root
		fi
	fi
	if [ "$CRON_TARGET_USER" = "openuptime" ] && ! id -u openuptime >/dev/null 2>&1; then
		CRON_TARGET_USER=root
	fi
	crontab -u root -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u root - >/dev/null 2>&1
	if id -u openuptime >/dev/null 2>&1; then
		crontab -u openuptime -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u openuptime - >/dev/null 2>&1
	fi
	if [ "$CRON_TARGET_USER" = "root" ]; then
		crontab -u root -l 2>/dev/null | { cat; echo "* * * * * bash /etc/openuptime/openuptime_agent.sh >> /etc/openuptime/openuptime_cron.log 2>&1"; } | crontab -u root - >/dev/null 2>&1
	else
		crontab -u openuptime -l 2>/dev/null | { cat; echo "* * * * * bash /etc/openuptime/openuptime_agent.sh >> /etc/openuptime/openuptime_cron.log 2>&1"; } | crontab -u openuptime - >/dev/null 2>&1
	fi
	if [ "$SYSTEMCTL_AVAILABLE" -eq 1 ]; then
		systemctl stop openuptime_agent.timer >/dev/null 2>&1
		systemctl disable openuptime_agent.timer >/dev/null 2>&1
		systemctl stop openuptime_agent.service >/dev/null 2>&1
		systemctl disable openuptime_agent.service >/dev/null 2>&1
		systemctl daemon-reload >/dev/null 2>&1
	fi
	rm -f /etc/systemd/system/openuptime_agent.timer >/dev/null 2>&1
	rm -f /etc/systemd/system/openuptime_agent.service >/dev/null 2>&1
	echo "... done."
elif [ "$USE_SYSTEMD" -eq 1 ]
then
	echo "Ensuring systemd service and timer schedule..."
	SERVICE_USER=$(stat -c '%U' /etc/openuptime/openuptime_agent.sh 2>/dev/null || echo root)
	if [ "$SERVICE_USER" != "root" ] && [ "$SERVICE_USER" != "openuptime" ]; then
		if id -u openuptime >/dev/null 2>&1; then
			SERVICE_USER=openuptime
		else
			SERVICE_USER=root
		fi
	fi
	if command -v crontab >/dev/null 2>&1; then
		crontab -u root -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u root - >/dev/null 2>&1
		if id -u openuptime >/dev/null 2>&1; then
			crontab -u openuptime -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u openuptime - >/dev/null 2>&1
		fi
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
	echo "... done."
fi

# Killing any running openuptime agents
echo "Making sure no openuptime agent scripts are currently running..."
ps aux | grep -ie openuptime_agent.sh | grep -v grep | awk '{print $2}' | xargs -r kill -9
echo "... done."

# Assign permissions
echo "Assigning permissions for the openuptime user..."
if id -u openuptime >/dev/null 2>&1
then
	chown -R openuptime:openuptime /etc/openuptime
	chmod -R 700 /etc/openuptime
fi

# Cleaning up update file
echo "Cleaning up the update file..."
if [ -f "$0" ]
then
	rm -f "$0"
fi
echo "... done."

# All done
echo "OpenUptime agent update completed. It can take up to two (2) minutes for new data to be collected."
