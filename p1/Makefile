# Two Vagrant guests, one K3s cluster
SERVER = vagrant ssh ael-mouzS
WORKER = vagrant ssh ael-mouzSW
.PHONY: help validate up status halt reload server worker nodes check defense

help:
	@echo "VMs       validate  up  status  halt  reload"
	@echo "SSH       server  worker"
	@echo "Defense   nodes  check  defense"

# Vagrant lifecycle
validate up status halt reload:
	vagrant $@

server:
	$(SERVER)

worker:
	$(WORKER)

# Show both hosts and verify the controller and agent.
nodes:
	$(SERVER) -c "kubectl get nodes -o wide"

check:
	$(SERVER) -c "systemctl is-active k3s && kubectl wait --for=condition=Ready node/ael-mouzs node/ael-mouzsw --timeout=180s"
	$(WORKER) -c "systemctl is-active k3s-agent"

defense: status
	$(SERVER) -c "hostname && ip -br -4 addr"
	$(WORKER) -c "hostname && ip -br -4 addr"
	@$(MAKE) --no-print-directory check nodes
