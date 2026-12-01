.PHONY: help plugin-dev plugin-nix plugin-swap plugin-status dms-restart

PLUGIN_LINK := sh scripts/plugin-link.sh

help: ## List the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

plugin-dev: ## Link the DMS plugin to this checkout and restart DMS
	@$(PLUGIN_LINK) dev

plugin-nix: ## Link the DMS plugin back to the nix store build and restart DMS
	@$(PLUGIN_LINK) nix

plugin-swap: ## Toggle the DMS plugin between this checkout and the nix store build
	@$(PLUGIN_LINK) toggle

plugin-status: ## Show which build the DMS plugin link points to
	@$(PLUGIN_LINK) status

dms-restart: ## Restart DMS twice, 2 seconds apart
	@$(PLUGIN_LINK) restart
