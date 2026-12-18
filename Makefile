# Run a lab from the repository root. Local SSH settings are optional.
-include local.mk
VM_DIR ?= .
SSH ?= ssh
.DEFAULT_GOAL := help
.PHONY: help vm tunnel

help:
	@echo "Inception of Things - run make PART-ACTION"
	@echo "Host      p1-up    p1-defense    p1-halt"
	@echo "Host      p2-up    p2-defense    p2-halt"
	@echo "GitOps    p3-install    p3-up    p3-defense"
	@echo "GitLab    bonus-up    bonus-connect    bonus-defense"
	@echo "More      p1-help    p2-help    p3-help    bonus-help"
	@echo "SSH       vm    tunnel    - configure VM in local.mk first"

# The two Vagrant labs share an address. Halt one before starting the other.
p1-%:
	@$(MAKE) --no-print-directory -C p1 $*

p2-%:
	@$(MAKE) --no-print-directory -C p2 $*

# Help stays available even when the standalone VM is off.
.PHONY: p3-help bonus-help
p3-help:
	@$(MAKE) --no-print-directory -C p3 help

bonus-help:
	@$(MAKE) --no-print-directory -C bonus help

# GitOps runs inside the standalone Linux VM, directly or over SSH.
ifdef VM
REMOTE = $(SSH) -t $(VM_FLAGS) $(VM)
endif

p3-%:
	@$(REMOTE) make --no-print-directory -C $(VM_DIR)/p3 $*

bonus-%:
	@$(REMOTE) make --no-print-directory -C $(VM_DIR)/bonus $*

# Keep the tunnel running in its own terminal.
vm tunnel: require-vm

.PHONY: require-vm
require-vm:
	$(if $(VM),,$(error Set VM=user@host in local.mk or on the command line))

vm:
	$(SSH) $(VM_FLAGS) $(VM)

tunnel:
	$(SSH) -N -o ExitOnForwardFailure=yes $(VM_FLAGS) -L 8080:127.0.0.1:8080 -L 8888:127.0.0.1:8888 -L 8090:127.0.0.1:8090 $(VM)
