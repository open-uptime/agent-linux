# =============================================================================
# OpenUptime Linux Monitoring Agent — Makefile
# =============================================================================

AGENT_NAME    := openuptime-agent-linux
VERSION       := 1.0.0
INSTALL_DIR   := /etc/openuptime
SERVICE_USER  := openuptime

SCRIPTS := openuptime_agent.sh openuptime_install.sh openuptime_update.sh openuptime_uninstall.sh
CONFIG  := openuptime.cfg

.PHONY: all install uninstall update package clean lint help

all: help

help:
	@echo "OpenUptime Linux Agent v$(VERSION)"
	@echo ""
	@echo "Usage:"
	@echo "  make install UUID=<uuid> URL=<reporting_url> KEY=<api_key>  Install the agent"
	@echo "  make uninstall                                              Uninstall the agent"
	@echo "  make update                                                 Update the agent in-place"
	@echo "  make package                                                Create a distributable tarball"
	@echo "  make lint                                                   Run shellcheck on all scripts"
	@echo "  make clean                                                  Remove build artifacts"

# Install the agent locally
install:
	@if [ -z "$(UUID)" ]; then echo "ERROR: UUID is required. Usage: make install UUID=<uuid> URL=<url> KEY=<key>"; exit 1; fi
	@if [ -z "$(URL)" ]; then echo "ERROR: URL is required. Usage: make install UUID=<uuid> URL=<url> KEY=<key>"; exit 1; fi
	@if [ -z "$(KEY)" ]; then echo "ERROR: KEY is required. Usage: make install UUID=<uuid> URL=<url> KEY=<key>"; exit 1; fi
	@if [ "$$(id -u)" -ne 0 ]; then echo "ERROR: Must be run as root."; exit 1; fi
	@echo "Installing OpenUptime agent..."
	mkdir -p $(INSTALL_DIR)
	cp $(SCRIPTS) $(INSTALL_DIR)/
	cp $(CONFIG) $(INSTALL_DIR)/
	chmod 700 $(INSTALL_DIR)/*.sh
	chmod 600 $(INSTALL_DIR)/$(CONFIG)
	sed -i 's|OPENUPTIME_SERVER_UUID=""|OPENUPTIME_SERVER_UUID="$(UUID)"|' $(INSTALL_DIR)/$(CONFIG)
	sed -i 's|OPENUPTIME_REPORTING_URL=""|OPENUPTIME_REPORTING_URL="$(URL)"|' $(INSTALL_DIR)/$(CONFIG)
	sed -i 's|OPENUPTIME_API_KEY=""|OPENUPTIME_API_KEY="$(KEY)"|' $(INSTALL_DIR)/$(CONFIG)
	@# Create service user if it doesn't exist
	id -u $(SERVICE_USER) >/dev/null 2>&1 || useradd $(SERVICE_USER) -r -d $(INSTALL_DIR) -s /bin/false
	chown -R $(SERVICE_USER):$(SERVICE_USER) $(INSTALL_DIR)
	@echo "Agent installed to $(INSTALL_DIR)"
	@echo "Configure scheduling with: make enable-systemd  or  make enable-cron"

# Enable systemd timer
enable-systemd:
	@if [ "$$(id -u)" -ne 0 ]; then echo "ERROR: Must be run as root."; exit 1; fi
	@echo "Configuring systemd timer..."
	@cat > /etc/systemd/system/openuptime_agent.service <<'EOF'\
[Unit]\
Description=OpenUptime Monitoring Agent\
\
[Service]\
Type=oneshot\
User=$(SERVICE_USER)\
ExecStart=/bin/bash $(INSTALL_DIR)/openuptime_agent.sh\
EOF
	@cat > /etc/systemd/system/openuptime_agent.timer <<'EOF'\
[Unit]\
Description=Runs OpenUptime agent every minute\
\
[Timer]\
OnBootSec=1min\
OnCalendar=*-*-* *:*:00 UTC\
AccuracySec=1s\
RandomizedDelaySec=0\
Persistent=true\
Unit=openuptime_agent.service\
\
[Install]\
WantedBy=timers.target\
EOF
	systemctl daemon-reload
	systemctl enable --now openuptime_agent.timer
	@echo "Systemd timer enabled."

# Enable cron scheduling
enable-cron:
	@if [ "$$(id -u)" -ne 0 ]; then echo "ERROR: Must be run as root."; exit 1; fi
	@echo "Configuring cron schedule..."
	(crontab -u $(SERVICE_USER) -l 2>/dev/null | grep -v 'openuptime_agent.sh'; echo "* * * * * bash $(INSTALL_DIR)/openuptime_agent.sh >> $(INSTALL_DIR)/openuptime_cron.log 2>&1") | crontab -u $(SERVICE_USER) -
	@echo "Cron schedule enabled."

# Uninstall the agent
uninstall:
	@if [ "$$(id -u)" -ne 0 ]; then echo "ERROR: Must be run as root."; exit 1; fi
	bash openuptime_uninstall.sh

# Update the agent in-place (preserves config)
update:
	@if [ "$$(id -u)" -ne 0 ]; then echo "ERROR: Must be run as root."; exit 1; fi
	bash openuptime_update.sh

# Create a distributable tarball
package:
	@echo "Packaging $(AGENT_NAME) v$(VERSION)..."
	mkdir -p dist
	tar -czf dist/$(AGENT_NAME)-$(VERSION).tar.gz \
		$(SCRIPTS) $(CONFIG) Makefile README.md
	@echo "Package created: dist/$(AGENT_NAME)-$(VERSION).tar.gz"

# Run shellcheck on all scripts
lint:
	@echo "Running shellcheck..."
	@for f in $(SCRIPTS); do \
		echo "  Checking $$f..."; \
		shellcheck -x "$$f" || true; \
	done
	@echo "Lint complete."

# Remove build artifacts
clean:
	rm -rf dist/
