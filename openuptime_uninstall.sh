#!/bin/bash
#
#
#	OpenUptime Server Monitoring Agent — Uninstall Script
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

# Check if uninstall script is run by root
echo "Checking root privileges..."
if [ "$EUID" -ne 0 ]
then
	echo "ERROR: Please run the uninstall script as root."
	exit 1
fi
echo "... done."

# Remove agent folder (if exists)
echo "Checking if openuptime agent folder exists..."
if [ -d /etc/openuptime ]
then
	echo "OpenUptime agent found, deleting it..."
	rm -rf /etc/openuptime
else
	echo "No openuptime agent folder found..."
fi
echo "... done."

# Killing any running openuptime agents
echo "Killing any openuptime agent scripts that may be currently running..."
ps aux | grep -ie openuptime_agent.sh | grep -v grep | awk '{print $2}' | xargs -r kill -9
echo "... done."

# Checking if openuptime user exists
echo "Checking if openuptime user exists..."
if id -u openuptime >/dev/null 2>&1
then
	echo "The openuptime user exists, killing its processes..."
	pkill -9 -u "$(id -u openuptime)"
	echo "Deleting openuptime user..."
	userdel openuptime
else
	echo "The openuptime user doesn't exist..."
fi
echo "... done."

# Removing systemd service/timer if exists
echo "Removing any openuptime systemd service/timer, if exists..."
if command -v systemctl >/dev/null 2>&1
then
	systemctl stop openuptime_agent.timer >/dev/null 2>&1
	systemctl disable openuptime_agent.timer >/dev/null 2>&1
	rm -f /etc/systemd/system/openuptime_agent.timer
	systemctl stop openuptime_agent.service >/dev/null 2>&1
	systemctl disable openuptime_agent.service >/dev/null 2>&1
	rm -f /etc/systemd/system/openuptime_agent.service
	systemctl daemon-reload >/dev/null 2>&1
fi
echo "... done."

# Removing cronjob (if exists)
echo "Removing any openuptime cronjob, if exists..."
if command -v crontab >/dev/null 2>&1
then
	crontab -u root -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u root - >/dev/null 2>&1
	crontab -u openuptime -l 2>/dev/null | grep -v 'openuptime_agent.sh' | crontab -u openuptime - >/dev/null 2>&1
fi
echo "... done."

# Cleaning up uninstall file
echo "Cleaning up the uninstall file..."
if [ -f "$0" ]
then
	rm -f "$0"
fi
echo "... done."

# All done
echo "OpenUptime agent uninstallation completed."
